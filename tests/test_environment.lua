-- Each scenario receives separate globals and an in-memory mode file store.
-- Diagnostics are always disabled, even when a local marker exists.
return function()
    local files = {}
    local environment = setmetatable({}, {__index = _G})
    environment._G = environment
    environment.io = {
        open = function(path, mode)
            if not path:match("^%./AI/USER_AI/Olympia_Mode_%d+%.txt$") then
                return nil, "test filesystem unavailable"
            end
            if mode == "rb" and files[path] then
                return {
                    read = function() return files[path] end,
                    close = function() return true end,
                }
            elseif mode == "wb" then
                return {
                    write = function(_, data) files[path] = data; return true end,
                    close = function() return true end,
                }
            end
            return nil, "test file unavailable"
        end,
    }
    environment.dofile = function(path)
        assert(path == "./AI/USER_AI/AI.lua" or
            path == "./AI/USER_AI/AI_EarlyCombat.lua" or
            path == "./AI/USER_AI/AI_ResummonLog.lua", "unexpected AI source path")
        return setfenv(assert(loadfile(path)), environment)()
    end
    return environment
end
