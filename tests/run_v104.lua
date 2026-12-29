-- Run from the repository root: lua tests/run_v104.lua (Lua 5.1).
local newEnvironment = dofile("tests/test_environment.lua")

local function read(path)
    local file = assert(io.open(path, "rb"))
    local text = assert(file:read("*a"))
    file:close()
    return text
end

local fixture = read("tests/v104_fixture.lua")
local suites = {
    {name="post-teleport", initializationTicks=4, expected=7},
    {name="independent-skill-cd", initializationTicks=10, expected=6},
    {name="mode-teleport-regression", initializationTicks=10, expected=12},
    {name="active-guard-regression", initializationTicks=10, expected=9},
}
local total, passed = 0, 0
for _, suite in ipairs(suites) do
    local source = fixture .. "\n" .. read("tests/" .. suite.name .. ".lua")
    local function createCases()
        local environment = newEnvironment()
        -- Teleport tests exercise the startup window. Other suites start in
        -- steady combat, after the new automatic Caprice startup cooldown.
        environment.initializationTicks = suite.initializationTicks
        return setfenv(assert(loadstring(source, "@" .. suite.name)), environment)()
    end

    local names = {}
    for name in pairs(createCases()) do names[#names+1] = name end
    assert(#names == suite.expected, "unexpected test count for " .. suite.name)
    table.sort(names)
    local suitePassed = 0
    for _, name in ipairs(names) do
        local ok, reason = pcall(createCases()[name])
        if ok then
            suitePassed = suitePassed + 1
            print("PASS " .. name)
        else
            print("FAIL " .. name .. ": " .. tostring(reason))
        end
    end
    print(("TOTAL %s %d/%d"):format(suite.name, suitePassed, #names))
    total, passed = total + #names, passed + suitePassed
end
print(("Olympia v1.0.4 checks: %d/%d passed"):format(passed, total))
assert(total == passed, "Olympia v1.0.4 regression failure")
