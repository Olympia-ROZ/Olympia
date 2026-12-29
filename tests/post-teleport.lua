local tests = {}

local function relocate()
    actors[owner].x, actors[owner].y = 150,150
    actors[pet].x, actors[pet].y = 150,150
    actors[other] = mob(1112,151)
    actors[other].y,actors[other][5] = 150,owner
    actors[owner][5] = other
end

local function fresh()
    dofile('./AI/USER_AI/AI.lua')
end

tests['fresh VM after a teleport attacks immediately but waits out possible prior Caprice cooldown'] = function()
    init(); field(); actors[pet][9] = 199
    expect(engage(),attack(enemy))
    actors[pet][9] = 500
    local action
    for _=1,12 do
        action=tick(350)
        if action == caprice(enemy) then break end
    end
    expect(action,caprice(enemy))
    relocate(); actors[enemy] = nil
    fresh()
    expect(tick(100),attack(other))
    local loadedAt = time
    for _=1,28 do
        local action = tick(100)
        assert(action == '' or action == attack(other), 'early action: '..action)
    end
    expect(tick(50),caprice(other))
    assert(time-loadedAt >= 2850)
end

tests['same VM teleport with missing snapshot must discard old near target'] = function()
    init(); field(); actors[pet][9] = 199
    expect(engage(),attack(enemy))
    local oldGetActors=GetActors
    relocate()
    -- The stale client handle still reports a valid target at the new coordinate.
    actors[enemy].x,actors[enemy].y=151,150
    actors[owner][5]=enemy
    GetActors = function() return nil end
    actors[pet][9]=500
    expect(tick(350),'')
    actors[enemy] = nil; actors[owner][5]=other
    GetActors=oldGetActors
    expect(tick(350),attack(other))
end

tests['same VM teleport preserves the last Caprice cooldown but attacks the new target promptly'] = function()
    init(); field(); actors[pet][9]=500
    local action
    for _=1,14 do
        action=tick(350)
        if action==caprice(enemy) then break end
    end
    expect(action,caprice(enemy))
    local last=time
    relocate(); actors[enemy]=nil
    expect(tick(350),attack(other))
    while time-last<2750 do
        action=tick(100)
        assert(action=='' or action==attack(other),'early action: '..action)
    end
    expect(tick(100),caprice(other))
end

tests['fresh VM can immediately heal an owner in danger'] = function()
    field(); actors[owner][8]=750; actors[pet][9]=500
    fresh()
    expect(tick(100),bless(3))
    expect(tick(350),attack(enemy))
end

tests['manual Caprice remains available on fresh VM'] = function()
    field(); actors[pet][9]=500
    fresh()
    expect(tick(100,{7,5,8013,enemy}),caprice(enemy))
end

tests['a failed refresh prevents automatic Caprice while the ordinary attack continues'] = function()
    init(); field(); actors[pet][9]=199
    expect(engage(),attack(enemy))
    for _=1,7 do expect(tick(350),attack(enemy)) end
    local oldGetActors=GetActors
    GetActors=function() return nil end
    actors[pet][9]=500
    expect(tick(350),attack(enemy))
    expect(tick(350),attack(enemy))
    GetActors=oldGetActors
    expect(tick(350),caprice(enemy))
end

tests['same VM teleport retains the independent prayer cooldown and basic attack'] = function()
    init(); field(); actors[owner][8]=750; actors[pet][9]=40
    expect(tick(350),bless(3))
    local prayerAt=time
    relocate(); actors[enemy]=nil
    expect(tick(350),attack(other))
    while time-prayerAt<2900 do
        local action=tick(100)
        assert(action=='' or action==attack(other),'early prayer: '..action)
    end
    expect(tick(100),bless(3))
end

return tests
