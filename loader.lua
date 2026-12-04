local URL = "https://raw.githubusercontent.com/whosdissss/ElysiumHub/refs/heads/main/Elysiumhub.lua"

local success, result = pcall(function()
    local source = game:HttpGet(URL)
    local scriptFunction = loadstring(source)

    assert(scriptFunction, "Elysium Hub: script laden mislukt")

    scriptFunction()
end)

if not success then
    warn("Elysium Hub Error: " .. tostring(result))
end
