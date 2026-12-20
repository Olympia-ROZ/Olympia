-- Vanilmirth field and dungeon policy. All distances are in map cells.
local dungeon = {
    [3810] = 40, [3811] = 40, [3812] = 40, -- Poring Village
    [3813] = 30, [3814] = 30, [3815] = 30, [3816] = 30,
    [3903] = 10, [3901] = 15, -- Orc flower, then hero
    [3897] = 30, [3898] = 30, [3899] = 30, [3900] = 30,
    [3974] = 10, [3975] = 15, [3973] = 25, [3972] = 30, -- dangerous egg, then boss
}
local boss = {[3810]=true, [3811]=true, [3812]=true, [3901]=true, [3975]=true}
local recovery = VanilmirthRecovery
local CAPRICE, CAPRICE_RANGE = 8013, 6
-- Harvest nodes and non-retaliating eggs and pupae use normal attacks.
-- This list gates automatic Caprice only, leaving selection and pursuit unchanged.
local skipAutoCaprice = {
    [1078] = true, [1079] = true, [1080] = true, -- red, blue, green plants
    [1081] = true, [1082] = true, [1083] = true, -- yellow, white, shining plants
    [1084] = true, [1085] = true, -- black and red mushrooms
    [1008] = true, [1047] = true, [1048] = true, [1097] = true, -- pupa and passive eggs
}
local FIELD_LEASH, ENGAGEMENT_LEASH, MANUAL_LEASH = 8, 12, 14
-- An out-of-melee approach can time out even if the client finds no landing.
local NO_MOVEMENT_MS, FOCUS_STALL_MS, APPROACH_RETRY_MS = 2000, 1050, 350
local MANUAL_CAST_WAIT_MS = 1000
local CAPRICE_INTERVAL_MS = 2850
local MANUAL_ECHO_MS = 500
local WALL_RETURN_TIMEOUT_MS = 1000
local GROUND_MOVE_STALL_MS = 1000
local ACTIVE_BY_DEFAULT, ACTIVE_FIELD_PRIORITY = true, 70
local state = {blocked = {}, active = ACTIVE_BY_DEFAULT}
local Move, MoveToOwner, Attack, SkillObject = Move, MoveToOwner, Attack, SkillObject
local log = PetResummonLog
if log then
    Move = log.wrapAction("Move", Move)
    MoveToOwner = log.wrapAction("MoveToOwner", MoveToOwner)
    Attack = log.wrapAction("Attack", Attack)
    SkillObject = log.wrapAction("SkillObject", SkillObject)
end

local function ready(now, previous, interval)
    return previous == nil or now < previous or now - previous >= interval
end

local function cell(x, y)
    return type(x) == "number" and type(y) == "number" and x >= 0 and y >= 0
end

local function distance(x, y, a, b)
    return math.max(math.abs(a - x), math.abs(b - y))
end

local function meleeLanding(frame, target, x, y, melee, leash)
    local a, b = GetV(V_POSITION_APPLY_SKILLATTACKRANGE, target, 0, 0)
    if cell(a, b) and (a ~= x or b ~= y) and distance(a, b, x, y) <= melee
        and distance(frame.ownerX, frame.ownerY, a, b) <= leash then
        return a, b
    end
    return nil, nil, a, b
end

local function blockedApproach(frame, class, x, y, route)
    return {class=class, x=x, y=y, ownerX=frame.ownerX, ownerY=frame.ownerY,
        landingX=route.x, landingY=route.y}
end

local function changedApproachGeometry(record, frame, class, x, y)
    return record.class ~= class or record.x ~= x or record.y ~= y
        or distance(frame.ownerX, frame.ownerY, record.ownerX, record.ownerY) >= 2
end

local function changedApproachContext(record, frame, class, x, y, melee)
    return distance(frame.petX, frame.petY, x, y) <= melee
        or changedApproachGeometry(record, frame, class, x, y)
end

-- The client uses floored Euclidean distance for the manual skill range.
local function skillDistance(x, y, a, b)
    return math.floor(math.sqrt((a - x)^2 + (b - y)^2))
end

local function isCapriceCommand(command)
    return command and command[1] == SKILL_OBJECT_CMD and command[3] == CAPRICE
end

local function sameManualInput(command, previous)
    return previous and isCapriceCommand(command) and command[2] == previous.level and command[4] == previous.target
end

local function manualLanding(frame, manual, x, y, melee)
    local a, b = GetV(V_POSITION_APPLY_SKILLATTACKRANGE, manual.target, CAPRICE, manual.level)
    if cell(a, b) and (a ~= x or b ~= y) and skillDistance(a, b, x, y) <= manual.range
        and distance(frame.ownerX, frame.ownerY, a, b) <= MANUAL_LEASH then
        return a, b
    end
    return meleeLanding(frame, manual.target, x, y, melee, MANUAL_LEASH)
end

local function monster(id, pet, owner)
    if type(id) ~= "number" or id <= 0 or id == owner or id == pet or IsMonster(id) ~= 1
        or GetV(3, id) == 3 then return nil end
    local class = GetV(7, id)
    if type(class) == "number" and class >= 1000 then return class end
end

local function hpBelow(id, percent)
    local hp, max = GetV(8, id), GetV(10, id)
    if type(hp) == "number" and hp > 0 and type(max) == "number" and max > 0 then
        return hp * 100 < percent * max, hp, max
    end
    return nil, hp, max
end

local function recordManualDiagnostic(skill, source, stage)
    if log and log.recordManual then pcall(log.recordManual, skill, source, stage) end
end

local function cast(pet, level, skill, target, frame, manualSource, sp, lowPet, lowOwner, diagnosticSource, health)
    local now = frame.now
    local beforeSp = manualSource and log and GetV(V_SP, pet)
    local ok, result = pcall(SkillObject, pet, level, skill, target)
    local submitted = ok and (result == 1 or (skill == CAPRICE and result == nil))
    if log and log.recordSkill then
        local observedSp = type(beforeSp) == "number" and beforeSp or sp
        pcall(log.recordSkill, skill, diagnosticSource or manualSource or "auto", level, frame.motion,
            observedSp, lowPet, lowOwner, now, ok, result, target, health)
    end
    if manualSource and log then
        log.mark("manual_caprice_dispatch_" .. manualSource, "level=" .. level .. " target=" .. target
            .. " result=" .. (ok and tostring(result) or "error"))
        if submitted then state.manualObservation = {source=manualSource, target=target, sp=beforeSp, at=now} end
    end
    if submitted then
        state.castAt, state.sawCastMotion = now, false
        state.needBasic, state.attackAt = true, nil
        state.interruptedApproach = frame.motion == MOTION_MOVE and state.approach or nil
        return true
    end
    return false
