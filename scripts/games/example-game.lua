--[[
    EXAMPLE GAME SCRIPT
    Runs only in the game whose placeId matches this file's entry in config.js.

    To add a game:
      1. Make a new file in scripts/games/, e.g. my-game.lua
      2. Add it to the `games` list in config.js with the game's placeId
      3. Restart / redeploy the website
]]

local StarterGui = game:GetService("StarterGui")

pcall(function()
    StarterGui:SetCore("SendNotification", {
        Title = Hub.Name,
        Text = Hub.Game .. " script loaded!",
        Duration = 6,
    })
end)
