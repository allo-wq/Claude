--[[
    UNIVERSAL SCRIPT
    Shows as "Universal" in the picker and works in any game.
    Only players with a valid key ever receive this file.

    The server adds a `Hub` table at the top for you to use:
        Hub.Name       -- your hub's name
        Hub.Discord    -- your Discord invite
        Hub.Game       -- the game the player picked
        Hub.Script     -- the kind of script they picked
        Hub.ExpiresAt  -- unix time the key expires (nil for lifetime keys)

    Replace everything below with your own script.
]]

local StarterGui = game:GetService("StarterGui")

pcall(function()
    StarterGui:SetCore("SendNotification", {
        Title = Hub.Name,
        Text = "Loaded! Put your script in scripts/games/universal.lua",
        Duration = 8,
    })
end)

print(("[%s] %s loaded"):format(Hub.Name, Hub.Game))