end

local function engagementLimit(id, class, ownerTarget, canRoam, ownerDistance)
    if id and id == state.manual then return MANUAL_LEASH end
    local support = state.focusSupport
    local pursuingNeutral = support and support.neutral and (support.moving or support.probing) and support.id == id
    if class and not dungeon[class] and (id == ownerTarget
        or (canRoam and (ownerDistance <= FIELD_LEASH or id == state.extendedTarget or pursuingNeutral))) then
        return ENGAGEMENT_LEASH
    end
    return FIELD_LEASH
end

local function diagnosticValue(value)
    return value ~= nil and tostring(value):sub(1, 8) or "-"
end

local function rememberSelection(diag, key, reason, id, class, x, y, a, b)
    if not diag[key] then
        diag[key] = table.concat({reason, diagnosticValue(id), diagnosticValue(class),
            diagnosticValue(x), diagnosticValue(y), diagnosticValue(a), diagnosticValue(b)}, "/")
    end
end

local function selectTarget(pet, frame, actors, ownerTarget, melee, canRoam, ownerDistance)
    local best, rank, nearest
    local bestLandingX, bestLandingY, bestLimit, bestSameRecovery
    local supportFocus, supportRange, neutralContext, supportVisible
    local priorNeutral = state.focusSupport and state.focusSupport.neutral
        and (state.focusSupport.moveUsed or state.focusSupport.probeUsed)
        and state.focusSupport or nil
    local diag = log and log.tailEnabled and log.tailEnabled()
        and {monsters=0, eligible=0, checked=0, invalid=0, same=0, outside=0, at=frame.now}
    local sameRetries = state.sameLandingRetries or {}
    state.sameLandingRetries = sameRetries
    local failedProbes = state.failedProbes
    local visibleRetries = (next(sameRetries) or (failedProbes and next(failedProbes))) and {}
    local meleeOwnerThreat, meleePetThreat = 45, 47 -- after dungeon and manual targets
    local ownerClass = monster(ownerTarget, pet, frame.owner)
    if ownerClass then
        local visible
        for _, actor in pairs(actors) do
            if actor == ownerTarget then
                visible = true
                break
            end
        end
        -- A visible distant focus still restricts unrelated pursuit to local defense.
        -- A stale owner target outside the actor snapshot does not.
        if not visible then ownerClass = nil end
    end
    local hasOwnerFocus = ownerClass and not dungeon[ownerClass]
    local canChaseFocus = ready(frame.now, state.focusStalledAt, FOCUS_STALL_MS)
    for id in pairs(state.blocked) do
        if not monster(id, pet, frame.owner) then
            state.blocked[id], sameRetries[id] = nil, nil
        end
    end
    for _, id in pairs(actors) do
        local class = id == ownerTarget and ownerClass or monster(id, pet, frame.owner)
        if class then
            if diag then diag.monsters = diag.monsters + 1 end
            local x, y = GetV(1, id)
            if state.focusSupport and state.focusSupport.id == id then supportVisible = true end
            if priorNeutral and priorNeutral.id == id and cell(x, y)
                and not changedApproachContext(priorNeutral, frame, class, x, y, melee) then
                neutralContext = id
            end
            local limit = engagementLimit(id, class, ownerTarget, canRoam, ownerDistance)
            local blocked = state.blocked[id]
            local retry = sameRetries[id]
            local failedProbe = failedProbes and failedProbes[id]
            if retry or failedProbe then visibleRetries[id] = true end
            if failedProbe and cell(x, y) and changedApproachGeometry(failedProbe, frame, class, x, y) then
                failedProbes[id] = nil
            end
            -- A delayed approach can put the pet in melee after we stopped chasing.
            if blocked and cell(x, y) and changedApproachContext(blocked, frame, class, x, y, melee) then
                state.blocked[id], blocked = nil, nil
            end
            if retry and cell(x, y) and changedApproachContext(retry, frame, class, x, y, melee) then
                sameRetries[id], retry = nil, nil
            end
            if ownerDistance <= limit and cell(x, y) and distance(frame.ownerX, frame.ownerY, x, y) <= limit then
                local dungeonPriority = dungeon[class]
                local priority = dungeonPriority
                local range = distance(frame.petX, frame.petY, x, y)
                if state.manualSkill and id == state.manualSkill.target then priority = 5
                elseif not priority then
                    local victim = GetV(5, id)
                    if id == state.manual then priority = 20
                    elseif id == ownerTarget then
                        if range <= melee or canChaseFocus then priority = 44 end
                    elseif range <= melee and victim == frame.owner then priority = meleeOwnerThreat
                    elseif range <= melee and victim == pet then priority = meleePetThreat
                    elseif not hasOwnerFocus then
                        if victim == frame.owner or victim == pet or (id == state.target and not state.proactive) then
                            priority = 60
                        elseif canRoam then
                            priority = ACTIVE_FIELD_PRIORITY
                        end
                    end
                elseif id == state.manual and priority > 10 then
                    priority = boss[class] and priority - 1 or 20
                end
                -- A timed-out field approach can recover if the client later finds a usable stance.
                local blockedField = blocked and not dungeonPriority and (priority == 44 or priority == 60)
                local reservedInRange = state.manualSkill and id == state.manualSkill.target
                    and state.manualSkill.waitingCooldown
                local needsLanding = range > melee
                    and (priority == ACTIVE_FIELD_PRIORITY or priority == 44 or blockedField
                        or (dungeonPriority and (not boss[class] or id ~= state.manual)) or reservedInRange)
                local eligible = priority and (not state.returning or range <= melee)
                if diag and eligible then diag.eligible = diag.eligible + 1 end
                if (not blocked or needsLanding) and eligible
                    and (not best or priority < rank or (priority == rank and
                    (id == state.target or (best ~= state.target and
                    (range < nearest or (range == nearest and id < best)))))) then
                    local a, b, moving, sameRecovery
                    if needsLanding then
                        local rawX, rawY
                        a, b, rawX, rawY = meleeLanding(frame, id, x, y, melee, limit)
                        if not a and priority == 44 then
                            supportFocus = {id=id, class=class, x=x, y=y, nativeX=rawX, nativeY=rawY}
                        elseif not a and priority == ACTIVE_FIELD_PRIORITY and not ownerClass
                            and (not supportFocus or (supportFocus.neutral and (id == neutralContext
                                or (supportFocus.id ~= neutralContext
                                    and (range < supportRange or (range == supportRange and id < supportFocus.id)))))) then
                            supportFocus, supportRange =
                                {id=id, class=class, x=x, y=y, nativeX=rawX, nativeY=rawY, neutral=true}, range
                        end
                        if diag then
                            diag.checked = diag.checked + 1
                            if not a then
                                diag.invalid = diag.invalid + 1
                                rememberSelection(diag, "path", "landing", id, class, x, y)
                            end
                        end
                        local route = id == state.target and state.approach
                        moving = route and route.x and frame.motion == MOTION_MOVE
                        if not a and not moving and not blocked and route and route.x then
                            blocked = blockedApproach(frame, class, x, y, route)
                            blocked.confirmLanding = true
                            state.blocked[id] = blocked
                        end
                        if blocked then
                            local confirmed = blocked.validAt and ready(frame.now, blocked.validAt, APPROACH_RETRY_MS)
                            local used = retry and retry.landingX == blocked.landingX and retry.landingY == blocked.landingY
                            if a and (a ~= blocked.landingX or b ~= blocked.landingY) then
                                state.blocked[id], blocked = nil, nil
                                sameRetries[id] = nil
                            elseif blocked.confirmLanding and not used then
                                -- Confirm the same lost tile on a later scan before restarting the walk.
                                if a and confirmed then
                                    state.blocked[id], blocked = nil, nil
                                else
                                    blocked.validAt = a and (blocked.validAt or frame.now) or nil
                                end
                            elseif not dungeonPriority and id ~= state.manual and blocked.landingX ~= nil and not used then
                                -- A timeout alone is insufficient: wait for a real unavailable-to-valid transition.
                                if not a then
                                    blocked.sawUnavailable, blocked.validAt = true, nil
                                elseif blocked.sawUnavailable then
                                    if confirmed then
                                        sameRecovery, blocked = blocked, nil
                                    else
                                        blocked.validAt = blocked.validAt or frame.now
                                    end
                                end
                            end
                            if diag and blocked and a then
                                diag.same = diag.same + 1
                                rememberSelection(diag, "path", "same", id, class, x, y, a, b)
                            end
                        end
                    end
                    if not blocked and (not needsLanding or a or moving) then
                        best, rank, nearest = id, priority, range
                        bestLandingX, bestLandingY, bestLimit, bestSameRecovery = a, b, limit, sameRecovery
                        if needsLanding and not a then bestLandingX = false end
                    end
                elseif diag and not eligible then
                    rememberSelection(diag, "other", "priority", id, class, x, y)
                end
            elseif diag then
                diag.outside = diag.outside + 1
                rememberSelection(diag, "other", cell(x, y) and "range" or "position", id, class, x, y)
            end
        end
    end
    if visibleRetries then
        for id in pairs(sameRetries) do
            if not visibleRetries[id] and not state.blocked[id] and id ~= state.target then
                sameRetries[id] = nil
            end
        end
        if failedProbes and frame.refreshed then
            for id in pairs(failedProbes) do
                if not visibleRetries[id] then failedProbes[id] = nil end
            end
        end
    end
    if frame.refreshed and state.focusSupport and not supportVisible then
        state.focusSupport = nil
    end
    if bestSameRecovery then
        -- Only the final selected target consumes its budget. Keep it across subsequent re-blocking.
        state.blocked[best], sameRetries[best] = nil, bestSameRecovery
    end
    -- Keep an unresolved neutral encounter pinned while its geometry is unchanged.
    -- Do not cycle across several native-rejected monsters after one failed walk.
    if supportFocus and supportFocus.neutral and neutralContext and supportFocus.id ~= neutralContext then
        supportFocus = nil
    end
    if diag then state.selectionDiag = diag end
    return best, bestLandingX, bestLandingY, rank == ACTIVE_FIELD_PRIORITY, bestLimit,
        not best and supportFocus or nil
