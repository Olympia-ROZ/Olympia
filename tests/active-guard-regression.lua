local tests = {}
local openFile = io.open
function io.open(path, mode)
    if path:find("Olympia_Mode_", 1, true) then return nil end
    return openFile(path, mode)
end

local function active(sp)
    init(); actors[pet][9] = sp or 199
    expect(tick(100,{9}),"follow")
    expect(tick(100,{9}),"follow")
end

tests["active mode prioritizes an actual owner attacker over the owner's unrelated target"] = function()
    active()
    actors[enemy] = mob(1111, 22); actors[enemy][5] = owner
    actors[other] = mob(1112, 21); actors[other].y = 21
    actors[owner][5] = other
    expect(tick(350), attack(enemy))
end

tests["when aggro transfers to the pet, active mode draws the next owner attacker"] = function()
    active()
    actors[enemy] = mob(1111, 22); actors[enemy][5] = owner
    actors[other] = mob(1112, 22); actors[other].y = 21; actors[other][5] = owner
    actors[owner][5] = enemy
    expect(tick(350), attack(enemy))
    actors[enemy][5] = pet
    expect(tick(350), attack(other))
end

tests["active mode rotates multiple persistent owner attackers while keeping the skill cycle"] = function()
    active(500)
    actors[enemy] = mob(1111, 22); actors[enemy][5] = owner
    actors[other] = mob(1112, 22); actors[other].y = 21; actors[other][5] = owner
    actors[owner][5] = enemy
    local attacks, castOther = 0, false
    for _ = 1, 35 do
        local action = tick(350)
        if action == attack(other) then attacks = attacks + 1 end
        if action == caprice(other) then castOther = true end
    end
    assert(attacks > 0 and castOther, "active guard never transferred its combat turn")
end

tests["switching to active mode preserves an accumulated guard turn"] = function()
    init(); actors[pet][9] = 199
    actors[enemy] = mob(1111, 22); actors[enemy][5] = owner
    actors[other] = mob(1112, 22); actors[other].y = 21; actors[other][5] = owner
    actors[owner][5] = enemy
    for _ = 1, 8 do expect(tick(350),attack(enemy)) end
    expect(tick(100,{9}),"follow")
    expect(tick(100,{9}),"follow")
    for _ = 1, 3 do expect(tick(350),attack(enemy)) end
    expect(tick(350),attack(other))
end

tests["active neutral hunting resumes once the last owner attacker disappears"] = function()
    active()
    actors[enemy] = mob(1111, 22); actors[enemy][5] = owner
    actors[other] = mob(1112, 21); actors[other].y = 21
    expect(tick(350), attack(enemy))
    actors[enemy][3] = 3
    expect(tick(350), attack(other))
end

tests["active mode still honors an explicit ordinary attack command"] = function()
    active()
    actors[enemy] = mob(1111, 22); actors[enemy][5] = owner
    actors[other] = mob(1112, 21); actors[other].y = 21
    expect(tick(350,{3,other}), attack(other))
end

tests["active mode still clears a dungeon flower ahead of an owner attacker"] = function()
    active(500)
    actors[enemy] = mob(1111, 22); actors[enemy][5] = owner
    actors[other] = mob(3903, 21); actors[other].y = 21
    for _ = 1, 6 do expect(tick(350), attack(other)) end
end

tests["active mode uses bodyguard pursuit for a distant owner attacker"] = function()
    active()
    actors[enemy] = mob(1111, 27); actors[enemy][5] = owner
    actors[other] = mob(1112, 22); actors[other][5] = pet
    expect(tick(350), "move:26:20")
    actors[pet].x = 26
    expect(tick(350), attack(enemy))
end

tests["owner attacker preempts active neutral chase without a mistaken wall return"] = function()
    active()
    actors[enemy] = mob(1111, 25)
    expect(tick(350), "move:24:20")
    actors[other] = mob(1368, 26)
    actors[other][5], actors[other].cellX, actors[other].cellY = owner, 26, 20
    expect(tick(350), "move:26:20")
end

return tests
