local tests = {}
local modeRecords, opens, writes, denyWrite = {}, 0, 0, false
local openFile = io.open
function io.open(path, mode)
    if not path:find("Olympia_Mode_", 1, true) then return openFile(path, mode) end
    opens = opens + 1
    if mode == "rb" then
        if not modeRecords[path] then return nil end
        return {read=function() return modeRecords[path] end, close=function() return true end}
    end
    if denyWrite then return nil end
    return {write=function(_, value)
        modeRecords[path] = value
        writes = writes + 1
        return true
    end, close=function() return true end}
end

local function setup()
    init()
    actors[pet][9] = 199
    actors[enemy] = mob(1111, 22)
    expect(tick(350), "")
end

local function toggle()
    expect(tick(100,{9}), "follow")
    expect(tick(100,{9}), "follow")
end

tests["active selection survives fresh AI reload and same-pet teleport"] = function()
    setup()
    toggle()
    expect(tick(350), attack(enemy))
    actors[owner].x, actors[owner].y = 96, 213
    actors[pet].x, actors[pet].y = 96, 213
    actors[enemy] = nil
    actors[other] = mob(1112, 97)
    actors[other].y = 213
    init()
    expect(tick(350), attack(other))
end

tests["guard selection stays guard on repeated reload"] = function()
    setup(); toggle()
    expect(tick(350), attack(enemy))
    toggle(); init()
    expect(tick(350), "")
    assert(writes == 2, "only two mode transitions may write")
end

tests["map reload with a new pet actor ID retains the same owner's active mode"] = function()
    setup(); toggle()
    local firstPet = pet
    pet = 105; actors[pet] = actors[firstPet]; actors[firstPet] = nil
    actors[owner].x, actors[owner].y = 275, 18
    actors[pet].x, actors[pet].y = 275, 18
    actors[enemy] = nil
    actors[other] = mob(1112, 276); actors[other].y = 18
    init(); expect(tick(350), attack(other))
    actors[firstPet] = actors[pet]; actors[pet] = nil; pet = firstPet
    init(); expect(tick(350), attack(other))
    assert(writes == 1, "changing the actor ID must not rewrite the mode")
end

tests["new pet actor with the same owner in a running VM retains active mode"] = function()
    setup(); toggle(); expect(tick(350), attack(enemy))
    local firstPet = pet
    pet = 105; actors[pet] = actors[firstPet]; actors[firstPet] = nil
    expect(tick(350), attack(enemy))
    assert(writes == 1, "changing the actor ID must not write guard")
end

tests["guard selection survives map reload with a new pet actor ID"] = function()
    setup(); toggle(); toggle()
    local firstPet = pet
    pet = 105; actors[pet] = actors[firstPet]; actors[firstPet] = nil
    init(); expect(tick(350), "")
    assert(writes == 2, "only explicit mode selections should write in this test")
end

tests["different owner can never inherit a previous character active selection"] = function()
    setup(); toggle()
    local firstOwner = owner
    owner = 107; actors[owner] = actors[firstOwner]; actors[firstOwner] = nil
    actors[pet][0] = owner
    init(); expect(tick(350), "")
end

tests["pet death cancels retained active preference"] = function()
    setup(); toggle()
    actors[pet][3] = 3; expect(tick(350), "")
    actors[pet][3] = 0; init(); expect(tick(350), "")
end

tests["clock rollback cannot revive a saved active mode"] = function()
    setup(); toggle()
    time = 1000
    init(); expect(tick(350), "")
end

tests["a half-complete Alt T pair cannot survive a reload"] = function()
    setup(); expect(tick(100,{9}), "follow")
    dofile("./AI/USER_AI/AI.lua")
    expect(tick(100,{9}), "follow")
    expect(tick(350), "")
end

tests["a failed mode-file write does not interrupt combat or manual control"] = function()
    setup(); denyWrite = true
    toggle(); expect(tick(350), attack(enemy))
    init(); expect(tick(350), "")
end

tests["ordinary scan and attack cycles do not repeatedly open the mode file"] = function()
    setup(); assert(opens == 1 and writes == 0, "fresh identity reads once")
    toggle()
    assert(opens == 2 and writes == 1, "one mode change writes once")
    for _ = 1, 25 do expect(tick(350), attack(enemy)) end
    assert(opens == 2 and writes == 1, "combat must not open the mode file")
    init(); expect(tick(350), attack(enemy))
    assert(opens == 3 and writes == 1, "same identity reload reads once without writing")
end

tests["malformed retained data defaults to guard without interrupting combat"] = function()
    modeRecords["./AI/USER_AI/Olympia_Mode_101.txt"] = "not a mode record"
    setup(); expect(tick(350), "")
end

return tests
