local URL = "PLAK_HIER_JE_RAW_GITHUB_LINK"

local success, result = pcall(function()
    local source = game:HttpGet(URL)
    local scriptFunction = loadstring(source)

    assert(scriptFunction, "Elysium Hub: script laden mislukt")

    scriptFunction()
end)

if not success then
    warn("Elysium Hub Error: " .. tostring(result))
end
