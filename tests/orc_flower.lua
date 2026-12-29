-- Run from the repository root with: lua tests/orc_flower.lua
local newEnvironment = dofile("tests/test_environment.lua")
local function scenarios()
    -- Motor commands are outputs. Client motion and V_TARGET are independent inputs:
    -- submitting Attack must not make the stub claim that the pet swung or moved.
    local owner, pet, enemy, other = 101, 102, 201, 202
    local actors = {
        [owner] = {x=20, y=20, [3]=0, [5]=0, [8]=1000, [10]=1000},
        [pet] = {x=21, y=20, [0]=owner, [3]=0, [4]=1, [5]=0, [6]=6,
                 [7]=4, [8]=1000, [9]=200, [10]=1000, [11]=500, [14]=6},
    }
    local time, events, command, result = 10000, {}, nil, nil
    function GetV(property, id)
        local a=actors[id]
        if not a then return nil end
        if property == 1 then return a.x,a.y end
        if property == 13 then return a.cellX or a.x-1,a.cellY or a.y end
        return a[property]
    end
    function IsMonster(id) return (actors[id] and actors[id].monster) or 0 end
    function GetActors()
        local ids={}
        for id in pairs(actors) do ids[#ids+1]=id end
        table.sort(ids)
        return ids
    end
    function GetTick() return time end
    function GetMsg() local msg=command; command=nil; return msg or {0} end
    function GetResMsg() return {0} end
    function TraceAI() end
    local function record(s) events[#events+1]=s end
    function Attack(_,target) record("attack:"..target) end
    function Move(_,x,y) record("move:"..x..":"..y) end
    function MoveToOwner() record("follow") end
    function SkillObject(_,lv,skill,target)
        record(skill..":"..lv..":"..target)
        if skill==8014 and result==nil then return 1 end
        return result
    end
    local function mob(class,x)
        return {x=x or 22,y=20,monster=1,[3]=0,[5]=0,[7]=class}
    end
    local function tick(ms, order)
        events, command, time = {}, order, time + ms
        AI(pet)
        return table.concat(events,",")
    end
    local function init()
        dofile("./AI/USER_AI/AI.lua")
        for _=1,4 do tick(350) end
    end
    local function expect(actual,wanted)
        assert(actual==wanted,"expected ["..wanted.."], got ["..actual.."]")
    end

    local function attack(id) return "attack:" .. id end

    local tests = {}

    local function fightHero()
        init()
        actors[pet][9] = 199
        actors[other] = mob(3901, 22)
        actors[other][5] = owner
        actors[owner][5] = other
        expect(tick(350), attack(other))
    end

    local function flowerAppears(rawX, rawY)
        fightHero()
        actors[enemy] = mob(3903, 25)
        actors[enemy].cellX, actors[enemy].cellY = rawX, rawY
    end

    tests["flower with raw native target tile gets one immediate walk ahead of hero"] = function()
        flowerAppears(25, 20)
        expect(tick(350), "move:25:20")
        actors[pet].x, actors[pet][3] = 22, 1
        expect(tick(200), "")
        actors[pet].x, actors[pet][3] = 24, 0
        actors[pet][9] = 500
        expect(tick(200), attack(enemy))
    end

    tests["no returned stand cell gets one Attack and returns to hero at 350ms if still idle"] = function()
        flowerAppears(-1, -1)
        expect(tick(350), attack(enemy))
        expect(tick(349), "")
        expect(tick(1), attack(other))
        for _ = 1, 5 do expect(tick(350), attack(other)) end
    end

    tests["an Attack that produces measured progress is not overwritten and resumes melee"] = function()
        flowerAppears(-1, -1)
        expect(tick(350), attack(enemy))
        actors[pet].x, actors[pet][3] = 22, 1
        expect(tick(350), "")
        actors[pet].x = 23
        expect(tick(350), "")
        actors[pet].x, actors[pet][3] = 24, 0
        actors[pet][9] = 500
        expect(tick(350), attack(enemy))
    end

    tests["failed raw native walk does not keep a nearby hero waiting"] = function()
        flowerAppears(25, 20)
        actors[owner].x = 19
        expect(tick(350), "move:25:20")
        expect(tick(350), attack(other))
        for _ = 1, 5 do expect(tick(350), attack(other)) end
    end

    tests["a real stance reopens an attempted flower while an unchanged bad stance does not"] = function()
        flowerAppears(-1, -1)
        expect(tick(350), attack(enemy))
        expect(tick(350), attack(other))
        actors[enemy].cellX, actors[enemy].cellY = 24, 21
        expect(tick(350), "move:24:21")
        actors[pet].x, actors[pet].y = 24, 21
        expect(tick(350), attack(enemy))
    end

    tests["existing legal flower approach stays first and only uses melee"] = function()
        flowerAppears(24, 21)
        expect(tick(350), "move:24:21")
        actors[pet].x, actors[pet].y, actors[pet][9] = 24, 21, 500
        for _ = 1, 4 do expect(tick(350), attack(enemy)) end
    end

    tests["a second flower with a legal stance is preferred over a nearer unconfirmed approach"] = function()
        fightHero()
        actors[enemy] = mob(3903, 24)
        actors[enemy].cellX = -1
        actors[203] = mob(3903, 26)
        actors[203].cellX = 25
        expect(tick(350), "move:25:20")
    end

    tests["outside leash and non-monster flower never trigger an approach"] = function()
        flowerAppears(-1, -1)
        actors[enemy].x = 29
        expect(tick(350), attack(other))
        actors[enemy].x, actors[enemy].monster = 25, 0
        expect(tick(350), attack(other))
    end

    tests["after a flower dies the AI immediately spends its next attack on the hero"] = function()
        flowerAppears(-1, -1)
        actors[enemy].x = 21
        expect(tick(350), attack(enemy))
        actors[enemy][3] = 3
        expect(tick(350), attack(other))
    end

    tests["active mode applies the same flower priority"] = function()
        fightHero()
        expect(tick(100, {9}), "follow")
        expect(tick(100, {9}), "follow")
        actors[enemy] = mob(3903, 25)
        actors[enemy].cellX = -1
        expect(tick(350), attack(enemy))
    end

    tests["adjacent dungeon egg still takes priority over its boss without skill use"] = function()
        init()
        actors[pet][9] = 500
        actors[enemy] = mob(3974, 21)
        actors[other] = mob(3975, 22)
        actors[other][5] = owner
        for _ = 1, 4 do expect(tick(350), attack(enemy)) end
    end

    return tests
end

local function isolatedScenarios()
    return setfenv(scenarios, newEnvironment())()
end

local names = {}
for name in pairs(isolatedScenarios()) do names[#names + 1] = name end
table.sort(names)
local failures = 0
for _, name in ipairs(names) do
    local ok, reason = pcall(isolatedScenarios()[name])
    if ok then
        print("PASS " .. name)
    else
        failures = failures + 1
        print("FAIL " .. name .. ": " .. tostring(reason))
    end
end
print(("Orc flower checks: %d/%d passed"):format(#names - failures, #names))
assert(failures == 0, "Orc flower regression failed")
