-- Opt-in startup diagnostics for the client Lua VM.
local MARKER_PATH = "./AI/USER_AI/ro-resummon-log.on"
local LOG_PATH = "./AI/USER_AI/ro-resummon-log.tsv"
local TAIL_PREFIX = "./AI/USER_AI/ro-resummon-tail-"
local PULSE_INTERVAL_MS = 5000
local BUCKET_SECONDS, TAIL_SLOTS = 900, 4
local MAX_LOG_BYTES = 128 * 1024
-- Leave room for one simultaneous bounded append from the other client.
local APPEND_HEADROOM = 1536
local MAX_SKILL_SAMPLES = 4

local enabled, markerPresent = pcall(function()
    local marker = io.open(MARKER_PATH, "rb")
    return marker and marker:close()
end)
if not enabled or not markerPresent then
    return nil
end

local function utcNow(epoch)
    local ok, date = pcall(function()
        return os.date("!%Y-%m-%dT%H:%M:%SZ", epoch)
    end)
    return ok and type(date) == "string" and date or "-"
end

local function clean(value, maxLength)
    if type(value) ~= "string" then
        return ""
    end
    return (value:sub(1, maxLength):gsub("%c", " "))
end

local cpuTimeAvailable, cpuTime = pcall(function() return os.clock() end)
local sessionSeries = rawget(_G, "ROZResummonLogSession")
if not sessionSeries then
    sessionSeries = {sequence = 0}
    rawset(_G, "ROZResummonLogSession", sessionSeries)
end
sessionSeries.sequence = sessionSeries.sequence + 1
local session = table.concat({
    utcNow(),
    cpuTimeAvailable and type(cpuTime) == "number" and math.floor(cpuTime * 1000000) or 0,
    tostring(sessionSeries):match("(%x+)$") or "unknown",
    sessionSeries.sequence,
}, "/")
local writing = true
local seen = {}
local sawAction, sawSkill = false, false
local tailWriting = true
local lastPulse, tailBucket, fullBucket
local moves, attacks, skills = 0, 0, 0
local lastAction, lastSkill
local skillIds = {8013, 8014}
local lastAnySkillAt, lastSkillAt = nil, {}

local function newSkillWindow()
    return {
        attempts=0,
        results={["1"]=0, ["0"]=0, ["nil"]=0, error=0, other=0},
        sources={auto=0, direct=0, reserved=0},
        manual={direct=0, reserved=0, edges=0, pendingDirect=0, pendingReserved=0},
        samples={},
    }
end

local skillWindow = {[8013]=newSkillWindow(), [8014]=newSkillWindow()}

local function boundedNumber(value, length)
    if type(value) ~= "number" or value ~= value then return "-" end
    return tostring(value):sub(1, length)
end

local function flag(value)
    if value == true then return "1" end
    if value == false then return "0" end
    return "-"
end

local function elapsed(now, previous)
    if type(now) ~= "number" or type(previous) ~= "number" or now < previous then return "-" end
    return boundedNumber(now - previous, 10)
end

