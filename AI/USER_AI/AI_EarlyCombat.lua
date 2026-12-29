-- Vanilmirth field and dungeon policy. All distances are in map cells.
local ORC_FLOWER = 3903
local dungeon = {
    [3810] = 40, [3811] = 40, [3812] = 40, -- Poring Village
    [3813] = 30, [3814] = 30, [3815] = 30, [3816] = 30,
    [ORC_FLOWER] = 10, [3901] = 15, -- Orc flower, then hero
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
local ACTIVE_BY_DEFAULT, ACTIVE_FIELD_PRIORITY = false, 70
-- Follow twice toggles neutral hunting. Owner protection remains active
-- in both modes with shared movement, attacks and skill scheduling.
local BODYGUARD_TURN_MS = 3000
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

-- The route may span several owner focuses, but only time spent on each
-- actual actor counts toward that actor's own failed approach.
local function pauseFocusAttempt()
    local attempt = state.approach and state.approach.focusAttempt
    if attempt then attempt.activeAt = nil end
end

local function focusAttempt(route, frame, id, class, x, y)
    state.focusAttempts = state.focusAttempts or {}
    local attempt = state.focusAttempts[id]
    if not attempt or changedApproachGeometry(attempt, frame, class, x, y) then
        attempt = {class=class, x=x, y=y, ownerX=frame.ownerX, ownerY=frame.ownerY,
            closestX=frame.petX, closestY=frame.petY, elapsed=0}
        state.focusAttempts[id] = attempt
    end
    if route.focusAttempt ~= attempt then
        pauseFocusAttempt()
        route.focusAttempt = attempt
    end
    attempt.activeAt = attempt.activeAt or frame.now
    return attempt
end

local function observeFocusAttempt(attempt, frame, x, y)
    if distance(frame.petX, frame.petY, x, y)
        < distance(attempt.closestX, attempt.closestY, x, y) then
        attempt.closestX, attempt.closestY, attempt.elapsed = frame.petX, frame.petY, 0
    elseif frame.now >= attempt.activeAt then
        attempt.elapsed = attempt.elapsed + frame.now - attempt.activeAt
    end
    attempt.activeAt = frame.now
    return attempt.elapsed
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
        pauseFocusAttempt()
        state.castAt, state.sawCastMotion = now, false
        state.needBasic, state.attackAt = true, nil
        state.interruptedApproach = frame.motion == MOTION_MOVE and state.approach or nil
        return true
    end
    return false
end

local function tryRecovery(pet, frame)
    local sp = GetV(9, pet)
    local lowPet, petHP, petMaxHP = hpBelow(pet, recovery.petHp)
    local lowOwner, ownerHP, ownerMaxHP = hpBelow(frame.owner, recovery.hp)
    if (lowPet or lowOwner) and type(sp) == "number" and sp >= recovery.sp
        and ready(frame.now, state.blessingAt, recovery.delay) then
        state.blessingAt = frame.now
        state.needBasic, state.attackAt = true, nil
        local health
        if log and log.recordSkill then health = {petHP, petMaxHP, ownerHP, ownerMaxHP} end
        local submitted = cast(pet, lowPet and recovery.petLevel or recovery.level, 8014, pet,
            frame, nil, sp, lowPet, lowOwner, nil, health)
        return submitted, sp, lowPet, lowOwner, true
    end
    return false, sp, lowPet, lowOwner, false
end

local function controlMotor(pet, frame, action)
    if action.order == 9 then
        MoveToOwner(pet)
    elseif action.order == 2 or action.order == 6 then
        Move(pet, frame.petX, frame.petY)
    else
        if action.order == 1 and state.groundMove then state.groundMove.progressAt = frame.now end
        Move(pet, action.x, action.y)
    end
end

local function controlCastBusy(frame, deferred)
    return deferred and deferred.submitted and frame.motion == 8
        and not ready(frame.now, deferred.at, APPROACH_RETRY_MS)
end

local function issueControl(pet, frame, action, allowPrayer, keepCasting, previousDeferred)
    if keepCasting and controlCastBusy(frame, previousDeferred) then
        action.at, action.submitted = previousDeferred.at, true
        state.deferredControl = action
        return
    end
    if allowPrayer and ready(frame.now, state.blessingAt, recovery.delay) then
        local submitted, _, _, _, attempted = tryRecovery(pet, frame)
        if attempted then
            action.at, action.submitted = frame.now, submitted
            state.deferredControl = action
            return
        end
    end
    controlMotor(pet, frame, action)
end

local function engagementLimit(id, class, ownerTarget, canRoam, ownerDistance)
    if id and id == state.manual then return MANUAL_LEASH end
    local support = state.focusSupport
    local pursuingNeutral = support and support.neutral and (support.moving or support.probing) and support.id == id
    if class and not dungeon[class] and (id == ownerTarget or id == state.guardTarget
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

local function guardRecord(id)
    local turns = state.guardTurns
    if not turns then
        turns = {}
        state.guardTurns = turns
    end
    if not turns[id] then turns[id] = {elapsed=0} end
    return turns[id]
end

local function guardBetter(id, range, other, otherRange)
    if not other then return true end
    local current = state.guardTarget
    local turns = state.guardTurns
    local expired = current and turns and turns[current]
        and turns[current].elapsed >= BODYGUARD_TURN_MS
    if id == current or other == current then
        -- Keep the current target until it transfers or spends its actual melee
        -- turn. An expired target remains eligible when nobody else is available.
        if id == other then return false end
        return expired and other == current or (not expired and id == current)
    end
    local last = turns and turns[id] and turns[id].lastTurn or -1
    local otherLast = turns and turns[other] and turns[other].lastTurn or -1
    if last ~= otherLast then return last < otherLast end
    return range < otherRange or (range == otherRange and id < other)
end

local function chooseGuard(id, now)
    local previous = state.guardTarget
    if previous and id and previous ~= id and state.guardTurns and state.guardTurns[previous] then
        local record = state.guardTurns[previous]
        record.elapsed, record.lastTurn = 0, now
    end
    state.guardTarget = id
    if id then guardRecord(id) end
end

local function guardSupportAvailable(route, frame, class, x, y, ownerDistance)
    if not route or changedApproachGeometry(route, frame, class, x, y) then return true end
    if route.probing or route.moving or route.recovering or not route.moveUsed then return true end
    -- Retain the existing one-shot deferred probe and bounded owner recovery;
    -- a spent raw route must not monopolize the remaining guard candidates.
    if route.moveKind == "target" and route.failedWalk and not route.probeUsed then return true end
    return route.failedWalk and ownerDistance > 0 and ownerDistance <= 2
        and (not route.recoveryUsed or (not route.exactRecoveryUsed and not route.exactRecoveryCancelled))
end

local function selectTarget(pet, frame, actors, ownerTarget, melee, canRoam, ownerDistance)
    local best, rank, nearest
    local bestLandingX, bestLandingY, bestLimit, bestSameRecovery
    local bestGuard, bestProtected, bestLocal
    local supportFocus, supportRange, neutralContext, supportVisible
    local guardSupport, guardSupportRange
    local guardVisible = state.guardTurns and {}
    local priorNeutral = state.focusSupport and state.focusSupport.neutral
        and (state.focusSupport.moveUsed or state.focusSupport.probeUsed)
        and state.focusSupport or nil
    local diag = log and log.tailEnabled and log.tailEnabled()
        and {monsters=0, eligible=0, checked=0, invalid=0, same=0, outside=0, at=frame.now}
    local sameRetries = state.sameLandingRetries or {}
    state.sameLandingRetries = sameRetries
    local failedProbes = state.failedProbes
    local focusAttempts = state.focusAttempts
    local visibleRetries = (next(sameRetries) or (failedProbes and next(failedProbes))
        or (focusAttempts and next(focusAttempts))) and {}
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
            local dungeonPriority = dungeon[class]
            local victim, victimRead
            local protected = id == state.manual or (state.manualSkill and id == state.manualSkill.target)
                or dungeonPriority == 10
            local guarding
            if guardVisible then guardVisible[id] = true end
            if not protected and not state.manual and not state.manualSkill
                and ownerDistance <= ENGAGEMENT_LEASH and cell(x, y)
                and distance(frame.ownerX, frame.ownerY, x, y) <= ENGAGEMENT_LEASH then
                victim, victimRead = GetV(5, id), true
                guarding = victim == frame.owner
                if guarding and not dungeonPriority then limit = ENGAGEMENT_LEASH end
            end
            local blocked = state.blocked[id]
            local retry = sameRetries[id]
            local failedProbe = failedProbes and failedProbes[id]
            local attempt = focusAttempts and focusAttempts[id]
            if retry or failedProbe or attempt then visibleRetries[id] = true end
            if failedProbe and cell(x, y) and changedApproachGeometry(failedProbe, frame, class, x, y) then
                failedProbes[id] = nil
            end
            if attempt and cell(x, y) and changedApproachGeometry(attempt, frame, class, x, y) then
                focusAttempts[id] = nil
            end
            -- A delayed approach can put the pet in melee after we stopped chasing.
            if blocked and cell(x, y) and changedApproachContext(blocked, frame, class, x, y, melee) then
                state.blocked[id], blocked = nil, nil
            end
            if retry and cell(x, y) and changedApproachContext(retry, frame, class, x, y, melee) then
                sameRetries[id], retry = nil, nil
            end
            if ownerDistance <= limit and cell(x, y) and distance(frame.ownerX, frame.ownerY, x, y) <= limit then
                local priority = dungeonPriority
                local range = distance(frame.petX, frame.petY, x, y)
                local nativeRecoveryPending = not failedProbe or not failedProbe.recoveryUsed
                    or (not failedProbe.exactRecoveryUsed and not failedProbe.exactRecoveryCancelled)
                    or failedProbe.recovering
                if blocked and blocked.nativeFocusStall and nativeRecoveryPending
                    and (id == ownerTarget or guarding) and not dungeonPriority and not state.manual and not state.manualSkill
                    and ownerDistance > 0 and ownerDistance <= 2 and range > melee then
                    -- Keep the ordinary same-tile block; only offer the owner return.
                    local candidate = {id=id, class=class, x=x, y=y, nativeBlocked=blocked}
                    if guarding then
                        if guardBetter(id, range, guardSupport and guardSupport.id, guardSupportRange) then
                            guardSupport, guardSupportRange = candidate, range
                        end
                    elseif id == ownerTarget then
                        supportFocus = candidate
                    end
                end
                if state.manualSkill and id == state.manualSkill.target then priority = 5
                elseif not priority then
                    if not victimRead then victim = GetV(5, id) end
                    if id == state.manual then priority = 20
                    elseif guarding then
                        priority = (range <= melee or canChaseFocus) and 44 or 48
                    elseif id == ownerTarget then
                        -- Aggregate stalled pursuit yields nearby retaliation;
                        -- a different reachable owner focus remains eligible.
                        priority = (range <= melee or canChaseFocus) and 44 or 48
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
                local ownerFocusPriority = priority == 44 or priority == 48
                local blockedField = blocked and not dungeonPriority and (ownerFocusPriority or priority == 60)
                local reservedInRange = state.manualSkill and id == state.manualSkill.target
                    and state.manualSkill.waitingCooldown
                local needsLanding = range > melee
                    and (priority == ACTIVE_FIELD_PRIORITY or ownerFocusPriority or blockedField
                        or (dungeonPriority and (not boss[class] or id ~= state.manual)) or reservedInRange)
                local eligible = priority and (not state.returning or range <= melee)
                if diag and eligible then diag.eligible = diag.eligible + 1 end
                local preferred = not best
                local winsTie = best and (id == state.target or (best ~= state.target
                    and (range < nearest or (range == nearest and id < best))))
                if best and priority then
                    if guarding and bestGuard then
                        preferred = guardBetter(id, range, best, nearest)
                    elseif guarding then
                        preferred = not bestProtected and not (bestLocal and priority == 48)
                    elseif bestGuard then
                        preferred = protected or (rank == 48 and range <= melee and victim == pet)
                    else
                        preferred = priority < rank or (priority == rank and winsTie)
                    end
                end
                if (not blocked or needsLanding) and eligible and preferred then
                    local a, b, moving, sameRecovery, flowerFallback
                    if needsLanding then
                        local rawX, rawY
                        a, b, rawX, rawY = meleeLanding(frame, id, x, y, melee, limit)
                        if not a and guarding and not dungeonPriority
                            and guardSupportAvailable(failedProbe, frame, class, x, y, ownerDistance)
                            and not (guardSupport and guardSupport.id == id and guardSupport.nativeBlocked)
                            and guardBetter(id, range, guardSupport and guardSupport.id, guardSupportRange) then
                            guardSupport, guardSupportRange =
                                {id=id, class=class, x=x, y=y, nativeX=rawX, nativeY=rawY}, range
                        elseif not a and ownerFocusPriority and id == ownerTarget
                            and not (supportFocus and supportFocus.nativeBlocked) then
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
                                rememberSelection(diag, "path", "landing", id, class, x, y, rawX, rawY)
                            end
                        end
                        local route = id == state.target and state.approach
                        moving = route and route.x and frame.motion == MOTION_MOVE
                        flowerFallback = class == ORC_FLOWER and not a
                            and ((route and route.flowerFallback) or (not retry and not (route and route.x)))
                        if flowerFallback then
                            -- Known reachable flowers still go first. The unconfirmed
                            -- approach remains ahead of the hero and ordinary threats.
                            priority = dungeonPriority + 1
                            flowerFallback = not best or priority < rank or (priority == rank and winsTie)
                        end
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
                                if focusAttempts then focusAttempts[id] = nil end
                            elseif blocked.confirmLanding and not used then
                                -- Confirm the same lost tile on a later scan before restarting the walk.
                                if a and confirmed then
                                    state.blocked[id], blocked = nil, nil
                                    if focusAttempts then focusAttempts[id] = nil end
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
                    if not blocked and (not needsLanding or a or moving or flowerFallback) then
                        best, rank, nearest = id, priority, range
                        bestGuard, bestProtected = guarding, protected
                        bestLocal = range <= melee and (victim == frame.owner or victim == pet)
                        bestLandingX, bestLandingY, bestLimit, bestSameRecovery = a, b, limit, sameRecovery
                        if needsLanding and not a and not flowerFallback then bestLandingX = false end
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
        if focusAttempts and frame.refreshed then
            for id in pairs(focusAttempts) do
                if not visibleRetries[id] then focusAttempts[id] = nil end
            end
        end
    end
    if frame.refreshed and state.focusSupport and not supportVisible then
        state.focusSupport = nil
    end
    if frame.refreshed and guardVisible then
        for id in pairs(state.guardTurns) do
            if not guardVisible[id] then state.guardTurns[id] = nil end
        end
    end
    local chosenGuard = bestGuard and best or nil
    local supportRoute = state.focusSupport
    local continuingGuardSupport
    if guardSupport and guardSupport.id == state.guardTarget and supportRoute
        and supportRoute.id == guardSupport.id and not bestProtected then
        local fairAttempt = supportRoute.fairFrom and (not bestLocal or best == supportRoute.fairFrom)
        if supportRoute.moving then
            local remaining = distance(frame.petX, frame.petY, supportRoute.moveX, supportRoute.moveY)
            continuingGuardSupport = fairAttempt or remaining < supportRoute.closest
                or (supportRoute.progressAt > supportRoute.sentAt
                    and not ready(frame.now, supportRoute.progressAt, FOCUS_STALL_MS))
        elseif supportRoute.probing then
            local remaining = distance(frame.petX, frame.petY, guardSupport.x, guardSupport.y)
            continuingGuardSupport = fairAttempt or remaining < supportRoute.probeClosest
                or (supportRoute.probeWalking and supportRoute.progressAt > supportRoute.probeAt
                    and not ready(frame.now, supportRoute.progressAt, FOCUS_STALL_MS))
        end
    end
    local expiredGuard = bestGuard and best == state.guardTarget and state.guardTurns
        and state.guardTurns[best] and state.guardTurns[best].elapsed >= BODYGUARD_TURN_MS
    if guardSupport and not bestProtected
        and ((not bestGuard and not bestLocal) or continuingGuardSupport
            or (expiredGuard and guardSupport.id ~= best)) then
        -- A genuine owner attacker with a remaining bounded path option may
        -- replace an unrelated lower-priority target. Immediate retaliation
        -- and critical/manual orders still take precedence.
        if expiredGuard and guardSupport.id ~= best then guardSupport.fairFrom = best end
        chosenGuard, supportFocus = guardSupport.id, guardSupport
        best, rank, bestLandingX, bestLandingY, bestLimit, bestSameRecovery = nil, nil, nil, nil, nil, nil
    end
    if bestSameRecovery then
        -- Only the final selected target consumes its budget. Keep it across subsequent re-blocking.
        state.blocked[best], sameRetries[best] = nil, bestSameRecovery
        if focusAttempts then focusAttempts[best] = nil end
    end
    -- Keep an unresolved neutral encounter pinned while its geometry is unchanged.
    -- Do not cycle across several native-rejected monsters after one failed walk.
    if supportFocus and supportFocus.neutral and neutralContext and supportFocus.id ~= neutralContext then
        supportFocus = nil
    end
    if diag then state.selectionDiag = diag end
    return best, bestLandingX, bestLandingY, rank == ACTIVE_FIELD_PRIORITY, bestLimit,
        not best and supportFocus or nil, chosenGuard
end

local function stopFocusSupport()
    state.focusCandidate = nil
    local support = state.focusSupport
    if support then
        if support.probing then support.probeOutcome = "stop" end
        if support.fairFrom and (support.moving or support.probing) then
            -- A higher-priority action may interrupt the fair turn before its
            -- deadline. Preserve whatever native command has already been sent;
            -- a later rotation cannot replay an interrupted identical request.
            state.failedProbes = state.failedProbes or {}
            state.failedProbes[support.id] = support
        end
        support.moving, support.probing, support.recovering = nil, nil, nil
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

local function beginFocusProbe(pet, frame, focus, route)
    local now = frame.now
    route.probeUsed, route.probeAt, route.progressAt = true, now, now
    route.probeWalking, route.probeMotion = nil, frame.motion == MOTION_MOVE
    route.probeClosest = distance(frame.petX, frame.petY, focus.x, focus.y)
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
    if ok then route.probing = true end
    return ok
end

local function recoverFailedFocus(pet, frame, focus, route, melee, ownerMoved)
    local now = frame.now
    local ownerDistance = distance(frame.petX, frame.petY, frame.ownerX, frame.ownerY)
    local recoveryEligible = route.failedWalk and not focus.neutral and not ownerMoved
        and frame.ownerX == route.ownerX and frame.ownerY == route.ownerY
        and ownerDistance > 0 and ownerDistance <= 2
        and distance(frame.petX, frame.petY, focus.x, focus.y) > melee
    if route.recoveryUsed and not route.exactRecoveryCancelled then
        if not recoveryEligible then
            route.recovering, route.exactRecoveryCancelled = nil, true
        elseif not route.recovering and not route.exactRecoveryUsed then
            -- Local defense may have interrupted the one follow. Observe
            -- the same focus again without resending that follow.
            route.recovering = true
            route.recoveryClosest, route.recoveryProgressAt = ownerDistance, now
        elseif route.recovering then
            if ownerDistance < route.recoveryClosest then
                route.recoveryClosest, route.recoveryProgressAt = ownerDistance, now
            elseif ready(now, route.recoveryProgressAt, WALL_RETURN_TIMEOUT_MS) then
                if route.exactRecoveryUsed then
                    route.recovering = nil
                else
                    route.exactRecoveryUsed, route.recoveryProgressAt = true, now
                    Move(pet, frame.ownerX, frame.ownerY)
                    return true
                end
            end
        end
    elseif recoveryEligible and not route.recoveryUsed then
        -- A failed focus walk can leave the pet just outside attack range but
        -- inside ordinary follow distance. One native follow may recover it.
        route.recoveryUsed, route.recovering = true, true
        route.recoveryClosest, route.recoveryProgressAt = ownerDistance, now
        MoveToOwner(pet)
        return true
    end
    return false
end

-- Only a genuine owner focus or eligible active neutral rejected for a melee landing can reach this fallback.
-- A known raw monster tile can be tried immediately. If that walk actually
-- stalls, try one native Attack before the bounded owner return.
local function assistBlockedFocus(pet, frame, melee, selectedNow, canRoam, ownerMoved)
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
        local nativeBlocked = focus.nativeBlocked
        route = prior or {id=focus.id, class=focus.class, x=focus.x, y=focus.y,
            ownerX=nativeBlocked and nativeBlocked.ownerX or frame.ownerX,
            ownerY=nativeBlocked and nativeBlocked.ownerY or frame.ownerY}
        route.probing, route.moving, route.recovering = nil, nil, nil
        state.focusSupport = route
    end
    route.neutral = focus.neutral
    route.fairFrom = focus.fairFrom or route.fairFrom
    local now = frame.now
    if focus.nativeBlocked then
        route.failedWalk = true
        if not route.moveKind then
            route.moveKind = "native_stall"
            route.moveX, route.moveY = focus.nativeBlocked.landingX, focus.nativeBlocked.landingY
        end
        rememberFailedProbe(route)
        return recoverFailedFocus(pet, frame, focus, route, melee, ownerMoved)
    end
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
            if remaining > 0 then
                route.failedWalk = true
                rememberFailedProbe(route)
                if route.moveKind == "target" and route.probeOutcome == "skip" and not route.probeUsed
                    and monster(focus.id, pet, frame.owner) == focus.class then
                    local x, y = GetV(V_POSITION, focus.id)
                    if x == focus.x and y == focus.y and beginFocusProbe(pet, frame, focus, route) then
                        return true
                    end
                end
            end
        else
            return true
        end
    end
    if route.moveUsed then
        return recoverFailedFocus(pet, frame, focus, route, melee, ownerMoved)
    end
    if not selectedNow then return false end
    local rawTargetGoal = focus.nativeX == focus.x and focus.nativeY == focus.y
    if not route.probeUsed and rawTargetGoal then
        -- The client has already supplied a legal navigation goal.
        route.probeOutcome, route.probeResult = "skip", "target"
    elseif not route.probeUsed then
        route.moveKind = nil
        if beginFocusProbe(pet, frame, focus, route) then return true end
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
        route.moveKind, route.failedWalk = "same", true
        rememberFailedProbe(route)
        return false
    end
    route.moving, route.sentAt = true, now
    route.closest, route.progressAt = distance(frame.petX, frame.petY, a, b), now
    Move(pet, a, b)
    return true
end

local function clearCombat()
    pauseFocusAttempt()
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

local function followWithoutTarget(pet, frame, ownerDistance, ownerMoved, closeFocusReturn, ownerTarget)
    local now = frame.now
    local priorRecovery = ownerTarget and state.failedProbes and state.failedProbes[ownerTarget]
    local sameOwnerRecovery = priorRecovery and priorRecovery.recoveryUsed
        and priorRecovery.ownerX == frame.ownerX and priorRecovery.ownerY == frame.ownerY
    local followNeeded = ownerDistance > 2 or state.returning
    if state.active and ownerDistance > 2 then state.returning = true end
    local progress = state.followProgress
    local watchForStall = not state.active or progress or ownerDistance >= FIELD_LEASH - 1 or closeFocusReturn
    if watchForStall and ownerDistance > 1 and (followNeeded or progress) then
        followNeeded = true
        if not progress then
            progress = {closest=ownerDistance, at=now}
            state.followProgress = progress
        elseif ownerMoved or ownerDistance < progress.closest then
            -- Moving sideways across the leash is not progress toward the owner.
            progress.closest, progress.at = ownerDistance, now
        end
        if closeFocusReturn and sameOwnerRecovery and priorRecovery.exactRecoveryUsed then
            progress.triedExact = true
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
            -- The same failed owner focus has one exact return budget across
            -- ordinary recall and the near-owner recovery sequence.
            if sameOwnerRecovery then
                if priorRecovery.exactRecoveryUsed then
                    state.wallReturn = nil
                    return
                end
                priorRecovery.exactRecoveryUsed, priorRecovery.exactRecoveryCancelled = true, true
                priorRecovery.recovering = nil
            end
            Move(pet, frame.ownerX, frame.ownerY)
        end
    elseif followNeeded and ready(now, state.followMoveAt, APPROACH_RETRY_MS) then
        state.followMoveAt = now
        if not (closeFocusReturn and sameOwnerRecovery) then MoveToOwner(pet) end
    end
end

local function isOwnerFocus(target, class, ownerTarget)
    return class and not dungeon[class] and target == ownerTarget and target ~= state.manual
end

local function visibleOwnerFieldFocus(pet, frame, actors, target)
    local class = monster(target, pet, frame.owner)
    if not class or dungeon[class] or state.manual or state.manualSkill or type(actors) ~= "table" then
        return false
    end
    for _, id in pairs(actors) do
        if id == target then
            local x, y = GetV(V_POSITION, target)
            return cell(x, y) and distance(frame.ownerX, frame.ownerY, x, y) <= ENGAGEMENT_LEASH
        end
    end
    return false
end

local function manualTargetWithinLeash(pet, frame, actors, freshlyRequested)
    local target = state.manual
    if not monster(target, pet, frame.owner) then return false end
    local x, y = GetV(V_POSITION, target)
    if not cell(x, y) or distance(frame.ownerX, frame.ownerY, x, y) > MANUAL_LEASH then
        return false
    end
    -- Give a new order until the next valid visibility scan to appear in the actor list.
    if freshlyRequested or not frame.refreshed or type(actors) ~= "table" or next(actors) == nil then return true end
    for _, actor in pairs(actors or {}) do
        if actor == target then return true end
    end
    return false
end

local function run(pet, frame, actors)
    local now, owner = frame.now, frame.owner
    -- A fresh Lua VM cannot know the final pre-teleport Caprice timestamp.
    -- Let ordinary combat begin immediately while one possible cooldown expires.
    state.autoCapriceStartedAt = state.autoCapriceStartedAt or now
    local previousGuardAt, previousGuardTarget = state.guardActiveAt, state.guardActiveTarget
    state.guardActiveAt, state.guardActiveTarget = nil, nil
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
    if order and order ~= NONE_CMD and order ~= 9 then state.followAt = nil end
    local control = order == 2 or order == 6 or order == 9 or (order == 1 and cell(cmd[2], cmd[3]))
    local previousControl = state.controlInput
    local continuousControl = control and previousControl and now >= previousControl.at and now - previousControl.at < 500
    local sameControl = continuousControl and order == previousControl.order
        and (order ~= 1 or (cmd[2] == previousControl.x and cmd[3] == previousControl.y))
    state.controlInput = control and {order=order, x=cmd[2], y=cmd[3], at=now} or nil
    -- Conservative policy: only a redundant stop already at rest or follow already
    -- within native follow distance can yield its motor slot to a due Prayer.
    local allowControlPrayer = sameControl and ((order == 2 or order == 6) and frame.motion == MOTION_STAND
        or (order == 9 and distance(frame.petX, frame.petY, frame.ownerX, frame.ownerY) <= 2))
    local keepControlCast = sameControl
    local previousDeferred = state.deferredControl
    state.deferredControl = nil
    if previousDeferred and (not order or order == NONE_CMD or
        (order == 1 and previousDeferred.order == 1 and cmd[2] == previousDeferred.x and cmd[3] == previousDeferred.y)) then
        if controlCastBusy(frame, previousDeferred) then
            state.deferredControl = previousDeferred
        else
            controlMotor(pet, frame, previousDeferred)
        end
        return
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
                    issueControl(pet, frame, {order=order,x=x,y=y}, allowControlPrayer, keepControlCast, previousDeferred)
                    return
                elseif frame.motion == MOTION_MOVE then
                    issueControl(pet, frame, {order=order,x=x,y=y}, allowControlPrayer, keepControlCast, previousDeferred)
                    return
                end
            end
        end
    elseif order == 2 or order == 6 then
        clearCombat()
        state.manual, state.hold = nil, true
        issueControl(pet, frame, {order=order,x=frame.petX,y=frame.petY}, allowControlPrayer, keepControlCast, previousDeferred)
        return
    elseif order == 9 then
        local toggled = state.followAt and now >= state.followAt and now - state.followAt < 500
        if toggled then
            state.active = not state.active
            state.followAt = nil
            if frame.modeChanged then frame.modeChanged(owner, pet, now, state.active) end
        else
            state.followAt = now
        end
        clearCombat()
        if toggled then
            -- Both modes protect the owner. Keep completed guard turns and
            -- shared cooldowns while clearing the current pursuit.
            state.guardActiveAt, state.guardActiveTarget = nil, nil
            state.focusSupport = nil
            state.returning = distance(frame.petX, frame.petY, frame.ownerX, frame.ownerY) > 2 or nil
            if log then log.mark("mode_switch", "mode=" .. (state.active and "active" or "bodyguard")) end
        end
        state.manual, state.hold = nil, nil
        issueControl(pet, frame, {order=order}, allowControlPrayer, keepControlCast, previousDeferred)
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
    local freshlyRequested = state.manual and ((order == ATTACK_OBJECT_CMD and cmd[2] == state.manual)
        or (order == SKILL_OBJECT_CMD and cmd[4] == state.manual))
    local usableManualSnapshot = not state.manual or (type(actors) == "table" and next(actors) ~= nil)
    if state.manual and (ownerDistance > FIELD_LEASH or (frame.refreshed and usableManualSnapshot)) then
        if ownerDistance > MANUAL_LEASH or not manualTargetWithinLeash(pet, frame, actors, freshlyRequested) then
            state.manual, state.manualSkill = nil, nil
        end
    end
    local recoverySubmitted, sp, lowPet, lowOwner = tryRecovery(pet, frame)
    if recoverySubmitted then return end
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
            if not manual.waitingCooldown and (usableManualSnapshot or freshlyRequested) then
                -- Normal attack motion is not busy for manual skill requests.
                local busy = frame.motion == 8 or (state.castAt and not ready(now, state.castAt, APPROACH_RETRY_MS))
                if busy then manual.busyAt = manual.busyAt or now end
                -- Wait for a real cast animation, but do not let stale motion erase the request.
                if busy and not ready(now, manual.busyAt, MANUAL_CAST_WAIT_MS) then return end
                manual.attempts = (manual.attempts or 0) + 1
                pauseFocusAttempt()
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
    local ownerTarget
    local closeFocusReturn = false
    if state.returning and ownerDistance == 2 and not ownerMoved
        and ready(now, state.ownerMovedAt, APPROACH_RETRY_MS) then
        ownerTarget = GetV(5, owner)
        closeFocusReturn = visibleOwnerFieldFocus(pet, frame, actors, state.guardTarget or ownerTarget)
    end
    local wallReturn = state.wallReturn
    if wallReturn and (ownerDistance == 0 or ownerDistance > MANUAL_LEASH or ownerMoved
        or (wallReturn.sentAt and ready(now, wallReturn.sentAt, WALL_RETURN_TIMEOUT_MS))) then
        state.wallReturn = nil
    end
    local followProgress = state.followProgress
    -- Native follow can settle at two cells. Finish a bounded exact recovery
    -- before allowing a stationary owner's real focus to take over at that range.
    local returnedToNativeRange = closeFocusReturn and not state.wallReturn and followProgress
        and followProgress.triedExact and ready(now, followProgress.at, WALL_RETURN_TIMEOUT_MS)
    if state.returning and not state.wallReturn and (ownerDistance <= 1 or returnedToNativeRange) then
        state.returning, state.snapshot = nil, nil
        if returnedToNativeRange then state.followProgress = nil end
    end
    local maximumLeash = state.manual and MANUAL_LEASH or ENGAGEMENT_LEASH
    if ownerDistance > maximumLeash then
        if state.target or state.manual or state.manualSkill then clearCombat() end
        state.manual, state.returning = nil, true
        followWithoutTarget(pet, frame, ownerDistance, ownerMoved)
        return
    end

    ownerTarget = ownerTarget or GetV(5, owner)
    local focusTarget = state.guardTarget or ownerTarget
    if state.focusSupport and not state.focusSupport.neutral and state.focusSupport.id ~= focusTarget then
        if state.focusSupport.recoveryUsed then state.focusSupport.exactRecoveryCancelled = true end
        stopFocusSupport()
        state.focusSupport = nil
    end
    local canRoam = state.active and not state.returning and ready(now, state.ownerMovedAt, APPROACH_RETRY_MS)
    if state.proactive and not canRoam and ownerDistance > 2 and not monster(focusTarget, pet, owner) then
        state.returning = true
    end
    if type(actors) ~= "table" then actors = state.snapshot or {} end
    local class = monster(state.target, pet, owner)
    local x, y
    if class then x, y = GetV(1, state.target) end
    local leash = engagementLimit(state.target, class, focusTarget, canRoam, ownerDistance)
    local approach = state.approach
    local focusGuardDue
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
        if approach.flowerFallback then
            madeProgress = distance(frame.petX, frame.petY, x, y)
                < distance(approach.closestX, approach.closestY, x, y)
            if madeProgress or (frame.motion == MOTION_MOVE and not approach.flowerStarted) then
                approach.flowerStarted, approach.progressAt = true, now
            end
            stallTimeout = approach.flowerStarted and FOCUS_STALL_MS or APPROACH_RETRY_MS
        elseif ownerFocus then
            -- Compare both positions against the current target, even if it moved.
            madeProgress = distance(frame.petX, frame.petY, x, y)
                < distance(approach.closestX, approach.closestY, x, y)
        end
        if madeProgress then
            approach.progressAt = now
            approach.closestX, approach.closestY = frame.petX, frame.petY
        end
        local aggregateStalled = now - approach.progressAt >= stallTimeout
        local ownStalled = aggregateStalled
        if ownerFocus then
            local attempt = focusAttempt(approach, frame, state.target, class, x, y)
            ownStalled = observeFocusAttempt(attempt, frame, x, y) >= stallTimeout
            if aggregateStalled and ready(now, state.focusStalledAt, FOCUS_STALL_MS) then
                state.focusStalledAt, focusGuardDue = now, true
            end
        end
        if ownStalled then
            local recoverToOwner = (state.proactive and canRoam)
                or (passiveField and not ownerMoved)
            local blocked = blockedApproach(frame, class, x, y, approach)
            local nativeFocusStall = ownerFocus and cell(approach.x, approach.y)
                and ownerDistance > 0 and ownerDistance <= 2 and not ownerMoved
                and ready(now, state.ownerMovedAt, APPROACH_RETRY_MS)
                and not state.manual and not state.manualSkill
            if nativeFocusStall then blocked.nativeFocusStall = true end
            local currentNearFocus = nativeFocusStall and (state.target == focusTarget
                or visibleOwnerFieldFocus(pet, frame, actors, focusTarget))
            state.blocked[state.target] = blocked
            if ownerFocus then state.focusStalledAt = now end
            -- A failed close-range walk cannot invalidate a reserved ranged skill.
            local retained = state.manualSkill and state.manualSkill.waitingCooldown and state.manualSkill
            if state.manual == state.target and not retained then state.manual = nil end
            clearCombat()
            if retained then
                state.manualSkill, state.manual = retained, retained.target
            else
                state.returning = not approach.flowerFallback and ownerDistance > 1 and not currentNearFocus
                if recoverToOwner and not currentNearFocus then
                    startWallReturn(ownerDistance)
                    if state.wallReturn then canRoam = false end
                end
            end
        end
    end
    local landingX, landingY, selectedNow
    local supportRoute = state.focusSupport
    local recoveryArrived = supportRoute and supportRoute.recovering
        and distance(frame.petX, frame.petY, supportRoute.x, supportRoute.y) <= melee
    if recoveryArrived then supportRoute.recovering = nil end
    local supportArrived = recoveryArrived or (supportRoute and (supportRoute.moving or supportRoute.probing)
        and ((supportRoute.moving and frame.petX == supportRoute.moveX and frame.petY == supportRoute.moveY)
            or distance(frame.petX, frame.petY, supportRoute.x, supportRoute.y) <= melee))
    local probeReady = supportRoute and probeExpired(supportRoute, now)
    -- A native walk may finish after its approach timeout but before the next scan.
    -- Revalidate a delayed melee arrival against the same cached actor snapshot.
    local blockedFocus = not state.target and state.blocked[focusTarget]
    local nearBlockedFocus = blockedFocus
        and distance(frame.petX, frame.petY, blockedFocus.x, blockedFocus.y) <= melee
    local blockedFocusArrived = nearBlockedFocus and not blockedFocus.arrivalChecked
    if blockedFocus then blockedFocus.arrivalChecked = nearBlockedFocus end
    -- When roaming becomes legal again, reuse the current actor snapshot immediately.
    local resumeAcquisition = canRoam and not state.target and frame.ownerMotion ~= MOTION_MOVE
        and (state.lastCanRoam == false or ownerStopped)
    state.lastCanRoam = canRoam
    if actors ~= state.snapshot or frame.refreshed or ownerTarget ~= state.ownerTarget
        or resumeAcquisition or supportArrived or blockedFocusArrived or probeReady or focusGuardDue
        or (state.proactive and not canRoam)
        or (state.target and (not cell(x, y) or ownerDistance > leash
            or distance(frame.ownerX, frame.ownerY, x, y) > leash)) then
        state.snapshot, state.ownerTarget = actors, ownerTarget
        if state.manual and not monster(state.manual, pet, owner) then state.manual = nil end
        local target, proactive, focusCandidate, chosenGuard
        local lostRoam = canRoam and state.proactive and state.approach
        target, landingX, landingY, proactive, leash, focusCandidate, chosenGuard =
            selectTarget(pet, frame, actors, ownerTarget, melee, canRoam, ownerDistance)
        chooseGuard(chosenGuard, now)
        focusTarget = state.guardTarget or ownerTarget
        if supportRoute and not supportRoute.neutral and supportRoute.id ~= focusTarget then
            if supportRoute.recoveryUsed then supportRoute.exactRecoveryCancelled = true end
            stopFocusSupport()
            state.focusSupport, supportRoute = nil, nil
        end
        selectedNow = true
        local previousClass = class
        class = monster(target, pet, owner)
        if class then x, y = GetV(1, target) end
        -- A valid normal stance for the same actor must not interrupt a native
        -- attack walk that is already making progress.
        if supportRoute and supportRoute.probing and state.focusCandidate and landingX
            and target == supportRoute.id and class and cell(x, y)
            and not state.manual and not state.manualSkill and not state.returning
            and (target == focusTarget or canRoam)
            and not changedApproachContext(supportRoute, frame, class, x, y, melee) then
            if observeProbe(supportRoute, frame, x, y) and supportRoute.probeWalking then
                state.focusCandidate.neutral = target ~= focusTarget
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
        if not target and lostRoam and previousClass and not chosenGuard then startWallReturn(ownerDistance) end
        if state.target ~= target then
            pauseFocusAttempt()
            state.target, state.attackAt = target, nil
            if supportRoute and supportRoute.moving and target == supportRoute.id
                and landingX == supportRoute.moveX and landingY == supportRoute.moveY then
                -- A native stance may confirm a walk already sent by the fallback.
                state.approach = {x=landingX, y=landingY, sentAt=supportRoute.sentAt, progressAt=now,
                    petX=frame.petX, petY=frame.petY, closestX=frame.petX, closestY=frame.petY,
                    ownerFocus=isOwnerFocus(target, class, focusTarget)}
            elseif not (previousClass and state.approach and state.approach.ownerFocus
                and isOwnerFocus(target, class, focusTarget)) then
                state.approach = nil
            end
            if target then state.needBasic = true end
        end
    end
    if not class or not cell(x, y) then
        pauseFocusAttempt()
        state.needBasic, state.approach = nil, nil
        if assistBlockedFocus(pet, frame, melee, selectedNow, canRoam, ownerMoved) then return end
        if ownerDistance > FIELD_LEASH then state.returning = true end
        followWithoutTarget(pet, frame, ownerDistance, ownerMoved, closeFocusReturn, focusTarget)
        return
    end
    local range = distance(frame.petX, frame.petY, x, y)
    local support = state.focusSupport
    if support and support.probing and support.id == state.target and range <= melee then
        support.probing, support.probeOutcome = nil, "arrive"
    end
    stopFocusSupport()
    if not state.wallReturn then state.followProgress = nil end

    local ownerFocus = isOwnerFocus(state.target, class, focusTarget)
    manual = state.manualSkill
    local manualTarget = manual and manual.target == state.target
    local guarding = state.target == state.guardTarget and not state.manual and not manual
    -- Recovery runs first whenever Prayer is due. Its cooldown must not
    -- suppress Caprice while health is still below the recovery threshold.
    if range <= melee and frame.actorSnapshotUsable and lowPet ~= nil and lowOwner ~= nil and not state.needBasic and not manual
        and not skipAutoCaprice[class] and (not dungeon[class] or boss[class])
        and type(sp) == "number" and sp >= 200 and ready(now, state.capriceAt, CAPRICE_INTERVAL_MS)
        and ready(now, state.autoCapriceStartedAt, CAPRICE_INTERVAL_MS) then
        state.capriceAt, state.needBasic, state.attackAt = now, true, nil
        if cast(pet, 5, CAPRICE, state.target, frame, nil, sp, lowPet, lowOwner) then return end
    end
    if range <= melee then
        pauseFocusAttempt()
        state.approach = nil
        if guarding then
            local record = guardRecord(state.target)
            if previousGuardTarget == state.target and previousGuardAt and now >= previousGuardAt then
                -- Count only consecutive in-range guarding callbacks. A long
                -- client interruption, Prayer or manual action does not spend a turn.
                record.elapsed = record.elapsed + math.min(now - previousGuardAt, APPROACH_RETRY_MS)
            end
            state.guardActiveAt, state.guardActiveTarget = now, state.target
        end
        if ready(now, state.attackAt, 250) then
            Attack(pet, state.target)
            state.attackAt, state.needBasic = now, nil
            if state.failedProbes then state.failedProbes[state.target] = nil end
            if state.focusAttempts then state.focusAttempts[state.target] = nil end
            local support = state.focusSupport
            if support and support.id == state.target and (support.neutral or state.target == focusTarget) then
                -- A real in-range attack after reaching the target completes the one-walk encounter.
                support.moveUsed, support.probeUsed, support.fairFrom = nil, nil, nil
                support.failedWalk, support.recoveryUsed, support.recovering = nil, nil, nil
                support.exactRecoveryUsed, support.exactRecoveryCancelled = nil, nil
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
    if ownerFocus then
        focusAttempt(route, frame, state.target, class, x, y)
    else
        pauseFocusAttempt()
    end
    if route.flowerFallback and frame.motion == MOTION_MOVE then return end
    local a, b, rawX, rawY
    if manualTarget then a, b = manual.landingX, manual.landingY end
    if not a then
        a, b = landingX, landingY
        if a == nil then
            a, b, rawX, rawY = meleeLanding(frame, state.target, x, y, melee, leash)
        end
        if not a then
            if class == ORC_FLOWER and not route.flowerFallback and not route.x
                and not state.sameLandingRetries[state.target] then
                -- One native request per unchanged encounter. A raw flower tile
                -- is a client-provided goal; otherwise let native Attack try.
                state.sameLandingRetries[state.target] = blockedApproach(frame, class, x, y, route)
                route.progressAt = now
                if rawX == x and rawY == y then
                    route.flowerFallback = "flower_move"
                    Move(pet, x, y)
                else
                    route.flowerFallback = "flower_attack"
                    pcall(Attack, pet, state.target)
                end
            end
            return
        end
    end
    if route.flowerFallback then
        route.flowerFallback, route.flowerStarted, route.progressAt = nil, nil, now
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
        or (approach and (approach.flowerFallback or (approach.x and "sent" or "waiting")) or "-")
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
    local recoveryDetail = support and (support.exactRecoveryUsed and "exact"
        or support.recoveryUsed and "follow") or "-"
    local probeDetail = support and support.probeOutcome
        and support.probeOutcome .. "/" .. (support.probeResult or "-") or "-"
    local supportDetail = support and support.moveKind and table.concat({support.moveKind,
        diagnosticValue(support.nativeX), diagnosticValue(support.nativeY),
        diagnosticValue(support.skillX), diagnosticValue(support.skillY),
        diagnosticValue(support.moveX), diagnosticValue(support.moveY)}, "/") or "-"
    if support and support.recoveryUsed then supportDetail = supportDetail .. "/follow" end
    local guardTurn = state.guardTarget and state.guardTurns and state.guardTurns[state.guardTarget]
    return string.format("hold=%d manual=%s target=%s focus=%s blocked=%s ret=%d exact=%d active=%d cmd=%s/%s route=%s recovery=%s probe=%s scan=%s reject=%s scan_age=%s guard=%s guard_ms=%s support=%s",
        state.hold and 1 or 0, tostring(state.manual or "-"), tostring(state.target or "-"),
        tostring(focus or "-"), blockedRoute,
        state.returning and 1 or 0, state.wallReturn and 1 or 0, state.active and 1 or 0,
        tostring(state.lastReceivedOrder or "-"), tostring(orderAge), route, recoveryDetail, probeDetail, scan, rejected, scanAge,
        tostring(state.guardTarget or "-"), tostring(guardTurn and guardTurn.elapsed or "-"), supportDetail)
end

return {
    run = run,
    reset = function(active, preserveCooldowns)
        local capriceAt = preserveCooldowns and state.capriceAt or nil
        local blessingAt = preserveCooldowns and state.blessingAt or nil
        local autoCapriceStartedAt = preserveCooldowns and state.autoCapriceStartedAt or nil
        state = {blocked = {}, active = active == nil and ACTIVE_BY_DEFAULT or active == true}
        state.capriceAt, state.blessingAt, state.autoCapriceStartedAt = capriceAt, blessingAt, autoCapriceStartedAt
    end,
    isActive = function() return state.active end,
    describe = describeCombat,
}