end

local function stopFocusSupport()
    state.focusCandidate = nil
    local support = state.focusSupport
    if support then
        if support.probing then support.probeOutcome = "stop" end
        support.moving, support.probing = nil, nil
    end
end

local function probeExpired(route, now)
    return route.probing and ready(now, route.probeWalking and route.progressAt or route.probeAt,
        route.probeWalking and FOCUS_STALL_MS or APPROACH_RETRY_MS)
end

-- Failed probes remain consumed through incidental focus changes while the
-- actor and its geometry are still present. Native landing retries are separate.
local function rememberFailedProbe(route)
    state.failedProbes = state.failedProbes or {}
    state.failedProbes[route.id] = route
end

local function observeProbe(route, frame, x, y)
    local remaining = distance(frame.petX, frame.petY, x, y)
    if remaining < route.probeClosest then
        route.probeClosest, route.progressAt, route.probeWalking = remaining, frame.now, true
    end
    local moving = frame.motion == MOTION_MOVE
    if moving and not route.probeMotion then route.probeWalking = true end
    route.probeMotion = moving
    if route.probeWalking then route.probeOutcome = "walk" end
    return not probeExpired(route, frame.now)
end

-- Only a genuine owner focus or eligible active neutral rejected for a melee landing can reach this fallback.
-- Probe native Attack first; only then ask the game to walk to one adjacent cell.
local function assistBlockedFocus(pet, frame, melee, selectedNow, canRoam)
    local focus = state.focusCandidate
    if not focus or state.manual or state.manualSkill or state.returning or (focus.neutral and not canRoam) then
        stopFocusSupport()
        return false
    end
    local route = state.focusSupport
    if not route or route.id ~= focus.id or changedApproachContext(route, frame, focus.class, focus.x, focus.y, melee) then
        local prior = state.failedProbes and state.failedProbes[focus.id]
        if prior and changedApproachGeometry(prior, frame, focus.class, focus.x, focus.y) then
            state.failedProbes[focus.id], prior = nil, nil
        end
        route = prior or {id=focus.id, class=focus.class, x=focus.x, y=focus.y,
            ownerX=frame.ownerX, ownerY=frame.ownerY}
        route.probing, route.moving = nil, nil
        state.focusSupport = route
    end
    route.neutral = focus.neutral
    local now = frame.now
    if route.probing then
        if observeProbe(route, frame, focus.x, focus.y) then return true end
        route.probing = nil
        route.probeOutcome = route.probeWalking and "stall" or "idle"
        rememberFailedProbe(route)
    end
    if route.moving then
        local remaining = distance(frame.petX, frame.petY, route.moveX, route.moveY)
        if remaining < route.closest then
            route.closest, route.progressAt = remaining, now
        end
        if remaining == 0 or ready(now, route.progressAt, FOCUS_STALL_MS) then
            route.moving = nil
            if remaining > 0 then rememberFailedProbe(route) end
        else
            return true
        end
    end
    if not selectedNow or route.moveUsed then return false end
    local rawTargetGoal = focus.nativeX == focus.x and focus.nativeY == focus.y
    if not route.probeUsed and rawTargetGoal then
        -- The client has already supplied a legal navigation goal.
        route.probeOutcome, route.probeResult = "skip", "target"
    elseif not route.probeUsed then
        route.probeUsed, route.probeAt, route.progressAt = true, now, now
        route.probeWalking, route.probeMotion = nil, frame.motion == MOTION_MOVE
        route.probeClosest = distance(frame.petX, frame.petY, focus.x, focus.y)
        route.moveKind = nil
        local ok, result = pcall(Attack, pet, focus.id)
        if not ok then route.probeResult = "error"
        elseif result == nil then route.probeResult = "nil"
        elseif type(result) == "number" or type(result) == "boolean" then
            route.probeResult = diagnosticValue(result)
        else route.probeResult = "other" end
        route.probeOutcome = ok and "sent" or "error"
        if not ok or state.blocked[focus.id] or (state.sameLandingRetries and state.sameLandingRetries[focus.id]) then
            rememberFailedProbe(route)
        end
        if ok then
            route.probing = true
            return true
        end
    end
    local skillX, skillY = GetV(V_POSITION_APPLY_SKILLATTACKRANGE, focus.id, CAPRICE, 5)
    local a, b = skillX, skillY
    local kind = "native"
    if not cell(a, b) or (a == focus.x and b == focus.y)
        or distance(a, b, focus.x, focus.y) > melee
        or distance(frame.ownerX, frame.ownerY, a, b) > ENGAGEMENT_LEASH then
        if rawTargetGoal then
            -- The client may return the monster tile as a navigation goal.
            -- The melee arrival check stops the walk as soon as an attack is in range.
            a, b, kind = focus.nativeX, focus.nativeY, "target"
        else
            -- The adjacent tile on the pet's side of the monster is deterministic.
            -- The game decides the actual path; no other guessed tile is sent.
            a = focus.x + math.max(-1, math.min(1, frame.petX - focus.x))
            b = focus.y + math.max(-1, math.min(1, frame.petY - focus.y))
            kind = "adj"
        end
    end
    if not cell(a, b) or (kind ~= "target" and a == focus.x and b == focus.y)
        or (a == frame.petX and b == frame.petY)
        or distance(a, b, focus.x, focus.y) > melee
        or distance(frame.ownerX, frame.ownerY, a, b) > ENGAGEMENT_LEASH then
        return false
    end
    route.moveUsed = true
    route.moveX, route.moveY = a, b
    route.moveKind, route.nativeX, route.nativeY = kind, focus.nativeX, focus.nativeY
    route.skillX, route.skillY = skillX, skillY
    local blocked = state.blocked[focus.id]
    if blocked and blocked.landingX == a and blocked.landingY == b then
        -- This exact walk already failed through the ordinary native route.
        route.moveKind = "same"
        rememberFailedProbe(route)
        return false
    end
    route.moving, route.sentAt = true, now
    route.closest, route.progressAt = distance(frame.petX, frame.petY, a, b), now
    Move(pet, a, b)
    return true