-- These records stay in memory until the existing rolling heartbeat is written.
local function recordSkill(skill, source, level, motion, sp, lowPet, lowOwner, now, ok, result, target, health)
    if not tailWriting then return end
    local previousAny, previousSame = lastAnySkillAt, lastSkillAt[skill]
    lastAnySkillAt = now
    local entry = skillWindow[skill]
    if not entry then return end
    lastSkillAt[skill] = now

    local status = "other"
    if not ok then status = "error"
    elseif result == 1 then status = "1"
    elseif result == 0 then status = "0"
    elseif result == nil then status = "nil" end
    if not entry.sources[source] then source = "auto" end

    entry.attempts = entry.attempts + 1
    entry.results[status] = entry.results[status] + 1
    entry.sources[source] = entry.sources[source] + 1
    local sample = table.concat({status, source, boundedNumber(level, 8), boundedNumber(motion, 8),
        boundedNumber(sp, 8), flag(lowPet), flag(lowOwner), elapsed(now, previousAny),
        elapsed(now, previousSame)}, "/")
    local prayerHealth
    if skill == 8014 then
        health = health or {}
        prayerHealth = table.concat({boundedNumber(target, 10), boundedNumber(health[1], 8),
            boundedNumber(health[2], 8), boundedNumber(health[3], 8), boundedNumber(health[4], 8)}, "/")
    end
    if #entry.samples >= MAX_SKILL_SAMPLES then table.remove(entry.samples, 1) end
    entry.samples[#entry.samples + 1] = {text=sample, at=now, prayerHealth=prayerHealth}
end

local function recordManual(skill, source, stage)
    if not tailWriting then return end
    local entry = skillWindow[skill]
    if not entry then return end
    local manual = entry.manual
    if stage == "raw" and (source == "direct" or source == "reserved") then
        manual[source] = manual[source] + 1
    elseif stage == "edge" and source == "reserved" then
        manual.edges = manual.edges + 1
    elseif stage == "pending" then
        if source == "direct" then manual.pendingDirect = manual.pendingDirect + 1 end
        if source == "reserved" then manual.pendingReserved = manual.pendingReserved + 1 end
    end
end

local function skillPulseDetail(now)
    local fields = {}
    for _, skill in ipairs(skillIds) do
        local entry = skillWindow[skill]
        local results, sources, manual = entry.results, entry.sources, entry.manual
        fields[#fields + 1] = "s" .. skill .. "=" .. table.concat({entry.attempts, results["1"],
            results["0"], results["nil"], results.error, results.other,
            sources.auto, sources.direct, sources.reserved}, ",")
        fields[#fields + 1] = "m" .. skill .. "=" .. table.concat({manual.direct, manual.reserved,
            manual.edges, manual.pendingDirect, manual.pendingReserved}, ",")
        local samples = {}
        for i, sample in ipairs(entry.samples) do
            samples[i] = sample.text .. "/" .. elapsed(now, sample.at)
        end
        fields[#fields + 1] = "s" .. skill .. "a=" .. (#samples > 0 and table.concat(samples, "|") or "-")
        if skill == 8014 then
            local healthSamples = {}
            for i, sample in ipairs(entry.samples) do
                healthSamples[i] = sample.prayerHealth .. "/" .. elapsed(now, sample.at)
            end
            fields[#fields + 1] = "h8014=" .. (#healthSamples > 0 and table.concat(healthSamples, "|") or "-")
        end
    end
    return " " .. table.concat(fields, " ")
end

local function writeLine(path, line, mode)
    local file
    local ok, result = pcall(function()
        file = io.open(path, mode)
        if not file then
            return nil
        end
        local size = file:seek("end")
        if not size then
            return nil
        end
        if size + #line > MAX_LOG_BYTES - APPEND_HEADROOM then
            return "full"
        end
        if file:write(line) then
            return "written"
        end
    end)
    if file then
        local closeOk, closed = pcall(file.close, file)
        if ok and closeOk and closed then
            return result
        end
    end
end

local function readBucket(path)
    local file, _, errorCode = io.open(path, "rb")
    if not file then
        return nil, errorCode == 2 -- The slot may not exist yet.
    end
    local readOk, head, readError = pcall(file.read, file, 384)
    local closeOk, closed = pcall(file.close, file)
    if not readOk or readError or not closeOk or not closed then
        return nil, false
    end
    if not head or head == "" then
        return nil, true
    end
    local bucket = tonumber(head:match("^[^\n]*\theartbeat\tbucket=(%d+) "))
    return bucket, bucket ~= nil
end

local function writeTail(path, line, bucket)
    if tailBucket == bucket then
        return writeLine(path, line, "ab")
    end
    local stored, readable = readBucket(path)
    if not readable then
        return nil
    end
    if stored == bucket then
        return writeLine(path, line, "ab")
    end
    if stored and stored > bucket then
        return "retry"
    end

    -- One client can replace a previous bucket. Recheck after winning the claim.
    local claimPath = path .. "." .. bucket .. ".lock"
    local claim, _, errorCode = io.open(claimPath, "wbx")
    if not claim then
        return errorCode == 17 and "retry" or nil
    end
    local closeOk, closed = pcall(claim.close, claim)
    local ok, result = pcall(function()
        if not closeOk or not closed then
            return nil
        end
        local current, safe = readBucket(path)
        if not safe then
            return nil
        end
        if current and current > bucket then
            return "retry"
        end
        return writeLine(path, line, current == bucket and "ab" or "wb")
    end)
    pcall(os.remove, claimPath)
    return ok and result or nil
end

local function pulse(now, state)
    if not tailWriting or type(now) ~= "number" or now ~= now
        or (lastPulse and now >= lastPulse and now - lastPulse < PULSE_INTERVAL_MS) then
        return
    end
    lastPulse = now

    local timeOk, epoch = pcall(function() return os.time() end)
    if not timeOk or type(epoch) ~= "number" or epoch < 0 then
        tailWriting = false
        return
    end
    local bucket = math.floor(epoch / BUCKET_SECONDS)
    if bucket == fullBucket then
        return
    end
    local detail = "bucket=" .. bucket .. " tick=" .. now .. " " .. clean(state, 320)
        .. " move=" .. moves .. " attack=" .. attacks .. " skill=" .. skills
        .. " last_action=" .. (lastAction or "-") .. " last_skill=" .. (lastSkill or "-")
        .. skillPulseDetail(now)
    local line = table.concat({utcNow(epoch), session, "heartbeat", detail}, "\t") .. "\n"
    local path = TAIL_PREFIX .. bucket % TAIL_SLOTS .. ".tsv"
    local ok, result = pcall(writeTail, path, line, bucket)
    if ok and result == "written" then
        tailBucket = bucket
        moves, attacks, skills = 0, 0, 0
        lastAction, lastSkill = nil, nil
        for _, skill in ipairs(skillIds) do skillWindow[skill] = newSkillWindow() end
    elseif ok and result == "full" then
        fullBucket = bucket
    elseif not ok or result ~= "retry" then
        tailWriting = false
    end
end

local function mark(event, detail)
    event = clean(event, 48)
    if not writing or event == "" or seen[event] then
        return
    end
    seen[event] = true
    local line = table.concat({utcNow(), session, event, clean(detail, 192)}, "\t") .. "\n"
    writing = writeLine(LOG_PATH, line, "ab") == "written"
end

local function wrapAction(kind, native)
    if type(native) ~= "function" then
        return native
    end
    local action = clean(kind, 32)
    local actionName = action:lower()
    local isSkill = actionName:find("skill", 1, true) == 1
    local isMove = actionName:find("move", 1, true) == 1
    return function(...)
        if tailWriting then
            lastAction = action
            if isSkill then
                skills = skills + 1
                local skill = select(3, ...)
                lastSkill = type(skill) == "number" and skill or nil
            elseif isMove then
                moves = moves + 1
            elseif actionName == "attack" then
                attacks = attacks + 1
            end
        end
        if not writing or (sawAction and (sawSkill or not isSkill)) then
            return native(...)
        end
        local firstAction, firstSkill = not sawAction, isSkill and not sawSkill
        sawAction, sawSkill = true, sawSkill or isSkill
        local detail = "kind=" .. action
        if isSkill then
            local _, level, skill = ...
            if type(level) == "number" and type(skill) == "number" then
                detail = detail .. " level=" .. level .. " skill=" .. skill
            end
        end
        if firstAction then
            mark("first_action_begin", detail)
        end
        if firstSkill then
            mark("first_skill_begin", detail)
        end
        local function recordReturns(...)
            local value = ...
            local valueType = type(value)
            local returned = detail .. " return_count=" .. select("#", ...) .. " result_type=" .. valueType
            if valueType == "number" or valueType == "boolean" then
                returned = returned .. " result=" .. tostring(value)
            elseif valueType == "string" then
                returned = returned .. " result_length=" .. #value
            end
            if firstAction then
                mark("first_action_return", returned)
            end
            if firstSkill then
                mark("first_skill_return", returned)
            end
            return ...
        end
        -- Let native errors propagate as before. A missing return record keeps the boundary visible.
        return recordReturns(native(...))
    end
end

return {mark = mark, wrapAction = wrapAction, pulse = pulse,
    recordSkill = recordSkill, recordManual = recordManual,
    tailEnabled = function() return tailWriting end}
