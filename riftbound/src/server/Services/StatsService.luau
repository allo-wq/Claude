--[[
	StatsService (group P, Priority 5)
	Combat stats, stamina / energy resources, health regen and WalkSpeed.

	Public API
	  StatsService:GetCombatStats(player) -> CombatStats        cached Formulas.CombatStatsFromProfile
	  StatsService:Refresh(player)                              recompute, apply MaxHealth (keeps the health
	                                                            fraction), WalkSpeed, MaxStamina/MaxEnergy
	                                                            attributes, clamp Stamina/Energy, Sync "Stats"
	  StatsService:SpendStamina(player, n) -> bool, SpendEnergy(player, n) -> bool
	  StatsService:GiveStamina(player, n), GiveEnergy(player, n)
	  StatsService:SetSpeedMultiplier(player, key, mult?)       nil removes; WalkSpeed = MoveSpeed x product,
	                                                            min 2 (exactly 0 when any multiplier is 0)
	  StatsService:MarkCombat(player)                           resets the out-of-combat timer
	  StatsService:IsExhausted(player) -> bool                  stamina hit Balance.Stamina.ExhaustedThreshold
	                                                            and has not regenerated to ExhaustedRecover yet

	Character attributes (server-owned numbers): Stamina, MaxStamina, Energy, MaxEnergy, plus boolean
	Exhausted. One 10 Hz loop over players handles stamina/energy regen (after RegenDelay) and health
	regen (HealthRegen per second, x Balance.Player.OutOfCombatRegenMultiplier once
	OutOfCombatDelay seconds passed since MarkCombat). The default Roblox "Health" regen script is
	removed from characters so regen follows these numbers. Stats are re-applied on every spawn
	(Players.CharacterAdded) and when the profile loads; runtime speed multipliers reset on respawn.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Riftbound")
local Config = Shared:WaitForChild("Config")
local Formulas = require(Shared:WaitForChild("Formulas"))
local Balance = require(Config:WaitForChild("Balance"))
local Net = require(Shared:WaitForChild("Net"))

local TICK = 0.1

local StatsService = {
	Name = "StatsService",
	Priority = 5,
}

type Resource = {
	Stamina: number,
	Energy: number,
	StaminaSpentAt: number,
	EnergySpentAt: number,
	CombatAt: number,
	Exhausted: boolean,
	SentStamina: number,
	SentEnergy: number,
}

local cache: { [Player]: any } = {}
local resources: { [Player]: Resource } = {}
local speedMults: { [Player]: { [string]: number } } = {}
local sprinting: { [Player]: boolean? } = {}

function StatsService:Init(registry)
	self.Registry = registry
end

local function getResource(player: Player): Resource
	local r = resources[player]
	if not r then
		r = {
			Stamina = Balance.Player.BaseMaxStamina,
			Energy = Balance.Player.BaseMaxEnergy,
			StaminaSpentAt = 0,
			EnergySpentAt = 0,
			CombatAt = 0,
			Exhausted = false,
			SentStamina = -1,
			SentEnergy = -1,
		}
		resources[player] = r
	end
	return r
end

local function aliveHumanoid(player: Player): (Model?, Humanoid?)
	local char = player.Character
	if not char or not char.Parent then
		return nil, nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then
		return char, nil
	end
	return char, hum
end

-- Writes Stamina/Energy attributes when they changed enough to matter for the UI.
local function pushResources(player: Player, r: Resource, force: boolean?)
	local char = player.Character
	if not char then
		return
	end
	local s = math.floor(r.Stamina * 10 + 0.5) / 10
	local e = math.floor(r.Energy * 10 + 0.5) / 10
	if force or s ~= r.SentStamina then
		r.SentStamina = s
		char:SetAttribute("Stamina", s)
	end
	if force or e ~= r.SentEnergy then
		r.SentEnergy = e
		char:SetAttribute("Energy", e)
	end
	if char:GetAttribute("Exhausted") ~= r.Exhausted then
		char:SetAttribute("Exhausted", r.Exhausted)
	end
end

function StatsService:_compute(player: Player)
	local DataService = self.Registry.DataService
	local profile = DataService and DataService:GetProfile(player)
	local stats
	if profile then
		stats = Formulas.CombatStatsFromProfile(profile)
	else
		stats = Formulas.ComputeCombatStats({ Level = 1 })
	end
	cache[player] = stats
	return stats
end

function StatsService:GetCombatStats(player: Player)
	return cache[player] or self:_compute(player)
end

local function speedProduct(player: Player): number
	local product = 1
	local mults = speedMults[player]
	if mults then
		for _, m in pairs(mults) do
			product *= m
		end
	end
	return product
end

function StatsService:_applySpeed(player: Player)
	local _, hum = aliveHumanoid(player)
	if not hum then
		return
	end
	local stats = self:GetCombatStats(player)
	local product = speedProduct(player)
	local speed
	if product <= 0 then
		speed = 0
	else
		speed = math.max(2, stats.MoveSpeed * product)
	end
	if math.abs(hum.WalkSpeed - speed) > 0.01 then
		hum.WalkSpeed = speed
	end
end

function StatsService:Refresh(player: Player)
	if player.Parent ~= Players then
		return
	end
	local stats = self:_compute(player)
	local char, hum = aliveHumanoid(player)
	local r = getResource(player)
	r.Stamina = math.min(r.Stamina, stats.MaxStamina)
	r.Energy = math.min(r.Energy, stats.MaxEnergy)
	if char and hum then
		local maxHealth = stats.MaxHealth
		if hum.MaxHealth ~= maxHealth then
			if hum.Health > 0 then
				local fraction = if hum.MaxHealth > 0 then math.clamp(hum.Health / hum.MaxHealth, 0, 1) else 1
				hum.MaxHealth = maxHealth
				hum.Health = math.max(1, maxHealth * fraction)
			else
				hum.MaxHealth = maxHealth
			end
		end
		char:SetAttribute("MaxStamina", stats.MaxStamina)
		char:SetAttribute("MaxEnergy", stats.MaxEnergy)
		pushResources(player, r, true)
		self:_applySpeed(player)
	end
	local DataService = self.Registry.DataService
	if DataService then
		DataService:Sync(player, "Stats")
	end
end

function StatsService:SpendStamina(player: Player, n: number): boolean
	if type(n) ~= "number" or n ~= n then
		return false
	end
	local r = getResource(player)
	if n <= 0 then
		return true
	end
	if r.Stamina < n then
		return false
	end
	r.Stamina -= n
	r.StaminaSpentAt = os.clock()
	if r.Stamina <= Balance.Stamina.ExhaustedThreshold then
		r.Exhausted = true
	end
	pushResources(player, r)
	return true
end

function StatsService:SpendEnergy(player: Player, n: number): boolean
	if type(n) ~= "number" or n ~= n then
		return false
	end
	local r = getResource(player)
	if n <= 0 then
		return true
	end
	if r.Energy < n then
		return false
	end
	r.Energy -= n
	r.EnergySpentAt = os.clock()
	pushResources(player, r)
	return true
end

function StatsService:GiveStamina(player: Player, n: number)
	if type(n) ~= "number" or n ~= n or n <= 0 then
		return
	end
	local r = getResource(player)
	r.Stamina = math.min(self:GetCombatStats(player).MaxStamina, r.Stamina + n)
	if r.Exhausted and r.Stamina >= Balance.Stamina.ExhaustedRecover then
		r.Exhausted = false
	end
	pushResources(player, r)
end

function StatsService:GiveEnergy(player: Player, n: number)
	if type(n) ~= "number" or n ~= n or n <= 0 then
		return
	end
	local r = getResource(player)
	r.Energy = math.min(self:GetCombatStats(player).MaxEnergy, r.Energy + n)
	pushResources(player, r)
end

function StatsService:IsExhausted(player: Player): boolean
	local r = resources[player]
	return r ~= nil and r.Exhausted
end

function StatsService:SetSpeedMultiplier(player: Player, key: string, mult: number?)
	if type(key) ~= "string" then
		return
	end
	local mults = speedMults[player]
	if not mults then
		mults = {}
		speedMults[player] = mults
	end
	if mult == nil then
		mults[key] = nil
	elseif type(mult) == "number" and mult == mult then
		mults[key] = math.max(0, mult)
	end
	self:_applySpeed(player)
end

-- Sprint: client sends Sprint(true/false); server applies the speed multiplier and drains stamina while moving.
function StatsService:_setSprint(player: Player, on: boolean)
	if on then
		local r = resources[player]
		if not r or r.Exhausted or r.Stamina <= 0 then
			on = false
		end
	end
	if (sprinting[player] or false) == on then
		return
	end
	sprinting[player] = if on then true else nil
	self:SetSpeedMultiplier(player, "Sprint", if on then Balance.Player.SprintSpeedMultiplier else nil)
	player:SetAttribute("Sprinting", on)
end

function StatsService:IsSprinting(player: Player): boolean
	return sprinting[player] == true
end

function StatsService:MarkCombat(player: Player)
	getResource(player).CombatAt = os.clock()
end

function StatsService:_onCharacter(player: Player, char: Model)
	speedMults[player] = nil
	sprinting[player] = nil
	player:SetAttribute("Sprinting", false)
	local hum = char:WaitForChild("Humanoid", 10)
	if not hum or not hum:IsA("Humanoid") or char.Parent == nil then
		return
	end
	-- Remove Roblox's default health regen script; regen is handled by the tick below.
	local healthScript = char:FindFirstChild("Health")
	if healthScript and healthScript:IsA("Script") then
		healthScript:Destroy()
	end
	-- StarterCharacterScripts may parent the default script a moment after spawn.
	local conn: RBXScriptConnection? = nil
	conn = char.ChildAdded:Connect(function(child)
		if child.Name == "Health" and child:IsA("Script") then
			task.defer(function()
				child:Destroy()
			end)
			if conn then
				conn:Disconnect()
			end
		end
	end)
	task.delay(5, function()
		if conn then
			conn:Disconnect()
		end
	end)
	local stats = self:_compute(player)
	local r = getResource(player)
	r.Stamina = stats.MaxStamina
	r.Energy = stats.MaxEnergy
	r.Exhausted = false
	r.StaminaSpentAt = 0
	r.EnergySpentAt = 0
	hum.MaxHealth = stats.MaxHealth
	hum.Health = stats.MaxHealth
	self:Refresh(player)
end

function StatsService:_tick(dt: number)
	local now = os.clock()
	for _, player in ipairs(Players:GetPlayers()) do
		local char, hum = aliveHumanoid(player)
		if char and hum and hum.Health > 0 then
			local stats = cache[player]
			local r = resources[player]
			if stats and r then
				if sprinting[player] then
					local moving = hum.MoveDirection.Magnitude > 0.1
					if moving then
						if r.Exhausted or r.Stamina <= 0 then
							self:_setSprint(player, false)
						else
							r.Stamina = math.max(0, r.Stamina - Balance.Player.SprintStaminaPerSecond * dt)
							r.StaminaSpentAt = now
							if r.Stamina <= 0 then
								r.Exhausted = true
								self:_setSprint(player, false)
							end
						end
					end
				end
				if r.Stamina < stats.MaxStamina and now - r.StaminaSpentAt >= Balance.Stamina.RegenDelay then
					r.Stamina = math.min(stats.MaxStamina, r.Stamina + stats.StaminaRegen * dt)
					if r.Exhausted and r.Stamina >= math.min(Balance.Stamina.ExhaustedRecover, stats.MaxStamina) then
						r.Exhausted = false
					end
				end
				if r.Energy < stats.MaxEnergy and now - r.EnergySpentAt >= Balance.Energy.RegenDelay then
					r.Energy = math.min(stats.MaxEnergy, r.Energy + stats.EnergyRegen * dt)
				end
				pushResources(player, r)
				if hum.Health < hum.MaxHealth then
					local regen = stats.HealthRegen or 0
					if now - r.CombatAt >= Balance.Player.OutOfCombatDelay then
						regen *= Balance.Player.OutOfCombatRegenMultiplier
					end
					if regen > 0 then
						hum.Health = math.min(hum.MaxHealth, hum.Health + regen * dt)
					end
				end
			end
		end
	end
end

function StatsService:Start()
	local function hook(player: Player)
		player.CharacterAdded:Connect(function(char)
			self:_onCharacter(player, char)
		end)
		if player.Character then
			task.spawn(function()
				self:_onCharacter(player, player.Character)
			end)
		end
	end
	Players.PlayerAdded:Connect(hook)
	for _, player in ipairs(Players:GetPlayers()) do
		hook(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		cache[player] = nil
		resources[player] = nil
		speedMults[player] = nil
		sprinting[player] = nil
	end)

	Net.OnServer("Sprint", function(player, on)
		self:_setSprint(player, on == true)
	end, { Net.V.Boolean() })

	local DataService = self.Registry.DataService
	if DataService then
		DataService:OnProfileLoaded(function(player)
			local stats = self:_compute(player)
			local r = getResource(player)
			r.Stamina = stats.MaxStamina
			r.Energy = stats.MaxEnergy
			self:Refresh(player)
		end)
	end

	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(TICK)
			local now = os.clock()
			local dt = math.min(now - last, 1)
			last = now
			self:_tick(dt)
		end
	end)
end

return StatsService