end

local function clearCombat()
    state.target, state.approach, state.attackAt, state.needBasic = nil, nil, nil, nil
    state.snapshot, state.manualSkill = nil, nil
    state.proactive, state.wallReturn, state.followProgress = nil, nil, nil
    state.groundMove, state.extendedTarget = nil, nil
    stopFocusSupport()
end

local function startWallReturn(ownerDistance)
    if ownerDistance > 0 then
        state.returning, state.wallReturn = true, {}
    end
end

local function followWithoutTarget(pet, frame, ownerDistance, ownerMoved)
    local now = frame.now
    local followNeeded = ownerDistance > 2 or state.returning
    if state.active and ownerDistance > 2 then state.returning = true end
    local progress = state.followProgress
    local watchForStall = not state.active or progress or ownerDistance >= FIELD_LEASH - 1
    if watchForStall and ownerDistance > 1 and (followNeeded or progress) then
        followNeeded = true
        if not progress then
            progress = {closest=ownerDistance, at=now}
            state.followProgress = progress
        elseif ownerMoved or ownerDistance < progress.closest then
            -- Moving sideways across the leash is not progress toward the owner.
            progress.closest, progress.at = ownerDistance, now
        end
        if ownerDistance <= MANUAL_LEASH and not state.wallReturn and not progress.triedExact
            and ready(now, progress.at, WALL_RETURN_TIMEOUT_MS) then
            startWallReturn(ownerDistance)
        end
    elseif not state.wallReturn then
        state.followProgress = nil
    end
    local wallReturn = state.wallReturn
    if wallReturn then
        if not wallReturn.sentAt then
            state.followProgress = state.followProgress or {closest=ownerDistance, at=now}
            state.followProgress.triedExact = true
            wallReturn.sentAt, state.followMoveAt = now, now
            Move(pet, frame.ownerX, frame.ownerY)
        end
    elseif followNeeded and ready(now, state.followMoveAt, APPROACH_RETRY_MS) then
        state.followMoveAt = now
        MoveToOwner(pet)
    end
