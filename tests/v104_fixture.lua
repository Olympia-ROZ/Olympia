-- Synthetic RO API. Commands are recorded without pretending that the game
-- accepted them, moved Vanilmirth or changed an actor's reported target.
local owner, pet, enemy, other = 101, 102, 201, 202
local actors = {
    [owner] = {x=20, y=20, [3]=0, [5]=0, [8]=1000, [10]=1000},
    [pet] = {x=21, y=20, [0]=owner, [3]=0, [4]=1, [5]=0, [6]=6,
             [7]=4, [8]=1000, [9]=200, [10]=1000, [11]=500, [14]=6},
}
local time, events, command = 10000, {}, nil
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
    if skill==8014 then return 1 end
    return nil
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
    for _=1,initializationTicks do tick(350) end
end
local function expect(actual,wanted)
    assert(actual==wanted,"expected ["..wanted.."], got ["..actual.."]")
end
local function engage(order)
    local action=tick(350,order)
    for _=1,3 do
        if action~="" then break end
        action=tick(350)
    end
    return action
end
local function field(x)
    actors[enemy]=mob(1111,x); actors[owner][5]=enemy; actors[enemy][5]=owner
end
local function attack(id) return "attack:"..id end
local function caprice(id) return "8013:5:"..id end
local function bless(lv) return "8014:"..lv..":"..pet end
