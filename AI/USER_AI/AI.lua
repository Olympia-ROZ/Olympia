-- Standalone Vanilmirth bootstrap for the game's documented AI API.
-- The combat policy is kept in the companion AI_EarlyCombat.lua file.
V_OWNER, V_POSITION, V_MOTION, V_HOMUNTYPE = 0, 1, 3, 7
V_SP, V_POSITION_APPLY_SKILLATTACKRANGE, V_SKILLATTACKRANGE_LEVEL = 9, 13, 14
MOTION_STAND, MOTION_MOVE, MOTION_ATTACK, MOTION_DEAD, MOTION_ATTACK2 = 0, 1, 2, 3, 9
NONE_CMD, ATTACK_OBJECT_CMD, SKILL_OBJECT_CMD = 0, 3, 7

VanilmirthRecovery = {hp=80, level=3, petHp=25, petLevel=4, sp=40, delay=3000}

local ok, diagnostics = pcall(dofile, "./AI/USER_AI/AI_ResummonLog.lua")
if not ok then diagnostics = nil end
if diagnostics then diagnostics.mark("load_begin", "build=vanilmirth-standalone-20261218") end
PetResummonLog = diagnostics
local combat = dofile("./AI/USER_AI/AI_EarlyCombat.lua")
PetResummonLog = nil
if diagnostics then diagnostics.mark("load_ready", "mode=early_combat") end

local ACTOR_REFRESH_MS, FOLLOW_DISTANCE, FOLLOW_RETRY_MS = 334, 2, 500
local RELOCATION_DISTANCE = 12
local supported = {[4]=true, [8]=true, [12]=true, [16]=true}
local frame = {}
local activePet, activeOwner, lastTick, lastPet, lastScan, actors
local actorsUsable
local followX, followY, followAt
local seenCallback, seenReady, seenScan, seenScanResult, seenRoute
local lastHeartbeat, combatCompletedAt
local pulse = diagnostics and diagnostics.pulse
local startupMove = diagnostics and diagnostics.wrapAction("Move", Move) or Move

local function validCell(x, y)
    return type(x)=="number" and type(y)=="number" and x>=0 and y>=0
end

local function actorId(id)
    return type(id) == "number" and id > 0 and id <= 4294967295 and id % 1 == 0
end

local function modePath(owner)
    if actorId(owner) then
        return "./AI/USER_AI/Olympia_Mode_" .. string.format("%.0f", owner) .. ".txt"
    end
end

-- Save only a completed mode selection. The preference belongs to the owner;
-- the pet actor ID is recorded for validation and may change at a map portal.
-- Loading the preference never restores an old target or movement command.
local function saveMode(owner, pet, now, active)
    local path = modePath(owner)
    if not path or not actorId(pet) then return end
    local file
    local ok, written = pcall(function()
        file = io.open(path, "wb")
        if file then return file:write(string.format("%.0f %.0f %d\n", pet, now, active and 1 or 0)) end
    end)
    local closed, result
    if file then closed, result = pcall(file.close, file) end
    if not (ok and written and closed and result) and diagnostics then
        diagnostics.mark("mode_save_failed", "mode=" .. (active and "active" or "bodyguard"))
    end
end

local function loadMode(owner, pet, now)
    local path = modePath(owner)
    if not path or not actorId(pet) then return false end
    local file
    local ok, record = pcall(function()
        file = io.open(path, "rb")
        if file then return file:read(80) end
    end)
    if file then pcall(file.close, file) end
    if not ok or type(record) ~= "string" then return false end
    local savedPet, savedTick, active = record:match("^(%d+) (%d+) ([01])\n$")
    if active ~= "1" then return false end
    if actorId(tonumber(savedPet)) and tonumber(savedTick) <= now then
        if diagnostics then diagnostics.mark("mode_restore", "mode=active") end
        return true
    end
    -- Invalid data or an earlier clock cannot restore an old active preference.
    saveMode(owner, pet, now, false)
    return false
end

frame.modeChanged = saveMode

-- Before GetActors returns its first usable snapshot, keep the pet two cells
-- from the owner, limiting resends of an unchanged destination to 500 ms.
local function boundedFollow(pet, now, ownerX, ownerY, petX, petY)
    local offsetX, offsetY = petX-ownerX, petY-ownerY
    if math.max(math.abs(offsetX), math.abs(offsetY)) <= FOLLOW_DISTANCE then
        followAt = nil
        return
    end
    local x = ownerX + math.min(FOLLOW_DISTANCE, math.max(-FOLLOW_DISTANCE, offsetX))
    local y = ownerY + math.min(FOLLOW_DISTANCE, math.max(-FOLLOW_DISTANCE, offsetY))
    if x~=followX or y~=followY or followAt==nil or now<followAt or now-followAt>=FOLLOW_RETRY_MS then
        startupMove(pet, x, y)
        followX, followY, followAt = x, y, now
    end
end

local function reset(active, preserveCooldowns)
    activePet, activeOwner, lastScan, actors = nil, nil, nil, nil
    actorsUsable = false
    followX, followY, followAt = nil, nil, nil
    combatCompletedAt = nil
    combat.reset(active, preserveCooldowns)