end

local function isOwnerFocus(target, class, ownerTarget)
    return class and not dungeon[class] and target == ownerTarget and target ~= state.manual
end

local function manualTargetWithinLeash(pet, frame, actors, freshlyRequested)
    local target = state.manual
    if not monster(target, pet, frame.owner) then return false end
    local x, y = GetV(V_POSITION, target)
    if not cell(x, y) or distance(frame.ownerX, frame.ownerY, x, y) > MANUAL_LEASH then
        return false
    end
    -- Give a new order until the next valid visibility scan to appear in the actor list.
    if freshlyRequested or not frame.refreshed then return true end
    for _, actor in pairs(actors or {}) do
        if actor == target then return true end
    end
    return false
end

local function run(pet, frame, actors)
    local now, owner = frame.now, frame.owner
    local ownerStopped = state.ownerMotion == MOTION_MOVE and type(frame.ownerMotion) == "number"
        and frame.ownerMotion ~= MOTION_MOVE
    local ownerMoved = state.ownerX and (state.ownerX ~= frame.ownerX or state.ownerY ~= frame.ownerY)
    if ownerMoved then
        local previousDistance = distance(frame.petX, frame.petY, state.ownerX, state.ownerY)
        local currentDistance = distance(frame.petX, frame.petY, frame.ownerX, frame.ownerY)
        if currentDistance > previousDistance then state.ownerMovedAt = now
        elseif currentDistance < previousDistance then state.ownerMovedAt = nil end
    end
    if ownerStopped then state.ownerMovedAt = nil end
    state.ownerMotion = frame.ownerMotion
    state.ownerX, state.ownerY = frame.ownerX, frame.ownerY
    local cmd, source = GetMsg(pet) or {NONE_CMD}, "direct"
    local reserved = GetResMsg(pet)
    if cmd[1] == SKILL_OBJECT_CMD then recordManualDiagnostic(cmd[3], "direct", "raw") end
    if type(reserved) == "table" and reserved[1] == SKILL_OBJECT_CMD then
        recordManualDiagnostic(reserved[3], "reserved", "raw")
    end
    local reservedSkill = isCapriceCommand(reserved)
    local newReserved = reservedSkill and not sameManualInput(reserved, state.reservedInput)
    local directEcho = state.directEcho
    if directEcho and (now < directEcho.at or now - directEcho.at > MANUAL_ECHO_MS) then
        state.directEcho, directEcho = nil, nil
    end
    -- Record the reservation even when a different explicit command wins this tick.
    -- A stale reservation must not reopen a cancelled skill on the next callback.
    if newReserved then
        recordManualDiagnostic(reserved[3], "reserved", "edge")
        state.reservedInput = {target=reserved[4], level=reserved[2]}
        if sameManualInput(reserved, directEcho) then
            newReserved, state.directEcho = false, nil
        end
    elseif not reservedSkill then
        state.reservedInput = nil
    end
    if (not cmd[1] or cmd[1] == NONE_CMD or (cmd[1] == ATTACK_OBJECT_CMD and reserved and cmd[2] == reserved[4]))
        and newReserved then
        cmd, source = reserved, "reserved"
    elseif cmd[1] == ATTACK_OBJECT_CMD and state.manualSkill and cmd[2] == state.manualSkill.target then
        -- A reserved skill and its accompanying attack click are one input.
        cmd = {NONE_CMD}
    end
    local observation = state.manualObservation
    if observation then
        local sp = GetV(V_SP, pet)
        local spent = type(sp) == "number" and type(observation.sp) == "number" and sp < observation.sp
        if frame.motion == 8 or spent or ready(now, observation.at, APPROACH_RETRY_MS) then
            log.mark("manual_caprice_observation_" .. observation.source, "target=" .. observation.target
                .. " motion=" .. tostring(frame.motion) .. " sp_decreased=" .. tostring(spent)
                .. " observed=" .. tostring(frame.motion == 8 or spent))
            state.manualObservation = nil
        end
    end
    local order = cmd[1]
    if log and order and order ~= NONE_CMD then
        state.lastReceivedOrder, state.lastReceivedAt = order, now
    end
    if order ~= 1 then state.groundInput = nil end
    if order == 1 and cell(cmd[2], cmd[3]) then
        local x, y = cmd[2], cmd[3]
        local previousInput, current = state.groundInput, state.groundMove
        if not previousInput or previousInput.x ~= x or previousInput.y ~= y then
            -- Keep continuous copies of the same command from reopening a completed or stalled walk.
            state.groundInput = {x=x, y=y}
            if not current or current.x ~= x or current.y ~= y then
                clearCombat()
                state.manual, state.hold, state.returning = nil, nil, nil
                local range = distance(frame.petX, frame.petY, x, y)
                if range > 0 then
                    state.groundMove = {x=x, y=y, closest=range, progressAt=now}
                    Move(pet, x, y)
                    return
                elseif frame.motion == MOTION_MOVE then
                    Move(pet, x, y)
                    return
                end
            end
        end
    elseif order == 2 or order == 6 then
        clearCombat()
        state.manual, state.hold = nil, true
        Move(pet, frame.petX, frame.petY)
        return
    elseif order == 9 then
        if state.followAt and now >= state.followAt and now - state.followAt < 500 then
            state.active = not state.active
        end
        clearCombat()
        state.followAt, state.manual, state.hold = now, nil, nil
        MoveToOwner(pet)
        return
    elseif order == 3 or order == 7 then
        local to = order == 3 and cmd[2] or cmd[4]
        local class = monster(to, pet, owner)
        if order == SKILL_OBJECT_CMD and cmd[3] == CAPRICE then
            if log then
                log.mark("manual_caprice_" .. source, "level=" .. tostring(cmd[2]) .. " target=" .. tostring(to)
                    .. " motion=" .. tostring(frame.motion))
            end
            local pending = state.manualSkill
            if class and (not dungeon[class] or boss[class]) and type(cmd[2]) == "number" and cmd[2] > 0
                and (not pending or pending.target ~= to or pending.level ~= cmd[2]) then
                clearCombat()
                state.blocked[to], state.returning = nil, nil
                state.manual, state.hold = to, nil
                local range = GetV(V_SKILLATTACKRANGE_LEVEL, pet, CAPRICE, cmd[2])
                if type(range) ~= "number" or range <= 0 then range = CAPRICE_RANGE end
                state.manualSkill = {target=to, level=cmd[2], range=range, source=source}
                recordManualDiagnostic(CAPRICE, source, "pending")
            end
            if source == "direct" and class and (not dungeon[class] or boss[class])
                and type(cmd[2]) == "number" and cmd[2] > 0 then
                -- The immediate reserved copy of a direct click is the same request.
                if reservedSkill and reserved[2] == cmd[2] and reserved[4] == to then
                    state.directEcho = nil
                else
                    state.directEcho = {target=to, level=cmd[2], at=now}
                end
            end
        elseif class then
            state.manualSkill = nil
            state.blocked[to], state.returning = nil, nil
            state.wallReturn, state.followProgress = nil, nil
            state.groundMove, state.extendedTarget = nil, nil
            state.manual, state.hold, state.snapshot = to, nil, nil
            if order == 3 then TraceAI("id:" .. to .. ",type" .. class) end
        end
        if order == 7 and cmd[3] ~= CAPRICE and (to == pet or to == owner or (class and (not dungeon[class] or boss[class])))
            and type(cmd[2]) == "number" and cmd[2] > 0 and type(cmd[3]) == "number" and cmd[3] > 0 then
            state.groundMove = nil
            if cmd[3] == 8014 then state.blessingAt = now end
            state.needBasic, state.attackAt = true, nil
            if cast(pet, cmd[2], cmd[3], to, frame, nil, nil, nil, nil, source) then
                return
            end
        end
    end

    if state.castAt then
        if frame.motion == 8 then
            state.sawCastMotion = true
            -- Only a reported animation for our own skill can defer auto commands.
            -- A stale animation gets one normal movement retry interval at most.
            if not ready(now, state.castAt, 350) then return end
        elseif state.sawCastMotion then
            local interrupted = state.interruptedApproach
            if interrupted and interrupted == state.approach and frame.motion == MOTION_STAND then
                interrupted.x, interrupted.y = nil, nil
            end
            state.interruptedApproach = nil
            state.castAt, state.sawCastMotion, state.attackAt = nil, nil, nil
        elseif ready(now, state.castAt, 350) then
            state.castAt, state.interruptedApproach = nil, nil
        end
    end
    local ownerDistance = distance(frame.petX, frame.petY, frame.ownerX, frame.ownerY)
    if state.manual and ownerDistance > FIELD_LEASH then
        local freshlyRequested = (order == ATTACK_OBJECT_CMD and cmd[2] == state.manual)
            or (order == SKILL_OBJECT_CMD and cmd[4] == state.manual)
        if ownerDistance > MANUAL_LEASH or not manualTargetWithinLeash(pet, frame, actors, freshlyRequested) then
            state.manual, state.manualSkill = nil, nil
        end
    end
    local sp = GetV(9, pet)
    local lowPet, petHP, petMaxHP = hpBelow(pet, recovery.petHp)
    local lowOwner, ownerHP, ownerMaxHP = hpBelow(owner, recovery.hp)
    local needsHeal = lowPet or lowOwner
    if needsHeal and type(sp) == "number" and sp >= recovery.sp and ready(now, state.blessingAt, recovery.delay) then
        state.blessingAt = now
        state.needBasic, state.attackAt = true, nil
        local health
        if log and log.recordSkill then
            health = {petHP, petMaxHP, ownerHP, ownerMaxHP}
        end
        if cast(pet, lowPet and recovery.petLevel or recovery.level, 8014, pet, frame, nil, sp, lowPet, lowOwner, nil, health) then return end
    end
    local melee = GetV(4, pet)
    if type(melee) ~= "number" or melee < 1 then melee = 1 end
    local manual = state.manualSkill
    if manual then
        local x, y
        if monster(manual.target, pet, owner) then x, y = GetV(V_POSITION, manual.target) end
        if not cell(x, y) or ownerDistance > MANUAL_LEASH
            or distance(frame.ownerX, frame.ownerY, x, y) > MANUAL_LEASH then
            clearCombat()
            state.manual = nil
        elseif skillDistance(frame.petX, frame.petY, x, y) <= manual.range then
            manual.landingX, manual.landingY = nil, nil
            -- Reserve the next safe Caprice slot. During the cooldown, keep ordinary
            -- combat running; the pending request already excludes automatic Caprice.
            manual.waitingCooldown = not ready(now, state.capriceAt, CAPRICE_INTERVAL_MS)
            if not manual.waitingCooldown then
                -- Normal attack motion is not busy for manual skill requests.
                local busy = frame.motion == 8 or (state.castAt and not ready(now, state.castAt, APPROACH_RETRY_MS))
                if busy then manual.busyAt = manual.busyAt or now end
                -- Wait for a real cast animation, but do not let stale motion erase the request.
                if busy and not ready(now, manual.busyAt, MANUAL_CAST_WAIT_MS) then return end
                manual.attempts = (manual.attempts or 0) + 1
                state.capriceAt, state.needBasic, state.attackAt, state.approach = now, true, nil, nil
                if cast(pet, manual.level, CAPRICE, manual.target, frame, manual.source, sp, lowPet, lowOwner) then
                    state.manualSkill = nil
                    return
                end
                if manual.attempts >= 2 then state.manualSkill = nil end
                manual.busyAt, manual.waitingCooldown = nil, true
            end
        else
            manual.busyAt, manual.waitingCooldown = nil, nil
            manual.landingX, manual.landingY = manualLanding(frame, manual, x, y, melee)
            if not manual.landingX then
                clearCombat()
                state.manual = nil
            end
        end
    end
    if state.hold then return end
    local groundMove = state.groundMove
    if groundMove then
        local range = distance(frame.petX, frame.petY, groundMove.x, groundMove.y)
        if range < groundMove.closest then
            groundMove.closest, groundMove.progressAt = range, now
        end
        if range == 0 or ready(now, groundMove.progressAt, GROUND_MOVE_STALL_MS) then
            state.groundMove = nil
        else
            return
        end
    end
    local wallReturn = state.wallReturn
    if wallReturn and (ownerDistance == 0 or ownerDistance > MANUAL_LEASH or ownerMoved
        or (wallReturn.sentAt and ready(now, wallReturn.sentAt, WALL_RETURN_TIMEOUT_MS))) then
        state.wallReturn = nil
    end
    if state.returning and not state.wallReturn and ownerDistance <= 1 then
        state.returning, state.snapshot = nil, nil
    end
    local maximumLeash = state.manual and MANUAL_LEASH or ENGAGEMENT_LEASH
    if ownerDistance > maximumLeash then
        if state.target or state.manual or state.manualSkill then clearCombat() end
        state.manual, state.returning = nil, true
        followWithoutTarget(pet, frame, ownerDistance, ownerMoved)
        return
    end

    local ownerTarget = GetV(5, owner)
    if state.focusSupport and not state.focusSupport.neutral and state.focusSupport.id ~= ownerTarget then
        stopFocusSupport()
        state.focusSupport = nil
    end
    local canRoam = state.active and not state.returning and ready(now, state.ownerMovedAt, APPROACH_RETRY_MS)
    if state.proactive and not canRoam and ownerDistance > 2 and not monster(ownerTarget, pet, owner) then
        state.returning = true
    end
    if type(actors) ~= "table" then actors = state.snapshot or {} end
    local class = monster(state.target, pet, owner)
    local x, y
    if class then x, y = GetV(1, state.target) end
    local leash = engagementLimit(state.target, class, ownerTarget, canRoam, ownerDistance)
    local approach = state.approach
    if approach and class and cell(x, y) and distance(frame.petX, frame.petY, x, y) > melee then
        local moved = approach.petX ~= frame.petX or approach.petY ~= frame.petY
        if moved then
            approach.petX, approach.petY = frame.petX, frame.petY
        end
        local ownerFocus = approach.ownerFocus
        local passiveField = not state.active and not dungeon[class] and not state.manual
        local stallTimeout = (ownerFocus or state.proactive) and FOCUS_STALL_MS or NO_MOVEMENT_MS
        if passiveField then stallTimeout = WALL_RETURN_TIMEOUT_MS end
        local madeProgress = moved
        if ownerFocus then
            -- Compare both positions against the current target, even if it moved.
            madeProgress = distance(frame.petX, frame.petY, x, y)
                < distance(approach.closestX, approach.closestY, x, y)
        end
        if madeProgress then
            approach.progressAt = now
            approach.closestX, approach.closestY = frame.petX, frame.petY
        elseif now - approach.progressAt >= stallTimeout then
            local recoverToOwner = (state.proactive and canRoam)
                or (passiveField and not ownerMoved)
            state.blocked[state.target] = blockedApproach(frame, class, x, y, approach)
            if ownerFocus then state.focusStalledAt = now end
            -- A failed close-range walk cannot invalidate a reserved ranged skill.
            local retained = state.manualSkill and state.manualSkill.waitingCooldown and state.manualSkill
            if state.manual == state.target and not retained then state.manual = nil end
            clearCombat()
            if retained then
                state.manualSkill, state.manual = retained, retained.target
            else
                state.returning = ownerDistance > 1
                if recoverToOwner then
                    startWallReturn(ownerDistance)
                    if state.wallReturn then canRoam = false end
                end
            end
        end
    end
    local landingX, landingY, selectedNow
    local supportRoute = state.focusSupport
    local supportArrived = supportRoute and (supportRoute.moving or supportRoute.probing)
        and ((supportRoute.moving and frame.petX == supportRoute.moveX and frame.petY == supportRoute.moveY)
            or distance(frame.petX, frame.petY, supportRoute.x, supportRoute.y) <= melee)
    local probeReady = supportRoute and probeExpired(supportRoute, now)
    -- A native walk may finish after its approach timeout but before the next scan.
    -- Revalidate a delayed melee arrival against the same cached actor snapshot.
    local blockedFocus = not state.target and state.blocked[ownerTarget]
    local nearBlockedFocus = blockedFocus
        and distance(frame.petX, frame.petY, blockedFocus.x, blockedFocus.y) <= melee
    local blockedFocusArrived = nearBlockedFocus and not blockedFocus.arrivalChecked
    if blockedFocus then blockedFocus.arrivalChecked = nearBlockedFocus end
    -- When roaming becomes legal again, reuse the current actor snapshot immediately.
    local resumeAcquisition = canRoam and not state.target and frame.ownerMotion ~= MOTION_MOVE
        and (state.lastCanRoam == false or ownerStopped)
    state.lastCanRoam = canRoam
    if actors ~= state.snapshot or frame.refreshed or ownerTarget ~= state.ownerTarget
        or resumeAcquisition or supportArrived or blockedFocusArrived or probeReady
        or (state.proactive and not canRoam)
        or (state.target and (not cell(x, y) or ownerDistance > leash
            or distance(frame.ownerX, frame.ownerY, x, y) > leash)) then
        state.snapshot, state.ownerTarget = actors, ownerTarget
        if state.manual and not monster(state.manual, pet, owner) then state.manual = nil end
        local target, proactive, focusCandidate
        local lostRoam = canRoam and state.proactive and state.approach
        target, landingX, landingY, proactive, leash, focusCandidate =
            selectTarget(pet, frame, actors, ownerTarget, melee, canRoam, ownerDistance)
        selectedNow = true
        local previousClass = class
        class = monster(target, pet, owner)
        if class then x, y = GetV(1, target) end
        -- A valid normal stance for the same actor must not interrupt a native
        -- attack walk that is already making progress.
        if supportRoute and supportRoute.probing and state.focusCandidate and landingX
            and target == supportRoute.id and class and cell(x, y)
            and not state.manual and not state.manualSkill and not state.returning
            and (target == ownerTarget or canRoam)
            and not changedApproachContext(supportRoute, frame, class, x, y, melee) then
            if observeProbe(supportRoute, frame, x, y) and supportRoute.probeWalking then
                state.focusCandidate.neutral = target ~= ownerTarget
                supportRoute.neutral = state.focusCandidate.neutral
                return
            end
            if probeExpired(supportRoute, now) then
                supportRoute.probing = nil
                supportRoute.probeOutcome = supportRoute.probeWalking and "stall" or "idle"
                rememberFailedProbe(supportRoute)
            end
        end
        state.proactive, state.focusCandidate = proactive, focusCandidate
        state.extendedTarget = leash == ENGAGEMENT_LEASH and target or nil
        if not target and lostRoam and previousClass then startWallReturn(ownerDistance) end
        if state.target ~= target then
            state.target, state.attackAt = target, nil
            if supportRoute and supportRoute.moving and target == supportRoute.id
                and landingX == supportRoute.moveX and landingY == supportRoute.moveY then
                -- A native stance may confirm a walk already sent by the fallback.
                state.approach = {x=landingX, y=landingY, sentAt=supportRoute.sentAt, progressAt=now,
                    petX=frame.petX, petY=frame.petY, closestX=frame.petX, closestY=frame.petY,
                    ownerFocus=isOwnerFocus(target, class, ownerTarget)}
            elseif not (previousClass and state.approach and state.approach.ownerFocus
                and isOwnerFocus(target, class, ownerTarget)) then
                state.approach = nil
            end
            if target then state.needBasic = true end
        end
    end
    if not class or not cell(x, y) then
        state.needBasic, state.approach = nil, nil
        if assistBlockedFocus(pet, frame, melee, selectedNow, canRoam) then return end
        if ownerDistance > FIELD_LEASH then state.returning = true end
        followWithoutTarget(pet, frame, ownerDistance, ownerMoved)
        return
    end
    local range = distance(frame.petX, frame.petY, x, y)
    local support = state.focusSupport
    if support and support.probing and support.id == state.target and range <= melee then
        support.probing, support.probeOutcome = nil, "arrive"
    end
    stopFocusSupport()
    if not state.wallReturn then state.followProgress = nil end

    local ownerFocus = isOwnerFocus(state.target, class, ownerTarget)
    manual = state.manualSkill
    local manualTarget = manual and manual.target == state.target
    if range <= melee and lowPet == false and lowOwner == false and not state.needBasic and not manual
        and not skipAutoCaprice[class] and (not dungeon[class] or boss[class])
        and type(sp) == "number" and sp >= 200 and ready(now, state.capriceAt, CAPRICE_INTERVAL_MS) then
        state.capriceAt, state.needBasic, state.attackAt = now, true, nil
        if cast(pet, 5, CAPRICE, state.target, frame, nil, sp, lowPet, lowOwner) then return end
    end
    if range <= melee then
        state.approach = nil
        if ready(now, state.attackAt, 250) then
            Attack(pet, state.target)
            state.attackAt, state.needBasic = now, nil
            if state.failedProbes then state.failedProbes[state.target] = nil end
            local support = state.focusSupport
            if support and support.id == state.target and (support.neutral or state.target == ownerTarget) then
                -- A real in-range attack after reaching the target completes the one-walk encounter.
                support.moveUsed, support.probeUsed = nil, nil
            end
        end
        return
    end

    local route = state.approach
    if not route then
        route = {petX=frame.petX, petY=frame.petY, closestX=frame.petX, closestY=frame.petY, progressAt=now}
        state.approach = route
    end
    route.ownerFocus = ownerFocus
    local a, b
    if manualTarget then a, b = manual.landingX, manual.landingY end
    if not a then
        a, b = landingX, landingY
        if a == nil then
            a, b = meleeLanding(frame, state.target, x, y, melee, leash)
        end
        if not a then return end
    end
    -- A monster can hold still while the client finds a different landing.
    if route.x ~= a or route.y ~= b then
        Move(pet, a, b)
        route.x, route.y, route.sentAt = a, b, now
        route.retryMove = state.proactive or (dungeon[class] and not boss[class])
    elseif route.retryMove and frame.motion == MOTION_STAND
        and ready(now, math.max(route.sentAt, route.progressAt), APPROACH_RETRY_MS) then
        Move(pet, a, b)
        route.retryMove = false
    end
