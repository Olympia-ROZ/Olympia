local tests = {}

local function setup(ownerHP, petHP, sp, class)
    init()
    field()
    actors[owner][8], actors[pet][8], actors[pet][9] = ownerHP, petHP, sp
    actors[enemy][7] = class or 1111
end

local function checkCycle(ownerHP, petHP, level)
    setup(ownerHP, petHP, 500)
    expect(tick(350), bless(level))
    expect(tick(350), attack(enemy))
    expect(tick(350), caprice(enemy))
    local lastBless, lastCaprice = time-700, time
    local blessings, caprices, attacks = 1, 1, 1
    for _ = 1, 50 do
        local action = tick(100)
        if action == bless(level) then
            assert(time-lastBless >= 3000, "prayer cooldown violated")
            lastBless, blessings = time, blessings+1
        elseif action == caprice(enemy) then
            assert(time-lastCaprice >= 2850, "caprice cooldown violated")
            assert(time-lastBless < 3000, "prayer due before caprice")
            lastCaprice, caprices = time, caprices+1
        elseif action == attack(enemy) then attacks=attacks+1
        else assert(action == "", "unexpected action: "..action) end
    end
    assert(blessings >= 2 and caprices >= 2 and attacks >= 2,
        "prayer, caprice and basic attack must all continue")
end

tests["owner remains below 80 percent while both independent cooldowns repeat"] = function()
    checkCycle(750,1000,3)
end

tests["pet remains below 25 percent while both independent cooldowns repeat"] = function()
    checkCycle(1000,200,4)
end

tests["both remain critical while both independent cooldowns repeat"] = function()
    checkCycle(750,200,4)
end

tests["prayer may use reserved SP but caprice must wait for 200 SP"] = function()
    setup(750,1000,200)
    expect(tick(350),bless(3))
    actors[pet][9] = 199
    expect(tick(350),attack(enemy))
    for _ = 1, 5 do
        local action = tick(100)
        assert(action == "" or action == attack(enemy), "unexpected cast at 199 SP")
    end
    actors[pet][9] = 200
    expect(tick(350),caprice(enemy))
    actors[pet][9] = 40
    local seen = false
    for _ = 1, 10 do
        local action = tick(350)
        if action == bless(3) then seen = true
        else assert(action == "" or action == attack(enemy), "reserved SP used for Caprice") end
    end
    assert(seen,"prayer failed to use reserved SP")
end

tests["an unknown HP reading prevents automatic Caprice"] = function()
    setup(1000,1000,500)
    actors[owner][8] = nil
    for _ = 1, 13 do
        local action = tick(350)
        assert(action == "" or action == attack(enemy), "unexpected skill with unknown HP")
    end
end

tests["dungeon flower still only uses basic attacks between prayers"] = function()
    setup(750,1000,500,3903)
    expect(tick(350),bless(3))
    local attacks = 0
    for _ = 1, 13 do
        local action = tick(350)
        if action == attack(enemy) then attacks=attacks+1
        else assert(action == "" or action == bless(3), "unexpected skill on a dungeon flower") end
    end
    assert(attacks > 0,"flower must be attacked")
end

return tests