end

local function recordActivity(now, mode, owner, pet, motion)
    if not pulse or (lastHeartbeat and now>=lastHeartbeat and now-lastHeartbeat<5000) then return end
    lastHeartbeat = now
    local detail = string.format("mode=%s owner=%s pet=%s motion=%s", mode, tostring(owner), tostring(pet), tostring(motion))
    if frame.now==now and frame.owner==owner then
        detail = detail .. string.format(" owner_xy=%d,%d pet_xy=%d,%d actors=%d",
            frame.ownerX, frame.ownerY, frame.petX, frame.petY, actors and #actors or 0)
    end
    if mode=="early_combat" and combat.describe then
        local age = combatCompletedAt and now-combatCompletedAt or "-"
        detail = detail .. " done_age="..tostring(age).." "..combat.describe(now)
    end
    pulse(now, detail)
end

function AI(pet)
    if diagnostics and not seenCallback then
        seenCallback = true
        diagnostics.mark("first_callback", "pet="..tostring(pet))
    end
    local now = GetTick()
    if now == lastTick and pet == lastPet then return end
    if lastTick and now < lastTick then reset() end
    lastTick, lastPet = now, pet

    local owner, motion = GetV(V_OWNER, pet), GetV(V_MOTION, pet)
    local hasOwner = type(owner)=="number" and owner>0
    local ownerMotion
    if motion~=MOTION_DEAD and hasOwner then ownerMotion = GetV(V_MOTION, owner) end
    if motion==MOTION_DEAD or ownerMotion==MOTION_DEAD then
        if activePet then
            if combat.isActive() then saveMode(activeOwner, activePet, now, false) end
            reset()
        end
        if diagnostics then diagnostics.mark("wait_dead", "pet_or_owner") end
        recordActivity(now, "wait_dead", owner, pet, motion)
        return
    end
    local petType = GetV(V_HOMUNTYPE, pet)
    if not hasOwner or type(petType)~="number" or petType<=0 then
        if diagnostics then diagnostics.mark("wait_identity", "owner_or_pet_type") end
        recordActivity(now, "wait_identity", owner, pet, motion)
        return
    end
    local ownerX, ownerY = GetV(V_POSITION, owner)
    local petX, petY = GetV(V_POSITION, pet)
    if not validCell(ownerX, ownerY) or not validCell(petX, petY) then
        if diagnostics then diagnostics.mark("wait_position", "owner_or_pet_position") end
        recordActivity(now, "wait_position", owner, pet, motion)
        return
    end
    if diagnostics and not seenReady then
        seenReady = true
        diagnostics.mark("first_ready", string.format("tick=%s owner=%s pet=%s type=%s motion=%s",
            tostring(now), tostring(owner), tostring(pet), tostring(petType), tostring(motion)))
    end
    if activePet ~= pet or activeOwner ~= owner then
        reset(supported[petType] and loadMode(owner, pet, now), activeOwner == owner)
        activePet, activeOwner = pet, owner
    elseif frame.ownerX and math.max(math.abs(ownerX-frame.ownerX), math.abs(ownerY-frame.ownerY)) > RELOCATION_DISTANCE then
        -- A relocation can invalidate every cached actor, even if the pet ID
        -- and old target handle still look valid to the client.
        reset(combat.isActive(), true)
        activePet, activeOwner = pet, owner
    end
    if not supported[petType] then
        -- This standalone package implements Vanilmirth only.
        boundedFollow(pet, now, ownerX, ownerY, petX, petY)
        return
    end

    frame.owner, frame.motion, frame.now, frame.ownerMotion = owner, motion, now, ownerMotion
    frame.ownerX, frame.ownerY, frame.petX, frame.petY = ownerX, ownerY, petX, petY
    local refreshed = not lastScan or now - lastScan >= ACTOR_REFRESH_MS
    if refreshed then
        if diagnostics and not seenScan then
            seenScan = true
            diagnostics.mark("first_scan_begin", "tick="..tostring(now))
        end
        local visible = GetActors()
        lastScan = now
        if type(visible) ~= "table" then
            if diagnostics then diagnostics.mark("first_scan_unavailable", "return_type="..type(visible)) end
            actorsUsable = false
            refreshed = false
        else
            if diagnostics and not seenScanResult then
                seenScanResult = true
                diagnostics.mark("first_scan_ready", "tick="..tostring(now).." actors="..#visible)
            end
            actors = visible
            actorsUsable = true
        end
    end
    if not actors then
        if diagnostics then diagnostics.mark("startup_follow_without_snapshot", "mode=follow") end
        recordActivity(now, "wait_snapshot", owner, pet, motion)
        boundedFollow(pet, now, ownerX, ownerY, petX, petY)
        return
    end
    frame.refreshed = refreshed
    frame.actorSnapshotUsable = actorsUsable
    if diagnostics and not seenRoute then
        seenRoute = true
        diagnostics.mark("first_route", "mode=early_combat")
    end
    recordActivity(now, "early_combat", owner, pet, motion)
    local result = combat.run(pet, frame, actors)
    if pulse then combatCompletedAt = now end
    return result
end