end

local function describeCombat(now)
    local approach = state.approach
    local route = state.groundMove and "ground"
        or (state.focusSupport and state.focusSupport.probing and "probe")
        or (state.focusSupport and state.focusSupport.moving and "support")
        or (approach and (approach.x and "sent" or "waiting") or "-")
    local orderAge = state.lastReceivedAt and now - state.lastReceivedAt or "-"
    local focus = state.ownerTarget
    local focusBlock = focus and state.blocked[focus]
    local blockedRoute = focusBlock and (focusBlock.landingX ~= nil and "sent" or "no_landing") or "-"
    local selection = state.selectionDiag
    local scan = selection and table.concat({selection.monsters, selection.eligible, selection.checked,
        selection.invalid, selection.same, selection.outside}, "/") or "-"
    local rejected = selection and (selection.path or selection.other) or "-"
    local scanAge = selection and diagnosticValue(now - selection.at) or "-"
    local support = state.focusSupport
    local probeDetail = support and support.probeOutcome
        and support.probeOutcome .. "/" .. (support.probeResult or "-") or "-"
    local supportDetail = support and support.moveKind and table.concat({support.moveKind,
        diagnosticValue(support.nativeX), diagnosticValue(support.nativeY),
        diagnosticValue(support.skillX), diagnosticValue(support.skillY),
        diagnosticValue(support.moveX), diagnosticValue(support.moveY)}, "/") or "-"
    return string.format("hold=%d manual=%s target=%s focus=%s blocked=%s ret=%d exact=%d active=%d cmd=%s/%s route=%s probe=%s scan=%s reject=%s scan_age=%s support=%s",
        state.hold and 1 or 0, tostring(state.manual or "-"), tostring(state.target or "-"),
        tostring(focus or "-"), blockedRoute,
        state.returning and 1 or 0, state.wallReturn and 1 or 0, state.active and 1 or 0,
        tostring(state.lastReceivedOrder or "-"), tostring(orderAge), route, probeDetail, scan, rejected, scanAge, supportDetail)
end

return {
    run = run,
    reset = function() state = {blocked = {}, active = ACTIVE_BY_DEFAULT} end,
    describe = describeCombat,
}
