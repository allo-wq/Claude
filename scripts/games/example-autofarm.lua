--[[
    EXAMPLE SCRIPT: "Auto Farm" for Example Game
    Players see this as one of the choices after they pick Example Game.
    Replace everything below with your real script.

    To add a game or a new kind of script:
      1. Make a new file in scripts/games/, e.g. my-game-autofarm.lua
      2. Add it to that game's `scripts` list in config.js
      3. Push to GitHub (Render redeploys by itself)
]]

pcall(function()
    game:GetService("StarterGui"):SetCore("SendNotification", {
        Title = Hub.Name,
        Text = Hub.Game .. ": " .. Hub.Script .. " loaded!",
        Duration = 6,
    })
end)
