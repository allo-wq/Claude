--[[
	volleybomb — deobfuscated
	Source: https://soloscripts.chika497111.workers.dev/volleybomb  (fetched 2026-11-30, 5,060,165 bytes)

	The original is a custom bytecode VM (56 opcodes) wrapping a two-stage string cipher
	(custom base64 / base85 + a PRNG running-sum cipher). Everything below was lifted from the
	VM bytecode back into Luau: 625 functions, ~69k VM instructions.

	Notes:
	  * Local variable / parameter names are not stored in the bytecode, so they are synthesized
	    (v12, a3, fn40, t7 ...) or guessed from usage (Players, hrp, conn ...). Global names,
	    property names, method names and every string are original.
	  * Comments from the original source are gone (they were never compiled in).
	  * Checked against the original VM: the utility module returns identical results on
	    20,000+ inputs, and full-script call traces match event-for-event in a stubbed environment.
]]

-- Line 1 of the original file is plain (not obfuscated) and runs before the VM:
-- it POSTs your executor name to the author's server as an execution counter.
pcall(function()
	local r = (syn and syn.request) or request or http_request or (http and http.request) or (fluxus and fluxus.request)
	if type(r) ~= "function" then return end
	local ex = "?"
	pcall(function() ex = identifyexecutor and identifyexecutor() or ex end)
	task.spawn(r, {
		Url = "https://soloscripts.chika497111.workers.dev/hit/volleybomb",
		Method = "POST",
		Headers = {["Content-Type"] = "application/json"},
		Body = game:GetService("HttpService"):JSONEncode({exec = tostring(ex)}),
	})
end)

-- ===================================================================== VM payload, lifted
_G.SOLO_NOVIRTUAL = true
local v4 = (function()
	local Players2 = game:GetService("Players")
	local RunService2 = game:GetService("RunService")
	local HttpService2 = game:GetService("HttpService")
	local v5 = Players2.LocalPlayer or Players2:GetPropertyChangedSignal("LocalPlayer"):Wait() or Players2.LocalPlayer
	local t28 = {}
	local t27 = {
		"K",
		"M",
		"B",
		"T",
		"Qa",
		"Qi",
		"Sx",
		"Sp",
		"Oc",
		"No",
		"Dc",
		"Ud",
		"Dd",
		"Td",
		"Qad",
		"Qid",
		"Sxd",
		"Spd",
		"Ocd",
		"Nod",
		"Vg",
		"Uvg",
		"Dvg",
		"Tvg",
		"Qavg",
		"Qivg",
		"Sxvg",
		"Spvg",
		"Ocvg",
		"Novg",
		"Tg"
	}
	function t28.fmt(a)
		local v6 = tonumber(a) or 0
		if v6 ~= v6 then
			return "0"
		end
		local abs = math.abs(v6)
		if abs < 1000 then
			return tostring(math.floor(v6 + 0.5))
		end
		local floor = math.floor(math.log10(abs) / 3)
		if floor > #t27 then
			return string.format("%.2e", v6)
		end
		local v7 = v6 / 10 ^ (floor * 3)
		if math.abs(v7) >= 999.995 and floor < #t27 then
			floor = floor + 1
			v7 = v6 / 10 ^ (floor * 3)
		end
		return string.format("%.2f", v7):gsub("0+$", ""):gsub("%.$", "") .. t27[floor]
	end
	function t28.clock(a2)
		local max = math.max(0, math.floor(a2 or 0))
		local v8, v9, v10 = math.floor(max / 3600), math.floor(max % 3600 / 60), max % 60
		if v8 > 0 then
			return string.format("%d:%02d:%02d", v8, v9, v10)
		end
		return string.format("%02d:%02d", v9, v10)
	end
	function t28.attr(a3)
		return v5:GetAttribute(a3)
	end
	function t28.num(a4, a5)
		return tonumber(v5:GetAttribute(a4)) or a5 or 0
	end
	function t28.hum()
		local character = v5.Character
		return character and character:FindFirstChildOfClass("Humanoid")
	end
	function t28.hrp()
		local character2 = v5.Character
		return character2 and character2:FindFirstChild("HumanoidRootPart")
	end
	function t28.alive()
		local hum = t28.hum()
		return hum ~= nil and hum.Health > 0 and t28.hrp() ~= nil
	end
	function t28.req(a6)
		if not a6 then
			return nil
		end
		local v11 = nil
		pcall(function()
			if getthreadidentity then
				v11 = getthreadidentity()
			end
		end)
		pcall(function()
			if setthreadidentity then
				setthreadidentity(2)
			end
		end)
		local v12, v13 = pcall(require, a6)
		pcall(function()
			if setthreadidentity and v11 then
				setthreadidentity(v11)
			end
		end)
		if v12 then
			return v13
		end
		return nil
	end
	function t28.config(a7, a8)
		local v14 = a7:match("^(.-)/[^/]+$")
		local t29 = {path = a7, dirty = false}
		pcall(function()
			if isfile and isfile(a7) then
				local v16 = HttpService2:JSONDecode(readfile(a7))
				if type(v16) == "table" then
					for k4, v15 in pairs(v16) do
						if a8[k4] ~= nil and type(a8[k4]) == type(v15) then
							a8[k4] = v15
						end
					end
				end
			end
		end)
		function t29.save(a9)
			if not a9 and a8.saveConfig == false then
				return
			end
			t29.dirty = false
			pcall(function()
				if v14 and makefolder and not (isfolder and isfolder(v14)) then
					makefolder(v14)
				end
				if writefile then
					writefile(a7, HttpService2:JSONEncode(a8))
				end
			end)
		end
		function t29.touch()
			t29.dirty = true
		end
		function t29.autosave(a10, a11)
			task.spawn(function()
				while a10 == nil or a10() do
					task.wait(a11 or 5)
					if t29.dirty then
						t29.save()
					end
				end
			end)
		end
		return t29
	end
	function t28.faceTo(a12)
		local hrp = t28.hrp()
		if not hrp then
			return false
		end
		hrp.CFrame = CFrame.new(a12)
		hrp.AssemblyLinearVelocity = Vector3.zero
		return true
	end
	function t28.hold(a13, a14)
		local hrp2 = t28.hrp()
		if not hrp2 then
			return false
		end
		if (hrp2.Position - a13).Magnitude > (a14 or 3) then
			hrp2.CFrame = CFrame.new(a13)
			hrp2.AssemblyLinearVelocity = Vector3.zero
		end
		return true
	end
	function t28.slideTo(a15, a16, a17)
		local hrp3 = t28.hrp()
		if not hrp3 then
			return false
		end
		local v17 = a16 or 90
		local position = hrp3.Position
		local magnitude = (a15 - position).Magnitude
		if magnitude < 1 then
			return true
		end
		local clamp = math.clamp(math.ceil(magnitude / (v17 / 60)), 1, 600)
		for i2 = 1, clamp do
			if a17 and not a17() then
				return false
			end
			local hrp4 = t28.hrp()
			if not hrp4 then
				return false
			end
			hrp4.CFrame = CFrame.new(position:Lerp(a15, i2 / clamp))
			hrp4.AssemblyLinearVelocity = Vector3.zero
			RunService2.Heartbeat:Wait()
		end
		return true
	end
	function t28.movement(a18, a19, a20)
		local v18 = a19 or {}
		local v19 = v18.wsOn or "wsOn"
		local v20 = v18.ws or "ws"
		local v21 = v18.jpOn or "jpOn"
		local v22 = v18.jp or "jp"
		local v23 = v18.noclip or "noclip"
		local v24, v25 = nil, nil
		local t30 = {
			restoreWalkSpeed = function()
				local hum2 = t28.hum()
				if hum2 and v24 then
					pcall(function()
						hum2.WalkSpeed = v24
					end)
				end
			end,
			restoreJump = function()
				local hum3 = t28.hum()
				if not (hum3 and v25) then
					return
				end
				pcall(function()
					if hum3.UseJumpPower then
						hum3.JumpPower = v25
					else
						hum3.JumpHeight = v25
					end
				end)
			end,
			restoreCollide = function()
				local character3 = v5.Character
				if not character3 then
					return
				end
				for k5, v26 in ipairs(character3:GetDescendants()) do
					if v26:IsA("BasePart") and v26.Name ~= "HumanoidRootPart" then
						pcall(function()
							v26.CanCollide = true
						end)
					end
				end
			end
		}
		task.spawn(function()
			while a20 == nil or a20() do
				pcall(function()
					local hum4 = t28.hum()
					if hum4 then
						if a18[v19] then
							if not v24 then
								v24 = hum4.WalkSpeed
							end
							if math.abs(hum4.WalkSpeed - a18[v20]) > 0.5 then
								hum4.WalkSpeed = a18[v20]
							end
						end
						if a18[v21] then
							if hum4.UseJumpPower then
								if not v25 then
									v25 = hum4.JumpPower
								end
								if math.abs(hum4.JumpPower - a18[v22]) > 0.5 then
									hum4.JumpPower = a18[v22]
								end
							else
								if not v25 then
									v25 = hum4.JumpHeight
								end
								local v28 = a18[v22] / 7.35
								if math.abs(hum4.JumpHeight - v28) > 0.2 then
									hum4.JumpHeight = v28
								end
							end
						end
					end
					if a18[v23] then
						local character4 = v5.Character
						if character4 then
							for k6, v27 in ipairs(character4:GetDescendants()) do
								if v27:IsA("BasePart") and v27.CanCollide and v27.Name ~= "HumanoidRootPart" then
									v27.CanCollide = false
								end
							end
						end
					end
				end)
				task.wait(0.3)
			end
		end)
		return t30
	end
	function t28.infiniteJump(a21, a22)
		return (game:GetService("UserInputService").JumpRequest:Connect(function()
			if not a21() then
				return
			end
			if a22 and not a22() then
				return
			end
			local hum5 = t28.hum()
			if hum5 then
				hum5:ChangeState(Enum.HumanoidStateType.Jumping)
			end
		end))
	end
	function t28.antiAfk(a23, a24)
		task.spawn(function()
			while a24 == nil or a24() do
				task.wait(120)
				if a23() then
					if rawget(_G, "SOLO_NOVIRTUAL") == true then
						pcall(function()
							local hum6 = t28.hum()
							if hum6 then
								hum6.Jump = true
							end
						end)
					else
						pcall(function()
							local VirtualUser = game:GetService("VirtualUser")
							VirtualUser:CaptureController()
							VirtualUser:ClickButton2(Vector2.new())
						end)
					end
				end
			end
		end)
	end
	function t28.rate(a25, a26, a27)
		local t31 = {t = 0, last = {}, per = {}}
		for v29 in pairs(a25) do
			t31.per[v29] = 0
		end
		task.spawn(function()
			while a26 == nil or a26() do
				task.wait(2)
				local clock2 = os.clock()
				if t31.t == 0 then
					t31.t = clock2
					for k7, v30 in pairs(a25) do
						t31.last[k7] = t28.num(v30)
					end
				elseif clock2 - t31.t >= (a27 or 10) then
					local v32 = clock2 - t31.t
					for k8, v31 in pairs(a25) do
						local num = t28.num(v31)
						t31.per[k8] = math.max(0, num - (t31.last[k8] or num)) / v32 * 60
						t31.last[k8] = num
					end
					t31.t = clock2
				end
			end
		end)
		return {
			get = function(a28)
				return t31.per[a28] or 0
			end
		}
	end
	function t28.loop(a29, a30, a31)
		task.spawn(function()
			while a31 == nil or a31() do
				local v33 = {pcall(a30)}
				local v34 = v33[2]
				if not v33[1] and _G.SOLO_DEBUG then
					warn("[solo] loop error: " .. tostring(v34))
				end
				task.wait(a29)
			end
		end)
	end
	function t28.rejoin()
		pcall(function()
			game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId, game.JobId, v5)
		end)
	end
	return t28
end)()
local v35 = (function()
	local Players3 = game:GetService("Players")
	local UserInputService = game:GetService("UserInputService")
	local TweenService = game:GetService("TweenService")
	local RunService3 = game:GetService("RunService")
	local Workspace2 = game:GetService("Workspace")
	local GuiService = game:GetService("GuiService")
	local v36 = Players3.LocalPlayer or Players3:GetPropertyChangedSignal("LocalPlayer"):Wait() or Players3.LocalPlayer
	local v37, v38, v39, v40 = Enum.EasingStyle.Quint, Enum.EasingStyle.Back, Enum.EasingStyle.Exponential, Enum.EasingStyle.Linear
	local v41, v42, v43 = Enum.EasingDirection.Out, Enum.EasingDirection.In, Enum.EasingDirection.InOut
	local v44, v45, v46 = 780, 520, 212
	local v47 = 20
	local v48, v49 = Color3.new(1, 1, 1), (Color3.new(0, 0, 0))
	local t35 = {
		soft = "rbxassetid://6014261993",
		blob = "rbxasset://textures/particles/explosion01_implosion_main.dds",
		spark = "rbxasset://textures/particles/sparkles_main.dds"
	}
	local rect = Rect.new(49, 49, 450, 450)
	local t34 = {
		activity = 10709752035,
		["alert-triangle"] = 10709753149,
		["arrow-up-circle"] = 10709768432,
		axe = 10709769508,
		backpack = 10709769841,
		bell = 10709775704,
		bot = 10709782230,
		box = 10709782497,
		check = 10709790644,
		["check-circle"] = 10709790387,
		["chevron-down"] = 10709790948,
		["chevrons-up"] = 10709797622,
		coins = 10709811110,
		crosshair = 10709818534,
		crown = 10709818626,
		dices = 10723343321,
		egg = 10723345518,
		eye = 10723346959,
		flame = 10723376114,
		["gamepad-2"] = 10723395215,
		gauge = 10723395708,
		gem = 10723396000,
		gift = 10723396402,
		hammer = 10723405360,
		home = 10723407389,
		info = 10723415903,
		joystick = 10723416527,
		layers = 10723424505,
		lightbulb = 10723425852,
		["map-pin"] = 10734886004,
		medal = 10734887072,
		minus = 10734896206,
		mountain = 10734897956,
		["mouse-pointer-click"] = 10734898355,
		move = 10734900011,
		navigation = 10734906744,
		package = 10734909540,
		["party-popper"] = 10734918735,
		["person-standing"] = 10734920149,
		play = 10734923549,
		plus = 10734924532,
		power = 10734930466,
		puzzle = 10734930886,
		["refresh-cw"] = 10734933222,
		rocket = 10734934585,
		scroll = 10734943448,
		settings = 10734950309,
		shield = 10734951847,
		["shopping-cart"] = 10734952479,
		skull = 10734962068,
		sliders = 10734963400,
		sprout = 10734965572,
		star = 10734966248,
		sword = 10734975486,
		swords = 10734975692,
		target = 10734977012,
		["trending-up"] = 10747363465,
		trophy = 10747363809,
		utensils = 10747373821,
		wand = 10747376565,
		wind = 10747382750,
		x = 10747384394
	}
	local t33 = {
		farm = "sprout",
		main = "home",
		home = "home",
		play = "play",
		games = "gamepad-2",
		game = "gamepad-2",
		upgrades = "chevrons-up",
		upgrade = "chevrons-up",
		progress = "trending-up",
		rebirth = "refresh-cw",
		movement = "wind",
		move = "wind",
		player = "person-standing",
		teleport = "map-pin",
		teleports = "map-pin",
		misc = "sliders",
		settings = "settings",
		extras = "layers",
		other = "layers",
		rewards = "gift",
		free = "gift",
		codes = "gift",
		combat = "swords",
		fight = "swords",
		mog = "flame",
		esp = "eye",
		visuals = "eye",
		aim = "crosshair",
		loot = "package",
		shop = "shopping-cart",
		train = "activity",
		stats = "activity",
		quests = "scroll",
		wins = "trophy",
		gather = "axe",
		mining = "hammer",
		craft = "hammer",
		boss = "skull",
		pets = "egg",
		eggs = "egg",
		auto = "bot",
		cook = "utensils",
		gems = "gem",
		coins = "coins",
		trade = "refresh-cw"
	}
	local function fn95(a32, a33, a34, a35, a36, a37)
		local v50 = TweenService:Create(a32, TweenInfo.new(a33, a35 or v37, a36 or v41, 0, false, a37 or 0), a34)
		v50:Play()
		return v50
	end
	local function fn96(a38, a39, a40, a41, a42)
		local v51 = TweenService:Create(a38, TweenInfo.new(a39, a41 or Enum.EasingStyle.Sine, v43, -1, a42 or false), a40)
		v51:Play()
		return v51
	end
	local v52 = pcall(function()
		Instance.new("CanvasGroup"):Destroy()
	end)
	local v53 = rawget(_G, "SOLO_NOASSETS") == true
	local function fn94(a43, a44)
		local v54 = {pcall(function()
			return Font.new(a43, a44)
		end)}
		local v55, v56 = v54[2], v54[1]
		if v56 and v55 then
			return v55
		end
		return Font.fromEnum(Enum.Font.GothamBold)
	end
	local t36 = nil
	local fontWeight = Enum.FontWeight
	if v53 then
		local v57 = "rbxasset://fonts/families/BuilderSans.json"
		t36 = {
			medium = fn94(v57, fontWeight.Medium),
			semibold = fn94(v57, fontWeight.SemiBold),
			bold = fn94(v57, fontWeight.Bold),
			extrabold = fn94(v57, fontWeight.ExtraBold),
			heavy = fn94(v57, fontWeight.Heavy)
		}
		t36.logo, t36.logoCap = t36.heavy, t36.semibold
	else
		local v58, v59 = "rbxasset://fonts/families/Ubuntu.json", "rbxasset://fonts/families/Montserrat.json"
		local v60, v61 = fn94(v58, fontWeight.Medium), (fn94(v58, fontWeight.Bold))
		t36 = {
			medium = v60,
			semibold = v60,
			bold = v61,
			extrabold = v61,
			heavy = v61,
			logo = fn94(v59, fontWeight.Heavy),
			logoCap = fn94(v59, fontWeight.SemiBold)
		}
	end
	local t32 = {S = 0.54, O = 0.7, L = 0.51}
	return {
		new = function(a45)
			a45 = a45 or {}
			local v62 = a45.settings or {}
			local t46 = {settings = v62, alive = true, conns = {}, setters = {}, dirty = false}
			local v63 = a45.accent or Color3.fromRGB(255, 164, 64)
			local v64 = {Color3.toHSV(v63)}
			local v65, v66, v67 = v64[1], v64[2], v64[3]
			local function fn99(a46, a47)
				return Color3.fromHSV(v65, a46, a47)
			end
			local v68 = fn99(0.26, 0.082)
			local fromRGB = Color3.fromRGB(248, 248, 250)
			local t45 = {
				base = fn99(0.34, 0.048),
				sheet = v68,
				card = fn99(0.24, 0.118),
				raise = fn99(0.22, 0.17),
				line = fn99(0.2, 0.225),
				txt = fromRGB,
				txt2 = fromRGB:Lerp(v68, 0.27),
				txt3 = fromRGB:Lerp(v68, 0.46),
				acc = v63,
				accTxt = Color3.fromHSV(v65, math.min(v66, 0.58), 1),
				acc2 = Color3.fromHSV((v65 + 0.085) % 1, math.min(1, v66 * 0.95), v67),
				acc3 = Color3.fromHSV((v65 - 0.075) % 1, math.min(1, v66 * 0.85), v67),
				accH = a45.accentHover,
				accInk = a45.accentInk,
				bad = Color3.fromRGB(255, 99, 99),
				good = Color3.fromRGB(92, 220, 150)
			}
			t45.bg, t45.bg2, t45.bg3, t45.bg4 = t45.base, t45.sheet, t45.card, t45.raise
			if not t45.accH then
				t45.accH = Color3.fromHSV(v65, math.max(0, v66 - 0.22), math.min(1, v67 + 0.12))
			end
			if not t45.accInk then
				t45.accInk = Color3.fromHSV(v65, math.min(1, v66 * 0.9), 0.1)
			end
			t46.colors = t45
			local function fn100(a48)
				return string.format("#%02X%02X%02X", math.floor(a48.R * 255 + 0.5), math.floor(a48.G * 255 + 0.5), math.floor(a48.B * 255 + 0.5))
			end
			local function fn101(a49, a50)
				local conn5 = a49:Connect(a50)
				t46.conns[#t46.conns + 1] = conn5
				return conn5
			end
			local function fn102(a51, a52)
				task.spawn(function()
					while t46.alive do
						pcall(a52)
						task.wait(a51)
					end
				end)
			end
			local function fn103(a53, a54)
				task.delay(a53, function()
					if t46.alive then
						a54()
					end
				end)
			end
			local function fn104(a55, a56)
				local uICorner = Instance.new("UICorner")
				uICorner.CornerRadius = UDim.new(0, a56 or 8)
				uICorner.Parent = a55
				return uICorner
			end
			local function fn105(a57)
				local uICorner2 = Instance.new("UICorner")
				uICorner2.CornerRadius = UDim.new(1, 0)
				uICorner2.Parent = a57
				return uICorner2
			end
			local function fn106(a58, a59, a60, a61)
				local uIStroke = Instance.new("UIStroke")
				uIStroke.Color = a59 or t45.line
				uIStroke.Thickness = a60 or 1
				uIStroke.Transparency = a61 or 0
				uIStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				uIStroke.Parent = a58
				return uIStroke
			end
			local function fn107(a62, a63, a64)
				local frame = Instance.new("Frame")
				frame.BackgroundColor3 = a63 or v48
				frame.BackgroundTransparency = a64 or 0
				frame.BorderSizePixel = 0
				frame.Parent = a62
				return frame
			end
			local function fn108(a65)
				local frame2 = Instance.new("Frame")
				frame2.BackgroundTransparency = 1
				frame2.BorderSizePixel = 0
				frame2.Parent = a65
				return frame2
			end
			local function fn109(a66, a67, a68, a69, a70)
				local textLabel2 = Instance.new("TextLabel")
				textLabel2.BackgroundTransparency = 1
				textLabel2.FontFace = t36[a70 or "medium"]
				textLabel2.TextSize = a68 or 13
				textLabel2.TextColor3 = a69 or t45.txt
				textLabel2.Text = a67
				textLabel2.TextXAlignment = Enum.TextXAlignment.Left
				textLabel2.Parent = a66
				return textLabel2
			end
			local function fn110(a71, a72, a73, a74)
				local imageLabel = Instance.new("ImageLabel")
				imageLabel.BackgroundTransparency = 1
				imageLabel.BorderSizePixel = 0
				imageLabel.Image = v53 and "" or a72
				imageLabel.ImageColor3 = a73 or v48
				imageLabel.ImageTransparency = a74 or 0
				imageLabel.Parent = a71
				return imageLabel
			end
			local function fn111(a75, a76, a77, a78)
				local v69 = fn110(a75, "rbxassetid://" .. tostring(t34[a76] or t34.layers), a78)
				v69.Size = UDim2.fromOffset(a77, a77)
				return v69
			end
			local function fn112(a79, a80, a81, a82, a83)
				local v70 = fn110(a79, t35.soft, a80, a81)
				v70.ScaleType = Enum.ScaleType.Slice
				v70.SliceCenter = rect
				v70.SliceScale = a83 or 1
				v70.Size = UDim2.new(1, a82 * 2, 1, a82 * 2)
				v70.Position = UDim2.fromOffset(-a82, -a82)
				return v70
			end
			local function fn113(a84, a85, a86, a87, a88, a89)
				local v71 = fn110(a84, t35.blob, a85, a86)
				v71.AnchorPoint = Vector2.new(0.5, 0.5)
				v71.Size = UDim2.fromOffset(a87, a87)
				v71.Position = UDim2.fromOffset(a88, a89)
				return v71
			end
			local function fn114(a90)
				local uIGradient7 = Instance.new("UIGradient")
				uIGradient7.Rotation = 90
				uIGradient7.Color = ColorSequence.new(v48, Color3.fromRGB(205, 205, 212))
				uIGradient7.Parent = a90
				return uIGradient7
			end
			local function fn115(a91, a92, a93, a94, a95, a96, a97, a98)
				local v72 = fn108(a91)
				v72.AnchorPoint = Vector2.new(0.5, 0.5)
				v72.Position = UDim2.fromOffset(a92, a93)
				v72.Size = UDim2.fromOffset(a94, a94)
				v72.ZIndex = a98 or 0
				fn105(v72)
				local v73 = fn106(v72, t45.accTxt, a97 or 2, 0.15)
				fn95(v72, a96, {Size = UDim2.fromOffset(a95, a95)}, v37, v41)
				fn95(v73, a96, {Transparency = 1}, Enum.EasingStyle.Quad, v41)
				task.delay(a96 + 0.1, function()
					pcall(function()
						v72:Destroy()
					end)
				end)
			end
			local function fn116(a99, a100, a101)
				local v74, v75, v76 = a99.AbsoluteSize.X, a99.TextBounds.X, a99.TextSize
				if v74 <= 0 or v75 <= 0 then
					return
				end
				local v77 = v75 * a100 / v76
				local v78 = v77 > v74 and math.max(a101, math.floor(a100 * v74 / v77 * 2) / 2) or a100
				if v78 ~= v76 then
					a99.TextSize = v78
				end
			end
			local function fn117(a102)
				local v79 = tostring(a102 or "")
				if v79 ~= "" and v79 == string.upper(v79) and v79 ~= string.lower(v79) then
					return string.upper(v79:sub(1, 1)) .. string.lower(v79:sub(2))
				end
				return v79
			end
			local function fn118(a103, a104, a105)
				local v80 = fn108(a103)
				v80.Size = UDim2.fromOffset(a104, a104)
				local v81 = fn113(v80, t45.acc, a105 or 0.35, a104 * 3, a104 / 2, a104 / 2)
				local v82 = fn108(v80)
				v82.Size = UDim2.fromScale(1, 1)
				fn105(v82)
				local v83 = fn106(v82, v48, math.max(2, a104 * 0.085), 0)
				local uIGradient8 = Instance.new("UIGradient")
				uIGradient8.Color = ColorSequence.new(t45.accTxt, t45.acc2)
				uIGradient8.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0),
					NumberSequenceKeypoint.new(0.6, 0.15),
					NumberSequenceKeypoint.new(1, 0.9)
				})
				uIGradient8.Parent = v83
				fn96(uIGradient8, 4, {Rotation = 360}, v40)
				local v84 = fn107(v80, v48, 0)
				local floor2 = math.floor(a104 * 0.32 + 0.5)
				v84.Size = UDim2.fromOffset(floor2, floor2)
				v84.AnchorPoint = Vector2.new(0.5, 0.5)
				v84.Position = UDim2.fromScale(0.5, 0.5)
				fn105(v84)
				local v85 = fn108(v80)
				v85.Size = UDim2.fromScale(1, 1)
				local v86 = fn107(v85, v48, 0)
				local max2 = math.max(3, math.floor(a104 * 0.15 + 0.5))
				v86.Size = UDim2.fromOffset(max2, max2)
				v86.AnchorPoint = Vector2.new(0.5, 0.5)
				v86.Position = UDim2.new(0.5, 0, 0, -1)
				fn105(v86)
				fn96(v85, 7, {Rotation = 360}, v40)
				return v80, {glow = v81, ring = v82, stroke = v83, core = v84, sat = v86}
			end
			local function fn119(a106, a107, a108, a109)
				local v88 = fn108(a106)
				local v89, v90 = 0, {}
				for v87 in string.gmatch("SOLO", ".") do
					local ceil = math.ceil(t32[v87] * a107)
					local v91 = fn109(v88, v87, a107, a109 or t45.txt, "logo")
					v91.Size = UDim2.fromOffset(ceil + 4, math.ceil(a107 * 1.25))
					v91.Position = UDim2.fromOffset(v89 - 2, 0)
					v91.TextXAlignment = Enum.TextXAlignment.Center
					v90[#v90 + 1] = v91
					v89 = v89 + ceil + a108
				end
				v88.Size = UDim2.fromOffset(v89 - a108, math.ceil(a107 * 1.25))
				return v88, v90
			end
			local CoreGui2 = nil
			pcall(function()
				if gethui then
					CoreGui2 = gethui()
				end
			end)
			if typeof(CoreGui2) ~= "Instance" then
				CoreGui2 = game:GetService("CoreGui")
			end
			if not pcall(function()
				local screenGui2 = Instance.new("ScreenGui")
				screenGui2.Parent = CoreGui2
				screenGui2:Destroy()
			end) then
				CoreGui2 = v36:WaitForChild("PlayerGui")
			end
			local screenGui = Instance.new("ScreenGui")
			screenGui.Name = "SOLO_" .. math.random(1000, 9999)
			screenGui.ResetOnSpawn = false
			screenGui.IgnoreGuiInset = true
			screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
			screenGui.DisplayOrder = 999999
			pcall(function()
				if syn and syn.protect_gui then
					syn.protect_gui(screenGui)
				end
			end)
			screenGui.Parent = CoreGui2
			t46.gui = screenGui
			local t44 = {
				scale = 1,
				viewport = function()
					local absoluteSize = screenGui.AbsoluteSize
					if absoluteSize.X > 0 and absoluteSize.Y > 0 then
						return absoluteSize
					end
					local currentCamera = Workspace2.CurrentCamera
					return currentCamera and currentCamera.ViewportSize or Vector2.new(1280, 720)
				end,
				inset = function()
					local v92 = {pcall(function()
						return GuiService:GetGuiInset()
					end)}
					local v93, v94 = v92[2], v92[1]
					return v94 and v93 and v93 or Vector2.new(0, 36)
				end
			}
			function t44.top()
				return t44.inset().Y + 6
			end
			function t44.abs(a110)
				return a110.AbsolutePosition + t44.inset()
			end
			function t44.fit()
				local viewport2 = t44.viewport()
				t44.scale = math.clamp(math.min(tonumber(a45.scale) or math.clamp(viewport2.Y / 1080, 1, 1.2), (math.min((viewport2.X - 24) / v44, (viewport2.Y - t44.top() - 12) / v45))), 0.5, 1.5)
			end
			function t44.clamp(a111, a112, a113, a114)
				local v95, v96 = t44.viewport(), (t44.top())
				return Vector2.new(math.floor(math.clamp(a111, 8, math.max(8, v95.X - a113 * t44.scale - 8)) + 0.5), math.floor(math.clamp(a112, v96, math.max(v96, v95.Y - a114 * t44.scale - 8)) + 0.5))
			end
			t44.fit()
			local t43 = {x = 0, y = 0, w = v44, h = v45}
			local t42 = {x = 0, y = 16, w = v46, h = 60}
			local function fn120(a115)
				local v97 = a115 or v44
				return {x = (v44 - v97) / 2, y = v45 / 2 - 1, w = v97, h = 2}
			end
			local clamp2, v98 = Vector2.new(0, 0), t43
			local viewport = t44.viewport()
			clamp2 = t44.clamp((viewport.X - v44 * t44.scale) / 2, (viewport.Y - v45 * t44.scale) / 2, v44, v45)
			local v99 = fn108(screenGui)
			v99.Size = UDim2.fromOffset(v44, v45)
			v99.Visible = false
			v99.ZIndex = 5
			local uIScale3 = Instance.new("UIScale")
			uIScale3.Scale = t44.scale
			uIScale3.Parent = v99
			local v100, v101 = 0.4, 0.74
			local t41 = {full = {aura = 2.3, shadow = 1.5}, chip = {aura = 0.6, shadow = 0.55}}
			local v102 = fn112(v99, v49, v100, 36, 1.5)
			v102.ZIndex = 0
			local v103 = fn112(v99, t45.acc, v101, 55, 2.3)
			v103.ZIndex = 0
			local v104 = fn112(v99, t45.acc, 0.86, 96, 4)
			v104.ZIndex = 0
			fn96(v104, 3.6, {ImageTransparency = 1}, Enum.EasingStyle.Sine, true)
			local v105 = fn110(v99, t35.blob, t45.accTxt, 1)
			v105.Size = UDim2.new(1, 520, 1, 380)
			v105.Position = UDim2.fromOffset(-260, -190)
			v105.ZIndex = 0
			local function fn121(a116, a117, a118, a119)
				local v108 = t41[a116]
				local v109, v110 = v108.aura * 24, v108.shadow * 24
				local t48 = {
					SliceScale = v108.aura,
					Size = UDim2.new(1, v109 * 2, 1, v109 * 2),
					Position = UDim2.fromOffset(-v109, -v109)
				}
				local t47 = {
					SliceScale = v108.shadow,
					Size = UDim2.new(1, v110 * 2, 1, v110 * 2),
					Position = UDim2.fromOffset(-v110, -v110 + 10)
				}
				if a117 and a117 > 0 then
					fn95(v103, a117, t48, a118, a119)
					fn95(v102, a117, t47, a118, a119)
				else
					for k9, v106 in pairs(t48) do
						v103[k9] = v106
					end
					for k10, v107 in pairs(t47) do
						v102[k10] = v107
					end
				end
			end
			fn121("full", 0)
			local v111 = fn107(v99, t45.base, 0)
			v111.Size = UDim2.fromScale(1, 1)
			v111.ClipsDescendants = true
			v111.ZIndex = 1
			fn104(v111, v47)
			local uIGradient6 = nil
			local v112 = fn106(v111, v48, 1.2, 0)
			uIGradient6 = Instance.new("UIGradient")
			uIGradient6.Rotation = -90
			uIGradient6.Color = ColorSequence.new(v48, t45.accTxt)
			uIGradient6.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.94),
				NumberSequenceKeypoint.new(0.55, 0.86),
				NumberSequenceKeypoint.new(1, 0.3)
			})
			uIGradient6.Parent = v112
			local v113 = v52 and a45.canvas ~= false
			local v114 = v113 and Instance.new("CanvasGroup") or Instance.new("Frame")
			v114.BackgroundTransparency = 1
			v114.BorderSizePixel = 0
			v114.Size = UDim2.fromScale(1, 1)
			v114.ClipsDescendants = true
			v114.ZIndex = 1
			v114.Parent = v111
			fn104(v114, v47)
			local v115 = fn108(v114)
			v115.Size = UDim2.fromOffset(v44, v45)
			local v116 = fn108(v111)
			v116.Size = UDim2.fromOffset(v44, v45)
			v116.ZIndex = 2
			local v117 = fn107(v111, v48, 1)
			v117.Size = UDim2.fromScale(1, 1)
			v117.ZIndex = 9
			local uIGradient5 = Instance.new("UIGradient")
			uIGradient5.Rotation = 90
			uIGradient5.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, t45.acc),
				ColorSequenceKeypoint.new(0.5, v48),
				ColorSequenceKeypoint.new(1, t45.acc)
			})
			uIGradient5.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.92),
				NumberSequenceKeypoint.new(0.38, 0),
				NumberSequenceKeypoint.new(0.62, 0),
				NumberSequenceKeypoint.new(1, 0.92)
			})
			uIGradient5.Parent = v117
			local function fn122()
				return UDim2.fromOffset(clamp2.X + v98.x * t44.scale, clamp2.Y + v98.y * t44.scale)
			end
			local function fn123()
				v99.Position = fn122()
			end
			local function fn124(a120, a121, a122, a123)
				v98 = a120
				local fromOffset2 = UDim2.fromOffset(a120.w, a120.h)
				local fromOffset = UDim2.fromOffset(-a120.x, -a120.y)
				if a121 and a121 > 0 then
					fn95(v99, a121, {Position = fn122(), Size = fromOffset2}, a122, a123)
					fn95(v116, a121, {Position = fromOffset}, a122, a123)
					fn95(v115, a121, {Position = fromOffset}, a122, a123)
				else
					v99.Position = fn122()
					v99.Size = fromOffset2
					v116.Position = fromOffset
					v115.Position = fromOffset
				end
			end
			local function fn125(a124)
				local clamp3 = t44.clamp(clamp2.X + v98.x * t44.scale, clamp2.Y + v98.y * t44.scale, v98.w, v98.h)
				clamp2 = Vector2.new(clamp3.X - v98.x * t44.scale, clamp3.Y - v98.y * t44.scale)
				if a124 and a124 > 0 then
					fn95(v99, a124, {Position = fn122()})
				else
					fn123()
				end
			end
			fn123()
			local v118 = nil
			pcall(function()
				local random = Random.new(11)
				local v120, v121 = 39, 45
				local function fn149(a125, a126, a127, a128)
					local position2 = a125.Position
					fn96(a125, a128, {Position = UDim2.fromOffset(position2.X.Offset + a126, position2.Y.Offset + a127)}, Enum.EasingStyle.Sine, true)
				end
				fn149(fn113(v115, t45.acc, 0.3, 760, 30, 20), 60, 50, 13)
				fn149(fn113(v115, t45.acc2, 0.52, 620, 420, -90), -70, 40, 17)
				fn149(fn113(v115, t45.acc3, 0.62, 520, 740, -30), -50, 30, 21)
				fn149(fn113(v115, t45.acc, 0.74, 460, 40, 560), 40, -40, 19)
				for k11, v119 in ipairs({66, 118, 182, 262, 360}) do
					local v122 = fn108(v115)
					v122.AnchorPoint = Vector2.new(0.5, 0.5)
					v122.Size = UDim2.fromOffset(v119 * 2, v119 * 2)
					v122.Position = UDim2.fromOffset(v120, v121)
					fn105(v122)
					local v123 = fn106(v122, v48, 1, 0)
					local uIGradient10 = Instance.new("UIGradient")
					uIGradient10.Color = ColorSequence.new(v48, t45.accTxt)
					uIGradient10.Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0.52 + k11 * 0.045),
						NumberSequenceKeypoint.new(0.5, 0.93),
						NumberSequenceKeypoint.new(1, 1)
					})
					uIGradient10.Rotation = random:NextInteger(0, 360)
					uIGradient10.Parent = v123
					fn96(uIGradient10, 16 + k11 * 9, {Rotation = uIGradient10.Rotation + (k11 % 2 == 0 and -360 or 360)}, v40)
					if v113 and (k11 == 2 or k11 == 4) then
						local v124 = fn108(v115)
						v124.AnchorPoint = Vector2.new(0.5, 0.5)
						v124.Size = UDim2.fromOffset(v119 * 2, v119 * 2)
						v124.Position = UDim2.fromOffset(v120, v121)
						v124.Rotation = random:NextInteger(90, 200)
						fn113(v124, t45.accTxt, 0.25, 26, v119, 0)
						local v125 = fn107(v124, v48, 0)
						v125.Size = UDim2.fromOffset(4, 4)
						v125.AnchorPoint = Vector2.new(0.5, 0.5)
						v125.Position = UDim2.fromScale(0.5, 0)
						fn105(v125)
						fn96(v124, 30 + k11 * 12, {Rotation = v124.Rotation + 360}, v40)
					end
				end
				for i3 = 1, 34 do
					local v126, v127
					if i3 % 3 == 0 then
						local v128 = random:NextNumber(v46 + 30, v44 - 120)
						v126 = random:NextNumber(18, 76)
						v127 = v128
					else
						local v129 = random:NextNumber(14, v46 - 14)
						v126 = random:NextNumber(14, v45 - 14)
						v127 = v129
					end
					local v130
					if i3 % 5 == 0 then
						local v131 = random:NextInteger(12, 20)
						v130 = fn110(v115, t35.spark, t45.txt, random:NextNumber(0.2, 0.5))
						v130.Size = UDim2.fromOffset(v131, v131)
						fn96(v130, random:NextNumber(2.2, 5), {ImageTransparency = 1, Rotation = 45}, Enum.EasingStyle.Sine, true)
					else
						local v132 = random:NextInteger(1, 2)
						v130 = fn107(v115, t45.txt, random:NextNumber(0.3, 0.75))
						v130.Size = UDim2.fromOffset(v132, v132)
						fn105(v130)
						fn96(v130, random:NextNumber(1.6, 4.4), {BackgroundTransparency = 1}, Enum.EasingStyle.Sine, true)
					end
					v130.AnchorPoint = Vector2.new(0.5, 0.5)
					v130.Position = UDim2.fromOffset(v127, v126)
				end
				v118 = fn113(v115, t45.accTxt, 1, 420, 0, 0)
				local v133 = fn107(v115, t45.base, 0)
				v133.Position = UDim2.fromOffset(0, 84)
				v133.Size = UDim2.fromOffset(v46 + 8, v45 - 84)
				local uIGradient9 = Instance.new("UIGradient")
				uIGradient9.Rotation = 90
				uIGradient9.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.16, 0.34),
					NumberSequenceKeypoint.new(1, 0.16)
				})
				uIGradient9.Parent = v133
			end)
			local v134 = fn108(v116)
			v134.Size = UDim2.fromOffset(v46, v45)
			v134.Active = true
			local t40 = {}
			fn118(v134, 34).Position = UDim2.fromOffset(22, 28)
			fn119(v134, 22, 3).Position = UDim2.fromOffset(70, 22)
			t40.name = fn109(v134, a45.name or "script", 12, t45.txt2, "semibold")
			t40.name.Position = UDim2.fromOffset(70, 51)
			t40.name.Size = UDim2.fromOffset(v46 - 110, 15)
			t40.name.TextTruncate = Enum.TextTruncate.AtEnd
			t40.expand = fn111(v134, "plus", 18, t45.txt2)
			t40.expand.AnchorPoint = Vector2.new(0.5, 0.5)
			t40.expand.Position = UDim2.fromOffset(v46 - 26, t42.y + t42.h / 2)
			t40.expand.ImageTransparency = 1
			local v135 = a45.footer and 112 or 62
			local v136 = v45 - 12 - v135
			local v137 = 104
			local v138 = v136 - v137 - 10
			local v139, v140 = 40, 44
			local scrollingFrame = Instance.new("ScrollingFrame")
			scrollingFrame.BackgroundTransparency = 1
			scrollingFrame.BorderSizePixel = 0
			scrollingFrame.Position = UDim2.fromOffset(12, v137)
			scrollingFrame.Size = UDim2.fromOffset(v46 - 24, v138)
			scrollingFrame.ScrollBarThickness = 0
			scrollingFrame.ScrollingDirection = Enum.ScrollingDirection.Y
			scrollingFrame.CanvasSize = UDim2.new()
			scrollingFrame.Parent = v134
			local v141 = fn107(scrollingFrame, t45.acc, 0.84)
			v141.Size = UDim2.new(1, 0, 0, v139)
			v141.Visible = false
			v141.ZIndex = 1
			fn104(v141, 11)
			fn106(v141, t45.accTxt, 1, 0.62)
			local v142 = fn107(v141, t45.accTxt, 0)
			v142.Size = UDim2.fromOffset(3, 16)
			v142.AnchorPoint = Vector2.new(0, 0.5)
			v142.Position = UDim2.new(0, 0, 0.5, 0)
			fn104(v142, 2)
			local t39 = {}
			local v143 = fn107(v134, t45.sheet, 0)
			v143.Size = UDim2.fromOffset(v46 - 24, v135)
			v143.Position = UDim2.fromOffset(12, v136)
			v143.ClipsDescendants = true
			fn104(v143, 14)
			fn106(v143, t45.line, 1, 0.25)
			t39.card = v143
			local v144 = fn108(v143)
			v144.Size = UDim2.fromOffset(36, 36)
			v144.Position = UDim2.fromOffset(13, 13)
			fn105(v144)
			t39.ring = fn106(v144, v48, 2, 0.72)
			local uIGradient4 = Instance.new("UIGradient")
			uIGradient4.Color = ColorSequence.new(t45.accTxt, t45.acc2)
			uIGradient4.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.65, 0.3),
				NumberSequenceKeypoint.new(1, 1)
			})
			uIGradient4.Parent = t39.ring
			fn96(uIGradient4, 2.2, {Rotation = 360}, v40)
			local v145 = fn110(v144, "", v48, 0)
			v145.Size = UDim2.new(1, -6, 1, -6)
			v145.Position = UDim2.fromOffset(3, 3)
			v145.BackgroundColor3 = t45.raise
			v145.BackgroundTransparency = 0
			fn105(v145)
			if a45.profile ~= false and not v53 then
				pcall(function()
					v145.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", v36.UserId)
				end)
			end
			local v146 = fn109(v143, a45.profile ~= false and v36.DisplayName or a45.name or "SOLO", 13, t45.txt, "bold")
			v146.Position = UDim2.fromOffset(60, 13)
			v146.Size = UDim2.new(1, -72, 0, 17)
			v146.TextTruncate = Enum.TextTruncate.AtEnd
			t39.status = fn109(v143, "", 11.5, t45.txt2, "medium")
			t39.status.Position = UDim2.fromOffset(60, 32)
			t39.status.Size = UDim2.new(1, -72, 0, 15)
			t39.status.TextTruncate = Enum.TextTruncate.AtEnd
			if a45.footer then
				local v147 = fn107(v143, t45.line, 0.35)
				v147.Size = UDim2.new(1, -26, 0, 1)
				v147.Position = UDim2.fromOffset(13, 61)
				t39.top = fn109(v143, "", 15, t45.txt, "extrabold")
				t39.top.Position = UDim2.fromOffset(14, 70)
				t39.top.Size = UDim2.new(1, -28, 0, 19)
				t39.bottom = fn109(v143, "", 12, t45.accTxt, "semibold")
				t39.bottom.Position = UDim2.fromOffset(14, 90)
				t39.bottom.Size = UDim2.new(1, -70, 0, 15)
				t39.bottom.TextTruncate = Enum.TextTruncate.AtEnd
				local v148 = fn109(v143, a45.version or "", 10.5, t45.txt3, "semibold")
				v148.Position = UDim2.new(1, -60, 0, 91)
				v148.Size = UDim2.fromOffset(47, 14)
				v148.TextXAlignment = Enum.TextXAlignment.Right
			end
			local v149 = fn107(v116, t45.sheet, 0)
			v149.Position = UDim2.fromOffset(v46, 8)
			v149.Size = UDim2.fromOffset(v44 - v46 - 8, v45 - 16)
			fn104(v149, 16)
			fn106(v149, t45.line, 1, 0.3)
			local v150 = 88
			local uIGradient3 = Instance.new("UIGradient")
			uIGradient3.Rotation = 90
			local v151 = v150 / (v45 - 16)
			uIGradient3.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.5),
				NumberSequenceKeypoint.new(v151 - 0.02, 0.06),
				NumberSequenceKeypoint.new(v151, 0),
				NumberSequenceKeypoint.new(1, 0)
			})
			uIGradient3.Parent = v149
			local v152 = fn107(v149, t45.sheet, 0)
			v152.Position = UDim2.fromOffset(1, v150)
			v152.Size = UDim2.new(1, -2, 0, 14)
			v152.ZIndex = 6
			local uIGradient2 = Instance.new("UIGradient")
			uIGradient2.Rotation = 90
			uIGradient2.Transparency = NumberSequence.new(0, 1)
			uIGradient2.Parent = v152
			local v153 = fn107(v149, t45.sheet, 0)
			v153.AnchorPoint = Vector2.new(0, 1)
			v153.Position = UDim2.new(0, 1, 1, -9)
			v153.Size = UDim2.new(1, -2, 0, 24)
			v153.ZIndex = 6
			local uIGradient = Instance.new("UIGradient")
			uIGradient.Rotation = 90
			uIGradient.Transparency = NumberSequence.new(1, 0)
			uIGradient.Parent = v153
			local v154, v155, v156 = false, false, false
			local fn139, fn142 = nil, nil
			local t38 = {}
			local v157 = fn108(v149)
			v157.Size = UDim2.new(1, 0, 0, v150)
			v157.Active = true
			t38.title = fn109(v157, "", 24, t45.txt, "extrabold")
			t38.title.Position = UDim2.fromOffset(26, 21)
			t38.title.Size = UDim2.new(1, -130, 0, 30)
			t38.sub = fn109(v157, "", 12.5, t45.txt2, "medium")
			t38.sub.Position = UDim2.fromOffset(26, 53)
			t38.sub.Size = UDim2.new(1, -130, 0, 16)
			t38.sub.TextTruncate = Enum.TextTruncate.AtEnd
			local function fn98(a129, a130, a131)
				local textButton2 = Instance.new("TextButton")
				textButton2.Size = UDim2.fromOffset(30, 30)
				textButton2.Position = UDim2.new(1, a129, 0, 21)
				textButton2.BackgroundColor3 = t45.raise
				textButton2.BackgroundTransparency = 1
				textButton2.BorderSizePixel = 0
				textButton2.Text = ""
				textButton2.AutoButtonColor = false
				textButton2.Parent = v157
				fn105(textButton2)
				local v158 = fn111(textButton2, a130, 16, t45.txt2)
				v158.AnchorPoint = Vector2.new(0.5, 0.5)
				v158.Position = UDim2.fromScale(0.5, 0.5)
				textButton2.MouseEnter:Connect(function()
					fn95(textButton2, 0.16, {BackgroundTransparency = 0})
					fn95(v158, 0.16, {ImageColor3 = a131 or t45.txt, Rotation = a131 and 90 or 0})
				end)
				textButton2.MouseLeave:Connect(function()
					fn95(textButton2, 0.22, {BackgroundTransparency = 1})
					fn95(v158, 0.22, {ImageColor3 = t45.txt2, Rotation = 0})
				end)
				return textButton2
			end
			t38.hide = fn98(-88, "minus")
			t38.close = fn98(-52, "x", t45.bad)
			local t37 = {on = false, moved = false}
			local function fn97(a132)
				if v156 then
					return
				end
				if a132.UserInputType == Enum.UserInputType.MouseButton1 or a132.UserInputType == Enum.UserInputType.Touch then
					t37.on = true
					t37.moved = false
					t37.start = a132.Position
					t37.home = clamp2
				end
			end
			v157.InputBegan:Connect(fn97)
			v134.InputBegan:Connect(fn97)
			fn101(UserInputService.InputChanged, function(a133)
				if t37.on and (a133.UserInputType == Enum.UserInputType.MouseMovement or a133.UserInputType == Enum.UserInputType.Touch) then
					local v159 = a133.Position - t37.start
					if math.abs(v159.X) + math.abs(v159.Y) > 5 then
						t37.moved = true
					end
					if t37.moved then
						clamp2 = t37.home + Vector2.new(v159.X, v159.Y)
						fn123()
					end
				end
			end)
			fn101(UserInputService.InputEnded, function(a134)
				if t37.on and (a134.UserInputType == Enum.UserInputType.MouseButton1 or a134.UserInputType == Enum.UserInputType.Touch) then
					t37.on = false
					if t37.moved then
						fn125(0.25)
					elseif v154 then
						fn139(false)
					end
				end
			end)
			local v160, v161 = 20, v150
			local v162, v163, v164, v165, v166, v167 = {}, {}, {}, {}, {}, {}
			local v168 = nil
			local function fn126()
				local scrollingFrame2 = Instance.new("ScrollingFrame")
				scrollingFrame2.Position = UDim2.fromOffset(v160, v161)
				scrollingFrame2.Size = UDim2.new(1, -(v160 + 8), 1, -(v161 + 10))
				scrollingFrame2.BackgroundTransparency = 1
				scrollingFrame2.BorderSizePixel = 0
				scrollingFrame2.ScrollBarThickness = 3
				scrollingFrame2.ScrollBarImageColor3 = t45.accTxt
				scrollingFrame2.ScrollBarImageTransparency = 0.35
				scrollingFrame2.CanvasSize = UDim2.new()
				scrollingFrame2.Visible = false
				scrollingFrame2.Parent = v149
				local uIListLayout3 = Instance.new("UIListLayout")
				uIListLayout3.Padding = UDim.new(0, 18)
				uIListLayout3.SortOrder = Enum.SortOrder.LayoutOrder
				uIListLayout3.Parent = scrollingFrame2
				local uIPadding2 = Instance.new("UIPadding")
				uIPadding2.PaddingRight = UDim.new(0, 14)
				uIPadding2.PaddingBottom = UDim.new(0, 14)
				uIPadding2.PaddingTop = UDim.new(0, 4)
				uIPadding2.PaddingLeft = UDim.new(0, 1)
				uIPadding2.Parent = scrollingFrame2
				uIListLayout3:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
					scrollingFrame2.CanvasSize = UDim2.fromOffset(0, uIListLayout3.AbsoluteContentSize.Y / t44.scale + 18)
				end)
				return scrollingFrame2
			end
			local function fn127(a135)
				local v169 = v163[a135]
				local v170 = fn108(a135)
				v170.Size = UDim2.new(1, 0, 0, 0)
				v170.AutomaticSize = Enum.AutomaticSize.Y
				v170.LayoutOrder = #v169 + 1
				local v171 = fn108(v170)
				v171.Size = UDim2.new(1, 0, 0, 0)
				v171.AutomaticSize = Enum.AutomaticSize.Y
				local v172 = fn107(v170, t45.sheet, 1)
				v172.Position = UDim2.fromOffset(-3, -3)
				v172.ZIndex = 20
				v172.Visible = false
				local function fn150()
					local absoluteSize2 = v171.AbsoluteSize
					v172.Size = UDim2.fromOffset(absoluteSize2.X / t44.scale + 6, absoluteSize2.Y / t44.scale + 5)
				end
				v171:GetPropertyChangedSignal("AbsoluteSize"):Connect(fn150)
				v169[#v169 + 1] = {veil = v172, fit = fn150}
				return v171
			end
			local function fn128(a136, a137)
				a136.Position = UDim2.fromOffset(v160, v161 + 16)
				fn95(a136, 0.5, {Position = UDim2.fromOffset(v160, v161)})
				for k12, v173 in ipairs(v163[a136] or {}) do
					v173.fit()
					v173.veil.Visible = true
					v173.veil.BackgroundTransparency = 0
					fn95(v173.veil, 0.38, {BackgroundTransparency = 1}, v37, v41, (a137 and 0.035 or 0.06) * (k12 - 1)).Completed:Connect(function(a138)
						if a138 == Enum.PlaybackState.Completed then
							v173.veil.Visible = false
						end
					end)
				end
			end
			local function fn129(a139)
				a139.Position = UDim2.fromOffset(v160, v161 + 8)
				fn95(a139, 0.26, {Position = UDim2.fromOffset(v160, v161)})
				for k13, v174 in ipairs(v163[a139] or {}) do
					v174.fit()
					v174.veil.Visible = true
					v174.veil.BackgroundTransparency = 0
					fn95(v174.veil, 0.2, {BackgroundTransparency = 1}, Enum.EasingStyle.Quad, v41).Completed:Connect(function(a140)
						if a140 == Enum.PlaybackState.Completed then
							v174.veil.Visible = false
						end
					end)
				end
			end
			local function fn130(a141)
				return (a141 - 1) * v140
			end
			local function fn131()
				local v176 = #v167
				v140 = v176 > 6 and math.max(36, math.floor(v138 / v176)) or 44
				v139 = v140 - 4
				for k14, v175 in ipairs(v167) do
					v175.btn.Position = UDim2.fromOffset(0, fn130(k14))
					v175.btn.Size = UDim2.new(1, 0, 0, v139)
				end
				v141.Size = UDim2.new(1, 0, 0, v139)
				scrollingFrame.CanvasSize = UDim2.fromOffset(0, v176 * v140)
			end
			local function fn132(a142)
				if v168 == a142 then
					return
				end
				local v179 = v168 and v166[v168]
				v168 = a142
				local v180 = v166[a142]
				t38.title.Text = a142
				t38.sub.Text = v180 and v180.sub or ""
				t38.title.TextTransparency = 1
				t38.title.Position = UDim2.fromOffset(26, 25)
				fn95(t38.title, 0.26, {TextTransparency = 0, Position = UDim2.fromOffset(26, 21)})
				t38.sub.TextTransparency = 1
				fn95(t38.sub, 0.22, {TextTransparency = 0}, Enum.EasingStyle.Quad, v41)
				for k15, v177 in pairs(v162) do
					v177.Visible = k15 == a142
				end
				for k16, v178 in pairs(v166) do
					local v181 = k16 == a142
					fn95(v178.lbl, 0.15, {TextColor3 = v181 and t45.txt or t45.txt2})
					fn95(v178.ico, 0.15, {ImageColor3 = v181 and t45.accTxt or t45.txt3})
				end
				if v180 then
					local v182 = fn130(v180.index)
					if not v179 or not v141.Visible or not v155 then
						v141.Visible = true
						v141.Position = UDim2.fromOffset(0, v182)
					else
						fn95(v141, 0.2, {Position = UDim2.fromOffset(0, v182), Size = UDim2.new(1, 0, 0, v139)})
					end
				end
				if v162[a142] and v155 then
					fn129(v162[a142])
				end
			end
			local function fn133(a143, a144)
				local v183 = fn127(a143)
				local uIListLayout5 = Instance.new("UIListLayout")
				uIListLayout5.Padding = UDim.new(0, 9)
				uIListLayout5.SortOrder = Enum.SortOrder.LayoutOrder
				uIListLayout5.Parent = v183
				if a144 then
					local v184 = fn108(v183)
					v184.Size = UDim2.new(1, 0, 0, 17)
					v184.LayoutOrder = 1
					local v185 = fn109(v184, fn117(a144), 13, t45.txt2, "bold")
					v185.Position = UDim2.fromOffset(4, 0)
					v185.Size = UDim2.new(1, -8, 1, 0)
				end
				local v186 = fn107(v183, t45.card, 0)
				v186.AutomaticSize = Enum.AutomaticSize.Y
				v186.Size = UDim2.new(1, 0, 0, 0)
				v186.LayoutOrder = 2
				fn104(v186, 14)
				fn106(v186, t45.line, 1, 0.35)
				fn114(v186)
				local uIListLayout4 = Instance.new("UIListLayout")
				uIListLayout4.Padding = UDim.new(0, 0)
				uIListLayout4.SortOrder = Enum.SortOrder.LayoutOrder
				uIListLayout4.Parent = v186
				v164[a143] = v186
				v165[v186] = 0
				return v186
			end
			local function fn134(a145, a146)
				local v187 = v164[a145] or fn133(a145, nil)
				local v188 = v165[v187]
				local v189 = fn108(v187)
				v189.Size = UDim2.new(1, 0, 0, a146 or 52)
				v189.LayoutOrder = v188 + 1
				local v190 = fn107(v189, t45.raise, 1)
				v190.Position = UDim2.fromOffset(4, 3)
				v190.Size = UDim2.new(1, -8, 1, -6)
				fn104(v190, 10)
				if v188 > 0 then
					local v191 = fn107(v189, t45.line, 0.45)
					v191.Size = UDim2.new(1, -28, 0, 1)
					v191.Position = UDim2.fromOffset(14, 0)
				end
				v165[v187] = v188 + 1
				v189.MouseEnter:Connect(function()
					fn95(v190, 0.16, {BackgroundTransparency = 0.5})
				end)
				v189.MouseLeave:Connect(function()
					fn95(v190, 0.26, {BackgroundTransparency = 1})
				end)
				return v189
			end
			local function fn135(a147, a148)
				t46.dirty = true
				if a45.onChange then
					pcall(a45.onChange, a147, a148)
				end
			end
			function t46.tab(a149, a150, a151, a152)
				local v192 = fn126()
				v162[a150] = v192
				v163[v192] = {}
				local v193 = #v167 + 1
				local textButton3 = Instance.new("TextButton")
				textButton3.BackgroundTransparency = 1
				textButton3.BorderSizePixel = 0
				textButton3.Text = ""
				textButton3.AutoButtonColor = false
				textButton3.ZIndex = 2
				textButton3.Parent = scrollingFrame
				local v194 = fn111(textButton3, type(a151) == "string" and t34[a151] and a151 or t33[string.lower(a150)] or "layers", 18, t45.txt3)
				v194.AnchorPoint = Vector2.new(0.5, 0.5)
				v194.Position = UDim2.new(0, 23, 0.5, 0)
				local v195 = fn109(textButton3, a150, 14, t45.txt2, "semibold")
				v195.Position = UDim2.fromOffset(44, 0)
				v195.Size = UDim2.new(1, -52, 1, 0)
				v195.TextTruncate = Enum.TextTruncate.AtEnd
				textButton3.MouseEnter:Connect(function()
					fn95(v195, 0.18, {Position = UDim2.fromOffset(47, 0)})
					if v168 ~= a150 then
						fn95(v195, 0.18, {TextColor3 = t45.txt})
						fn95(v194, 0.18, {ImageColor3 = t45.txt2})
					end
				end)
				textButton3.MouseLeave:Connect(function()
					fn95(v195, 0.26, {Position = UDim2.fromOffset(44, 0)})
					if v168 ~= a150 then
						fn95(v195, 0.26, {TextColor3 = t45.txt2})
						fn95(v194, 0.26, {ImageColor3 = t45.txt3})
					end
				end)
				textButton3.MouseButton1Click:Connect(function()
					fn132(a150)
				end)
				task.spawn(function()
					pcall(function()
						game:GetService("ContentProvider"):PreloadAsync({v194})
					end)
				end)
				v166[a150] = {btn = textButton3, lbl = v195, ico = v194, index = v193, sub = a152 or ""}
				v167[v193] = v166[a150]
				fn131()
				return v192
			end
			function t46.section(a153, a154, a155)
				fn133(a154, a155)
			end
			function t46.toggle(a156, a157, a158, a159, a160)
				local v196 = a160 or {}
				local v197, v198 = v196.desc, v196.cb
				local v199 = fn134(a157, v197 and 66 or 52)
				local v200 = fn109(v199, a158, 14, t45.txt, "semibold")
				v200.Position = UDim2.fromOffset(18, v197 and 13 or 0)
				v200.Size = UDim2.new(1, -96, 0, v197 and 19 or 52)
				v200.TextTruncate = Enum.TextTruncate.AtEnd
				if v197 then
					local v201 = fn109(v199, v197, 12, t45.txt2, "medium")
					v201.Position = UDim2.fromOffset(18, 35)
					v201.Size = UDim2.new(1, -96, 0, 16)
					v201.TextTruncate = Enum.TextTruncate.AtEnd
				end
				local v202 = fn108(v199)
				v202.Size = UDim2.fromOffset(46, 26)
				v202.Position = UDim2.new(1, -64, 0.5, -13)
				local v203 = fn112(v202, t45.acc, 1, 12, 0.5)
				v203.ZIndex = 1
				local textButton4 = Instance.new("TextButton")
				textButton4.Size = UDim2.fromScale(1, 1)
				textButton4.BackgroundColor3 = t45.raise
				textButton4.Text = ""
				textButton4.AutoButtonColor = false
				textButton4.BorderSizePixel = 0
				textButton4.ZIndex = 2
				textButton4.Parent = v202
				fn105(textButton4)
				local v204 = fn106(textButton4, t45.line, 1, 0)
				local v205 = fn107(textButton4, v48, 0)
				v205.Size = UDim2.fromOffset(20, 20)
				v205.AnchorPoint = Vector2.new(0.5, 0.5)
				v205.Position = UDim2.new(0, 13, 0.5, 0)
				fn105(v205)
				local v206, v207 = 13, 33
				local function fn151(a161)
					local v208 = v62[a159] and true or false
					local uDim2 = UDim2.new(0, v208 and v207 or v206, 0.5, 0)
					local v209 = v208 and v48 or t45.txt3
					local v210 = v208 and t45.acc or t45.raise
					if not a161 then
						textButton4.BackgroundColor3 = v210
						v204.Transparency = v208 and 1 or 0
						v205.Position = uDim2
						v205.BackgroundColor3 = v209
						v203.ImageTransparency = v208 and 0.62 or 1
						return
					end
					fn95(textButton4, 0.26, {BackgroundColor3 = v210})
					fn95(v204, 0.26, {Transparency = v208 and 1 or 0})
					fn95(v203, 0.4, {ImageTransparency = v208 and 0.62 or 1})
					fn95(v205, 0.1, {Size = UDim2.fromOffset(27, 17)})
					fn95(v205, 0.38, {Position = uDim2, BackgroundColor3 = v209}, v38)
					fn103(0.12, function()
						if v205.Parent then
							fn95(v205, 0.32, {Size = UDim2.fromOffset(20, 20)}, v38)
						end
					end)
				end
				fn151(false)
				t46.setters[a159] = function(a162)
					if (v62[a159] and true or false) == (a162 and true or false) then
						return
					end
					v62[a159] = a162 and true or false
					fn135(a159, v62[a159])
					fn151(true)
					if v198 then
						pcall(v198, v62[a159])
					end
				end
				textButton4.MouseButton1Click:Connect(function()
					t46.setters[a159](not v62[a159])
				end)
			end
			function t46.slider(a163, a164, a165, a166, a167, a168, a169, a170)
				local v211 = a170 or {}
				local v212, v213 = v211.suffix, v211.cb
				local v214 = fn134(a164, 74)
				local function fn152(a171)
					return (a169 < 1 and string.format("%.1f", a171) or tostring(math.floor(a171 + 0.5))) .. (v212 or "")
				end
				local v215 = fn109(v214, a165, 14, t45.txt, "semibold")
				v215.Position = UDim2.fromOffset(18, 14)
				v215.Size = UDim2.new(1, -120, 0, 19)
				v215.TextTruncate = Enum.TextTruncate.AtEnd
				local v216 = fn107(v214, t45.raise, 0)
				v216.Size = UDim2.fromOffset(62, 26)
				v216.Position = UDim2.new(1, -80, 0, 11)
				fn104(v216, 8)
				local v217 = fn109(v216, fn152(v62[a166] or a167), 13, t45.accTxt, "bold")
				v217.Size = UDim2.fromScale(1, 1)
				v217.TextXAlignment = Enum.TextXAlignment.Center
				local v218 = fn107(v214, t45.raise, 0)
				v218.Size = UDim2.new(1, -36, 0, 6)
				v218.Position = UDim2.fromOffset(18, 51)
				fn105(v218)
				local v219 = fn107(v218, v48, 0)
				v219.Size = UDim2.fromScale(math.clamp(((v62[a166] or a167) - a167) / (a168 - a167), 0, 1), 1)
				fn105(v219)
				local uIGradient11 = Instance.new("UIGradient")
				uIGradient11.Color = ColorSequence.new(t45.acc2, t45.acc)
				uIGradient11.Parent = v219
				local v220 = fn107(v218, v48, 0)
				v220.Size = UDim2.fromOffset(16, 16)
				v220.AnchorPoint = Vector2.new(0.5, 0.5)
				v220.Position = UDim2.new(v219.Size.X.Scale, 0, 0.5, 0)
				v220.ZIndex = 3
				fn105(v220)
				local v221 = fn106(v220, t45.acc, 0, 0.55)
				local textButton5 = Instance.new("TextButton")
				textButton5.Size = UDim2.new(1, 16, 0, 34)
				textButton5.Position = UDim2.fromOffset(-8, -14)
				textButton5.BackgroundTransparency = 1
				textButton5.Text = ""
				textButton5.ZIndex = 4
				textButton5.Parent = v218
				local v222 = false
				local function fn153(a172, a173)
					local v223 = (a172 - a167) / (a168 - a167)
					if a173 then
						fn95(v219, 0.22, {Size = UDim2.fromScale(v223, 1)})
						fn95(v220, 0.22, {Position = UDim2.new(v223, 0, 0.5, 0)})
					else
						v219.Size = UDim2.fromScale(v223, 1)
						v220.Position = UDim2.new(v223, 0, 0.5, 0)
					end
					v217.Text = fn152(a172)
				end
				local function fn154(a174, a175)
					local clamp4 = math.clamp(math.floor((a167 + math.clamp((a174 - v218.AbsolutePosition.X) / math.max(1, v218.AbsoluteSize.X), 0, 1) * (a168 - a167)) / a169 + 0.5) * a169, a167, a168)
					if clamp4 == v62[a166] then
						return
					end
					v62[a166] = clamp4
					fn135(a166, clamp4)
					fn153(clamp4, a175)
					if v213 then
						pcall(v213, clamp4)
					end
				end
				textButton5.InputBegan:Connect(function(a176)
					if a176.UserInputType == Enum.UserInputType.MouseButton1 or a176.UserInputType == Enum.UserInputType.Touch then
						v222 = true
						fn95(v221, 0.18, {Thickness = 6})
						fn95(v216, 0.18, {BackgroundColor3 = t45.acc})
						fn95(v217, 0.18, {TextColor3 = t45.accInk})
						fn154(a176.Position.X, true)
					end
				end)
				fn101(UserInputService.InputChanged, function(a177)
					if v222 and (a177.UserInputType == Enum.UserInputType.MouseMovement or a177.UserInputType == Enum.UserInputType.Touch) then
						fn154(a177.Position.X)
					end
				end)
				fn101(UserInputService.InputEnded, function(a178)
					if v222 and (a178.UserInputType == Enum.UserInputType.MouseButton1 or a178.UserInputType == Enum.UserInputType.Touch) then
						v222 = false
						fn95(v221, 0.35, {Thickness = 0})
						fn95(v216, 0.3, {BackgroundColor3 = t45.raise})
						fn95(v217, 0.3, {TextColor3 = t45.accTxt})
					end
				end)
				t46.setters[a166] = function(a179)
					local clamp5 = math.clamp(a179, a167, a168)
					v62[a166] = clamp5
					fn135(a166, clamp5)
					fn153(clamp5, true)
				end
			end
			function t46.dropdown(a180, a181, a182, a183, a184, a185, a186)
				local v227 = a186 or {}
				local v228, v229 = v227.cb, v227.cols or 3
				local v230 = 52
				local v231 = fn134(a181, v230)
				v231.ClipsDescendants = true
				local v232 = fn109(v231, a182, 14, t45.txt, "semibold")
				v232.Position = UDim2.fromOffset(18, 0)
				v232.Size = UDim2.new(1, -226, 0, v230)
				v232.TextTruncate = Enum.TextTruncate.AtEnd
				local textButton6 = Instance.new("TextButton")
				textButton6.Size = UDim2.fromOffset(190, 32)
				textButton6.Position = UDim2.new(1, -208, 0, 10)
				textButton6.BackgroundColor3 = t45.raise
				textButton6.BorderSizePixel = 0
				textButton6.AutoButtonColor = false
				textButton6.Text = ""
				textButton6.Parent = v231
				fn104(textButton6, 9)
				local v233 = fn106(textButton6, t45.line, 1, 0)
				local v234 = fn109(textButton6, "", 13, t45.txt, "semibold")
				v234.Position = UDim2.fromOffset(12, 0)
				v234.Size = UDim2.new(1, -40, 1, 0)
				v234.TextTruncate = Enum.TextTruncate.AtEnd
				local v235 = fn111(textButton6, "chevron-down", 16, t45.txt2)
				v235.AnchorPoint = Vector2.new(0.5, 0.5)
				v235.Position = UDim2.new(1, -17, 0.5, 0)
				local v236 = fn108(v231)
				v236.Position = UDim2.fromOffset(14, v230)
				v236.Size = UDim2.new(1, -28, 0, 0)
				local uIGridLayout = Instance.new("UIGridLayout")
				uIGridLayout.CellPadding = UDim2.fromOffset(6, 6)
				uIGridLayout.CellSize = UDim2.new(1 / v229, -(6 * (v229 - 1) / v229) - 1, 0, 32)
				uIGridLayout.SortOrder = Enum.SortOrder.LayoutOrder
				uIGridLayout.Parent = v236
				local function fn155(a187)
					return a185 and a185[a187] or tostring(a187)
				end
				local v237, v238 = {}, {}
				local function fn156(a188)
					local v239, v240 = t45.raise, t45.txt2
					if v62[a183] == a188 then
						v239, v240 = t45.acc, t45.accInk
					end
					return {BackgroundColor3 = v239, TextColor3 = v240}
				end
				local function fn157()
					v234.Text = fn155(v62[a183])
					for k20, v241 in pairs(v237) do
						fn95(v241, 0.2, fn156(k20))
					end
				end
				for k17, v224 in ipairs(a184) do
					local textButton7 = Instance.new("TextButton")
					textButton7.LayoutOrder = k17
					textButton7.BorderSizePixel = 0
					textButton7.AutoButtonColor = false
					textButton7.FontFace = t36.semibold
					textButton7.TextSize = 12.5
					textButton7.Text = fn155(v224)
					textButton7.TextTruncate = Enum.TextTruncate.AtEnd
					textButton7.Parent = v236
					fn104(textButton7, 9)
					for k19, v226 in pairs(fn156(v224)) do
						textButton7[k19] = v226
					end
					v237[v224] = textButton7
					v238[k17] = textButton7
				end
				local v242 = v230 + math.ceil(#a184 / v229) * 38 + 8
				local v243 = false
				local function fn158(a189)
					v243 = a189
					fn95(v231, 0.4, {Size = UDim2.new(1, 0, 0, a189 and v242 or v230)})
					fn95(v235, 0.36, {Rotation = a189 and 180 or 0}, v38)
					fn95(v233, 0.22, {Color = a189 and t45.accTxt or t45.line})
					if a189 then
						for k21, v244 in ipairs(v238) do
							v244.TextTransparency = 1
							v244.BackgroundTransparency = 1
							fn95(v244, 0.3, {TextTransparency = 0, BackgroundTransparency = 0}, v37, v41, 0.03 * k21)
						end
					end
				end
				for k18, v225 in pairs(v237) do
					v225.MouseEnter:Connect(function()
						if v62[a183] ~= k18 then
							fn95(v225, 0.14, {BackgroundColor3 = t45.line, TextColor3 = t45.txt})
						end
					end)
					v225.MouseLeave:Connect(function()
						if v62[a183] ~= k18 then
							fn95(v225, 0.2, fn156(k18))
						end
					end)
					v225.MouseButton1Click:Connect(function()
						v62[a183] = k18
						fn135(a183, k18)
						fn157()
						fn158(false)
						if v228 then
							pcall(v228, k18)
						end
					end)
				end
				textButton6.MouseEnter:Connect(function()
					fn95(textButton6, 0.14, {BackgroundColor3 = t45.line})
				end)
				textButton6.MouseLeave:Connect(function()
					fn95(textButton6, 0.2, {BackgroundColor3 = t45.raise})
				end)
				textButton6.MouseButton1Click:Connect(function()
					fn158(not v243)
				end)
				v234.Text = fn155(v62[a183])
				t46.setters[a183] = function(a190)
					v62[a183] = a190
					fn135(a183, a190)
					fn157()
				end
			end
			function t46.button(a191, a192, a193, a194, a195)
				local v245 = fn108((fn134(a192, 56)))
				v245.Size = UDim2.new(1, -28, 0, 38)
				v245.Position = UDim2.fromOffset(14, 9)
				local v246 = nil
				if a195 then
					v246 = fn112(v245, t45.acc, 0.78, 14, 0.55)
					v246.ZIndex = 1
				end
				local textButton8 = Instance.new("TextButton")
				textButton8.Size = UDim2.fromScale(1, 1)
				textButton8.BackgroundColor3 = a195 and v48 or t45.raise
				textButton8.BorderSizePixel = 0
				textButton8.AutoButtonColor = false
				textButton8.FontFace = t36.bold
				textButton8.TextSize = 13.5
				textButton8.TextColor3 = a195 and t45.accInk or t45.txt
				textButton8.Text = a193
				textButton8.ZIndex = 2
				textButton8.Parent = v245
				fn104(textButton8, 10)
				if a195 then
					local uIGradient13 = Instance.new("UIGradient")
					uIGradient13.Color = ColorSequence.new(t45.accH, t45.acc)
					uIGradient13.Rotation = 90
					uIGradient13.Parent = textButton8
				else
					fn106(textButton8, t45.line, 1, 0)
				end
				local v247 = fn107(textButton8, v48, 0)
				v247.Size = UDim2.fromScale(1, 1)
				v247.ZIndex = 3
				fn104(v247, 10)
				local uIGradient12 = Instance.new("UIGradient")
				uIGradient12.Rotation = 20
				uIGradient12.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.5, a195 and 0.5 or 0.8),
					NumberSequenceKeypoint.new(1, 1)
				})
				uIGradient12.Offset = Vector2.new(-1, 0)
				uIGradient12.Parent = v247
				local uIScale4 = Instance.new("UIScale")
				uIScale4.Parent = v245
				textButton8.MouseEnter:Connect(function()
					fn95(uIScale4, 0.3, {Scale = 1.012}, v38)
					if v246 then
						fn95(v246, 0.2, {ImageTransparency = 0.55})
					else
						fn95(textButton8, 0.16, {BackgroundColor3 = t45.line})
					end
				end)
				textButton8.MouseLeave:Connect(function()
					fn95(uIScale4, 0.3, {Scale = 1})
					if v246 then
						fn95(v246, 0.3, {ImageTransparency = 0.78})
					else
						fn95(textButton8, 0.24, {BackgroundColor3 = t45.raise})
					end
				end)
				textButton8.MouseButton1Down:Connect(function()
					fn95(uIScale4, 0.1, {Scale = 0.975})
				end)
				textButton8.MouseButton1Up:Connect(function()
					fn95(uIScale4, 0.34, {Scale = 1.012}, v38)
				end)
				textButton8.MouseButton1Click:Connect(function()
					uIGradient12.Offset = Vector2.new(-1, 0)
					fn95(uIGradient12, 0.6, {Offset = Vector2.new(1, 0)}, Enum.EasingStyle.Quad)
					if a194 then
						task.spawn(function()
							pcall(a194)
						end)
					end
				end)
				return textButton8
			end
			function t46.info(a196, a197, a198)
				local v248 = fn134(a197, 46)
				local v249 = fn111(v248, "info", 16, t45.accTxt)
				v249.AnchorPoint = Vector2.new(0, 0.5)
				v249.Position = UDim2.new(0, 18, 0.5, 0)
				local v250 = fn109(v248, "", 12.5, t45.txt2, "medium")
				v250.Position = UDim2.fromOffset(44, 0)
				v250.Size = UDim2.new(1, -60, 1, 0)
				v250.TextTruncate = Enum.TextTruncate.AtEnd
				fn102(0.5, function()
					if v248.Parent then
						v250.Text = tostring(a198() or "")
					end
				end)
			end
			function t46.cards(a199, a200, a201)
				local v252 = fn127(a200)
				v252.AutomaticSize = Enum.AutomaticSize.None
				v252.Size = UDim2.new(1, 0, 0, 96)
				local v253, v254 = math.max(1, #a201), 10
				local t49 = {}
				for k22, v251 in ipairs(a201) do
					local v255 = fn107(v252, t45.card, 0)
					v255.Size = UDim2.new(1 / v253, -(v254 * (v253 - 1) / v253), 1, -2)
					v255.Position = UDim2.new((k22 - 1) / v253, (k22 - 1) * v254 / v253, 0, 1)
					fn104(v255, 14)
					v255.ClipsDescendants = true
					local v256 = k22 == 1
					local v257, v258 = v256 and t45.accTxt or t45.line, v256 and 0.5 or 0.35
					if v256 then
						v255.BackgroundColor3 = v48
						local uIGradient14 = Instance.new("UIGradient")
						uIGradient14.Rotation = 62
						uIGradient14.Color = ColorSequence.new(t45.card:Lerp(t45.acc, 0.62), t45.card:Lerp(t45.acc, 0.1))
						uIGradient14.Parent = v255
					else
						fn114(v255)
					end
					local v259 = fn106(v255, v257, 1, v258)
					local v260 = fn109(v255, fn117(v251.title), 12, v256 and t45.txt or t45.txt2, "semibold")
					v260.Position = UDim2.fromOffset(16, 13)
					v260.Size = UDim2.new(1, -32, 0, 15)
					v260.TextTruncate = Enum.TextTruncate.AtEnd
					local v261 = fn109(v255, "—", 23, t45.txt, "extrabold")
					v261.Position = UDim2.fromOffset(16, 31)
					v261.Size = UDim2.new(1, -28, 0, 30)
					local v262 = fn109(v255, "", 12.5, v256 and t45.txt or t45.accTxt, "semibold")
					v262.Position = UDim2.fromOffset(16, 64)
					v262.Size = UDim2.new(1, -28, 0, 18)
					v255.MouseEnter:Connect(function()
						fn95(v259, 0.2, {Color = t45.accTxt, Transparency = 0.2})
					end)
					v255.MouseLeave:Connect(function()
						fn95(v259, 0.3, {Color = v257, Transparency = v258})
					end)
					t49[#t49 + 1] = {def = v251, v = v261, s = v262}
				end
				fn102(0.5, function()
					if not v252.Parent then
						return
					end
					for k23, v263 in ipairs(t49) do
						if v263.def.value then
							v263.v.Text = tostring(v263.def.value() or "—")
						end
						if v263.def.sub then
							v263.s.Text = tostring(v263.def.sub() or "")
						end
						fn116(v263.v, 23, 13)
						fn116(v263.s, 12.5, 9.5)
					end
				end)
			end
			local v264, v265 = a45.intro == false, {}
			local v266 = nil
			local v267 = fn108(screenGui)
			v267.AnchorPoint = Vector2.new(1, 1)
			v267.Position = UDim2.new(1, -20, 1, -20)
			v267.Size = UDim2.fromOffset(340, 460)
			v267.ZIndex = 8
			local uIScale2 = Instance.new("UIScale")
			uIScale2.Scale = math.max(1, t44.scale)
			uIScale2.Parent = v267
			local uIListLayout2 = Instance.new("UIListLayout")
			uIListLayout2.Padding = UDim.new(0, 10)
			uIListLayout2.VerticalAlignment = Enum.VerticalAlignment.Bottom
			uIListLayout2.HorizontalAlignment = Enum.HorizontalAlignment.Right
			uIListLayout2.SortOrder = Enum.SortOrder.LayoutOrder
			uIListLayout2.Parent = v267
			local v268 = 0
			function t46.toast(a202, a203, a204, a205, a206)
				if not v264 then
					v265[#v265 + 1] = {a203, a204, a205, a206}
					return
				end
				local v269 = a205 or t45.acc
				local v270 = a206 or 4
				local v271 = a204 ~= nil and a204 ~= ""
				local v272 = v271 and 70 or 54
				v268 = v268 + 1
				local v273 = fn108(v267)
				v273.Size = UDim2.fromOffset(330, v272)
				v273.LayoutOrder = v268
				local v274 = fn107(v273, t45.sheet, 0)
				v274.Size = UDim2.fromOffset(330, v272)
				v274.Position = UDim2.fromOffset(400, 0)
				v274.ClipsDescendants = true
				fn104(v274, 14)
				fn106(v274, t45.line, 1, 0.1)
				local v275 = v269 == t45.acc and t45.accTxt or v269
				local v276 = fn107(v274, v269, 0.82)
				v276.Size = UDim2.fromOffset(34, 34)
				v276.Position = UDim2.new(0, 14, 0.5, -17)
				fn105(v276)
				local v277 = fn111(v276, v269 == t45.bad and "alert-triangle" or v269 == t45.good and "check" or "bell", 17, v275)
				v277.AnchorPoint = Vector2.new(0.5, 0.5)
				v277.Position = UDim2.fromScale(0.5, 0.5)
				local v278 = fn109(v274, a203, 14, t45.txt, "bold")
				v278.Position = UDim2.fromOffset(60, v271 and 15 or 0)
				v278.Size = UDim2.new(1, -76, 0, v271 and 19 or v272)
				v278.TextTruncate = Enum.TextTruncate.AtEnd
				if v271 then
					local v279 = fn109(v274, a204, 12, t45.txt2, "medium")
					v279.Position = UDim2.fromOffset(60, 37)
					v279.Size = UDim2.new(1, -76, 0, 16)
					v279.TextTruncate = Enum.TextTruncate.AtEnd
				end
				local v280 = fn107(v274, v275, 0.2)
				v280.Size = UDim2.new(1, 0, 0, 2)
				v280.Position = UDim2.new(0, 0, 1, -2)
				fn95(v274, 0.6, {Position = UDim2.fromOffset(0, 0)}, v38)
				v277.Size = UDim2.fromOffset(6, 6)
				fn95(v277, 0.5, {Size = UDim2.fromOffset(17, 17)}, v38, v41, 0.18)
				fn95(v280, v270, {Size = UDim2.new(0, 0, 0, 2)}, v40)
				task.delay(v270, function()
					if not v274.Parent then
						return
					end
					fn95(v274, 0.36, {Position = UDim2.fromOffset(420, 0)}, v37, v42)
					task.delay(0.36, function()
						if not v273.Parent then
							return
						end
						v274.Visible = false
						fn95(v273, 0.26, {Size = UDim2.fromOffset(330, 0)})
						task.delay(0.28, function()
							pcall(function()
								v273:Destroy()
							end)
						end)
					end)
				end)
			end
			local v281 = fn107(screenGui, t45.base, 0.04)
			v281.AutomaticSize = Enum.AutomaticSize.X
			v281.Size = UDim2.fromOffset(0, 36)
			v281.AnchorPoint = Vector2.new(0.5, 0)
			v281.Position = UDim2.new(0.5, 0, 0, -50)
			v281.ZIndex = 6
			fn105(v281)
			fn106(v281, t45.line, 1, 0)
			local uIPadding = Instance.new("UIPadding")
			uIPadding.PaddingLeft = UDim.new(0, 14)
			uIPadding.PaddingRight = UDim.new(0, 18)
			uIPadding.Parent = v281
			local uIListLayout = Instance.new("UIListLayout")
			uIListLayout.FillDirection = Enum.FillDirection.Horizontal
			uIListLayout.VerticalAlignment = Enum.VerticalAlignment.Center
			uIListLayout.Padding = UDim.new(0, 10)
			uIListLayout.SortOrder = Enum.SortOrder.LayoutOrder
			uIListLayout.Parent = v281
			local uIScale = Instance.new("UIScale")
			uIScale.Scale = math.max(1, t44.scale)
			uIScale.Parent = v281
			fn118(v281, 14, 1).LayoutOrder = 1
			local textLabel = Instance.new("TextLabel")
			textLabel.BackgroundTransparency = 1
			textLabel.AutomaticSize = Enum.AutomaticSize.X
			textLabel.Size = UDim2.new(0, 0, 1, 0)
			textLabel.FontFace = t36.semibold
			textLabel.LayoutOrder = 2
			textLabel.TextSize = 13
			textLabel.TextColor3 = t45.txt
			textLabel.RichText = true
			textLabel.Text = ""
			textLabel.Parent = v281
			v281.Visible = false
			local v282 = false
			fn102(0.5, function()
				local v283 = v264 and a45.hud and a45.hud() or nil
				local v284 = not (v283 == nil or v283 == false)
				if v284 then
					textLabel.Text = tostring(v283)
				end
				if v284 ~= v282 then
					v282 = v284
					if v284 then
						v281.Visible = true
						fn95(v281, 0.6, {Position = UDim2.new(0.5, 0, 0, 10)}, v38)
					else
						fn95(v281, 0.3, {Position = UDim2.new(0.5, 0, 0, -50)}, v37, v42)
						fn103(0.32, function()
							if not v282 then
								v281.Visible = false
							end
						end)
					end
				end
			end)
			t46.hudSep = string.format("<font color='%s'>   |   </font>", fn100(t45.line:Lerp(t45.txt, 0.2)))
			function t46.hudBrand(a207)
				return string.format("<font color='%s'><b>SOLO</b></font>", fn100(t45.accTxt))
			end
			local v285 = false
			fn102(0.5, function()
				local footer = a45.footer
				if a45.status then
					t39.status.Text = tostring(a45.status() or "")
				end
				local v286 = footer and footer.top and tostring(footer.top() or "") or ""
				if t39.top then
					t39.top.Text = v286
					fn116(t39.top, 15, 11)
				end
				if t39.bottom and footer and footer.bottom then
					t39.bottom.Text = tostring(footer.bottom() or "")
				end
				t40.name.Text = v154 and v286 ~= "" and v286 or a45.name or "script"
				local v287 = footer and footer.busy and footer.busy() and true or false
				if v287 ~= v285 then
					v285 = v287
					fn95(t39.ring, 0.4, {Transparency = v287 and 0 or 0.72})
				end
			end)
			local v288, v289, v290, v291 = -90, v44 / 2, v45 / 2, 1
			fn101(RunService3.RenderStepped, function(a208)
				if not v99.Visible then
					return
				end
				local mouseLocation = UserInputService:GetMouseLocation()
				local v292 = v99.AbsolutePosition + t44.inset()
				local v293 = (mouseLocation.X - v292.X) / t44.scale + v98.x
				local v294 = (mouseLocation.Y - v292.Y) / t44.scale + v98.y
				local v295, v296 = v293 > -160 and v293 < v44 + 160 and v294 > -160 and v294 < v45 + 160, 1 - math.exp(-a208 * 7)
				v288 = v288 + (((v295 and math.deg(math.atan2(v294 - v45 / 2, v293 - v44 / 2)) or -90) - v288 + 180) % 360 - 180) * v296
				uIGradient6.Rotation = v288
				local v297 = v293 > 0 and v293 < v44 and v294 > 0 and v294 < v45
				v289 = v289 + (v293 - v289) * v296
				v290 = v290 + (v294 - v290) * v296
				v291 = v291 + ((v297 and 0.56 or 1) - v291) * v296
				if v118 then
					v118.Position = UDim2.fromOffset(v289, v290)
					v118.ImageTransparency = v291
				end
			end)
			local function fn136()
				for k24, v298 in ipairs(v167) do
					v298.lbl.TextTransparency = 1
					v298.ico.ImageTransparency = 1
					v298.lbl.Position = UDim2.fromOffset(30, 0)
					fn95(v298.lbl, 0.5, {TextTransparency = 0, Position = UDim2.fromOffset(44, 0)}, v37, v41, 0.05 * k24)
					fn95(v298.ico, 0.5, {ImageTransparency = 0}, v37, v41, 0.05 * k24)
				end
				t39.card.Position = UDim2.fromOffset(12, v136 + 26)
				fn95(t39.card, 0.6, {Position = UDim2.fromOffset(12, v136)}, v37, v41, 0.12)
				if v168 and v162[v168] then
					fn128(v162[v168])
				end
			end
			local function fn137(a209, a210)
				v156 = true
				v99.Visible = true
				fn124(fn120(a209), 0)
				v117.BackgroundTransparency = 0
				v103.ImageTransparency = 1
				v102.ImageTransparency = 1
				v104.Visible = false
				v105.ImageTransparency = 0.05
				fn121("full", 0)
				fn124(fn120(v44), 0.24, v39, v41)
				fn103(0.2, function()
					fn124(t43, 0.52, v37, v41)
					fn95(v117, 0.5, {BackgroundTransparency = 1}, v37, v41)
					fn95(v105, 0.9, {ImageTransparency = 1}, Enum.EasingStyle.Quad, v41)
					fn136()
					fn103(0.3, function()
						fn95(v103, 0.7, {ImageTransparency = v101})
						fn95(v102, 0.5, {ImageTransparency = v100})
					end)
					fn103(0.56, function()
						v156 = false
						v104.Visible = true
						if a210 then
							a210()
						end
					end)
				end)
			end
			local function fn138(a211)
				v156 = true
				v104.Visible = false
				fn124(fn120(v44), 0.24, v37, v42)
				fn95(v117, 0.22, {BackgroundTransparency = 0}, v37, v42)
				fn95(v102, 0.12, {ImageTransparency = 1})
				fn95(v103, 0.12, {ImageTransparency = 1})
				fn95(v105, 0.24, {ImageTransparency = 0.25}, v37, v42)
				fn103(0.24, function()
					fn124(fn120(0), 0.18, v37, v42)
					fn95(v105, 0.18, {ImageTransparency = 1})
					fn103(0.19, function()
						v99.Visible = false
						v156 = false
						if a211 then
							a211()
						end
					end)
				end)
			end
			function fn139(a212)
				if v154 == a212 or v156 or not v155 then
					return
				end
				v154 = a212
				v156 = true
				if a212 then
					v104.Visible = false
					fn124(t42, 0.5, v37, v43)
					fn121("chip", 0.5, v37, v43)
					fn95(t40.expand, 0.3, {ImageTransparency = 0}, v37, v41, 0.3)
					fn103(0.52, function()
						v156 = false
						fn125(0.25)
					end)
				else
					fn95(t40.expand, 0.15, {ImageTransparency = 1})
					fn124(t43, 0.5, v37, v43)
					fn121("full", 0.5, v37, v43)
					t40.name.Text = a45.name or "script"
					fn103(0.2, function()
						if v168 and v162[v168] then
							fn128(v162[v168], true)
						end
					end)
					fn103(0.52, function()
						v156 = false
						v104.Visible = true
						fn125(0.25)
					end)
				end
			end
			local function fn140(a213)
				v156 = true
				local v300 = clamp2 + Vector2.new(v44 / 2, v45 / 2) * t44.scale
				local v301 = fn107(screenGui, v49, 1)
				v301.Size = UDim2.fromScale(1, 1)
				v301.ZIndex = 1
				fn95(v301, 0.5, {BackgroundTransparency = 0.34})
				local v302 = nil
				if a45.blur ~= false then
					pcall(function()
						v302 = Instance.new("BlurEffect")
						v302.Size = 0
						v302.Parent = Workspace2.CurrentCamera
						fn95(v302, 0.6, {Size = 18})
					end)
					t46.blur = v302
				end
				local v303 = fn108(screenGui)
				v303.AnchorPoint = Vector2.new(0.5, 0.5)
				v303.Position = UDim2.fromOffset(v300.X, v300.Y)
				v303.Size = UDim2.fromOffset(460, 320)
				v303.ZIndex = 3
				local uIScale6 = Instance.new("UIScale")
				uIScale6.Scale = t44.scale
				uIScale6.Parent = v303
				local v304, v305 = 230, 104
				local v306 = fn113(v303, t45.acc, 1, 520, v304, v305)
				v306.ZIndex = 0
				fn95(v306, 0.7, {ImageTransparency = 0.3}, v37, v41, 0.1)
				local v307 = 0
				local v308 = 1
				local v309
				while v309 do
					local v310 = v307
					fn103(0.1 + v310 * 0.26, function()
						if v303.Parent then
							fn115(v303, v304, v305, 70, 900 + v310 * 160, 1.5, 2, 0)
						end
					end)
					v307 = v307 + v308
				end
				local v311 = {fn118(v303, 78, 1)}
				local v312, v313 = v311[1], v311[2]
				v312.AnchorPoint = Vector2.new(0.5, 0.5)
				v312.Position = UDim2.fromOffset(v304, v305)
				v312.ZIndex = 2
				local uIScale5 = Instance.new("UIScale")
				uIScale5.Scale = 0.2
				uIScale5.Parent = v312
				v313.stroke.Transparency = 1
				v313.core.BackgroundTransparency = 1
				v313.sat.BackgroundTransparency = 1
				fn95(uIScale5, 0.7, {Scale = 1}, v38, v41, 0.05)
				v313.ring.Rotation = -540
				fn95(v313.ring, 1.7, {Rotation = 0}, v37, v41, 0.1)
				fn95(v313.core, 0.3, {BackgroundTransparency = 0}, v37, v41, 0.05)
				fn95(v313.stroke, 0.5, {Transparency = 0}, v37, v41, 0.18)
				fn95(v313.sat, 0.4, {BackgroundTransparency = 0}, v37, v41, 0.4)
				fn95(v313.glow, 0.6, {ImageTransparency = 0.35}, v37, v41, 0.15)
				local v314 = {fn119(v303, 46, 12)}
				local v315, v316 = v314[1], v314[2]
				v315.AnchorPoint = Vector2.new(0.5, 0)
				v315.Position = UDim2.fromOffset(v304, 168)
				v315.ZIndex = 2
				for k25, v299 in ipairs(v316) do
					local position3 = v299.Position
					v299.TextTransparency = 1
					v299.Position = UDim2.fromOffset(position3.X.Offset, 22)
					fn95(v299, 0.6, {TextTransparency = 0, Position = position3}, v37, v41, 0.42 + k25 * 0.07)
				end
				local v317 = fn109(v303, a45.name or "", 15, t45.txt2, "logoCap")
				v317.Size = UDim2.fromOffset(460, 20)
				v317.Position = UDim2.fromOffset(0, 234)
				v317.TextXAlignment = Enum.TextXAlignment.Center
				v317.TextTransparency = 1
				v317.ZIndex = 2
				fn95(v317, 0.5, {TextTransparency = 0}, v37, v41, 0.85)
				local v318 = fn107(v303, v48, 1)
				v318.AnchorPoint = Vector2.new(0.5, 0)
				v318.Position = UDim2.fromOffset(v304, 274)
				v318.Size = UDim2.fromOffset(200, 3)
				v318.ZIndex = 2
				fn105(v318)
				fn95(v318, 0.4, {BackgroundTransparency = 0.86}, v37, v41, 0.9)
				local v319 = fn107(v318, v48, 0)
				v319.Size = UDim2.fromScale(0, 1)
				fn105(v319)
				local uIGradient15 = Instance.new("UIGradient")
				uIGradient15.Color = ColorSequence.new(t45.acc2, t45.accTxt)
				uIGradient15.Parent = v319
				fn95(v319, 0.85, {Size = UDim2.fromScale(1, 1)}, Enum.EasingStyle.Quart, v43, 0.95)
				fn103(1.9, function()
					for k26, v320 in ipairs(v316) do
						fn95(v320, 0.2, {TextTransparency = 1})
					end
					fn95(v317, 0.2, {TextTransparency = 1})
					fn95(v318, 0.2, {BackgroundTransparency = 1})
					fn95(v319, 0.2, {BackgroundTransparency = 1})
					fn95(uIScale5, 0.28, {Scale = 0.1}, v37, v42)
					fn95(v313.glow, 0.2, {ImageTransparency = 1})
					fn95(v306, 0.3, {ImageTransparency = 1})
					fn103(0.24, function()
						v303:Destroy()
						fn115(screenGui, v300.X, v300.Y, 120, 2600 * t44.scale, 1.3, 3, 2)
						fn115(screenGui, v300.X, v300.Y, 80, 1500 * t44.scale, 1.1, 2, 2)
						for i4 = 1, 14 do
							local v321 = i4 / 14 * math.pi * 2 + 0.2
							local v322 = fn110(screenGui, t35.spark, t45.accTxt, 0)
							v322.AnchorPoint = Vector2.new(0.5, 0.5)
							v322.Position = UDim2.fromOffset(v300.X, v300.Y)
							v322.Size = UDim2.fromOffset(26, 26)
							v322.ZIndex = 2
							local v323 = (260 + i4 % 3 * 110) * t44.scale
							fn95(v322, 0.9 + i4 % 4 * 0.12, {
								Position = UDim2.fromOffset(v300.X + math.cos(v321) * v323 * 1.5, v300.Y + math.sin(v321) * v323),
								ImageTransparency = 1,
								Rotation = 120,
								Size = UDim2.fromOffset(8, 8)
							}, v37, v41)
							task.delay(1.5, function()
								pcall(function()
									v322:Destroy()
								end)
							end)
						end
						fn95(v301, 0.7, {BackgroundTransparency = 1})
						if v302 then
							pcall(function()
								fn95(v302, 0.7, {Size = 0})
							end)
						end
						task.delay(1.3, function()
							pcall(function()
								v301:Destroy()
							end)
							pcall(function()
								if v302 then
									v302:Destroy()
								end
							end)
							t46.blur = nil
						end)
						fn137(0, a213)
					end)
				end)
			end
			local textButton = Instance.new("TextButton")
			textButton.Size = UDim2.fromOffset(52, 52)
			textButton.Position = UDim2.new(0, 18, 0.5, -26)
			textButton.BackgroundColor3 = t45.base
			textButton.BorderSizePixel = 0
			textButton.AutoButtonColor = false
			textButton.Text = ""
			textButton.Visible = false
			textButton.ZIndex = 7
			textButton.Parent = screenGui
			fn105(textButton)
			fn106(textButton, t45.line, 1, 0)
			local v324 = fn118(textButton, 24, 1)
			v324.AnchorPoint = Vector2.new(0.5, 0.5)
			v324.Position = UDim2.fromScale(0.5, 0.5)
			local function fn141()
				v264 = true
				for k27, v325 in ipairs(v265) do
					t46:toast(v325[1], v325[2], v325[3], v325[4])
				end
				v265 = {}
				if v266 then
					local v326 = v266
					v266 = nil
					fn103(0.5, function()
						t46:announce(v326)
					end)
				end
			end
			function fn142(a214)
				if a214 == v155 or v156 then
					return
				end
				v155 = a214
				textButton.Visible = not a214 or UserInputService.TouchEnabled
				if a214 then
					if not v264 and a45.intro ~= false then
						fn140(fn141)
					elseif v154 then
						v99.Visible = true
						uIScale3.Scale = t44.scale * 0.8
						fn95(uIScale3, 0.4, {Scale = t44.scale}, v38)
					else
						fn137(120, fn141)
					end
				elseif v154 then
					fn95(uIScale3, 0.18, {Scale = t44.scale * 0.8}, v37, v42)
					fn103(0.18, function()
						if not v155 then
							v99.Visible = false
							uIScale3.Scale = t44.scale
						end
					end)
				else
					fn138()
				end
			end
			local v327, v328, v329, v330 = false, false, nil, nil
			textButton.InputBegan:Connect(function(a215)
				if a215.UserInputType == Enum.UserInputType.MouseButton1 or a215.UserInputType == Enum.UserInputType.Touch then
					v327 = true
					v328 = false
					v329 = a215.Position
					v330 = textButton.Position
				end
			end)
			fn101(UserInputService.InputChanged, function(a216)
				if v327 and (a216.UserInputType == Enum.UserInputType.MouseMovement or a216.UserInputType == Enum.UserInputType.Touch) then
					local v331 = a216.Position - v329
					if math.abs(v331.X) + math.abs(v331.Y) > 6 then
						v328 = true
					end
					textButton.Position = UDim2.new(v330.X.Scale, v330.X.Offset + v331.X, v330.Y.Scale, v330.Y.Offset + v331.Y)
				end
			end)
			fn101(UserInputService.InputEnded, function(a217)
				if a217.UserInputType == Enum.UserInputType.MouseButton1 or a217.UserInputType == Enum.UserInputType.Touch then
					if v327 and not v328 then
						fn142(not v155)
					elseif v327 then
						local v332, v333 = t44.abs(textButton), (t44.viewport())
						textButton.Position = UDim2.fromOffset(math.clamp(v332.X, 8, v333.X - 60), math.clamp(v332.Y, t44.top(), v333.Y - 60))
					end
					v327 = false
				end
			end)
			t38.hide.MouseButton1Click:Connect(function()
				fn139(not v154)
			end)
			t38.close.MouseButton1Click:Connect(function()
				t46:destroy()
			end)
			fn101(screenGui:GetPropertyChangedSignal("AbsoluteSize"), function()
				t44.fit()
				uIScale3.Scale = t44.scale
				uIScale2.Scale = math.max(1, t44.scale)
				if not v156 then
					fn125(0)
				end
			end)
			fn101(UserInputService.InputBegan, function(a218, a219)
				if a219 then
					return
				end
				if a218.KeyCode == (a45.hotkey or Enum.KeyCode.RightShift) then
					fn142(not v155)
				end
			end)
			function t46.select(a220, a221)
				fn132(a221)
			end
			function t46.opened(a222)
				return v155 == true
			end
			local discord = a45.discord
			if discord == nil then
				discord = {code = "tAnRsDaS7F"}
			end
			local v334 = "SOLOscripts/discord_seen.txt"
			local function fn143()
				return "https://discord.gg/" .. discord.code
			end
			local function fn144()
				local v335 = setclipboard or toclipboard
				return v335 ~= nil and pcall(v335, fn143())
			end
			local function fn145()
				local v336 = syn and syn.request or http_request or request
				if not v336 then
					return false
				end
				local HttpService3 = game:GetService("HttpService")
				local v337 = {pcall(v336, {
					Url = "http://127.0.0.1:6463/rpc?v=1",
					Method = "POST",
					Headers = {["Content-Type"] = "application/json", Origin = "https://discord.com"},
					Body = HttpService3:JSONEncode({cmd = "INVITE_BROWSER", args = {code = discord.code}, nonce = HttpService3:GenerateGUID(false)})
				})}
				local v338, v339 = v337[2], v337[1]
				return v339 and type(v338) == "table" and (v338.StatusCode == 200 or v338.Success == true)
			end
			local function fn146()
				pcall(function()
					if makefolder and isfolder and not isfolder("SOLOscripts") then
						makefolder("SOLOscripts")
					end
					writefile(v334, "1")
				end)
			end
			local function fn147()
				local v340 = {pcall(function()
					return isfile and isfile(v334)
				end)}
				return v340[1] and v340[2] == true
			end
			local function fn148(a223)
				local v341 = fn107(screenGui, v49, 1)
				v341.Size = UDim2.fromScale(1, 1)
				v341.ZIndex = 50
				v341.Active = true
				fn95(v341, 0.25, {BackgroundTransparency = 0.45})
				local v342 = fn107(v341, t45.sheet, 0)
				v342.AnchorPoint = Vector2.new(0.5, 0.5)
				v342.Position = UDim2.fromScale(0.5, 0.5)
				v342.Size = UDim2.fromOffset(440, 262)
				v342.ZIndex = 51
				fn104(v342, 18)
				fn106(v342, t45.line, 1, 0)
				local uIScale7 = Instance.new("UIScale")
				uIScale7.Scale = 0.9
				uIScale7.Parent = v342
				fn95(uIScale7, 0.38, {Scale = math.max(1, t44.scale)}, v38)
				local v343 = fn107(v342, v48, 0)
				v343.Size = UDim2.new(1, -48, 0, 3)
				v343.Position = UDim2.fromOffset(24, 22)
				v343.ZIndex = 52
				fn104(v343, 2)
				local uIGradient16 = Instance.new("UIGradient")
				uIGradient16.Color = ColorSequence.new(t45.acc, t45.acc2)
				uIGradient16.Parent = v343
				local function fn161(a224, a225, a226, a227, a228, a229)
					local v344 = fn109(v342, a224, a227, a228, a229)
					v344.Position = UDim2.fromOffset(24, a225)
					v344.Size = UDim2.new(1, -48, 0, a226)
					v344.ZIndex = 52
					v344.TextWrapped = true
					v344.TextYAlignment = Enum.TextYAlignment.Top
					return v344
				end
				fn161("Welcome to SOLO scripts", 38, 28, 21, t45.txt, "heavy")
				fn161(discord.text or "Our Discord is open. The best keyless scripts, live status of every script, help and new releases first.", 74, 56, 13.5, t45.txt2, "medium")
				fn161("discord.gg/" .. discord.code, 134, 18, 13, t45.accTxt, "semibold")
				local v345 = fn161("", 226, 16, 11.5, t45.txt3, "medium")
				local v346 = fn108(v342)
				v346.Position = UDim2.fromOffset(24, 176)
				v346.Size = UDim2.new(1, -48, 0, 42)
				v346.ZIndex = 52
				local uIListLayout6 = Instance.new("UIListLayout")
				uIListLayout6.FillDirection = Enum.FillDirection.Horizontal
				uIListLayout6.Padding = UDim.new(0, 10)
				uIListLayout6.Parent = v346
				local function fn160(a230, a231, a232)
					local textButton9 = Instance.new("TextButton")
					textButton9.Size = UDim2.fromOffset(a232, 42)
					textButton9.AutoButtonColor = false
					textButton9.BorderSizePixel = 0
					textButton9.BackgroundColor3 = a231 and v48 or t45.raise
					textButton9.FontFace = t36.bold
					textButton9.TextSize = 13.5
					textButton9.TextColor3 = a231 and t45.accInk or t45.txt
					textButton9.Text = a230
					textButton9.ZIndex = 53
					textButton9.Parent = v346
					fn104(textButton9, 11)
					if a231 then
						local uIGradient17 = Instance.new("UIGradient")
						uIGradient17.Color = ColorSequence.new(t45.accH, t45.acc)
						uIGradient17.Rotation = 90
						uIGradient17.Parent = textButton9
					else
						fn106(textButton9, t45.line, 1, 0)
					end
					local uIScale8 = Instance.new("UIScale")
					uIScale8.Parent = textButton9
					textButton9.MouseEnter:Connect(function()
						fn95(uIScale8, 0.22, {Scale = 1.03}, v38)
					end)
					textButton9.MouseLeave:Connect(function()
						fn95(uIScale8, 0.22, {Scale = 1})
					end)
					return textButton9
				end
				local v347 = false
				local function fn159()
					if v347 then
						return
					end
					v347 = true
					fn95(uIScale7, 0.18, {Scale = 0.94})
					fn95(v341, 0.2, {BackgroundTransparency = 1})
					v342.Visible = false
					task.delay(0.2, function()
						pcall(function()
							v341:Destroy()
						end)
						a223()
					end)
				end
				fn160("Join Discord", true, 150).MouseButton1Click:Connect(function()
					if fn145() then
						fn146()
						v345.Text = "Opened in the Discord app"
					elseif fn144() then
						fn146()
						v345.Text = "Discord app not running — invite copied, paste it in your browser"
					else
						v345.Text = "Open discord.gg/" .. discord.code
					end
				end)
				fn160("Copy link", false, 116).MouseButton1Click:Connect(function()
					if fn144() then
						fn146()
						v345.Text = "Invite copied"
					else
						v345.Text = "discord.gg/" .. discord.code
					end
				end)
				fn160("OK", false, 106).MouseButton1Click:Connect(fn159)
			end
			function t46.discord(a233, a234)
				if not discord then
					return
				end
				t46:button(a234, "SOLO Discord  ·  copy invite", function()
					if fn144() then
						fn146()
						t46:toast("Discord", "Invite copied — discord.gg/" .. discord.code, t45.acc, 5)
					else
						t46:toast("Discord", "discord.gg/" .. discord.code, t45.acc, 8)
					end
				end, true)
			end
			local v348 = false
			function t46.announce(a235, a236)
				a236 = a236 or {}
				if v348 then
					return
				end
				if not v264 then
					v266 = a236
					return
				end
				local format = string.format("SOLOscripts/seen_%s_%s.txt", a236.tag or "upd", tostring(a236.version or "x"))
				if a236.once ~= false then
					local v352 = {pcall(function()
						return isfile and isfile(format)
					end)}
					if v352[1] and v352[2] then
						return
					end
				end
				v348 = true
				local v353 = a236.items or {}
				local v354, v355, v356, v357 = 380, 22, 46, 10
				local v358 = a236.title and math.ceil(#a236.title * 5.9 / (v354 - v355 * 2)) * 18 or 0
				local v359 = 94 + v358 + 14
				local v360 = v359 + #v353 * v356 + math.max(0, #v353 - 1) * v357 + 20 + 46 + 20
				local v361 = fn108(screenGui)
				v361.AnchorPoint = Vector2.new(1, 0.5)
				v361.Position = UDim2.new(1, -28, 0.5, 0)
				v361.Size = UDim2.fromOffset(v354, v360)
				v361.ZIndex = 40
				local uIScale10 = Instance.new("UIScale")
				uIScale10.Scale = math.max(1, t44.scale)
				uIScale10.Parent = v361
				local v362 = fn107(v361, t45.sheet, 0)
				v362.Size = UDim2.fromScale(1, 1)
				v362.Position = UDim2.fromOffset(v354 + 60, 0)
				v362.ZIndex = 40
				fn104(v362, 20)
				fn106(v362, t45.line, 1, 0.1)
				fn112(v362, t45.acc, 0.82, 30, 0.6).ZIndex = 39
				fn114(v362)
				local v363 = fn107(v362, t45.acc, 0)
				v363.Size = UDim2.new(1, 0, 0, 150)
				v363.ZIndex = 40
				fn104(v363, 20)
				local uIGradient19 = Instance.new("UIGradient")
				uIGradient19.Rotation = 90
				uIGradient19.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.72), NumberSequenceKeypoint.new(1, 1)})
				uIGradient19.Parent = v363
				local v364 = fn107(v362, t45.acc, 0.78)
				v364.Size = UDim2.fromOffset(86, 24)
				v364.Position = UDim2.fromOffset(v355, 22)
				v364.ZIndex = 42
				fn105(v364)
				local v365 = fn111(v364, "rocket", 13, t45.accTxt)
				v365.AnchorPoint = Vector2.new(0, 0.5)
				v365.Position = UDim2.new(0, 10, 0.5, 0)
				v365.ZIndex = 43
				local v366 = fn109(v364, "UPDATE", 11, t45.accTxt, "extrabold")
				v366.Position = UDim2.fromOffset(28, 0)
				v366.Size = UDim2.new(1, -32, 1, 0)
				v366.ZIndex = 43
				if a236.version then
					local v367 = fn109(v362, tostring(a236.version), 12, t45.txt3, "semibold")
					v367.Position = UDim2.fromOffset(v355 + 96, 22)
					v367.Size = UDim2.fromOffset(80, 24)
					v367.ZIndex = 42
				end
				local textButton11 = Instance.new("TextButton")
				textButton11.Size = UDim2.fromOffset(30, 30)
				textButton11.Position = UDim2.new(1, -(v355 + 26), 0, 19)
				textButton11.BackgroundColor3 = t45.raise
				textButton11.BackgroundTransparency = 0.2
				textButton11.Text = ""
				textButton11.AutoButtonColor = false
				textButton11.BorderSizePixel = 0
				textButton11.ZIndex = 43
				textButton11.Parent = v362
				fn105(textButton11)
				local v368 = fn111(textButton11, "x", 15, t45.txt2)
				v368.AnchorPoint = Vector2.new(0.5, 0.5)
				v368.Position = UDim2.fromScale(0.5, 0.5)
				v368.ZIndex = 44
				textButton11.MouseEnter:Connect(function()
					fn95(textButton11, 0.15, {BackgroundColor3 = t45.line})
					fn95(v368, 0.15, {ImageColor3 = t45.txt})
				end)
				textButton11.MouseLeave:Connect(function()
					fn95(textButton11, 0.2, {BackgroundColor3 = t45.raise})
					fn95(v368, 0.2, {ImageColor3 = t45.txt2})
				end)
				local v369 = fn109(v362, a236.header or "Script updated", 22, t45.txt, "heavy")
				v369.Position = UDim2.fromOffset(v355, 60)
				v369.Size = UDim2.new(1, -v355 * 2, 0, 28)
				v369.ZIndex = 42
				v369.TextTruncate = Enum.TextTruncate.AtEnd
				if a236.title then
					local v370 = fn109(v362, a236.title, 13, t45.txt2, "medium")
					v370.Position = UDim2.fromOffset(v355, 94)
					v370.Size = UDim2.new(1, -v355 * 2, 0, v358)
					v370.ZIndex = 42
					v370.TextWrapped = true
					v370.TextYAlignment = Enum.TextYAlignment.Top
				end
				local t50 = {}
				for k28, v349 in ipairs(v353) do
					local v371 = v359 + (k28 - 1) * (v356 + v357)
					local v372 = fn108(v362)
					v372.Position = UDim2.fromOffset(v355, v371)
					v372.Size = UDim2.new(1, -v355 * 2, 0, v356)
					v372.ZIndex = 42
					local v373 = fn107(v372, t45.acc, 0.8)
					v373.Size = UDim2.fromOffset(40, 40)
					v373.Position = UDim2.fromOffset(0, 3)
					v373.ZIndex = 42
					fn104(v373, 12)
					local uIScale11 = Instance.new("UIScale")
					uIScale11.Parent = v373
					local v374 = fn111(v373, v349.icon or "star", 19, t45.accTxt)
					v374.AnchorPoint = Vector2.new(0.5, 0.5)
					v374.Position = UDim2.fromScale(0.5, 0.5)
					v374.ZIndex = 43
					local v375 = fn109(v372, v349.title or "", 14, t45.txt, "bold")
					v375.Position = UDim2.fromOffset(54, 4)
					v375.Size = UDim2.new(1, -54, 0, 19)
					v375.ZIndex = 42
					v375.TextTruncate = Enum.TextTruncate.AtEnd
					local v376 = fn109(v372, v349.text or "", 12.5, t45.txt2, "medium")
					v376.Position = UDim2.fromOffset(54, 24)
					v376.Size = UDim2.new(1, -54, 0, 17)
					v376.ZIndex = 42
					v376.TextTruncate = Enum.TextTruncate.AtEnd
					t50[k28] = {tt = v375, td = v376, tile = v373, ts = uIScale11}
				end
				local textButton10 = Instance.new("TextButton")
				textButton10.Size = UDim2.new(1, -v355 * 2, 0, 46)
				textButton10.Position = UDim2.new(0, v355, 1, -66)
				textButton10.BackgroundColor3 = t45.raise
				textButton10.AutoButtonColor = false
				textButton10.BorderSizePixel = 0
				textButton10.Text = ""
				textButton10.ZIndex = 42
				textButton10.Parent = v362
				fn104(textButton10, 13)
				fn106(textButton10, t45.line, 1, 0)
				local v377 = fn107(textButton10, v48, 0)
				v377.Size = UDim2.fromScale(1, 1)
				v377.ZIndex = 43
				fn104(v377, 13)
				local uIGradient18 = Instance.new("UIGradient")
				uIGradient18.Color = ColorSequence.new(t45.accH, t45.acc)
				uIGradient18.Parent = v377
				local v378 = fn109(textButton10, a236.button or "Got it", 14, v48, "bold")
				v378.Size = UDim2.fromScale(1, 1)
				v378.TextXAlignment = Enum.TextXAlignment.Center
				v378.ZIndex = 44
				local uIScale9 = Instance.new("UIScale")
				uIScale9.Parent = textButton10
				fn95(v362, 0.7, {Position = UDim2.fromOffset(0, 0)}, v38)
				for k29, v350 in ipairs(t50) do
					local v379 = 0.18 + 0.07 * k29
					v350.ts.Scale = 0.4
					fn95(v350.ts, 0.5, {Scale = 1}, v38, v41, v379)
					v350.tile.BackgroundTransparency = 1
					fn95(v350.tile, 0.4, {BackgroundTransparency = 0.8}, v37, v41, v379)
					for k30, v351 in ipairs({v350.tt, v350.td}) do
						local offset = v351.Position.X.Offset
						v351.TextTransparency = 1
						v351.Position = UDim2.fromOffset(offset + 14, v351.Position.Y.Offset)
						fn95(v351, 0.45, {TextTransparency = 0, Position = UDim2.fromOffset(offset, v351.Position.Y.Offset)}, v37, v41, v379)
					end
				end
				local v380 = false
				local function fn162()
					if v380 then
						return
					end
					v380 = true
					pcall(function()
						writefile(format, tostring(a236.version or ""))
					end)
					fn95(v362, 0.42, {Position = UDim2.fromOffset(v354 + 80, 0)}, v37, v42)
					task.delay(0.45, function()
						pcall(function()
							v361:Destroy()
						end)
					end)
				end
				local v381 = TweenService:Create(v377, TweenInfo.new(a236.dur or 18, v40), {Size = UDim2.fromScale(0, 1)})
				fn103(0.7, function()
					if not v380 then
						v381:Play()
					end
				end)
				v381.Completed:Connect(function(a237)
					if a237 == Enum.PlaybackState.Completed then
						fn162()
					end
				end)
				v362.MouseEnter:Connect(function()
					if v381.PlaybackState == Enum.PlaybackState.Playing then
						v381:Pause()
					end
				end)
				v362.MouseLeave:Connect(function()
					if not v380 and v381.PlaybackState == Enum.PlaybackState.Paused then
						v381:Play()
					end
				end)
				textButton10.MouseEnter:Connect(function()
					fn95(uIScale9, 0.25, {Scale = 1.02}, v38)
				end)
				textButton10.MouseLeave:Connect(function()
					fn95(uIScale9, 0.25, {Scale = 1})
				end)
				textButton10.MouseButton1Down:Connect(function()
					fn95(uIScale9, 0.1, {Scale = 0.97})
				end)
				textButton10.MouseButton1Click:Connect(fn162)
				textButton11.MouseButton1Click:Connect(fn162)
			end
			local v382 = false
			function t46.show(a238, a239)
				if a239 ~= false and not v382 and discord and (discord.always or not fn147()) then
					v382 = true
					fn148(function()
						if t46.alive then
							fn142(true)
						end
					end)
					return
				end
				v382 = true
				fn142(a239 ~= false)
			end
			function t46.collapse(a240, a241)
				fn139(a241 ~= false)
			end
			function t46.set(a242, a243, a244)
				if t46.setters[a243] then
					t46.setters[a243](a244)
				else
					v62[a243] = a244
					fn135(a243, a244)
				end
			end
			function t46.destroy(a245)
				if not t46.alive then
					return
				end
				t46.alive = false
				for k31, v383 in ipairs(t46.conns) do
					pcall(function()
						v383:Disconnect()
					end)
				end
				pcall(function()
					if t46.blur then
						t46.blur:Destroy()
					end
				end)
				pcall(function()
					screenGui:Destroy()
				end)
				if a45.onUnload then
					pcall(a45.onUnload)
				end
			end
			return t46
		end
	}
end)()
if not (v4 and v35) then
	error("SOLO scripts: this is the SOURCE file. Run the built one — scripts/solo/build/volleybomb.lua (python scripts/tools/build.py scripts/solo/src/volleybomb.lua)", 0)
end
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
if not game:IsLoaded() then
	game.Loaded:Wait()
end
local localPlayer = Players.LocalPlayer
local v384 = "v6.2"
if type(_G.SoloUnload) == "function" then
	pcall(_G.SoloUnload)
end
local v385, v386 = v4, v35
local v387 = true
local new = nil
function _G.SoloUnload()
	v387 = false
end
local t26 = {
	until_ = 1795582800,
	label = "free",
	lock = false,
	discord = "tAnRsDaS7F",
	act = {
		autoBot = true,
		aggroBot = true,
		autoHit = true,
		autoServe = true,
		autoMove = true,
		autoDive = true,
		autoJump = true,
		hitBump = true,
		hitSpike = true,
		useAbility = true,
		botSpikes = true,
		botDive = true,
		botAbility = true,
		packAuto = true,
		wheelAuto = true,
		claimAuto = true,
		autoHop = true
	}
}
function t26.left()
	return t26.until_ - os.time()
end
function t26.over()
	return t26.left() <= 0
end
function t26.line()
	return "FREE · Volley Bomb Auto Bot · discord.gg/" .. t26.discord
end
local v388 = t26.lock and t26.over() or false
function t26.watch()
	if v388 or not t26.lock or not t26.over() then
		return
	end
	v388 = true
	if new then
		pcall(function()
			new:set("autoBot", false)
		end)
		pcall(function()
			new:set("aggroBot", false)
		end)
		pcall(function()
			new:toast("Free access ended", string.format("Volley Bomb was free until %s. Paid version: discord.gg/%s", t26.label, t26.discord), new.colors.bad, 20)
		end)
	end
end
local t25 = {
	autoBot = false,
	botSpikes = true,
	botDive = true,
	botAbility = false,
	humanize = true,
	teamPlay = true,
	fleeShockwave = true,
	desyncBot = false,
	dsyLie = 13,
	dsySpike = true,
	dsyWalk = true,
	dsyServe = true,
	autoHit = false,
	hitBump = true,
	hitSpike = true,
	perfectSpike = true,
	humanDelay = 0.05,
	hitMargin = 0.6,
	autoServe = true,
	serveDelay = 0.8,
	aimMode = "smart",
	freeAim = true,
	freeAimMode = "camera",
	fakeFace = false,
	aggroBot = false,
	aggroBody = true,
	aggroWall = true,
	aggroAbility = true,
	aggroSpikeOnly = false,
	aggroFastServe = true,
	autoMove = false,
	moveOnlyMine = true,
	autoJump = false,
	useAbility = false,
	autoDive = false,
	espLanding = true,
	espPath = true,
	espBall = true,
	blackBox = true,
	logAll = false,
	autoHop = false,
	hopMin = 4,
	focusHelper = true,
	direct = true,
	packAuto = false,
	packSkipDone = true,
	packReserve = 0,
	packDelay = 0.15,
	wheelAuto = false,
	claimAuto = true,
	emotes = true,
	emoteChance = 55,
	antiAfk = true,
	statusHud = true,
	saveConfig = true,
	telemetry = true
}
local config = v385.config("SOLOscripts/VolleyBomb.json", t25)
config.autosave(function()
	return v387
end)
if t25.aimMode ~= "smart" and t25.aimMode ~= "enemy" and t25.aimMode ~= "far" and t25.aimMode ~= "facing" then
	t25.aimMode = "smart"
end
t25.freeAimMode = "camera"
t25.fakeFace = false
t25.packAuto = false
if v388 then
	t25.autoBot = false
end
t25.dsyLie = math.clamp(tonumber(t25.dsyLie) or 13, 0, 14)
if t25.desyncBot then
	t25.autoBot = false
end
if v388 then
	t25.desyncBot = false
end
t25.aggroBot = false
local t24 = {
	autoHit = true,
	autoServe = true,
	autoMove = true,
	moveOnlyMine = true,
	hitBump = true,
	hitSpike = true,
	perfectSpike = true,
	autoJump = true,
	autoDive = true,
	useAbility = true,
	teamPlay = true,
	fleeShockwave = true,
	humanize = true,
	emotes = true,
	humanDelay = 0.03,
	hitMargin = 1.2,
	serveDelay = 0.5,
	aimMode = "smart"
}
local v389 = setmetatable({}, {
	__index = function(a246, a247)
		if v388 and t26.act[a247] then
			return false
		end
		if t25.aggroBot then
			if a247 == "aimMode" then
				return (t25.aggroBody or t25.aggroWall) and "aggro" or "smart"
			end
			if a247 == "serveDelay" then
				return t25.aggroFastServe and 0.15 or t24.serveDelay
			end
			if a247 == "useAbility" then
				return t25.aggroAbility
			end
			if a247 == "autoJump" or a247 == "hitSpike" then
				return true
			end
			if a247 == "autoDive" then
				return t25.botDive
			end
			local v390 = t24[a247]
			if v390 ~= nil then
				return v390
			end
			return t25[a247]
		end
		if t25.desyncBot then
			if a247 == "autoHit" or a247 == "autoServe" or a247 == "autoJump" or a247 == "autoDive" or a247 == "hitBump" or a247 == "hitSpike" or a247 == "emotes" or a247 == "humanize" or a247 == "perfectSpike" then
				return false
			end
			if a247 == "autoMove" or a247 == "moveOnlyMine" or a247 == "freeAim" then
				return true
			end
			if a247 == "aimMode" then
				return "smart"
			end
			return t25[a247]
		end
		if t25.autoBot then
			local v391 = t24[a247]
			if v391 ~= nil then
				return v391
			end
		end
		return t25[a247]
	end
})
local Shared = ReplicatedStorage:WaitForChild("Shared")
local req2 = v385.req(Shared.Controllers:WaitForChild("BallController"))
local req = v385.req(Shared.Modules:WaitForChild("Ball"))
local v392 = nil
pcall(function()
	v392 = v385.req(Shared.Controllers:WaitForChild("AbilityController", 5))
end)
local function fn2()
	return Workspace:GetServerTimeNow()
end
local function fn3()
	return localPlayer:GetAttribute("InRound") or "Main"
end
local function fn4()
	local character5 = localPlayer.Character
	if not character5 then
		return
	end
	local v393, v394, v395 = character5:FindFirstChild("HumanoidRootPart"), character5:FindFirstChildOfClass("Humanoid"), (character5:FindFirstChild("Head"))
	if v393 and v394 and v395 and v394.Health > 0 then
		return character5, v393, v394, v395
	end
end
local function fn5()
	local v396 = req2 and req2._balls and req2._balls[fn3()]
	return v396 and v396.Zones or {}
end
local function fn6(a248)
	local vector3 = Vector3.new(a248.X, 0, a248.Z)
	return vector3.Magnitude > 0.001 and vector3.Unit or nil
end
local function fn7(a249, a250)
	return ((a249 - a250) * Vector3.new(1, 0, 1)).Magnitude
end
local t23 = {own = false, lastUsed = -1000, RADIUS = 30, SAFE = 36}
local t22 = {
	hits = 0,
	spikes = 0,
	serves = 0,
	misses = 0,
	dives = 0,
	sent = 0,
	rejected = 0,
	status = "Idle",
	lastKind = "-",
	lastQ = 0,
	kills = 0,
	lastKill = "-"
}
local v397 = "ClientRunTime"
local t21 = {ok = false, why = "self-test…", err = nil}
local function fn8()
	if not (debug.setmemorycategory and debug.getmemorycategory) then
		return false
	end
	pcall(debug.setmemorycategory, v397)
	local v398 = {pcall(debug.getmemorycategory)}
	local v399, v400 = v398[2], v398[1]
	return v400 and type(v399) == "string" and v399 ~= ""
end
task.spawn(function()
	if not (req2 and type(req2.Swing) == "function") then
		t21.why = "BallController.Swing not found"
		return
	end
	if not fn8() then
		t21.why = "executor has no debug.setmemorycategory"
		return
	end
	local v401, conn6 = nil, nil
	conn6 = RunService.Heartbeat:Connect(function()
		v401 = debug.getmemorycategory()
		if conn6 then
			conn6:Disconnect()
		end
	end)
	local clock3 = os.clock()
	while v401 == nil and os.clock() - clock3 < 2 do
		task.wait()
	end
	pcall(function()
		conn6:Disconnect()
	end)
	if type(v401) == "string" and v401 ~= "" then
		t21.ok, t21.why = true, "ok"
	else
		t21.why = "game threads don't inherit the memory category"
	end
end)
local function fn9()
	return t25.direct and t21.ok
end
local function fn10(a251, a252, ...)
	if not (a251 and type(a251[a252]) == "function") then
		t21.err = a252 .. " missing"
		return false
	end
	if not fn8() then
		t21.err = "memory category not set"
		return false
	end
	local v402 = nil
	pcall(function()
		if getthreadidentity then
			v402 = getthreadidentity()
		end
	end)
	pcall(function()
		if setthreadidentity then
			setthreadidentity(2)
		end
	end)
	local v403 = {pcall(a251[a252], a251, ...)}
	local v404, v405 = v403[1], v403[2]
	pcall(function()
		if setthreadidentity and v402 then
			setthreadidentity(v402)
		end
	end)
	if not v404 then
		t21.err = tostring(v405)
	end
	return v404
end
local function fn11()
	if isrbxactive then
		local v406 = {pcall(isrbxactive)}
		local v407 = v406[2]
		if v406[1] then
			return v407 == true
		end
	end
	if iswindowactive then
		local v408 = {pcall(iswindowactive)}
		local v409 = v408[2]
		if v408[1] then
			return v409 == true
		end
	end
	return true
end
local t20 = {
	noFocusLogged = 0,
	cache = {},
	at = -10,
	aliveAt = -10,
	aliveOk = false,
	seq = 0,
	CAS = game:GetService("ContextActionService"),
	DIGITS = {
		Zero = 48,
		One = 49,
		Two = 50,
		Three = 51,
		Four = 52,
		Five = 53,
		Six = 54,
		Seven = 55,
		Eight = 56,
		Nine = 57
	}
}
local function fn12(a253)
	local name = a253.Name
	if #name == 1 and name:match("%u") then
		return string.byte(name)
	end
	local v410 = name:match("^F(%d+)$")
	if v410 then
		return 111 + tonumber(v410)
	end
	return t20.DIGITS[name]
end
local function fn13(a254)
	if os.clock() - t20.at > 5 then
		t20.cache, t20.at = {}, (os.clock())
	end
	if t20.cache[a254] == nil then
		local v411 = false
		pcall(function()
			for k32, v412 in ipairs(t20.CAS:GetBoundActionInfo(a254).inputTypes or {}) do
				if typeof(v412) == "EnumItem" and v412.EnumType == Enum.KeyCode then
					local v413 = fn12(v412)
					if v413 then
						v411 = v413
						break
					end
				end
			end
		end)
		t20.cache[a254] = v411
	end
	return t20.cache[a254] or nil
end
local function fn14()
	if not t25.focusHelper then
		return false
	end
	if os.clock() - t20.aliveAt > 1 then
		t20.aliveAt, t20.aliveOk = os.clock(), false
		pcall(function()
			local v414 = tonumber(readfile("SOLOscripts/focus.alive"))
			t20.aliveOk = v414 ~= nil and math.abs(os.time() - v414) <= 4
		end)
	end
	return t20.aliveOk
end
local function fn15(a255)
	if fn11() then
		a255()
		return true
	end
	if not fn14() then
		return false
	end
	t20.seq = t20.seq + 1
	local v415 = tostring(os.time()) .. "-" .. t20.seq
	pcall(writefile, "SOLOscripts/focus.req", v415)
	local clock4 = os.clock()
	while os.clock() - clock4 < 0.3 and not fn11() do
		task.wait()
	end
	if not fn11() then
		pcall(writefile, "SOLOscripts/focus.done", v415)
		return false
	end
	a255()
	task.wait(0.06)
	pcall(writefile, "SOLOscripts/focus.done", v415)
	return true
end
local function fn16(a256)
	t21.synth = os.clock() + 0.3
	if keypress and keyrelease then
		pcall(keypress, a256)
		task.wait(0.03)
		pcall(keyrelease, a256)
	end
end
local function fn17()
	if fn9() then
		return fn10(req2, "Swing")
	end
	local v416 = fn13("HitBall")
	if v416 then
		return fn15(function()
			fn16(v416)
		end)
	end
	if not fn11() then
		return false
	end
	t21.synth = os.clock() + 0.3
	if mouse1press and mouse1release then
		pcall(mouse1press)
		task.wait(0.03)
		pcall(mouse1release)
	elseif mouse1click then
		pcall(mouse1click)
	end
	return true
end
local function fn18()
	if fn9() and v392 then
		return fn10(v392, "Activate", "Dive")
	end
	local v417 = fn13("Dive") or 69
	return fn15(function()
		fn16(v417)
	end)
end
local function fn19()
	if fn9() and v392 then
		return fn10(v392, "ActivateEquipped")
	end
	local v418 = fn13("Ability") or 82
	return fn15(function()
		fn16(v418)
	end)
end
local function fn20()
	return fn9() or fn11()
end
local function fn21()
	return fn9() and "direct" or "native focus=" .. tostring(fn11())
end
local v419 = 6
local function fn22(a257)
	return a257.Magnet ~= nil or a257.EndTime == math.huge or a257.EndTime ~= a257.EndTime
end
local function fn23(a258, a259)
	local t51 = {a258}
	if fn22(a258) then
		return t51
	end
	local v420 = fn5()
	local v421 = a258
	for i5 = 1, a259 do
		local v422 = nil
		if v421.Reflect then
			local v423 = {pcall(req.Bounce, v421)}
			v422 = v423[1] and v423[2] or nil
		else
			local v424, v425 = pcall(req.At, v421, v421.EndTime)
			local v426, v427 = false, nil
			if v424 then
				local v428 = {pcall(req.BounceTarget, v420, v425)}
				v426, v427 = v428[1], v428[2]
			end
			if v426 and v427 then
				local v429 = {pcall(req.BounceTo, v421, v427.Position)}
				v422 = v429[1] and v429[2] or nil
			end
		end
		if not v422 or fn22(v422) or v422.EndTime <= v421.EndTime then
			break
		end
		t51[#t51 + 1] = v422
		v421 = v422
	end
	return t51
end
local t19 = {st = nil, segs = nil, mods = nil}
local function fn24(a260)
	if not a260 or a260.Dead or a260.Server ~= nil then
		return nil
	end
	if t19.st ~= a260 then
		t19.st, t19.segs = a260, (fn23(a260, v419))
	end
	return t19.segs
end
local function fn25(a261, a262)
	local v430 = 1
	local v431 = #a261
	local v432 = 1
	for i6 = v430, v431, v432 do
		local v433 = a261[i6]
		if a262 < v433.EndTime or i6 == #a261 then
			return req.At(v433, a262)
		end
		v430 = v430 + v432
	end
end
local function fn26(a263)
	local v434 = a263[#a263]
	if fn22(v434) then
		return nil
	end
	local v435 = {pcall(req.At, v434, v434.EndTime)}
	local v436, v437 = v435[2], v435[1]
	if v437 and v436 then
		return req.Contain(v436), v434.EndTime
	end
end
local function fn27(a264)
	local v438 = fn24(a264)
	if not v438 then
		return nil
	end
	local v439 = {fn26(v438)}
	local v440, v441 = v439[1], v439[2]
	if v440 then
		return v440, v441, v438
	end
end
local function fn28(a265)
	local v443, v444 = {}, (fn5())
	for k33, v442 in ipairs(Players:GetPlayers()) do
		if v442 ~= localPlayer and v442.Character then
			local HumanoidRootPart = v442.Character:FindFirstChild("HumanoidRootPart")
			local Humanoid = v442.Character:FindFirstChildOfClass("Humanoid")
			local v445 = HumanoidRootPart and req.ZoneAt(v444, HumanoidRootPart.Position)
			if v445 and v445 ~= a265 and Humanoid and Humanoid.Health > 0 then
				v443[#v443 + 1] = {pos = HumanoidRootPart.Position, zone = v445, ws = Humanoid.WalkSpeed}
			end
		end
	end
	return v443
end
local function fn29(a266, a267, a268, a269, a270, a271)
	local v446 = {pcall(req.Inside, fn5(), a268, a269)}
	local v447 = v446[2]
	local v448 = v446[3]
	local v449 = v446[1]
	local v450 = v447
	local v451 = v448
	if not v449 or not v450 then
		v450, v451 = a268, a269
	end
	local v452 = {pcall(req.Hits[a266], a267.Multipliers, v450, v451, a270, a271 or 1, t19.mods and table.clone(t19.mods) or {Boost = 1})}
	local v453 = v452[2]
	local v454 = v452[1]
	local v455 = v453
	if not v454 or type(v455) ~= "table" then
		return nil
	end
	local v456 = fn23(v455, v419)
	local v457 = {fn26(v456)}
	return v457[1], v457[2], v456
end
local t18 = {LINE_SAFE = 4.5, LINE_SAFE_WALL = 6.5, RING = {}}
for i = 0, 7 do
	local v458 = i / 8 * math.pi * 2
	t18.RING[#t18.RING + 1] = Vector3.new(math.cos(v458), 0, math.sin(v458))
end
function t18.depth(a272, a273, a274)
	for k34, v459 in ipairs({1, 2, 2.5, 3.5, 5}) do
		for k35, v460 in ipairs(t18.RING) do
			local zoneAt = req.ZoneAt(a272, a273 + v460 * v459)
			if zoneAt and zoneAt ~= a274 then
				return v459
			end
		end
	end
	return 99
end
function t18.margin(a275, a276, a277)
	for k36, v461 in ipairs({1, 2, 3, 4.5, 6.5, 9}) do
		for k37, v462 in ipairs(t18.RING) do
			if req.ZoneAt(a275, a276 + v462 * v461) == a277 then
				return v461
			end
		end
	end
	return 99
end
function t18.intercept(a278, a279, a280, a281, a282)
	if #a282 == 0 then
		return nil
	end
	local v464 = a279 + 0.05
	while v464 < a280 - 0.03 do
		local v465 = {pcall(fn25, a278, v464)}
		local v466, v467 = v465[2], v465[1]
		if v467 and v466 then
			local zoneAt2 = req.ZoneAt(a281, v466)
			if zoneAt2 then
				for k38, v463 in ipairs(a282) do
					if v463.zone == zoneAt2 and fn7(v463.pos, v466) <= 9 and v466.Y - v463.pos.Y <= 9 then
						return v464 - a279
					end
				end
			end
		end
		v464 = v464 + 0.05
	end
	return nil
end
function t18.foeAtBall(a283, a284, a285, a286)
	for k39, v468 in ipairs({0, 0.4}) do
		local v470 = {pcall(req.At, a283, a284 + v468)}
		local v471, v472 = v470[2], v470[1]
		if v472 and v471 then
			local zoneAt3 = req.ZoneAt(a285, req.Contain(v471))
			if zoneAt3 and zoneAt3 ~= a286 then
				for k40, v469 in ipairs(Players:GetPlayers()) do
					local v473 = v469 ~= localPlayer and v469.Character
					local v474 = v473 and v473:FindFirstChild("HumanoidRootPart")
					local v475 = v473 and v473:FindFirstChildOfClass("Humanoid")
					if v474 and v475 and v475.Health > 0 and req.ZoneAt(a285, v474.Position) == zoneAt3 and fn7(v474.Position, v471) < 26 then
						return true
					end
				end
			end
		end
	end
	return false
end
function t18.crossesLow(a287, a288, a289, a290, a291)
	local v476 = false
	local v477 = 1
	local v478 = #a287
	local v479 = 1
	for i7 = v477, v478, v479 do
		if a287[i7].Reflect then
			v476 = true
			break
		end
		v477 = v477 + v479
	end
	local v480 = false
	local v481 = a288 + 0.1
	while v481 < a289 - 0.05 do
		local v482 = #a287
		local v483 = 1
		local v484 = #a287
		local v485 = 1
		for i8 = v483, v484, v485 do
			if v481 < a287[i8].EndTime then
				v482 = i8
				break
			end
			v483 = v483 + v485
		end
		local v486 = {pcall(fn25, a287, v481)}
		local v487, v488 = v486[2], v486[1]
		if v488 and v487 then
			if not (req.ZoneAt(a290, v487) == a291) then
				v480 = true
			elseif v480 or v482 >= 2 then
				local v489 = {pcall(req.Ground, v487)}
				local v490, v491 = v489[2], v489[1]
				if v487.Y - (v491 and v490 and v490.Y or v487.Y - 10) < 8 then
					return true, v476
				end
			end
		end
		v481 = v481 + 0.08
	end
	return false, v476
end
function t18.threat(a292, a293, a294)
	local clock5 = os.clock()
	local read = t18.read
	if read and read.st == a292 and clock5 - read.at < 0.1 then
		return read.land, read.who
	end
	local v494, v495 = nil, nil
	local v496 = fn24(a292)
	local v497 = {pcall(req.At, a292, a293)}
	local v498 = v497[2]
	local v499 = v497[1]
	local v500 = v498
	if v496 and v499 and v500 then
		local v501 = fn5()
		local zoneAt4 = req.ZoneAt(v501, req.Contain(v500))
		local v502, v503 = false, nil
		if zoneAt4 and zoneAt4 ~= a294 then
			local v504 = {pcall(req.CanTouch, a292, zoneAt4)}
			v502, v503 = v504[1], v504[2]
		end
		if zoneAt4 and zoneAt4 ~= a294 and not (v502 and v503 == false) then
			local v505, v506 = nil, nil
			for k41, v492 in ipairs(Players:GetPlayers()) do
				local v507 = v492 ~= localPlayer and v492.Character
				local v508 = v507 and v507:FindFirstChild("HumanoidRootPart")
				local v509 = v507 and v507:FindFirstChildOfClass("Humanoid")
				if v508 and v509 and v509.Health > 0 and req.ZoneAt(v501, v508.Position) == zoneAt4 then
					local magnitude2 = (v508.Position - v500).Magnitude
					if magnitude2 < 18 and (not v506 or magnitude2 < v506) then
						v505, v506 = {r = v508, h = v509, name = v492.Name}, magnitude2
					end
				end
			end
			if v505 then
				local v510 = fn6(v505.r.CFrame.LookVector)
				local v511 = v505.h.FloorMaterial == Enum.Material.Air
				local v512 = req.Ranges.Spike + req.Radius + (v511 and 1.5 or 4.5)
				local v513 = v505.r.Position + Vector3.new(0, 2, 0)
				local v514 = nil
				local v515 = nil
				local v516 = v514
				local v517 = v515
				local v518 = 0
				local v519 = 14
				local v520 = 1
				for i9 = v518, v519, v520 do
					local v521 = {pcall(fn25, v496, a293 + i9 * 0.05)}
					local v522, v523 = v521[2], v521[1]
					if v523 and v522 and (v522 - v513).Magnitude <= v512 then
						v516, v517 = v522, a293 + i9 * 0.05
						break
					end
					v518 = v518 + v520
				end
				if v510 and v516 then
					local v524 = (v511 or v516.Y - v505.r.Position.Y > 5) and "Spike" or "Bump"
					local zero = Vector3.zero
					local v525 = 0
					local v526 = zero
					local v527 = v525
					for k42, v493 in ipairs({0, 0.22, -0.22}) do
						local v528, v529 = math.cos(v493), (math.sin(v493))
						local v530 = {pcall(fn29, v524, a292, v516, Vector3.new(v510.X * v528 - v510.Z * v529, 0, v510.X * v529 + v510.Z * v528), v517, 1)}
						local v531, v532 = v530[2], v530[1]
						if v532 and v531 and req.ZoneAt(v501, v531) == a294 then
							local v533 = v493 == 0 and 2 or 1
							v526, v527 = v526 + v531 * v533, v527 + v533
						end
					end
					if v527 > 0 then
						v494, v495 = v526 / v527, v505.name
					end
				end
			end
		end
	end
	t18.read = {at = clock5, st = a292, land = v494, who = v495}
	return v494, v495
end
function t18.aggroDir(a295, a296, a297, a298, a299, a300)
	local v537, v538 = fn28(a298), (fn5())
	if #v537 == 0 then
		return nil
	end
	local t52 = {}
	local function fn163(a301, a302)
		local v539, v540 = math.cos(a302), (math.sin(a302))
		return Vector3.new(a301.X * v539 - a301.Z * v540, 0, a301.X * v540 + a301.Z * v539)
	end
	for k43, v534 in ipairs(v537) do
		local v541 = fn6(v534.pos - a297)
		if v541 then
			if t25.aggroBody then
				t52[#t52 + 1] = v541
			end
			if t25.aggroWall then
				t52[#t52 + 1] = fn163(v541, 0.45)
				t52[#t52 + 1] = fn163(v541, -0.45)
			end
		end
	end
	for i10 = 0, 15 do
		local v542 = i10 / 16 * math.pi * 2
		t52[#t52 + 1] = Vector3.new(math.cos(v542), 0, math.sin(v542))
	end
	local v543, v544 = nil, -math.huge
	for k44, v535 in ipairs(t52) do
		local v545 = {fn29(a295, a296, a297, v535, a299, a300)}
		local v546, v547, v548 = v545[1], v545[2], v545[3]
		if v546 then
			local zoneAt5 = req.ZoneAt(v538, v546)
			if zoneAt5 and zoneAt5 ~= a298 and not t18.crossesLow(v548, a299, v547, v538, a298) and t18.margin(v538, v546, a298) >= t18.LINE_SAFE then
				local huge = math.huge
				for k45, v536 in ipairs(v537) do
					huge = math.min(huge, fn7(v536.pos, v546))
				end
				local v549 = -huge * 3 - math.max(v547 - a299, 0.05) * 4
				if v549 > v544 then
					v543, v544 = v535, v549
				end
			end
		end
	end
	return v543
end
local function fn30(a303, a304, a305, a306, a307, a308, a309, a310, a311)
	local v552 = {fn29(a303, a304, a305, a309, a307, a308)}
	local v553, v554, v555 = v552[1], v552[2], v552[3]
	if not v553 then
		return nil
	end
	local zoneAt6 = req.ZoneAt(a311, v553)
	if not zoneAt6 or zoneAt6 == a306 then
		return nil
	end
	local v556 = {t18.crossesLow(v555, a307, v554, a311, a306)}
	local v557 = v556[2]
	if v556[1] then
		return nil
	end
	local margin = t18.margin(a311, v553, a306)
	if margin < (v557 and t18.LINE_SAFE_WALL or t18.LINE_SAFE) then
		return nil
	end
	local v558 = 0
	local intercept = t18.intercept(v555, a307, v554, a311, a310)
	if intercept then
		v558 = -200 - (0.6 - math.min(intercept, 0.6)) * 300
	end
	local v559 = 0
	if t23.own and os.clock() - t23.lastUsed > 45 then
		local v560, v561 = fn4()
		if v561 and fn7(v553, v561.Position) < t23.SAFE then
			v559 = -1000
		end
	end
	local max3 = math.max(v554 - a307, 0.05)
	local huge3 = 0
	if #a310 > 0 then
		huge3 = math.huge
		for k46, v550 in ipairs(a310) do
			huge3 = math.min(huge3, math.max(fn7(v550.pos, v553) - req.Ranges.Bump, 0) / math.max(v550.ws, 1) - max3)
		end
	end
	local v562 = zoneAt6:GetAttribute("Occupied") and 0 or -50
	local v563 = 0
	if #a310 > 0 then
		local huge2 = math.huge
		for k47, v551 in ipairs(a310) do
			huge2 = math.min(huge2, fn7(v551.pos, v553))
		end
		v563 = huge2 * 0.3
	end
	return huge3 * 18 - max3 + v562 + v559 + v563 + math.min(margin, 12) * 0.5 + v558
end
local function fn31(a312, a313, a314, a315, a316, a317, a318)
	local v568, v569 = fn28(a315), (fn5())
	local t53 = {}
	for k48, v564 in ipairs(a318 or {}) do
		t53[#t53 + 1] = v564
	end
	for i11 = 0, 23 do
		local v570 = i11 / 24 * math.pi * 2
		t53[#t53 + 1] = Vector3.new(math.cos(v570), 0, math.sin(v570))
	end
	for k49, v565 in ipairs(v568) do
		local v571 = fn6(v565.zone.Position - a314)
		if v571 then
			t53[#t53 + 1] = v571
		end
	end
	local v572, v573 = nil, -math.huge
	for k50, v566 in ipairs(t53) do
		local v574 = fn30(a312, a313, a314, a315, a316, a317, v566, v568, v569)
		if v574 and v574 > v573 then
			v572, v573 = v566, v574
		end
	end
	if v572 then
		return v572
	end
	local v575, v576 = nil, -1
	local v577, v578 = nil, -math.huge
	for k51, v567 in ipairs(t53) do
		local v579 = {fn29(a312, a313, a314, v567, a316, a317)}
		local v580, v581 = v579[1], v579[2]
		if v580 then
			if req.ZoneAt(v569, v580) ~= a315 then
				local v582 = t18.margin(v569, v580, a315) * 10 + (v581 - a316)
				if v582 > v576 then
					v575, v576 = v567, v582
				end
			end
			if v581 - a316 > v578 then
				v577, v578 = v567, v581 - a316
			end
		end
	end
	return v575 or v577
end
t18.AB = {
	name = nil,
	at = -10,
	SPIKE = {Superspike = true, Adrenaline = true},
	P = {
		Superspike = {Burst = 1.6, Decay = 3, MinSpeed = 60.9},
		Adrenaline = {Boost = 1.3, MinSpeed = 60.9}
	}
}
function t18.abName()
	local ab = t18.AB
	if os.clock() - ab.at < 3 then
		return ab.name
	end
	ab.at = os.clock()
	if ab.utils == nil then
		ab.utils = false
		pcall(function()
			ab.utils = v385.req(Shared.Utils:WaitForChild("AbilityUtils", 3)) or false
		end)
		pcall(function()
			local Abilities = Shared.Modules:FindFirstChild("Abilities")
			local v583 = Abilities and v385.req(Abilities:FindFirstChild("Superspike"))
			if type(v583) == "table" and tonumber(v583.Burst) then
				ab.P.Superspike = {Burst = v583.Burst, Decay = tonumber(v583.Decay) or 3, MinSpeed = tonumber(v583.MinSpeed) or 0}
			end
			local v584 = Abilities and v385.req(Abilities:FindFirstChild("Adrenaline"))
			if type(v584) == "table" and tonumber(v584.SpikeBoost) then
				ab.P.Adrenaline = {Boost = v584.SpikeBoost, MinSpeed = tonumber(v584.MinSpikeSpeed) or 0}
			end
		end)
	end
	local attribute2 = localPlayer:GetAttribute("PracticeAbility")
	if not attribute2 and ab.utils and type(ab.utils.Equipped) == "function" then
		local v585 = {pcall(ab.utils.Equipped, localPlayer)}
		local v586 = v585[2]
		if v585[1] then
			attribute2 = v586
		end
	end
	ab.name = type(attribute2) == "string" and attribute2 or nil
	return ab.name
end
function t18.abSpike()
	local abName = t18.abName()
	return abName ~= nil and t18.AB.SPIKE[abName] == true, abName
end
function t18.abMods(a319)
	if a319 ~= "Spike" or not (req2 and type(req2.HitModifiers) == "table") or next(req2.HitModifiers) == nil then
		return nil
	end
	local abName2 = t18.abName()
	local v588 = abName2 and t18.AB.SPIKE[abName2] and t18.AB.P[abName2]
	if not v588 then
		return nil
	end
	local t54 = {Boost = 1}
	for k52, v587 in pairs(v588) do
		t54[k52] = v587
	end
	return t54
end
function t18.foeTouch(a320, a321, a322, a323, a324, a325)
	local v590 = fn28(a325)
	if #v590 == 0 then
		return nil
	end
	local v591 = req.TeamCooldown or 0.35
	local v592 = req.Ranges.Spike + req.Radius + 4.5
	local v593 = a322
	while v593 <= a323 do
		local v594 = {pcall(fn25, a321, v593)}
		local v595, v596 = v594[2], v594[1]
		if v596 and v595 then
			local contain = req.Contain(v595)
			local zoneAt7 = req.ZoneAt(a324, contain)
			if zoneAt7 == a325 then
				return nil
			end
			if zoneAt7 and not (a320.HitZone == zoneAt7 and type(a320.HitAt) == "number" and v593 < a320.HitAt + v591) then
				local v597 = {pcall(req.CanTouch, a320, zoneAt7)}
				if not (v597[1] and v597[2] == false) then
					for k53, v589 in ipairs(v590) do
						if v589.zone == zoneAt7 then
							local v598 = math.max(v593 - a322 - 0.15, 0) * math.max(v589.ws or 16, 1)
							local max4 = math.max
							local v599 = fn7(v589.pos, contain)
							local v600 = max4(v599 - v598, 0)
							local v601 = contain.Y - (v589.pos.Y + 2)
							if v600 * v600 + v601 * v601 <= v592 * v592 then
								return v593 - a322, v589
							end
						end
					end
				end
			end
		end
		v593 = v593 + 0.03
	end
	return nil
end
function t18.spikeOk(a326, a327, a328, a329)
	local sok = t18.sok
	if sok and sok.st == a326 and os.clock() - sok.at < 0.25 then
		return sok.ok
	end
	local v604, v605 = fn28(a328), (fn5())
	local t55 = {}
	for i12 = 0, 23 do
		local v606 = i12 / 24 * math.pi * 2
		t55[#t55 + 1] = Vector3.new(math.cos(v606), 0, math.sin(v606))
	end
	for k54, v602 in ipairs(v604) do
		local v607 = fn6(v602.zone.Position - a327)
		if v607 then
			t55[#t55 + 1] = v607
		end
	end
	local v608 = false
	for k55, v603 in ipairs(t55) do
		local v609 = {pcall(fn30, "Spike", a326, a327, a328, a329, 1, v603, v604, v605)}
		if v609[1] and v609[2] then
			v608 = true
			break
		end
	end
	t18.sok = {st = a326, at = os.clock(), ok = v608}
	return v608
end
local function fn32(a330, a331, a332)
	local v612, v613 = nil, -math.huge
	for k56, v610 in ipairs(fn5()) do
		if v610 ~= a331 and v610:GetAttribute("Occupied") then
			local v614 = fn7(v610.Position, a330)
			local v615
			if a332 == "far" then
				v615 = v614
			else
				local huge4 = math.huge
				for k57, v611 in ipairs(fn28(a331)) do
					if v611.zone == v610 then
						huge4 = math.min(huge4, fn7(v611.pos, v610.Position))
					end
				end
				v615 = (huge4 == math.huge and 0 or huge4) * 10 + v614 * 0.1
			end
			if v615 > v613 then
				v612, v613 = v610, v615
			end
		end
	end
	return v612 and fn6(v612.Position - a330) or nil
end
local function fn33(a333, a334, a335, a336, a337, a338)
	local aimMode = v389.aimMode
	if aimMode == "facing" then
		return nil
	end
	if aimMode == "aggro" then
		local v616 = {pcall(t18.aggroDir, a333, a334, a335, a336, a337, a338)}
		local v617, v618 = v616[2], v616[1]
		if v618 and v617 then
			return v617
		end
		aimMode = "smart"
	end
	if aimMode == "smart" then
		local v619 = {pcall(fn31, a333, a334, a335, a336, a337, a338)}
		local v620, v621 = v619[2], v619[1]
		if v621 and v620 then
			return v620
		end
		aimMode = "enemy"
	end
	local v622 = fn32(a335, a336, aimMode)
	if v622 then
		local v623 = {pcall(fn30, a333, a334, a335, a336, a337, a338, v622, fn28(a336), fn5())}
		if v623[1] and v623[2] then
			return v622
		end
	end
	local v624 = {pcall(fn31, a333, a334, a335, a336, a337, a338, v622 and {v622} or nil)}
	return v624[1] and v624[2] or v622
end
local v625 = "SOLOscripts/VolleyBombLogs"
local t17 = {
	frames = {},
	events = {},
	maxFrames = 110,
	maxEvents = 90,
	round = 0,
	wins = 0,
	losses = 0,
	botRound = false,
	lastVerdict = "-",
	dbg = {},
	lastAbility = nil,
	lastDead = nil,
	winsAtStart = 0,
	roundStart = 0,
	rs = {swings = 0, sent = 0, hits = 0, spikes = 0, sets = 0, rejected = 0}
}
pcall(function()
	if not isfolder("SOLOscripts") then
		makefolder("SOLOscripts")
	end
	if not isfolder(v625) then
		makefolder(v625)
	end
end)
t17.sessionFile = v625 .. "/session_" .. os.date("%Y-%m-%d_%H-%M-%S") .. ".txt"
local function fn34(a339, a340)
	pcall(function()
		if appendfile and isfile and isfile(a339) then
			appendfile(a339, a340)
		elseif isfile and isfile(a339) then
			writefile(a339, readfile(a339) .. a340)
		else
			writefile(a339, a340)
		end
	end)
end
local function fn35(a341)
	if typeof(a341) ~= "Vector3" then
		return tostring(a341)
	end
	return string.format("(%.1f,%.1f,%.1f)", a341.X, a341.Y, a341.Z)
end
local function fn36(a342, a343)
	local v627 = a343 or 0
	local v628 = typeof(a342)
	if v628 == "Vector3" then
		return fn35(a342)
	elseif v628 == "Instance" then
		if a342:IsA("Player") then
			return "@" .. a342.Name
		end
		local v629 = {pcall(function()
			return a342:GetFullName()
		end)}
		return v629[1] and v629[2] or a342.ClassName
	elseif v628 == "table" then
		if v627 >= 2 then
			return "{…}"
		end
		local v630, v631 = {}, 0
		for k58, v626 in pairs(a342) do
			v631 = v631 + 1
			if v631 > 24 then
				v630[#v630 + 1] = "…"
				break
			end
			v630[#v630 + 1] = tostring(k58) .. "=" .. fn36(v626, v627 + 1)
		end
		return "{" .. table.concat(v630, ", ") .. "}"
	elseif v628 == "number" then
		return a342 % 1 == 0 and tostring(a342) or string.format("%.3f", a342)
	end
	return tostring(a342)
end
local clock = os.clock()
local function fn37()
	return string.format("%8.2f", os.clock() - clock)
end
local function fn38(a344, a345)
	if not (t25.blackBox and v387) then
		return
	end
	local format2 = string.format("[%s] %-10s %s", fn37(), a344, a345 or "")
	local events = t17.events
	events[#events + 1] = {t = os.clock(), kind = a344, line = format2}
	if #events > t17.maxEvents then
		table.remove(events, 1)
	end
	if t25.logAll then
		fn34(t17.sessionFile, format2 .. "\n")
	end
end
local function fn39(a346)
	if typeof(a346) == "Instance" then
		return a346.Name
	end
	return tostring(a346)
end
local t16 = {last = req2 and req2._lastHit or 0, pend = {}, want = nil}
local function fn40()
	local v632 = {pcall(function()
		return localPlayer:GetNetworkPing()
	end)}
	local v633, v634 = v632[2], v632[1]
	return v634 and type(v633) == "number" and v633 or 0
end
local function fn41()
	local rs = t17.rs
	return string.format("swings %d · sent %d · server hits %d (spike %d, set %d) · rejected %d", rs.swings, rs.sent, rs.hits, rs.spikes, rs.sets, rs.rejected)
end
local v635 = nil
pcall(function()
	v635 = v385.req(Shared.Controllers:FindFirstChild("EmoteController"))
end)
local t15 = {at = nil, untilT = 0, playing = false, count = 0, last = "-"}
local function fn42()
	if not t15.playing then
		return
	end
	t15.playing, t15.untilT = false, 0
	pcall(function()
		for k59, v636 in pairs(v635._tracks) do
			v636:Stop(0.15)
		end
	end)
end
local function fn43()
	if not (v635 and type(v635._tracks) == "table" and type(v635.Play) == "function") then
		return
	end
	local t56 = {}
	for v637 in pairs(v635._tracks) do
		t56[#t56 + 1] = v637
	end
	if #t56 == 0 then
		return
	end
	local v638 = t56[math.random(#t56)]
	if pcall(v635.Play, v635, v638) then
		t15.playing, t15.untilT = true, os.clock() + 1.4 + math.random() * 1.6
		t15.count, t15.last = t15.count + 1, (tostring(v638))
	end
end
local function fn44()
	if not (v387 and req2) then
		return
	end
	local v639 = req2._lastHit or 0
	if v639 > t16.last then
		t16.last = v639
		local _state = req2._state
		local want = t16.want
		if want and os.clock() - want.clock > 1 then
			want = nil
		end
		local v640 = _state and _state.Kind or want and want.kind or "?"
		local v641, v642 = fn4()
		local v643 = nil
		if _state then
			pcall(function()
				v643 = req.At(_state, v639)
			end)
		end
		local v644 = v642 and fn6(v642.CFrame.LookVector)
		t22.sent = t22.sent + 1
		t17.rs.sent = t17.rs.sent + 1
		t16.pend[#t16.pend + 1] = {
			kind = v640,
			t = v639,
			clock = os.clock(),
			vel = _state and _state.Velocity,
			origin = _state and _state.Origin
		}
		fn38("SENT", string.format("HitBall %s dir=%s pos=%s t=%.3f ball=%s vel=%s q=%s ping=%dms mode=%s", v640, fn35(v644), fn35(v642 and v642.Position), v639, fn35(v643), fn35(_state and _state.Velocity), _state and type(_state.Quality) == "number" and string.format("%.2f", _state.Quality) or want and string.format("%.2f", want.q or 0) or "-", math.floor(fn40() * 1000 + 0.5), fn21()))
	end
	local max5 = math.max(0.7, fn40() * 3 + 0.35)
	local v645 = #t16.pend
	local v646 = 1
	local v647 = -1
	for i13 = v645, v646, v647 do
		local v648 = t16.pend[i13]
		if os.clock() - v648.clock > max5 then
			table.remove(t16.pend, i13)
			t22.rejected = t22.rejected + 1
			t17.rs.rejected = t17.rs.rejected + 1
			if v648.kind ~= "Toss" then
				t22.status = "Server rejected " .. tostring(v648.kind)
			end
			fn38("REJECT", string.format("%s sent at t=%.3f — no server confirmation in %.2fs (ping %dms)", tostring(v648.kind), v648.t, max5, math.floor(fn40() * 1000 + 0.5)))
		end
		v645 = v645 + v647
	end
end
local function fn45(a347)
	if a347.HitBy ~= localPlayer or a347.Kind == nil then
		return
	end
	local v650 = tostring(a347.Kind)
	local v651, v652 = nil, nil
	for k60, v649 in ipairs(t16.pend) do
		if v649.kind == v650 then
			v651, v652 = v649, k60
			break
		end
	end
	if not v651 and #t16.pend > 0 then
		v651, v652 = t16.pend[1], 1
	end
	if v652 then
		table.remove(t16.pend, v652)
	end
	local v653 = type(a347.Quality) == "number" and a347.Quality or nil
	if v650 ~= "Toss" then
		t22.hits = t22.hits + 1
		t17.rs.hits = t17.rs.hits + 1
		if v650 == "Spike" then
			t22.spikes = t22.spikes + 1
			t17.rs.spikes = t17.rs.spikes + 1
		end
		if v650 == "Set" then
			t17.rs.sets = t17.rs.sets + 1
		end
		t22.lastKind, t22.lastQ = v650, v653 or 0
		t22.status = v650 == "Spike" and string.format("SPIKE q%.2f", v653 or 0) or v650
		if t25.autoBot and v389.emotes and v650 ~= "Set" and math.random() * 100 < t25.emoteChance then
			t15.at = os.clock() + 0.25 + math.random() * 0.35
		end
	end
	local v654, v655 = "-", "-"
	if v651 then
		pcall(function()
			v654 = string.format("%.1f", (a347.Velocity - v651.vel).Magnitude)
		end)
		pcall(function()
			v655 = string.format("%.1f", (a347.Origin - v651.origin).Magnitude)
		end)
	end
	fn38("HIT", string.format("%s CONFIRMED BY SERVER touch=%s q=%s origin=%s vel=%s speed=%.0f | confirm %s | client-vs-server: vel %s, origin %s", v650, tostring(a347.Hits), v653 and string.format("%.2f", v653) or "-", fn35(a347.Origin), fn35(a347.Velocity), typeof(a347.Velocity) == "Vector3" and a347.Velocity.Magnitude or 0, v651 and string.format("%dms", math.floor((os.clock() - v651.clock) * 1000 + 0.5)) or "n/a (not sent by this session)", v654, v655))
end
local v656, v657 = 0, nil
local function fn46(a348, a349)
	if not v657 then
		return
	end
	if os.clock() < v656 then
		a349.CFrame = CFrame.lookAt(a349.Position, a349.Position + v657)
	else
		v657 = nil
		a348.AutoRotate = true
	end
end
local t14 = {
	want = nil,
	serveAt = nil,
	lastAt = 0,
	cut = 0,
	seenHit = 0,
	seenRej = 0,
	streak = 0,
	spikes = 0,
	bumps = 0,
	last = "off",
	MARGIN = 0.3,
	LINE = 3,
	WAIT_STEPS = 9
}
local t13 = {dir = nil, until_ = 0, hooked = false, last = nil, lastAt = 0, src = "-", err = nil}
function t13.set(a350, a351)
	local v658 = t13
	local v659 = "dir"
	local v660 = t13
	local v661 = "until_"
	local v662 = a350
	v660[v661] = os.clock() + (a351 or 0.9)
	v658[v659] = v662
end
function t13.mouse(a352)
	local currentCamera2 = Workspace.CurrentCamera
	if not currentCamera2 then
		return nil
	end
	t13.uis = t13.uis or game:GetService("UserInputService")
	local mouseLocation2 = t13.uis:GetMouseLocation()
	local v664 = currentCamera2:ViewportPointToRay(mouseLocation2.X, mouseLocation2.Y)
	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	local t57 = {}
	for k61, v663 in ipairs(Players:GetPlayers()) do
		if v663.Character then
			t57[#t57 + 1] = v663.Character
		end
	end
	local v665 = req2._balls and req2._balls[fn3()]
	if v665 and v665.Part then
		t57[#t57 + 1] = v665.Part
	end
	raycastParams.FilterDescendantsInstances = t57
	local v666 = Workspace:Raycast(v664.Origin, v664.Direction * 2000, raycastParams)
	return fn6((v666 and v666.Position or v664.Origin + v664.Direction * 400) - a352)
end
function t13.pick(a353, a354, a355, a356, a357, a358)
	if t13.dir and os.clock() < t13.until_ then
		t13.src = "auto"
		return t13.dir
	end
	local freeAimMode = v389.freeAimMode
	if freeAimMode == "mouse" then
		t13.src = "mouse"
		return t13.mouse(a355)
	end
	if freeAimMode == "camera" then
		local currentCamera3 = Workspace.CurrentCamera
		t13.src = "camera"
		return currentCamera3 and fn6(currentCamera3.CFrame.LookVector) or nil
	end
	if a356 then
		local v667 = {pcall(fn33, a353, a354, a355, a356, a357, a358)}
		local v668, v669 = v667[2], v667[1]
		if v669 and v668 then
			t13.src = "smart"
			return v668
		end
	end
	return nil
end
t13.faceDir, t13.faceUntil = nil, 0
function t13.facing()
	return t13.faceDir and os.clock() < t13.faceUntil and t13.faceDir or nil
end
function t13.decoy(a359, a360, a361)
	local v672, v673 = nil, -1
	for k62, v670 in ipairs(fn5()) do
		if v670 ~= a361 then
			local v674, v675 = math.max(v670.Size.X / 2 - 2, 0), (math.max(v670.Size.Z / 2 - 2, 0))
			for k63, v671 in ipairs({
				Vector3.new(0, 0, 0),
				Vector3.new(v674, 0, v675),
				Vector3.new(-v674, 0, v675),
				Vector3.new(v674, 0, -v675),
				Vector3.new(-v674, 0, -v675)
			}) do
				local v676 = {pcall(function()
					return v670.CFrame:PointToWorldSpace(v671)
				end)}
				local v677 = v676[1] and fn6(v676[2] - a360)
				if v677 then
					local v678 = a359 and 1 - v677:Dot(a359) or 1
					if v670:GetAttribute("Occupied") then
						v678 = v678 + 0.25
					end
					if v678 > v673 then
						v672, v673 = v677, v678
					end
				end
			end
		end
	end
	return v672 or a359 and -a359 or nil
end
function t13.face(a362, a363)
	if not a362 then
		return
	end
	local v679 = t13
	local v680 = "faceDir"
	local v681 = t13
	local v682 = "faceUntil"
	local v683 = a362
	v681[v682] = os.clock() + (a363 or 0.6)
	v679[v680] = v683
end
function t13.hold(a364, a365)
	local facing = t13.facing()
	if facing then
		if a364.AutoRotate then
			a364.AutoRotate = false
		end
		a365.CFrame = CFrame.lookAt(a365.Position, a365.Position + facing)
	elseif t13.faceDir then
		t13.faceDir = nil
		a364.AutoRotate = true
	end
end
function t13.hook()
	if t13.hooked or not (req2 and type(req2.Hit) == "function") then
		return
	end
	local hit = req2.Hit
	function req2.Hit(a366, a367, a368, a369)
		local want2 = t14.want
		if v387 and t25.desyncBot and want2 and os.clock() < want2.until_ then
			local hit2 = t14.hit(a366, hit, want2, a369)
			if hit2 ~= nil then
				return hit2
			end
		end
		local v684, v685, pick = localPlayer.Character, nil, nil
		v685 = v684 and v684:FindFirstChild("HumanoidRootPart")
		local v686 = a366 and a366._state
		if v387 and v389.freeAim and v685 and v686 and not v686.Dead and v686.Server == nil then
			local v687 = fn2()
			local v688 = {pcall(function()
				return req.Contain(req.At(v686, v687))
			end)}
			local v689, v690 = v688[2], v688[1]
			if v690 and v689 then
				local v691, v692 = a367, 1
				pcall(function()
					local v693 = {req.Resolve(a367, v684.Head.Position, v689, req.Jump(v684, v685.Position), v686.Magnet == localPlayer)}
					v691, v692 = v693[1], v693[2]
				end)
				local v694 = {pcall(req.ZoneAt, fn5(), v685.Position)}
				pick = t13.pick(v691, v686, v689, v694[1] and v694[2] or nil, v687, v692)
			end
		end
		if not pick then
			return hit(a366, a367, a368, a369)
		end
		local cFrame = v685.CFrame
		v685.CFrame = CFrame.lookAt(cFrame.Position, cFrame.Position + pick)
		local v695 = {pcall(hit, a366, a367, a368, a369)}
		local v696 = v695[2]
		local v697 = v695[1]
		local v698 = v696
		v685.CFrame = cFrame
		if not v697 then
			t13.err = tostring(v698)
			return nil
		end
		if v698 then
			t13.last, t13.lastAt, t13.dir = pick, os.clock(), nil
		end
		return v698
	end
	t13.hooked = true
end
t13.hook()
local v699, v700, v701 = false, 0, nil
local function fn47(a370, a371, a372, a373, a374, a375, a376, a377)
	v699, v700 = true, (os.clock())
	local v702 = fn2()
	task.spawn(function()
		if v389.humanDelay > 0 and not a377 then
			task.wait(v389.humanDelay * (0.7 + math.random() * 0.6))
		end
		if a370 == "Spike" and v389.useAbility then
			local v703 = {t18.abSpike()}
			local v704 = v703[2]
			if v703[1] then
				fn19()
				task.wait(0.05)
				fn38("ABILITY", "activated before spike: " .. tostring(v704))
			end
		end
		local clock6 = os.clock()
		t19.mods = t18.abMods(a370)
		local v705 = {pcall(fn33, a370, a372, a373, a374, v702, a371)}
		local v706 = v705[2]
		local v707 = v705[1]
		local v708 = v706
		t19.mods = nil
		if not v707 then
			v708 = nil
		end
		t22.aimMax = math.max(t22.aimMax or 0, os.clock() - clock6)
		if v708 then
			if v389.freeAim then
				t13.set(v708, 0.9)
				if v389.fakeFace then
					t13.face(t13.decoy(v708, a373, a374), 0.6)
				end
			else
				v657, v656 = v708, os.clock() + 0.45
				a375.AutoRotate = false
				a376.CFrame = CFrame.lookAt(a376.Position, a376.Position + v708)
			end
		end
		local v709 = req2._lastHit or 0
		local v710, v711 = pcall(function()
			return (req.Reach(a370, a376.Position, localPlayer.Character) - req.At(a372, fn2())).Magnitude
		end)
		fn38("SWING", string.format("%s q=%.2f dist=%s aim=%s%s dir=%s status=%s", a370, a371 or 0, v710 and string.format("%.2f", v711) or "?", tostring(v389.aimMode), v389.freeAim and (v389.fakeFace and " free+fake" or " free") or " turn", v708 and fn35(v708) or "facing", t22.status))
		t17.rs.swings = t17.rs.swings + 1
		t16.want = {kind = a370, q = a371, clock = os.clock()}
		local v712 = req2._swingEnd or 0
		local v713 = fn17()
		task.wait(0.1)
		if not v713 or not ((req2._swingEnd or 0) ~= v712 or (req2._lastHit or 0) > v709) then
			fn38("NOINPUT", string.format("%s %s — game Swing did not start (%s%s)", a370, v713 and "sent" or "blocked", fn21(), not v713 and t21.err and " err=" .. t21.err or ""))
		end
		task.wait(0.25)
		if (req2._lastHit or 0) <= v709 then
			t22.misses = t22.misses + 1
			t22.status = "Swing missed"
			fn38("MISS", string.format("%s swing window ended — the game sent no HitBall", a370))
		end
		v699 = false
	end)
end
local function fn48()
	if not (v387 and req2 and req) then
		return
	end
	if t25.desyncBot then
		return
	end
	local v714 = {fn4()}
	local v715, v716, v717, v718 = v714[1], v714[2], v714[3], v714[4]
	if not v715 then
		return
	end
	fn46(v717, v716)
	t13.hold(v717, v716)
	if v699 then
		return
	end
	if not fn9() and (v389.autoHit or v389.autoServe) and not fn11() and fn14() and not fn13("HitBall") then
		t22.status = "Background: bind Hit to a key (F)"
		return
	end
	if not fn9() and (v389.autoHit or v389.autoServe) and not fn11() and not fn14() then
		t22.status = "Roblox not focused"
		if os.clock() - t20.noFocusLogged > 5 and localPlayer:GetAttribute("InRound") then
			t20.noFocusLogged = os.clock()
			fn38("NOFOCUS", "Roblox window is not active — clicks/keys paused")
		end
		return
	end
	local _state2 = req2._state
	if not _state2 or _state2.Dead then
		v701 = nil
		t22.status = "No ball"
		return
	end
	if req2.Busy and req2:Busy() then
		return
	end
	local v719 = fn2()
	local v720 = fn5()
	local zoneAt8 = req.ZoneAt(v720, v716.Position)
	if _state2.Server ~= nil then
		if _state2.Server ~= localPlayer then
			t22.status = "Serve: other"
			v701 = nil
			return
		end
		if not v389.autoServe then
			return
		end
		v701 = v701 or os.clock() + v389.serveDelay
		if os.clock() < v701 or os.clock() - v700 < 0.8 then
			t22.status = "Serving…"
			return
		end
		v700, v701, v699 = os.clock(), nil, true
		task.spawn(function()
			fn17()
			t22.serves = t22.serves + 1
			t22.status = "Served"
			fn38("SERVE", "toss (" .. fn21() .. ")")
			task.wait(0.3)
			v699 = false
		end)
		return
	end
	v701 = nil
	if not v389.autoHit then
		return
	end
	local contain2 = req.Contain(req.At(_state2, v719))
	if not zoneAt8 then
		t22.status = "Waiting"
		return
	end
	local function fn165(a378)
		return req.Ranges[a378] + req.Radius - v389.hitMargin
	end
	if req.ZoneAt(v720, contain2) ~= zoneAt8 then
		if not (v389.hitBump and v717.FloorMaterial ~= Enum.Material.Air) then
			t22.status = "Waiting"
			return
		end
		if v719 - (req2._lastBump or 0) < req.BumpCooldown or v719 - (req2._lastHit or 0) < req.HitCooldown then
			return
		end
		local v721 = fn24(_state2)
		if not v721 then
			t22.status = "Waiting"
			return
		end
		local reach2 = req.Reach("Bump", v716.Position, v715)
		local v722 = req.Ranges.Bump + req.Radius - 0.15
		local v723 = nil
		local v724 = false
		local v725 = nil
		local v726 = nil
		local v727 = v723
		local v728 = v724
		local v729 = v725
		local v730 = v726
		local v731 = 1
		local v732 = 13
		local v733 = 1
		for i14 = v731, v732, v733 do
			local contain3 = req.Contain(fn25(v721, v719 + i14 * 0.03))
			if req.ZoneAt(v720, contain3) == zoneAt8 then
				local magnitude4 = (reach2 - contain3).Magnitude
				if magnitude4 <= fn165("Bump") then
					v728, v729, v730 = true, contain3, i14 * 0.03
					break
				end
				if i14 <= 4 and magnitude4 <= v722 and not v727 then
					v727 = contain3
				end
			end
			v731 = v731 + v733
		end
		if v728 and v730 <= 0.25 then
			local v734, v735 = fn26(v721)
			if v735 and v735 - (v719 + v730) < 0.15 then
				fn47("Bump", 1, _state2, v729, zoneAt8, v717, v716, true)
				t22.status = "Pre-swing (brief entry)"
				return
			end
		end
		if v727 and not v728 then
			fn47("Bump", 1, _state2, v727, zoneAt8, v717, v716)
			t22.status = "Edge bump (skim)"
			return
		end
		t22.status = "Waiting"
		return
	end
	if _state2.HitZone and _state2.HitZone == zoneAt8 and _state2.HitBy ~= localPlayer and v719 - (_state2.HitAt or 0) < req.TeamCooldown then
		return
	end
	local v736 = {pcall(req.CanTouch, _state2, zoneAt8)}
	if v736[1] and v736[2] == false then
		t22.status = "Max touches"
		return
	end
	if v719 - (req2._lastHit or 0) < req.HitCooldown then
		return
	end
	local v737 = v717.FloorMaterial == Enum.Material.Air
	local v738 = _state2.Magnet == localPlayer
	local function fn164(a379)
		return req.Ranges[a379] + req.Radius - v389.hitMargin
	end
	if v737 then
		if req2._spiked then
			return
		end
		local jump = req.Jump(v715, v716.Position)
		local reach3 = req.Reach("Spike", v716.Position, v715)
		local v739 = {req.Resolve("Spike", v718.Position, contain2, jump, v738)}
		local v740 = v739[2]
		local v741 = v739[1]
		local v742 = v740
		if not ((reach3 - contain2).Magnitude <= fn164("Spike")) then
			t22.status = "Air: ball near"
			return
		end
		local v743 = 0.05
		local y = v716.AssemblyLinearVelocity.Y
		local vector32 = Vector3.new(0, y * v743 - 0.5 * Workspace.Gravity * v743 * v743, 0)
		local contain4 = req.Contain(req.At(_state2, v719 + v743))
		local v744, v745 = req.Resolve("Spike", v718.Position + vector32, contain4, req.Jump(v715, v716.Position + vector32), v738)
		local v746 = (reach3 + vector32 - contain4).Magnitude <= fn164("Spike")
		if v741 == "Spike" and v389.hitSpike then
			if v389.perfectSpike and v744 == "Spike" and v746 then
				if y > 1 and jump < 0.95 or (v742 or 0) < 0.97 and (v745 or 0) > (v742 or 0) then
					t22.status = "Spike aim…"
					return
				end
			end
			fn47("Spike", v742, _state2, contain2, zoneAt8, v717, v716)
			return
		end
		local at = req.At(_state2, v719 + 0.08)
		local v747 = (reach3 - at).Magnitude > fn164("Spike") or at.Y - v718.Position.Y < req.SpikeFloor
		if t25.aggroBot and t25.aggroSpikeOnly and v389.hitSpike then
			t22.status = v747 and "Aggro: spike or nothing" or "Rising…"
		elseif v747 or not v389.hitSpike then
			if v389.hitBump then
				fn47("Bump", 1, _state2, contain2, zoneAt8, v717, v716)
			end
		else
			t22.status = "Rising…"
		end
		return
	end
	if not v389.hitBump then
		return
	end
	if v719 - (req2._lastBump or 0) < req.BumpCooldown then
		return
	end
	local reach = req.Reach("Bump", v716.Position, v715)
	local v748 = req.Ranges.Bump + req.Radius - 0.15
	local v749 = fn164("Bump")
	local magnitude3 = (reach - contain2).Magnitude
	local v750 = fn24(_state2)
	local v751 = v750 and (reach - req.Contain(fn25(v750, v719 + 0.05))).Magnitude or magnitude3
	local v752 = fn40() * 1000
	local v753 = _state2.Velocity and _state2.Velocity.Magnitude or 0
	local min = 0
	if v752 >= 200 and v753 > 35 then
		min = math.min(2.5, (v752 - 150) / 100 + (v753 - 35) / 30)
	end
	local v754 = v749 - min
	local v755 = nil
	if v750 then
		local v756
		v756, v755 = fn26(v750)
	end
	local v757 = v755 ~= nil and v755 - v719 <= fn40() * 0.5 + 0.2
	if magnitude3 <= v754 or v757 and magnitude3 <= v748 then
		fn47("Bump", 1, _state2, contain2, zoneAt8, v717, v716, v757)
		return
	end
	if v757 and v750 then
		local v758 = 1
		local v759 = 10
		local v760 = 1
		for i15 = v758, v759, v760 do
			local v761 = v719 + i15 * 0.03
			if v761 > v755 then
				break
			end
			if (reach - req.Contain(fn25(v750, v761))).Magnitude <= v748 then
				fn47("Bump", 1, _state2, contain2, zoneAt8, v717, v716, true)
				t22.status = "Pre-swing (ball dying)"
				return
			end
			v758 = v758 + v760
		end
	end
	if magnitude3 <= v748 and v751 >= magnitude3 and (v752 < 200 or v753 <= 35) then
		fn47("Bump", 1, _state2, contain2, zoneAt8, v717, v716)
		t22.status = "Edge bump"
		return
	end
	t22.status = v752 >= 200 and v753 > 35 and string.format("Waiting (ping %dms, vel %.0f)", v752, v753) or "Ball near"
end
local v762, v763, v764 = nil, false, 0
local v765 = nil
local function fn49(a380, a381)
	if v763 then
		a380:MoveTo(a381.Position)
		v763 = false
	end
end
local function fn50(a382, a383, a384)
	local v766 = a382.CFrame:PointToObjectSpace(a383)
	local v767, v768 = a382.Size.X / 2 - a384, a382.Size.Z / 2 - a384
	return a382.CFrame:PointToWorldSpace(Vector3.new(math.clamp(v766.X, -v767, v767), v766.Y, math.clamp(v766.Z, -v768, v768)))
end
local function fn51(a385, a386, a387, a388)
	local v769 = fn50(a387, a388, 1.2)
	local v770 = fn7(v769, a386.Position)
	if v770 < 1.2 or not v763 and v770 < 2.5 then
		fn49(a385, a386)
		return
	end
	a385:MoveTo(Vector3.new(v769.X, a386.Position.Y, v769.Z))
	v763 = true
end
local function fn52(a389)
	local gravity = Workspace.Gravity
	local v771 = a389.UseJumpPower and a389.JumpPower or math.sqrt(2 * gravity * a389.JumpHeight)
	return v771 / gravity, v771 * v771 / (2 * gravity)
end
local function fn53(a390, a391, a392, a393, a394, a395, a396)
	local clamp6 = math.clamp(a390[#a390].EndTime - a391, 0, 6)
	local v772 = req.Ranges.Bump - 1
	local v773 = nil
	local v774 = nil
	local v775 = v773
	local y2 = v774
	for i16 = 0, math.floor(clamp6 / 0.04) do
		local v776 = a391 + i16 * 0.04
		local v777 = fn25(a390, v776)
		if y2 and v777.Y < y2 and req.ZoneAt(a394, v777) == a395 then
			local v778 = v777.Y - a393.Position.Y
			if v778 <= 2.5 and v778 >= -3 then
				v775 = v777
				if fn7(v777, a392.Position) - v772 <= a396 * (v776 - a391) + 0.5 then
					return v777, true
				end
			end
		end
		y2 = v777.Y
	end
	return v775, false
end
local v779 = 0.5
local v780 = -10
local function fn54(a397)
	local clamp7 = math.clamp(a397 / v779, 0, 1)
	return 0.82 * v779 * (30 * clamp7 + 30 * (1 - (1 - clamp7) ^ 3))
end
local function fn55(a398, a399, a400, a401, a402, a403)
	local endTime = a398[#a398].EndTime
	local v781 = a400.Position.Y + (2.5 - a400.Size.Y / 2 - a401.HipHeight)
	local v782, v783 = 4 + req.Radius, 1.6 + req.Radius
	local v784 = "nozone"
	local function fn166(a404, a405)
		local v786 = fn7(a404, a400.Position)
		local v787 = fn54(a405) + 2
		local v788 = fn54(math.max(a405 - 0.2, 0)) + 2
		local v789 = a404.Y - v781
		if v789 > v782 - 0.5 or v789 < -v782 + 0.5 then
			v784 = "height"
			return nil
		end
		if v786 > v787 + v783 - 0.6 then
			v784 = "far"
			return nil
		end
		if v786 < v788 - v783 then
			v784 = "early"
			return nil
		end
		local v790 = fn6(a404 - a400.Position)
		if not v790 then
			v784 = "nodir"
			return nil
		end
		local raycastParams2 = RaycastParams.new()
		raycastParams2.FilterType = Enum.RaycastFilterType.Exclude
		local t58 = {req2._part}
		for k64, v785 in ipairs(Players:GetPlayers()) do
			if v785.Character then
				t58[#t58 + 1] = v785.Character
			end
		end
		raycastParams2.FilterDescendantsInstances = t58
		raycastParams2.RespectCanCollide = true
		pcall(function()
			raycastParams2.CollisionGroup = a400.CollisionGroup
		end)
		local v791 = {pcall(Workspace.Spherecast, Workspace, a400.Position, 1, v790 * (math.max(v786 - 4, 1) + 1), raycastParams2)}
		if v791[1] and v791[2] then
			v784 = "blocked"
			return nil
		end
		return v790
	end
	local v792 = 2
	local v793 = 10
	local v794 = 1
	for i17 = v792, v793, v794 do
		local v795 = i17 * 0.03
		local v796 = a399 + v795
		if v796 >= endTime then
			break
		end
		local v797 = fn25(a398, v796)
		if req.ZoneAt(a402, v797) == a403 then
			local v798 = fn166(v797, v795)
			if v798 then
				return v798, v795
			end
		end
		v792 = v792 + v794
	end
	local v799 = endTime - a399
	if v799 >= 0.06 and v799 <= 0.33 then
		local v800 = fn26(a398)
		if v800 and req.ZoneAt(a402, v800) == a403 then
			local v801 = fn166(v800, v799)
			if v801 then
				return v801, v799
			end
		end
	end
	t18.diveWhy = v784
	return nil
end
local function fn56(a406, a407)
	local v802 = a406.HitZone == a407 and (tonumber(a406.Hits) or 0) or 0
	local v803 = {pcall(req.GetMaxHits)}
	return v802 + 1 < (v803[1] and tonumber(v803[2]) or 4)
end
function t18.bumpSoon(a408, a409, a410, a411, a412)
	local character6 = localPlayer.Character
	if not (a408 and character6) then
		return false
	end
	local v804 = {pcall(req.Reach, "Bump", a410.Position, character6)}
	local v805 = v804[2]
	local v806 = v804[1]
	local v807 = v805
	if not v806 or not v807 then
		return false
	end
	local v808 = req.Ranges.Bump + req.Radius - 0.3
	local v809 = 1
	local v810 = 20
	local v811 = 1
	for i18 = v809, v810, v811 do
		local v812 = {pcall(fn25, a408, a409 + i18 * 0.02)}
		local v813, v814 = v812[2], v812[1]
		if v814 and v813 then
			local contain5 = req.Contain(v813)
			if req.ZoneAt(a411, contain5) == a412 and (v807 - contain5).Magnitude <= v808 then
				return true
			end
		end
		v809 = v809 + v811
	end
	return false
end
local function fn57(a413, a414, a415)
	v699 = true
	v780 = os.clock()
	task.spawn(function()
		a413:MoveTo(a414.Position + a415 * 30)
		a414.CFrame = CFrame.lookAt(a414.Position, a414.Position + a415)
		RunService.Heartbeat:Wait()
		local v815 = fn18()
		fn38("DIVE", string.format("dir=%s from=%s", fn35(a415), fn35(a414.Position)))
		task.wait(0.12)
		if not (req2 and req2._diving) then
			fn38("NOINPUT", string.format("Dive %s — dive did not start (%s%s)", v815 and "sent" or "blocked", fn21(), not v815 and t21.err and " err=" .. t21.err or ""))
		end
		t22.dives = t22.dives + 1
		t22.status = "DIVE"
		local clock7 = os.clock()
		while os.clock() - clock7 < v779 + 0.1 do
			if os.clock() - clock7 > 0.15 and not (req2 and req2._diving) then
				break
			end
			task.wait()
		end
		v699 = false
	end)
end
local function fn58(a416)
	local t59 = {}
	for k65, v816 in ipairs(Players:GetPlayers()) do
		if v816 ~= localPlayer and v816.Character then
			local HumanoidRootPart2 = v816.Character:FindFirstChild("HumanoidRootPart")
			local Humanoid2 = v816.Character:FindFirstChildOfClass("Humanoid")
			if HumanoidRootPart2 and Humanoid2 and Humanoid2.Health > 0 and req.ZoneAt({a416}, HumanoidRootPart2.Position) then
				t59[#t59 + 1] = {pos = HumanoidRootPart2.Position, ws = Humanoid2.WalkSpeed, name = v816.Name}
			end
		end
	end
	return t59
end
local function fn59(a417)
	if not v389.teamPlay then
		return a417.Position, 0.3
	end
	local v818 = fn58(a417)
	if #v818 == 0 then
		return a417.Position, 0.3
	end
	local zero2 = Vector3.zero
	for k66, v817 in ipairs(v818) do
		zero2 = zero2 + v817.pos
	end
	local v819 = math.min(a417.Size.X, a417.Size.Z) * 0.24
	local position4 = a417.Position
	local v820 = fn6(a417.Position - zero2 / #v818) or Vector3.new(0, 0, 1)
	return position4 + v820 * v819, 0.14
end
local t12 = {target = nil, zone = nil, nextAt = 0, ox = 0, oz = 0}
local function fn60(a418, a419, a420, a421, a422)
	local v821 = {fn59(a420)}
	local v822, min2 = v821[1], v821[2]
	if a421 ~= nil and not a421.Dead and a421.Server == nil then
		local v823 = {pcall(t18.threat, a421, a422, a420)}
		local v824, v825, v826 = v823[2], v823[3], v823[1]
		if v826 and v824 then
			v822 = a420.Position:Lerp(Vector3.new(v824.X, a420.Position.Y, v824.Z), 0.85)
			min2 = 0.02
			t22.status = "Reading " .. tostring(v825)
			if os.clock() - (t18.readLog or 0) > 1 then
				t18.readLog = os.clock()
				fn38("READ", string.format("%s aims at %s → cover", tostring(v825), fn35(v824)))
			end
		else
			local v827 = {pcall(req.At, a421, a422)}
			local v828, v829 = v827[2], v827[1]
			local v830 = v829 and v828 and fn6(v828 - a420.Position)
			if v830 then
				v822 = v822 + v830 * (math.min(a420.Size.X, a420.Size.Z) * 0.18)
			end
			min2 = math.min(min2, 0.08)
		end
	end
	if not v389.humanize then
		fn51(a418, a419, a420, v822)
		return
	end
	local clock8 = os.clock()
	if clock8 >= t12.nextAt or t12.zone ~= a420 then
		t12.ox, t12.oz = math.random() * 2 - 1, math.random() * 2 - 1
		t12.zone = a420
		t12.nextAt = clock8 + 2 + math.random() * 3
	end
	t12.target = v822 + a420.CFrame:VectorToWorldSpace(Vector3.new(t12.ox * a420.Size.X * min2, 0, t12.oz * a420.Size.Z * min2))
	fn51(a418, a419, a420, t12.target)
	if v763 or v657 or t13.facing() then
		return
	end
	if a421 and not a421.Dead then
		local v831 = {pcall(req.At, a421, a422)}
		local v832, v833 = v831[2], v831[1]
		local v834 = v833 and v832 and fn6(v832 - a419.Position)
		if v834 then
			local lookAt = CFrame.lookAt(a419.Position, a419.Position + v834)
			local v835 = a419
			local v836 = "CFrame"
			local cFrame2 = a419.CFrame
			v835[v836] = cFrame2:Lerp(lookAt, 0.12)
		end
	end
end
local v837 = nil
local function fn61(a423, a424)
	if not v389.fleeShockwave then
		return false
	end
	local Shockwave = Workspace:FindFirstChild("Shockwave")
	if not (Shockwave and Shockwave:IsA("BasePart")) then
		v837 = nil
		return false
	end
	local position5 = Shockwave.Position
	local v838 = fn7(a424.Position, position5)
	if v838 > t23.SAFE + 6 then
		return false
	end
	local v839 = position5 + (fn6(a424.Position - position5) or Vector3.new(1, 0, 0)) * (t23.SAFE + 8)
	a423:MoveTo(Vector3.new(v839.X, a424.Position.Y, v839.Z))
	v763 = true
	t22.status = "Fleeing shockwave"
	if v837 ~= Shockwave then
		v837 = Shockwave
		fn38("SHOCKWAVE", string.format("flee: center=%s dist=%.1f size=%.1f", fn35(position5), v838, Shockwave.Size.X))
	end
	return true
end
local t11 = {target = nil, untilT = 0}
local conn3 = Workspace.ChildAdded:Connect(function(a425)
	if a425.Name ~= "Portal" or not a425:IsA("Model") then
		return
	end
	task.defer(function()
		if not v387 then
			return
		end
		local v840 = req2 and req2._state
		if not (v840 and v840.Dead) then
			return
		end
		local v841 = {pcall(a425.GetPivot, a425)}
		local v842 = v841[2]
		local v843 = v841[1]
		local v844 = v842
		if not v843 then
			return
		end
		local v845, v846 = v844.Position, -v844.RightVector
		if v846.Y > -0.2 then
			v846 = -v846
		end
		if v846.Y > -0.2 then
			return
		end
		local v847 = fn5()
		local v848, v849 = fn4()
		local v850 = v849 and (req.ZoneAt(v847, v849.Position) or v762)
		local zoneAt9 = req.ZoneAt(v847, v845)
		local v851 = {pcall(req.Ground, v845)}
		local v852, v853 = v851[2], v851[1]
		local v854 = v845 + v846 * ((v845.Y - ((v853 and v852 and v852.Y or v845.Y - 12) + 4)) / -v846.Y)
		if v849 and zoneAt9 and zoneAt9 == v850 then
			t11.target, t11.untilT = v854, os.clock() + 2.4
			fn38("PORTAL", string.format("EXIT IN MY ZONE at %s dir=%s → covering %s (%.1f st away)", fn35(v845), fn35(v846), fn35(v854), fn7(v854, v849.Position)))
		else
			fn38("PORTAL", string.format("exit at %s — not my zone", fn35(v845)))
		end
	end)
end)
local function fn62()
	if not v387 then
		return
	end
	local v855 = {fn4()}
	local v856 = v855[2]
	local v857 = v855[3]
	local v858 = v855[4]
	local v859 = v855[1]
	local v860 = v856
	local v861 = v857
	local v862 = v858
	if not v859 then
		return
	end
	if fn61(v861, v860) then
		return
	end
	local v863 = fn5()
	local zoneAt10 = req.ZoneAt(v863, v860.Position)
	if zoneAt10 then
		v762 = zoneAt10
	elseif v762 and not v762.Parent then
		v762 = nil
	end
	local v864 = zoneAt10 or v762
	local v865 = req2 and req2._state
	if not v864 then
		if v763 then
			fn49(v861, v860)
		end
		return
	end
	local v866 = fn2()
	if t25.desyncBot then
		t14.move(v861, v860, v864, v865, v866)
		return
	end
	if t11.target then
		if os.clock() > t11.untilT or v865 and not v865.Dead then
			t11.target = nil
		elseif v389.autoMove then
			t22.status = "Portal: covering exit"
			fn51(v861, v860, v864, t11.target)
			return
		end
	end
	if v389.autoMove and v865 and not v865.Dead and v865.Magnet and v865.Magnet ~= localPlayer then
		local v867 = {pcall(t18.threat, v865, v866, v864)}
		local v868, v869, v870 = v867[2], v867[3], v867[1]
		if v870 and v868 then
			t22.status = "Magnet: reading " .. tostring(v869)
			fn51(v861, v860, v864, v864.Position:Lerp(Vector3.new(v868.X, v864.Position.Y, v868.Z), 0.7))
		else
			t22.status = "Magnet: hold position"
			fn51(v861, v860, v864, (fn59(v864)))
		end
		return
	end
	local v871, v872 = nil, nil
	if v865 and not v865.Dead and v865.Server == nil and not fn22(v865) then
		local v873, v874
		v873, v874, v871 = fn27(v865)
		v872 = v873
	end
	local v875 = v865 and v865.HitBy == localPlayer and v866 - (v865.HitAt or 0) < 0.15
	local v876 = v872 and req.ZoneAt(v863, v872) == v864 and not v875
	if not v876 then
		t17.dbg.land, t17.dbg.canWalk, t17.dbg.divePlan = v872, nil, nil
	end
	local v877 = false
	if v865 and (t15.at or t15.playing) then
		v877 = v865.HitBy ~= nil and v865.HitBy ~= localPlayer or t18.foeAtBall(v865, v866, v863, v864)
	end
	if v876 or v877 or not localPlayer:GetAttribute("InRound") then
		t15.at = nil
		fn42()
	elseif t15.at and os.clock() >= t15.at then
		t15.at = nil
		if v389.emotes and v861.FloorMaterial ~= Enum.Material.Air then
			fn49(v861, v860)
			fn43()
		end
	end
	if t15.playing then
		if os.clock() >= t15.untilT then
			fn42()
		else
			t22.status = "Emote"
			fn49(v861, v860)
			return
		end
	end
	if v389.autoMove then
		if v876 and v865.Tornado then
			t17.dbg.land, t17.dbg.canWalk = v872, true
			t22.status = "Tornado → target"
			fn51(v861, v860, v864, v872)
		elseif v876 then
			local v878 = {fn53(v871, v866, v860, v862, v863, v864, v861.WalkSpeed)}
			local v879, v880 = v878[1], v878[2]
			t17.dbg.land, t17.dbg.canWalk, t17.dbg.ip = v872, v880, v879
			if not v880 and v389.autoDive and not v699 and not (req2 and req2._diving) and v861.FloorMaterial ~= Enum.Material.Air and os.clock() - v780 > v779 + 0.25 and os.clock() - v764 > 0.8 and req.CanTouch(v865, v864) then
				local v881 = nil
				if t18.bumpSoon(v871, v866, v860, v863, v864) then
					t17.dbg.divePlan = "bump-instead"
				elseif fn56(v865, v864) then
					v881 = fn55(v871, v866, v860, v861, v863, v864)
					t17.dbg.divePlan = v881 ~= nil and true or t18.diveWhy or false
				else
					t17.dbg.divePlan = "last-touch"
				end
				if v881 then
					fn57(v861, v860, v881)
					return
				end
			end
			if v765 and os.clock() - v764 < 0.75 then
				t22.status = "Spike jump"
				fn51(v861, v860, v864, v765)
			else
				fn51(v861, v860, v864, v879 or v872)
			end
		elseif t25.autoBot or t25.aggroBot then
			fn60(v861, v860, v864, v865, v866)
		elseif not v389.moveOnlyMine and v872 then
			fn51(v861, v860, v864, v872)
		elseif v763 then
			fn49(v861, v860)
		end
	elseif v763 then
		fn49(v861, v860)
	end
	if v389.autoJump and v389.autoHit and v389.hitSpike and v871 and v876 and v861.FloorMaterial ~= Enum.Material.Air and os.clock() - v764 > 0.7 and not v699 and req.CanTouch(v865, v864) then
		local v882 = {fn52(v861)}
		local v883, v884 = v882[1], v882[2]
		local v885 = v862.Position.Y + v884
		local v886 = req.Ranges.Spike + req.Radius - 0.9
		local v887 = {pcall(t18.foeTouch, v865, v871, v866, v866 + v883 + 0.03, v863, v864)}
		local v888, v889 = v887[2], v887[1]
		if v889 and v888 then
			v883 = nil
			if os.clock() - (t18.baitLog or 0) > 1 then
				t18.baitLog = os.clock()
				fn38("NOJUMP", string.format("a foe can touch it in %.2fs before it reaches us → no spike jump", v888))
			end
		end
		local v890 = -1
		local v891 = 1
		local v892 = 1
		for i19 = v890, v891, v892 do
			if not v883 then
				t22.status = "Wait: their touch"
				break
			end
			local v893 = v866 + v883 + i19 * 0.03
			local v894 = fn25(v871, v893)
			local v895 = v894.Y - v885
			if req.ZoneAt(v863, v894) == v864 and t18.depth(v863, v894, v864) >= 5 and v895 >= -0.3 and v895 <= 3 then
				if (Vector3.new(v860.Position.X, v885, v860.Position.Z) - v894).Magnitude <= v886 then
					if not t18.spikeOk(v865, v894, v864, v893) then
						t22.status = "No safe spike here: bump"
						if os.clock() - (t18.sokLog or 0) > 1 then
							t18.sokLog = os.clock()
							fn38("NOSPIKE", string.format("no safe spike direction from %s → bump instead", fn35(v894)))
						end
						break
					end
					v861:ChangeState(Enum.HumanoidStateType.Jumping)
					v764, v765 = os.clock(), v894
					fn38("JUMP", string.format("spike jump: apex in %.2fs ball@apex=%s up=%.2f", v883, fn35(v894), v895))
					break
				end
			end
			v890 = v890 + v892
		end
	end
end
function t14.cap()
	return math.clamp((tonumber(t25.dsyLie) or 13) - t14.cut, 0, 14)
end
function t14.reach()
	return t14.cap() + req.Ranges.Bump + req.Radius - t14.MARGIN
end
function t14.lift(a426, a427)
	local v896, v897 = req.Jump(a426, a427), (req.Jump(a426, a427 + Vector3.new(0, 1, 0)))
	local v898 = v897 - v896
	if v898 <= 0.0001 then
		return 7
	end
	return math.max((req.SpikeMinJump + 0.05 - v896) / v898, 0)
end
function t14.solve(a428, a429, a430, a431, a432, a433, a434, a435)
	local v899, v900 = a430.Position, a431.Position - a430.Position
	local v901 = a432.Magnet == localPlayer
	local v902 = req.Ranges[a428] + req.Radius - t14.MARGIN
	local vector34
	if a428 == "Spike" then
		local v903 = v901 and v899.Y or v899.Y + t14.lift(a429, v899)
		local v904 = a433.Y - v900.Y + 0.1
		if v903 > v904 then
			return nil
		end
		local clamp8 = math.clamp(a433.Y - v900.Y - 1.5, v903, v904)
		local v905 = a433.Y - (clamp8 + v900.Y)
		local v906 = v902 * v902 - v905 * v905
		if v906 <= 0 then
			return nil
		end
		local sqrt = math.sqrt(v906)
		local vector33 = Vector3.new(a433.X - v899.X, 0, a433.Z - v899.Z)
		local magnitude6 = vector33.Magnitude
		vector34 = Vector3.new(v899.X, clamp8, v899.Z)
		if magnitude6 > sqrt then
			vector34 = vector34 + vector33.Unit * (magnitude6 - sqrt + 0.3)
		end
	else
		local magnitude7 = (a433 - v899).Magnitude
		vector34 = magnitude7 > v902 and v899 + (a433 - v899).Unit * (magnitude7 - v902 + 0.3) or v899
	end
	local magnitude5 = (vector34 - v899).Magnitude
	if magnitude5 > t14.cap() then
		return nil
	end
	if req.ZoneAt(a434, vector34) ~= a435 then
		return nil
	end
	local v907 = {pcall(req.Resolve, a428, vector34 + v900, a433, req.Jump(a429, vector34), v901)}
	local v908 = v907[3]
	if not v907[1] or v907[2] ~= a428 then
		return nil
	end
	if ((a428 == "Spike" and vector34 + v900 or vector34) - a433).Magnitude > v902 then
		return nil
	end
	return vector34, v908 or 1, magnitude5
end
function t14.soon(a436, a437, a438, a439, a440, a441, a442)
	local v909 = fn24(a439)
	if not v909 then
		return false
	end
	local v910, v911 = fn26(v909)
	local v912 = 2
	local v913 = 13
	local v914 = 1
	for i20 = v912, v913, v914 do
		local v915 = a440 + i20 * 0.03
		if v911 and v915 > v911 - 0.12 then
			return false
		end
		local v916 = {pcall(function()
			return req.Contain(fn25(v909, v915))
		end)}
		local v917, v918 = v916[2], v916[1]
		if v918 and v917 and req.ZoneAt(a441, v917) == a442 then
			local v919 = {t14.solve("Spike", a436, a437, a438, a439, v917, a441, a442)}
			if v919[1] and (v919[2] or 0) >= 0.99 then
				local v920 = {pcall(t18.spikeOk, a439, v917, a442, v915)}
				if not v920[1] or v920[2] then
					return true
				end
			end
		end
		v912 = v912 + v914
	end
	return false
end
function t14.nearLine(a443, a444, a445)
	for k67, v921 in ipairs({0.75, 1.5, 2.25, t14.LINE}) do
		for k68, v922 in ipairs(t18.RING) do
			local zoneAt11 = req.ZoneAt(a443, a444 + v922 * v921)
			if zoneAt11 and zoneAt11 ~= a445 then
				return true
			end
		end
	end
	return false
end
function t14.later(a446, a447, a448, a449, a450, a451, a452, a453, a454)
	local v923 = fn24(a449)
	if not v923 then
		return false
	end
	local v924 = 1
	local wait_steps = t14.WAIT_STEPS
	local v925 = 1
	for i21 = v924, wait_steps, v925 do
		local v926 = a450 + i21 * 0.05
		if a451 and v926 > a451 - 0.3 then
			return false
		end
		local v927 = {pcall(function()
			return req.Contain(fn25(v923, v926))
		end)}
		local v928, v929 = v927[2], v927[1]
		if not (v929 and v928) or req.ZoneAt(a452, v928) ~= a453 then
			return false
		end
		if not t14.nearLine(a452, v928, a453) then
			local v930 = {t14.solve(a454, a446, a447, a448, a449, v928, a452, a453)}
			if v930[1] and (v930[2] or 0) >= (a454 == "Spike" and 0.99 or 0.9) then
				return true
			end
		end
		v924 = v924 + v925
	end
	return false
end
function t14.plan(a455, a456, a457, a458, a459, a460, a461)
	if a458.Magnet and a458.Magnet ~= localPlayer then
		return nil, "Their magnet"
	end
	local v931 = {pcall(function()
		return req.Contain(req.At(a458, a459))
	end)}
	local v932, v933 = v931[2], v931[1]
	if not (v933 and v932) then
		return nil, "Waiting"
	end
	if req.ZoneAt(a460, v932) ~= a461 then
		return nil, "Their half"
	end
	if a458.HitZone and a458.HitZone == a461 and a458.HitBy ~= localPlayer and a459 - (a458.HitAt or 0) < req.TeamCooldown then
		return nil, "Team cooldown"
	end
	local v934 = {pcall(req.CanTouch, a458, a461)}
	if v934[1] and v934[2] == false then
		return nil, "Max touches"
	end
	local v935, v936 = fn27(a458)
	local v937 = v936 ~= nil and v936 - a459 < 0.5 or false
	local t60 = nil
	if t25.dsySpike then
		local v938 = {t14.solve("Spike", a455, a456, a457, a458, v932, a460, a461)}
		local v939, v940, v941 = v938[1], v938[2], v938[3]
		if v939 and (v940 or 0) >= 0.99 then
			local v942 = {pcall(t18.spikeOk, a458, v932, a461, a459)}
			if not v942[1] or v942[2] or v937 then
				t60 = {kind = "Spike", q = v940, pos = v939, bp = v932, lie = v941}
			end
		elseif not v937 and t14.soon(a455, a456, a457, a458, a459, a460, a461) then
			return nil, "Holding for the spike"
		end
	end
	if not t60 then
		local v943 = {t14.solve("Bump", a455, a456, a457, a458, v932, a460, a461)}
		local v944, v945, v946 = v943[1], v943[2], v943[3]
		if v944 then
			t60 = {kind = "Bump", q = v945, pos = v944, bp = v932, lie = v946}
		end
	end
	if not t60 then
		return nil, string.format("Out of reach (%.0f st)", (v932 - a456.Position).Magnitude)
	end
	if not v937 and t14.nearLine(a460, v932, a461) and t14.later(a455, a456, a457, a458, a459, v936, a460, a461, t60.kind) then
		return nil, "Holding: ball on the line"
	end
	return t60
end
function t14.hit(a462, a463, a464, a465)
	local v947, v948, v949, v950 = fn4()
	local v951 = v947
	local v952 = v948
	local v953 = v950
	local v954 = a462 and a462._state
	if not (v951 and v954 and not v954.Dead and v954.Server == nil) then
		return nil
	end
	local v955 = fn2()
	local v956 = {pcall(function()
		return req.Contain(req.At(v954, v955))
	end)}
	local v957, v958 = v956[2], v956[1]
	if not (v958 and v957) then
		return nil
	end
	local v959 = fn5()
	local zoneAt12 = req.ZoneAt(v959, v952.Position)
	if not zoneAt12 then
		return nil
	end
	local kind = a464.kind
	local v960 = {t14.solve(kind, v951, v952, v953, v954, v957, v959, zoneAt12)}
	local v961, v962, v963 = v960[1], v960[2], v960[3]
	if not v961 and kind == "Spike" then
		kind = "Bump"
		local v964 = {t14.solve(kind, v951, v952, v953, v954, v957, v959, zoneAt12)}
		v961, v962, v963 = v964[1], v964[2], v964[3]
	end
	if not v961 then
		return nil
	end
	local cFrame3 = v952.CFrame
	local v965 = a464.dir or fn6(cFrame3.LookVector) or Vector3.new(1, 0, 0)
	v952.CFrame = CFrame.lookAt(v961, v961 + v965)
	local v966 = {pcall(a463, a462, kind, nil, a465)}
	local v967 = v966[2]
	local v968 = v966[1]
	local v969 = v967
	v952.CFrame = cFrame3
	if not v968 then
		t13.err = tostring(v969)
		return nil
	end
	if v969 then
		t14.want, t14.lastAt = nil, (os.clock())
		if kind == "Spike" then
			t14.spikes = t14.spikes + 1
		else
			t14.bumps = t14.bumps + 1
		end
		t14.last = string.format("%s q%.2f · lie %.1f st · ball %.1f st", kind, v962 or 0, v963 or 0, (v957 - cFrame3.Position).Magnitude)
		fn38("DESYNC", string.format("%s standing: claimed %s (real %s, lie %.1f) ball=%s q=%.2f dir=%s", kind, fn35(v961), fn35(cFrame3.Position), v963 or 0, fn35(v957), v962 or 0, fn35(v965)))
	end
	return v969
end
function t14.watch()
	if t22.hits > t14.seenHit then
		t14.seenHit, t14.streak = t22.hits, 0
	end
	if t22.rejected > t14.seenRej then
		t14.streak = t14.streak + (t22.rejected - t14.seenRej)
		t14.seenRej = t22.rejected
		if t14.streak >= 3 and t14.cut < 8 then
			t14.cut, t14.streak = t14.cut + 2, 0
			t14.last = string.format("server rejected 3 in a row → desync %.0f st", t14.cap())
			fn38("DESYNC", t14.last)
		end
	end
end
function t14.start()
	t14.cut, t14.streak, t14.seenHit, t14.seenRej = 0, 0, t22.hits, t22.rejected
	t14.want, t14.serveAt, t14.last = nil, nil, "on"
	t22.status = "Desync: standing by"
	fn38("DESYNC", string.format("bot ON · desync %.0f st · ground spikes %s · step for far balls %s", t14.cap(), tostring(t25.dsySpike), tostring(t25.dsyWalk)))
end
function t14.stop()
	t14.want, t14.serveAt, t14.last = nil, nil, "off"
	local v970 = {fn4()}
	local v971, v972 = v970[2], v970[3]
	if v972 and v971 then
		pcall(fn49, v972, v971)
	end
	fn38("DESYNC", string.format("bot OFF · spikes %d · bumps %d", t14.spikes, t14.bumps))
end
function t14.move(a466, a467, a468, a469, a470)
	local v973 = fn5()
	local v974 = a469 and not a469.Dead and a469.Server == nil and not fn22(a469) and fn27(a469) or nil
	if v974 and req.ZoneAt(v973, v974) == a468 then
		local v975, v976 = t14.reach() - 1.5, (fn7(v974, a467.Position))
		local v977 = v976 > v975 and fn6(v974 - a467.Position) or nil
		if v977 and t25.dsyWalk then
			t22.status = string.format("Step %.0f st: ball lands out of reach", v976 - v975)
			fn51(a466, a467, a468, a467.Position + v977 * (v976 - v975))
			return
		end
		fn49(a466, a467)
		return
	end
	local v978 = fn59(a468)
	if fn7(v978, a467.Position) > 3 then
		fn51(a466, a467, a468, v978)
	else
		fn49(a466, a467)
	end
end
function t14.step()
	if not (v387 and t25.desyncBot and req2 and req) then
		return
	end
	t14.watch()
	if v699 then
		return
	end
	local v979, v980, v981, v982 = fn4()
	local v983 = v979
	local v984 = v980
	local v985 = v982
	if not v983 then
		return
	end
	if req2.Busy and req2:Busy() then
		return
	end
	if not fn20() then
		t22.status = "Roblox not focused"
		return
	end
	local _state3 = req2._state
	if not _state3 or _state3.Dead then
		t14.serveAt = nil
		t22.status = "No ball"
		return
	end
	local v986 = fn2()
	if _state3.Server ~= nil then
		if _state3.Server ~= localPlayer then
			t14.serveAt = nil
			t22.status = "Serve: other"
			return
		end
		if not t25.dsyServe then
			t22.status = "Your serve"
			return
		end
		t14.serveAt = t14.serveAt or os.clock() + 0.6
		if os.clock() < t14.serveAt then
			t22.status = "Serving…"
			return
		end
		t14.serveAt, v699 = nil, true
		task.spawn(function()
			fn17()
			t22.serves = t22.serves + 1
			t22.status = "Served"
			fn38("SERVE", "desync bot toss (" .. fn21() .. ")")
			task.wait(0.35)
			v699 = false
		end)
		return
	end
	t14.serveAt = nil
	if v986 - (req2._lastHit or 0) < req.HitCooldown then
		return
	end
	if v986 - (req2._lastBump or 0) < req.BumpCooldown then
		return
	end
	local v987 = fn5()
	local zoneAt13 = req.ZoneAt(v987, v984.Position)
	if not zoneAt13 then
		t22.status = "Off the court"
		return
	end
	local v988 = {t14.plan(v983, v984, v985, _state3, v986, v987, zoneAt13)}
	local v989, v990 = v988[1], v988[2]
	if not v989 then
		t22.status = v990 or "Waiting"
		return
	end
	local clock9 = os.clock()
	local v991 = fn33(v989.kind, _state3, v989.bp, zoneAt13, v986, v989.q)
	t22.aimMax = math.max(t22.aimMax or 0, os.clock() - clock9)
	t14.want = {kind = v989.kind, dir = v991 or fn6(v984.CFrame.LookVector), until_ = os.clock() + 0.5}
	v699 = true
	t22.status = v989.kind == "Spike" and string.format("SPIKE standing q%.2f", v989.q or 0) or "Bump standing"
	fn38("SWING", string.format("desync %s lie=%.1f ball=%.1f st aim=%s ping=%dms", v989.kind, v989.lie or 0, (v989.bp - v984.Position).Magnitude, v991 and fn35(v991) or "facing", math.floor(fn40() * 1000 + 0.5)))
	task.spawn(function()
		if not fn17() then
			fn38("NOINPUT", "desync swing blocked (" .. fn21() .. ")")
		end
		task.wait(0.5)
		v699, t14.want = false, nil
	end)
end
local v992 = 0
local function fn63(a471)
	if not a471 then
		return 0
	end
	for k69, v993 in ipairs(fn5()) do
		if v993 == a471 then
			return k69
		end
	end
	return -1
end
local t10 = {"Magnet", "Tornado", "Frozen", "Burst", "FallScale", "IgnoreWalls", "Pull"}
local function fn64()
	if not (t25.blackBox and v387) then
		return
	end
	local clock10 = os.clock()
	if clock10 - v992 < 0.05 then
		return
	end
	v992 = clock10
	if not localPlayer:GetAttribute("InRound") then
		return
	end
	local v995 = {fn4()}
	local v996, v997, v998 = v995[1], v995[2], v995[3]
	if not v996 then
		return
	end
	local v999 = req2 and req2._state
	local v1000 = fn2()
	local v1001 = fn5()
	local v1002, v1003 = nil, nil
	if v999 and not v999.Dead then
		pcall(function()
			v1002 = req.At(v999, v1000)
			v1003 = req.VelocityAt(v999, v1000)
		end)
	end
	local zoneAt14 = req.ZoneAt(v1001, v997.Position)
	local v1004 = v1002 and req.ZoneAt(v1001, v1002)
	local v1005 = nil
	if v1002 then
		pcall(function()
			v1005 = (req.Reach("Bump", v997.Position, v996) - v1002).Magnitude
		end)
	end
	local t62 = {}
	if v999 then
		for k70, v994 in ipairs(t10) do
			if v999[v994] then
				t62[#t62 + 1] = v994
			end
		end
		if v999.Reflect then
			t62[#t62 + 1] = "Reflect"
		end
	end
	local dbg = t17.dbg
	local frames = t17.frames
	local t61 = {
		t = clock10,
		line = "",
		d = v1005,
		inMine = zoneAt14 ~= nil and v1004 == zoneAt14,
		status = t22.status,
		special = #t62 > 0 and table.concat(t62, ",") or nil,
		walk = dbg.canWalk,
		land = dbg.land,
		focus = fn20()
	}
	if t25.desyncBot then
		t61.dsyOn = true
		if v1002 then
			pcall(function()
				t61.dsy = (v1002 - v997.Position).Magnitude - t14.reach()
			end)
		end
	end
	frames[#frames + 1] = t61
	local v1006 = {pcall(function()
		return string.format("%s%s ball=%s v=%s bz=%d | me=%s mz=%d air=%s ws=%.0f | d=%s | kind=%s by=%s hits=%s srv=%s [%s] | land=%s walk=%s divePlan=%s | cdHit=%.2f cdBump=%.2f pend=%s busy=%s | %s", fn37(), fn20() and "" or " [NOFOCUS]", fn35(v1002), fn35(v1003), fn63(v1004), fn35(v997.Position), fn63(zoneAt14), v998.FloorMaterial == Enum.Material.Air and string.format("true jump=%.2f", req.Jump(v996, v997.Position)) or "false", v998.WalkSpeed, v1005 and string.format("%.2f", v1005) or "-", tostring(v999 and v999.Kind), v999 and v999.HitBy and fn39(v999.HitBy) or "-", tostring(v999 and v999.Hits), v999 and v999.Server and fn39(v999.Server) or "-", table.concat(t62, ","), fn35(dbg.land), tostring(dbg.canWalk), tostring(dbg.divePlan), v1000 - (req2._lastHit or 0), v1000 - (req2._lastBump or 0), tostring(v699), tostring(req2.Busy and req2:Busy() or false), t22.status)
	end)}
	local v1007, v1008 = v1006[1], v1006[2]
	t61.line = v1007 and v1008 or "[line error] " .. tostring(v1008)
	if t61.dsy then
		pcall(function()
			t61.line = t61.line .. string.format(" | dsy %+.1f", t61.dsy)
		end)
	end
	if not v1007 and not t17.lineErr then
		t17.lineErr = tostring(v1008)
	end
	if #frames > t17.maxFrames then
		table.remove(frames, 1)
	end
end
local t9 = {}
local Net = ReplicatedStorage:WaitForChild("Packages"):WaitForChild("Net")
local function fn(a472, a473)
	local v1009 = Net:FindFirstChild("RE/" .. a472)
	if not v1009 then
		return
	end
	t9[#t9 + 1] = v1009.OnClientEvent:Connect(function(...)
		local pack = table.pack(...)
		pcall(function()
			if a473 then
				a473(table.unpack(pack, 1, pack.n))
			else
				fn38(a472:upper(), fn36({table.unpack(pack, 1, pack.n)}))
			end
		end)
	end)
end
fn("BallState", function(a474)
	if type(a474) ~= "table" then
		return
	end
	if a474.Arena and a474.Arena ~= fn3() then
		return
	end
	local t63 = {}
	for v1010 in pairs(a474) do
		t63[#t63 + 1] = tostring(v1010)
	end
	table.sort(t63)
	fn38("BALLSTATE", string.format("kind=%s by=%s hits=%s srv=%s dead=%s origin=%s vel=%s keys=[%s]", tostring(a474.Kind), a474.HitBy and fn39(a474.HitBy) or "-", tostring(a474.Hits), a474.Server and fn39(a474.Server) or "-", tostring(a474.Dead), fn35(a474.Origin), fn35(a474.Velocity), table.concat(t63, ",")))
	if a474.Dead then
		t17.lastDead = {t = os.clock(), origin = a474.Origin, zone = a474.HitZone}
	end
	fn45(a474)
end)
fn("PassiveUsed", function(a475)
	local v1011 = tostring(a475)
	t17.lastAbility = {name = v1011, who = "ME (passive)", t = os.clock()}
	if v1011 == "Shockwave" then
		t23.own = true
		t23.lastUsed = os.clock()
	end
	fn38("ABILITY", "my passive " .. v1011)
end)
for k, v in ipairs({
	"Superspike",
	"Moonball",
	"Curveball",
	"Forcefield",
	"Portal",
	"Adrenaline",
	"Frozen",
	"TornadoBall",
	"PullBall",
	"ReleaseBall"
}) do
	fn(v, function(...)
		local t64 = {...}
		local v1012 = t64[1] and fn39(t64[1]) or "?"
		t17.lastAbility = {name = v, who = v1012, t = os.clock()}
		fn38("ABILITY", v .. " by " .. v1012 .. " " .. fn36(t64))
	end)
end
fn("AttachFX", function(...)
	local t65 = {...}
	local v1013 = tostring(t65[2])
	t17.lastAbility = {name = v1013, who = t65[1] and fn39(t65[1]) or "?", t = os.clock()}
	fn38("FX", "attach " .. v1013 .. " on " .. (t65[1] and fn39(t65[1]) or "?"))
end)
function t17.isMe(a476)
	local v1015 = " " .. tostring(a476 or "") .. " "
	for k71, v1014 in ipairs({localPlayer.Name, localPlayer.DisplayName}) do
		if type(v1014) == "string" and v1014 ~= "" then
			local v1016 = 1
			while true do
				local v1017 = {string.find(v1015, v1014, v1016, true)}
				local v1018, v1019 = v1017[1], v1017[2]
				if not v1018 then
					break
				end
				local sub = string.sub(v1015, v1019 + 1, v1019 + 1)
				if not string.find(string.sub(v1015, v1018 - 1, v1018 - 1), "[%w_]") and not string.find(sub, "[%w_]") then
					return true
				end
				v1016 = v1019 + 1
			end
		end
	end
	return false
end
fn("RoundNotification", function(a477, a478, a479)
	local v1020 = tostring(a478)
	local v1021 = v1020:match("([%w_]+) used Shockwave")
	if v1021 then
		t17.lastShockwave = {who = v1021, t = os.clock()}
		if t17.isMe(v1021) then
			t23.own = true
			t23.lastUsed = os.clock()
		end
	end
	local v1022 = {v1020:match("([%w_]+) used ([%w ]-) ability")}
	local v1023 = v1022[2]
	local v1024 = v1022[1]
	local v1025 = v1023
	if v1025 and v1025 ~= "Shockwave" then
		t17.lastAbility = {name = v1025, who = v1024, t = os.clock()}
	end
	local v1026 = v1020:gsub("<[^>]->", "")
	local isMe = t17.isMe
	if (v1026:find("has won") or v1026:find("have won")) and isMe(v1026:match("^(.-)ha[sv]e? won") or "") then
		t17.wonRound = true
	end
	local v1027 = v1026:match("eliminated%s+(.-)!")
	if v1027 and isMe(v1027) then
		t17.outRound = true
	end
	if v1027 and isMe(v1026:match("^%s*(.-)%s+eliminated%s") or "") then
		t22.kills = t22.kills + 1 + select(2, v1027:gsub("%s+and%s+", " "))
		t22.lastKill = v1027:sub(1, 40)
	end
	local v1028 = v1026:match("^%s*(.-)%s+eliminated!%s*")
	if v1028 and isMe(v1028) then
		t17.outRound = true
	end
	fn38("NOTICE", string.format("%s: %s %s", tostring(a477), tostring(a478), a479 and tostring(a479) or ""))
end)
local function fn65()
	local leaderstats = localPlayer:FindFirstChild("leaderstats")
	local v1029 = leaderstats and leaderstats:FindFirstChild("Wins")
	return v1029 and tonumber(v1029.Value) or 0
end
local t8 = {
	file = v625 .. "/stats.json",
	txt = v625 .. "/stats.txt",
	all = {
		rounds = 0,
		wins = 0,
		losses = 0,
		streak = 0,
		best = 0,
		sessions = 0,
		secs = 0,
		codes = {},
		modes = {},
		first = os.time(),
		last = os.time()
	},
	sess = {codes = {}, start = os.time()},
	dirty = false,
	savedAt = 0,
	codeTxt = {
		STALL = "Roblox froze — the script did not run while the ball flew",
		PORTAL = "ball teleported by a Portal ability",
		SHOCKWAVE = "killed by a Shockwave wave",
		DIRECTFAIL = "game refused the direct call (cooldown / busy / in air)",
		NOFOCUS = "key press never reached Roblox (window not focused)",
		SPECIAL = "special ball (magnet / pull) — path not predictable",
		NOTINZONE = "ball never came near me inside my zone",
		DIVESHORT = "dive did not reach the ball",
		TOOFAR = "could not get there in time, no dive window",
		POSITION = "positioning: thought it could walk there",
		NOSWING = "ball was in reach but the bot did not swing",
		RETURNED = "own confirmed hit came back after bounces",
		REJECTED = "server rejected the hit (hitbox edge / ping / zone)",
		LATE = "server answer came after the ball died",
		NOSEND = "swing started, the game sent no hit",
		DSY_FAR = "Desync: the ball never came within reach",
		DSY_HOLD = "Desync: ball in reach, bot waited (spike / line) and never hit",
		DSY_TEAM = "Desync: ball in reach, the rules forbade the hit",
		DSY_NOSWING = "Desync: ball in reach, no swing",
		DSY_NOSOLVE = "Desync: swung, but no claim position on the hit frame",
		DSY_UNKNOWN = "Desync: claimed the hit, the game sent nothing",
		UNKNOWN = "unknown"
	}
}
local t7 = {
	url = "https://soloscripts.chika497111.workers.dev/stat/volleybomb",
	sent = 0,
	fail = 0,
	last = "-",
	sid = "?",
	exec = "?",
	at = os.clock(),
	pend = {n = 0, sec = 0, swings = 0, sent = 0, hits = 0, spikes = 0, rejected = 0}
}
local v1030 = {pcall(function()
	return isfile and isfile(t8.file) and readfile(t8.file) or nil
end)}
local v1031, v1032, v1033 = v1030[1], nil, v1030[2]
if v1031 and type(v1033) == "string" then
	local v1034 = {pcall(function()
		return HttpService:JSONDecode(v1033)
	end)}
	local v1035, v1036 = v1034[2], v1034[1]
	if v1036 and type(v1035) == "table" then
		v1032 = v1035
	end
end
if v1032 then
	for k3, v3 in pairs(t8.all) do
		if type(v1032[k3]) == type(v3) then
			t8.all[k3] = v1032[k3]
		end
	end
end
t8.all.sessions = (tonumber(t8.all.sessions) or 0) + 1
function t8.pct(a480, a481)
	local v1037 = (tonumber(a480) or 0) + (tonumber(a481) or 0)
	if v1037 <= 0 then
		return 0
	end
	return (tonumber(a480) or 0) / v1037 * 100
end
function t8.pctTxt(a482, a483)
	return string.format("%.1f%%", t8.pct(a482, a483))
end
function t8.sorted(a484, a485)
	local t66 = {}
	for k72, v1038 in pairs(a484 or {}) do
		t66[#t66 + 1] = {tostring(k72), tonumber(v1038) or 0}
	end
	table.sort(t66, function(a486, a487)
		if a486[2] == a487[2] then
			return a486[1] < a487[1]
		end
		return a486[2] > a487[2]
	end)
	while a485 and #t66 > a485 do
		table.remove(t66)
	end
	return t66
end
function t8.codesLine(a488)
	local sorted = t8.sorted(a488, 4)
	if #sorted == 0 then
		return "no losses yet"
	end
	local t67 = {}
	for k73, v1039 in ipairs(sorted) do
		t67[#t67 + 1] = v1039[1] .. " x" .. v1039[2]
	end
	return table.concat(t67, " · ")
end
function t8.report()
	local v1042, v1043 = t8.all, {}
	v1043[#v1043 + 1] = "Volley Bomb · SOLO scripts Auto Bot — your stats (no console needed)"
	v1043[#v1043 + 1] = string.format("updated %s · script %s · sessions %d", os.date("%Y-%m-%d %H:%M:%S"), v384, v1042.sessions or 0)
	v1043[#v1043 + 1] = ""
	v1043[#v1043 + 1] = string.format("ALL TIME   %d rounds · %d W / %d L · %s · streak %d (best %d) · on court %s", v1042.rounds, v1042.wins, v1042.losses, t8.pctTxt(v1042.wins, v1042.losses), v1042.streak or 0, v1042.best or 0, v385.clock(v1042.secs or 0))
	v1043[#v1043 + 1] = string.format("THIS RUN   %d rounds · %d W / %d L · %s", t17.round, t17.wins, t17.losses, t8.pctTxt(t17.wins, t17.losses))
	v1043[#v1043 + 1] = ""
	v1043[#v1043 + 1] = "WHY IT LOST (all time)"
	local sorted2 = t8.sorted(v1042.codes)
	if #sorted2 == 0 then
		v1043[#v1043 + 1] = "  nothing yet — no lost round recorded"
	else
		for k75, v1041 in ipairs(sorted2) do
			v1043[#v1043 + 1] = string.format("  %-11s %4d  %5.1f%%  %s", v1041[1], v1041[2], v1042.losses > 0 and v1041[2] / v1042.losses * 100 or 0, t8.codeTxt[v1041[1]] or "")
		end
	end
	v1043[#v1043 + 1] = ""
	v1043[#v1043 + 1] = "BY MODE"
	local v1044 = false
	for k74, v1040 in pairs(v1042.modes or {}) do
		if type(v1040) == "table" then
			v1044 = true
			v1043[#v1043 + 1] = string.format("  %-16s %4d W / %4d L  %s", tostring(k74), tonumber(v1040.w) or 0, tonumber(v1040.l) or 0, t8.pctTxt(v1040.w, v1040.l))
		end
	end
	if not v1044 then
		v1043[#v1043 + 1] = "  nothing yet"
	end
	v1043[#v1043 + 1] = ""
	v1043[#v1043 + 1] = "Round by round: summary.txt · every loss with 20 Hz frames: losses.txt · all events: session_*.txt"
	return table.concat(v1043, "\n") .. "\n"
end
function t8.save(a489)
	if not (t8.dirty or a489) then
		return
	end
	if not a489 and os.clock() - t8.savedAt < 5 then
		return
	end
	t8.savedAt, t8.dirty = os.clock(), false
	t8.all.last = os.time()
	pcall(function()
		writefile(t8.file, HttpService:JSONEncode(t8.all))
	end)
	pcall(function()
		writefile(t8.txt, t8.report())
	end)
end
function t8.mode()
	return string.format("%s/%s", tostring(Workspace:GetAttribute("Gamemode")), tostring(Workspace:GetAttribute("Teammode")))
end
function t8.add(a490, a491, a492)
	local all = t8.all
	all.rounds = all.rounds + 1
	all.secs = (tonumber(all.secs) or 0) + math.max(0, math.floor(a492 or 0))
	if a490 then
		local v1045 = all
		local v1046 = "wins"
		local v1047 = all
		local v1048 = "streak"
		local v1049 = all.wins + 1
		v1047[v1048] = (all.streak or 0) + 1
		v1045[v1046] = v1049
		if all.streak > (all.best or 0) then
			all.best = all.streak
		end
	else
		local v1050 = a491 or "UNKNOWN"
		all.losses, all.streak = all.losses + 1, 0
		all.codes[v1050] = (tonumber(all.codes[v1050]) or 0) + 1
		t8.sess.codes[v1050] = (tonumber(t8.sess.codes[v1050]) or 0) + 1
	end
	local mode = t8.mode()
	if type(all.modes[mode]) ~= "table" then
		all.modes[mode] = {w = 0, l = 0}
	end
	local v1051 = all.modes[mode]
	if a490 then
		v1051.w = (tonumber(v1051.w) or 0) + 1
	else
		v1051.l = (tonumber(v1051.l) or 0) + 1
	end
	t8.dirty = true
end
local v1052 = syn and syn.request or http and http.request or http_request or request or fluxus and fluxus.request
pcall(function()
	t7.exec = tostring(identifyexecutor and identifyexecutor() or "?"):sub(1, 40)
end)
t7.onDelta = string.find(string.lower(t7.exec), "delta", 1, true) ~= nil
pcall(function()
	t7.sid = HttpService:GenerateGUID(false):gsub("%-", ""):sub(1, 8)
end)
t7.names = {}
function t7.remember(a493)
	if not a493 then
		return
	end
	for k76, v1053 in ipairs({a493.Name, a493.DisplayName}) do
		if type(v1053) == "string" and #v1053 >= 2 then
			t7.names[v1053] = a493 == localPlayer and "ME" or t7.names[v1053] or "P"
		end
	end
end
for k2, v2 in ipairs(Players:GetPlayers()) do
	pcall(t7.remember, v2)
end
t7.addCon = Players.PlayerAdded:Connect(function(a494)
	pcall(t7.remember, a494)
end)
function t7.scrub(a495)
	local gsub = tostring(a495 or "")
	local t68 = {}
	for k77, v1054 in pairs(t7.names) do
		t68[#t68 + 1] = {k77, v1054}
	end
	table.sort(t68, function(a496, a497)
		return #a496[1] > #a497[1]
	end)
	for k78, v1055 in ipairs(t68) do
		gsub = string.gsub(gsub, "%f[%w_]" .. string.gsub(v1055[1], "[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0") .. "%f[^%w_]", v1055[2])
	end
	return (string.gsub(gsub, "by=([^%s,]+)", function(a498)
		if a498 == "ME" or a498 == "P" or a498 == "-" then
			return nil
		end
		return "by=P"
	end))
end
if type(v1052) ~= "function" then
	t7.last = "executor has no http"
end
function t7.safe(a499, a500)
	local sub2 = string.sub(tostring(a499), 1, a500 or 400)
	if utf8.len(sub2) then
		return sub2
	end
	return (string.gsub(sub2, "[\128-\255]", "?"))
end
function t7.send(a501)
	if not (t25.telemetry and type(v1052) == "function") then
		return
	end
	task.spawn(function()
		local v1056 = {pcall(function()
			return HttpService:JSONEncode(a501)
		end)}
		local v1057 = v1056[2]
		local v1058 = v1056[1]
		local v1059 = v1057
		if not v1058 then
			local t69 = {
				v = 1,
				kind = a501.kind,
				game = "volleybomb",
				ver = v384,
				code = a501.code,
				sid = a501.sid,
				exec = a501.exec,
				n = a501.n,
				err = t7.safe("json: " .. tostring(v1059), 300)
			}
			local v1060 = {pcall(function()
				return HttpService:JSONEncode(t69)
			end)}
			local v1061
			v1061, v1059 = v1060[1], v1060[2]
			if not v1061 then
				t7.fail, t7.last = t7.fail + 1, "json failed " .. os.date("%H:%M:%S")
				return
			end
		end
		local v1062 = {pcall(v1052, {Url = t7.url, Method = "POST", Headers = {["Content-Type"] = "application/json"}, Body = v1059})}
		local v1063, v1064 = v1062[2], v1062[1]
		if v1064 and type(v1063) == "table" and (v1063.Success == true or (tonumber(v1063.StatusCode) or 0) == 200) then
			t7.sent, t7.last = t7.sent + 1, "ok " .. os.date("%H:%M:%S")
		else
			t7.fail, t7.last = t7.fail + 1, "failed " .. os.date("%H:%M:%S")
		end
	end)
end
function t7.base(a502)
	local all2 = t8.all
	return {
		v = 1,
		kind = a502,
		game = "volleybomb",
		ver = v384,
		exec = t7.exec,
		sid = t7.sid,
		place = game.PlaceId,
		mode = {
			g = tostring(Workspace:GetAttribute("Gamemode")),
			t = tostring(Workspace:GetAttribute("Teammode")),
			p = #Players:GetPlayers(),
			mh = tonumber(Workspace:GetAttribute("MaxHits")) or 0
		},
		bot = {
			on = (t25.autoBot or t25.aggroBot or t25.desyncBot) and true or false,
			aggro = t25.aggroBot and true or false,
			desync = t25.desyncBot and true or false,
			spikes = v389.hitSpike and true or false,
			dive = v389.autoDive and true or false,
			aim = tostring(v389.aimMode),
			direct = fn9() and true or false
		},
		sess = {r = t17.round, w = t17.wins, l = t17.losses},
		all = {r = all2.rounds, w = all2.wins, l = all2.losses, streak = all2.streak or 0, best = all2.best or 0},
		ping = t7.pingMs(),
		dev = t7.dev(),
		fps = t7.fps,
		cpu = t7.cpu(true)
	}
end
function t7.cpu(a503)
	local v1065 = t22.cpuN or 0
	local function fn167(a504)
		return math.floor((a504 or 0) * 10000 + 0.5) / 10
	end
	local t70 = {
		avg = v1065 > 0 and fn167((t22.cpuSum or 0) / v1065) or nil,
		max = fn167(t22.cpuMax),
		aim = fn167(t22.aimMax),
		n = v1065
	}
	if a503 then
		t22.cpuN, t22.cpuSum, t22.cpuMax, t22.aimMax = 0, 0, 0, 0
	end
	return t70
end
function t7.pingMs()
	local v1066 = {pcall(function()
		return math.floor(fn40() * 1000 + 0.5)
	end)}
	return v1066[1] and v1066[2] or nil
end
function t7.dev()
	local v1067 = {pcall(function()
		local UserInputService2 = game:GetService("UserInputService")
		if UserInputService2.TouchEnabled and not UserInputService2.KeyboardEnabled then
			return "touch"
		end
		if UserInputService2.GamepadEnabled and not UserInputService2.KeyboardEnabled then
			return "pad"
		end
		return "pc"
	end)}
	return v1067[1] and v1067[2] or "?"
end
t7.fps, t7.fc, t7.ft = nil, 0, (os.clock())
t7.fpsCon = RunService.Heartbeat:Connect(function()
	t7.fc = t7.fc + 1
	local clock11 = os.clock()
	if clock11 - t7.ft >= 2 then
		t7.fps = math.floor(t7.fc / (clock11 - t7.ft) + 0.5)
		t7.fc, t7.ft = 0, clock11
	end
end)
pcall(function()
	t7.inCon = game:GetService("UserInputService").InputBegan:Connect(function(a505)
		local userInputType = a505.UserInputType
		if userInputType == Enum.UserInputType.MouseMovement or userInputType == Enum.UserInputType.MouseWheel or userInputType == Enum.UserInputType.Focus then
			return
		end
		if os.clock() < (t21.synth or 0) then
			return
		end
		if localPlayer:GetAttribute("InRound") and t17.rs then
			t17.rs.touched = true
		end
	end)
end)
local function fn66(a506)
	local v1068 = a506 or t17.rs
	return {
		swings = v1068.swings or 0,
		sent = v1068.sent or 0,
		hits = v1068.hits or 0,
		spikes = v1068.spikes or 0,
		sets = v1068.sets or 0,
		rejected = v1068.rejected or 0
	}
end
function t7.loss(a507, a508, a509, a510, a511, a512)
	local base = t7.base("loss")
	pcall(function()
		if type(a512) ~= "table" or #a512 == 0 then
			return
		end
		local t72 = a512[#a512].t
		local t71 = {}
		for k79, v1069 in ipairs(a512) do
			if t72 - v1069.t <= 3 and v1069.kind ~= "FX" then
				local sub3 = tostring(v1069.line)
				local v1070 = string.find(sub3, " keys=[", 1, true) or string.find(sub3, " | client-vs-server", 1, true)
				if v1070 then
					sub3 = string.sub(sub3, 1, v1070 - 1)
				end
				t71[#t71 + 1] = string.sub(sub3, 1, 170)
			end
		end
		local concat = table.concat(t71, " ;; ")
		if #concat > 2200 then
			concat = string.sub(concat, #concat - 2199)
		end
		base.ev = t7.safe(t7.scrub(concat), 2200)
	end)
	base.code = a507 or "UNKNOWN"
	base.verdict = t7.safe(t7.scrub(a508), 400)
	pcall(function()
		base.ping = math.floor(fn40() * 1000 + 0.5)
	end)
	if type(a511) == "table" then
		local v1071 = {pcall(table.concat, a511, " || ")}
		local v1072 = v1071[2]
		if v1071[1] then
			base.notes = t7.safe(t7.scrub(v1072), 700)
		end
	end
	base.sec = math.max(0, math.floor(a509 or 0))
	base.rs = fn66(a510)
	base.touched = a510 and a510.touched and true or false
	base.codes = t8.sess.codes
	t7.send(base)
end
function t7.flush(a513)
	local pend = t7.pend
	if pend.n <= 0 then
		return
	end
	if not a513 and pend.n < 5 and os.clock() - t7.at < 180 then
		return
	end
	local base2 = t7.base("wins")
	base2.n, base2.sec = pend.n, (math.floor(pend.sec))
	base2.rs = {
		swings = pend.swings,
		sent = pend.sent,
		hits = pend.hits,
		spikes = pend.spikes,
		rejected = pend.rejected
	}
	base2.touchRounds = pend.touched or 0
	t7.send(base2)
	t7.pend = {n = 0, sec = 0, swings = 0, sent = 0, hits = 0, spikes = 0, rejected = 0, touched = 0}
	t7.at = os.clock()
end
function t7.win(a514, a515)
	local v1073 = a515 or t17.rs
	local pend2 = t7.pend
	pend2.n = pend2.n + 1
	pend2.touched = (pend2.touched or 0) + (v1073 and v1073.touched and 1 or 0)
	pend2.sec = pend2.sec + math.max(0, a514 or 0)
	pend2.swings = pend2.swings + (v1073.swings or 0)
	pend2.sent = pend2.sent + (v1073.sent or 0)
	pend2.hits = pend2.hits + (v1073.hits or 0)
	pend2.spikes = pend2.spikes + (v1073.spikes or 0)
	pend2.rejected = pend2.rejected + (v1073.rejected or 0)
	t7.flush()
end
function t7.session(a516)
	local base3 = t7.base("session")
	base3.reason = tostring(a516 or "end")
	base3.sec = os.time() - t8.sess.start
	base3.codes = t8.sess.codes
	t7.send(base3)
end
task.spawn(function()
	while v387 do
		task.wait(20)
		pcall(t7.flush)
		pcall(t8.save)
		pcall(t26.watch)
	end
end)
function t14.verdict(a517, a518, a519)
	local dsy, v1078 = math.huge, 0
	for k80, v1074 in ipairs(a517) do
		if v1074.inMine then
			v1078 = v1078 + 1
			if v1074.dsy and v1074.dsy < dsy then
				dsy = v1074.dsy
			end
		end
	end
	local v1079, v1080, v1081, v1082, v1083 = 0, 0, 0, 0, 0
	for k81, v1075 in ipairs(a518) do
		if a519 - v1075.t <= 3 then
			if v1075.kind == "SWING" and string.find(v1075.line, "desync", 1, true) then
				v1079 = v1079 + 1
			elseif v1075.kind == "DESYNC" and string.find(v1075.line, "standing:", 1, true) then
				v1080 = v1080 + 1
			elseif v1075.kind == "SENT" then
				v1081 = v1081 + 1
			elseif v1075.kind == "HIT" then
				v1082 = v1082 + 1
			elseif v1075.kind == "REJECT" then
				v1083 = v1083 + 1
			end
		end
	end
	local v1084, v1085, v1086 = {}, "-", 0
	for k82, v1076 in ipairs(a517) do
		if v1076.inMine and v1076.dsy and v1076.dsy <= 0 then
			v1084[v1076.status] = (v1084[v1076.status] or 0) + 1
		end
	end
	for k83, v1077 in pairs(v1084) do
		if v1077 > v1086 then
			v1085, v1086 = k83, v1077
		end
	end
	local format3 = string.format("desync swings %d, claimed %d, sent %d, server hits %d, rejected %d", v1079, v1080, v1081, v1082, v1083)
	if v1078 == 0 then
		return "NOTINZONE", "DESYNC: мяч не был в моей зоне в последние 3 с · " .. format3
	end
	if dsy > 0 then
		return "DSY_FAR", string.format("DESYNC: мяч ни разу не вошёл в досягаемость (не хватило %.1f ст, досягаемость %.0f ст, шаг к мячу %s) · %s", dsy, t14.reach(), t25.dsyWalk and "вкл" or "выкл", format3)
	end
	if v1082 > 0 then
		return "RETURNED", "DESYNC: удар подтверждён сервером, но мяч всё равно упал ко мне · " .. format3
	end
	if v1079 == 0 then
		if string.find(v1085, "Holding", 1, true) then
			return "DSY_HOLD", "DESYNC: мяч был в досягаемости, бот ждал (" .. v1085 .. ") и не ударил · " .. format3
		end
		if v1085 == "Team cooldown" or v1085 == "Max touches" then
			return "DSY_TEAM", "DESYNC: мяч в досягаемости, удар запрещён правилами (" .. v1085 .. ") · " .. format3
		end
		return "DSY_NOSWING", "DESYNC: мяч в досягаемости, удара не было · статус: " .. v1085 .. " · " .. format3
	end
	if v1080 == 0 then
		return "DSY_NOSOLVE", "DESYNC: свинг был, но в кадре удара позиция не нашлась · " .. format3
	end
	if v1083 > 0 then
		return "REJECTED", "DESYNC: сервер отклонил удар со смещением · " .. format3
	end
	if v1081 > 0 then
		return "LATE", "DESYNC: удар ушёл, подтверждения нет до вылета · " .. format3
	end
	return "DSY_UNKNOWN", "DESYNC: удар заявлен, игра пакет не отправила · " .. format3
end
local function fn67(a520, a521)
	local v1097 = a520[#a520] and a520[#a520].t or os.clock()
	local t76 = {}
	for k84, v1087 in ipairs(a520) do
		if v1097 - v1087.t <= 3 then
			t76[#t76 + 1] = v1087
		end
	end
	local t75 = {}
	local lastAbility = t17.lastAbility
	local v1098 = lastAbility and v1097 - lastAbility.t <= 4 and string.format("%s by %s, %.1fs before", lastAbility.name, lastAbility.who, v1097 - lastAbility.t) or "none"
	local special = nil
	for k85, v1088 in ipairs(t76) do
		if v1088.special and (v1088.special:find("Magnet") or v1088.special:find("Pull")) then
			special = v1088.special
		end
	end
	local v1099, v1100 = math.huge, nil
	for k86, v1089 in ipairs(t76) do
		if v1089.inMine and v1089.d and v1089.d < v1099 then
			v1099, v1100 = v1089.d, v1089
		end
	end
	local v1101, v1102, v1103, v1104, v1105, v1106, v1107, v1108 = 0, 0, 0, 0, 0, 0, 0, 0
	local v1109 = false
	for k87, v1090 in ipairs(t76) do
		if v1090.focus == false then
			v1109 = true
		end
	end
	for k88, v1091 in ipairs(a521) do
		if v1097 - v1091.t <= 3 then
			if v1091.kind == "SWING" then
				v1101 = v1101 + 1
			elseif v1091.kind == "SENT" then
				v1107 = v1107 + 1
			elseif v1091.kind == "REJECT" then
				v1108 = v1108 + 1
			elseif v1091.kind == "MISS" then
				v1102 = v1102 + 1
			elseif v1091.kind == "HIT" then
				v1103 = v1103 + 1
			elseif v1091.kind == "DIVE" then
				v1104 = v1104 + 1
			elseif v1091.kind == "JUMP" then
				v1105 = v1105 + 1
			elseif v1091.kind == "NOINPUT" or v1091.kind == "NOFOCUS" then
				v1106 = v1106 + 1
			end
		end
	end
	local v1110, v1111 = false, false
	for k89, v1092 in ipairs(t76) do
		if v1092.walk == false then
			v1110 = true
		end
		if v1092.dsyOn then
			v1111 = true
		end
	end
	local t74 = {}
	for k90, v1093 in ipairs(t76) do
		if v1093.inMine then
			t74[v1093.status] = (t74[v1093.status] or 0) + 1
		end
	end
	local t73 = {}
	for k91, v1094 in pairs(t74) do
		t73[#t73 + 1] = k91 .. "×" .. v1094
	end
	local v1112 = req.Ranges.Bump + req.Radius
	local lastShockwave = t17.lastShockwave
	local v1113 = false
	for k92, v1095 in ipairs(a521) do
		if v1097 - v1095.t <= 4 and v1095.kind == "NOTICE" and v1095.line:find("eliminated") and t17.isMe(v1095.line) then
			v1113 = true
		end
	end
	local v1114 = nil
	for k93, v1096 in ipairs(a521) do
		if v1097 - v1096.t <= 4 and v1096.kind == "PORTAL" then
			v1114 = v1096
		end
	end
	local v1115 = 0
	local v1116 = 2
	local v1117 = #t76
	local v1118 = 1
	for i22 = v1116, v1117, v1118 do
		local v1119 = t76[i22].t - t76[i22 - 1].t
		if v1119 > v1115 then
			v1115 = v1119
		end
		v1116 = v1116 + v1118
	end
	local v1120, format4
	if v1115 >= 0.5 then
		v1120 = "STALL"
		format4 = string.format("КЛИЕНТ ЗАВИС на %.2f с — кадров нет, скрипт не выполнялся; мяч долетел, пока игра стояла", v1115)
	elseif v1114 and not (lastShockwave and v1097 - lastShockwave.t <= 4 and not v1113) and v1103 == 0 then
		v1120 = "PORTAL"
		format4 = string.format("PORTAL: мяч телепортирован порталом и вышел над зоной — %s | ближе всего %s при хитбоксе %.1f", v1114.line:match("PORTAL%s+(.*)") or "?", v1099 == math.huge and "never" or string.format("%.1f", v1099), v1112)
	elseif lastShockwave and v1097 - lastShockwave.t <= 4 and not v1113 then
		v1120 = "SHOCKWAVE"
		format4 = string.format("УБИТ ВОЛНОЙ SHOCKWAVE (%s, %.1fs до вылета) — стоял в радиусе %d студов от взрыва", t17.isMe(lastShockwave.who) and "СВОЯ пассивка" or "от " .. lastShockwave.who, v1097 - lastShockwave.t, t23.RADIUS)
	elseif v1106 > 0 or v1109 then
		if fn9() then
			v1120 = "DIRECTFAIL"
			format4 = string.format("ПРЯМОЙ ВЫЗОВ НЕ СРАБОТАЛ (%d раз) — игра не начала удар/дайв: %s", v1106, tostring(t21.err or "КД / занят / в воздухе"))
		else
			v1120 = "NOFOCUS"
			format4 = string.format("ВВОД НЕ ДОШЁЛ ДО ИГРЫ (окно Roblox не в фокусе=%s, недоставленных кликов/E: %d) — бот всё решил, но игра не получила нажатие", tostring(v1109), v1106)
		end
	elseif special then
		v1120 = "SPECIAL"
		format4 = "SPECIAL BALL (" .. special .. ") — траектория не предсказывается (магнит/торнадо/заморозка)"
	elseif v1111 then
		local v1121 = {t14.verdict(t76, a521, v1097)}
		v1120, format4 = v1121[1], v1121[2]
	elseif v1099 == math.huge then
		v1120 = "NOTINZONE"
		format4 = "МЯЧ НЕ БЫЛ В МОЕЙ ЗОНЕ рядом со мной в последние 3с (влетел и упал за 1 кадр / прилетел снаружи / смерть не от мяча)"
	elseif v1099 > v1112 then
		if v1104 > 0 then
			v1120 = "DIVESHORT"
			format4 = string.format("ДАЙВ НЕ ДОСТАЛ: ближе всего %.1f при хитбоксе %.1f", v1099, v1112)
		elseif v1110 then
			v1120 = "TOOFAR"
			format4 = string.format("НЕ ДОБЕЖАЛ, ДАЙВ НЕ НАШЁЛ МОМЕНТ: ближе всего %.1f > %.1f", v1099, v1112)
		else
			v1120 = "POSITION"
			format4 = string.format("ПОЗИЦИОНИРОВАНИЕ: считал что успевает пешком, но ближе всего %.1f > %.1f", v1099, v1112)
		end
	elseif v1101 == 0 and v1107 == 0 then
		v1120 = "NOSWING"
		format4 = string.format("БЫЛ В ХИТБОКСЕ (%.1f ≤ %.1f), НО НЕ УДАРИЛ — статус: %s", v1099, v1112, v1100 and v1100.status or "?")
	elseif v1103 > 0 then
		v1120 = "RETURNED"
		format4 = string.format("УДАР ПОДТВЕРЖДЁН СЕРВЕРОМ (%d), НО МЯЧ ВСЁ РАВНО УПАЛ КО МНЕ (свой удар вернулся после отскоков / следующий мяч не взят)", v1103)
	elseif v1108 > 0 then
		v1120 = "REJECTED"
		format4 = string.format("СЕРВЕР ОТКЛОНИЛ УДАР: пакет HitBall ушёл (%d), подтверждения нет (%d) — край хитбокса / пинг / зона", v1107, v1108)
	elseif v1107 > 0 then
		v1120 = "LATE"
		format4 = "ПАКЕТ HitBall УШЁЛ, ОТВЕТ СЕРВЕРА НЕ УСПЕЛ ПРИЙТИ ДО ВЫЛЕТА"
	elseif v1102 > 0 then
		v1120 = "NOSEND"
		format4 = "СВИНГ БЫЛ, НО ИГРА УДАР НЕ ОТПРАВИЛА (игровой Hit отказал: зона/дистанция/КД)"
	else
		v1120 = "UNKNOWN"
		format4 = "СВИНГ БЫЛ, РЕЗУЛЬТАТ НЕИЗВЕСТЕН"
	end
	local format5 = "n/a"
	local land = nil
	local v1122 = #a520
	local v1123 = 1
	local v1124 = -1
	for i23 = v1122, v1123, v1124 do
		if a520[i23].land then
			land = a520[i23].land
			break
		end
		v1122 = v1122 + v1124
	end
	if land and t17.lastDead and t17.lastDead.origin and os.clock() - t17.lastDead.t < 6 then
		format5 = string.format("%.1f studs (predicted %s, died at %s)", fn7(land, t17.lastDead.origin), fn35(land), fn35(t17.lastDead.origin))
	end
	t75[#t75 + 1] = string.format("closest in my zone: %s | last 3s: swings %d, sent %d, server hits %d, rejected %d, misses %d, dives %d, jumps %d, undelivered %d | walkable=%s | focus lost=%s", v1099 == math.huge and "never" or string.format("%.2f", v1099), v1101, v1107, v1103, v1108, v1102, v1104, v1105, v1106, v1110 and "NO" or "yes", tostring(v1109))
	t75[#t75 + 1] = "whole round: " .. fn41()
	t75[#t75 + 1] = "statuses while ball in my zone: " .. (#t73 > 0 and table.concat(t73, ", ") or "-")
	t75[#t75 + 1] = "ability: " .. v1098
	t75[#t75 + 1] = "prediction error: " .. format5
	return format4, t75, v1098, v1120 or "UNKNOWN"
end
local function fn68(a522, a523, a524, a525, a526)
	local v1125 = {pcall(fn67, a522, a523)}
	local v1126 = v1125[2]
	local v1127 = v1125[3]
	local v1128 = v1125[4]
	local v1129 = v1125[5]
	local v1130 = v1125[1]
	local v1131 = v1126
	local t77 = v1127
	local v1132 = v1128
	local v1133 = v1129
	if not v1130 then
		v1131, t77, v1132, v1133 = "analysis failed: " .. tostring(v1131), {}, "?", "UNKNOWN"
	end
	if type(t77) ~= "table" then
		t77 = {}
	end
	pcall(function()
		table.insert(t77, 1, string.format("frames=%d frameErr=%s(x%d) lineErr=%s", #a522, tostring(t17.frameErr or "-"):sub(1, 120), t17.frameErrN or 0, tostring(t17.lineErr or "-"):sub(1, 80)))
	end)
	local v1134 = tostring(v1131)
	local v1135 = tostring(v1132)
	v1133 = tostring(v1133 or "UNKNOWN")
	v1132 = v1135
	v1131 = v1134
	t17.lastVerdict = v1131
	local v1136 = a524 or os.clock() - t17.roundStart
	if not a526 then
		pcall(function()
			t8.add(false, v1133, v1136)
		end)
		pcall(t8.save)
		pcall(t7.loss, v1133, v1131, v1136, a525, t77, a523)
	end
	pcall(function()
		t17.dumpFiles(a522, a523, a526, v1131, t77, v1132, v1133)
	end)
end
function t17.dumpFiles(a527, a528, a529, a530, a531, a532, a533)
	local t78 = {}
	t78[#t78 + 1] = string.format("==================== LOSS #%d  ·  round #%d  ·  %s ====================", t17.losses, t17.round, os.date("%Y-%m-%d %H:%M:%S"))
	t78[#t78 + 1] = string.format("bot=%s spikes=%s dive=%s aim=%s humanize=%s | players=%d mode=%s/%s maxHits=%s | round time %.0fs", t25.aggroBot and "AGGRO" or tostring(t25.autoBot), tostring(v389.hitSpike), tostring(v389.autoDive), tostring(v389.aimMode), tostring(v389.humanize), #Players:GetPlayers(), tostring(Workspace:GetAttribute("Gamemode")), tostring(Workspace:GetAttribute("Teammode")), tostring(Workspace:GetAttribute("MaxHits")), os.clock() - t17.roundStart)
	t78[#t78 + 1] = "VERDICT: " .. a530
	for k94, v1137 in ipairs(a531) do
		t78[#t78 + 1] = "  " .. v1137
	end
	t78[#t78 + 1] = "---- events (newest last) ----"
	for k95, v1138 in ipairs(a528) do
		t78[#t78 + 1] = v1138.line
	end
	t78[#t78 + 1] = "---- frames 20Hz (d = distance from my bump reach to ball; hitbox = " .. req.Ranges.Bump + req.Radius .. ") ----"
	for k96, v1139 in ipairs(a527) do
		t78[#t78 + 1] = v1139.line
	end
	fn34(v625 .. "/losses.txt", table.concat(t78, "\n") .. "\n\n")
	fn34(v625 .. "/summary.txt", string.format("%s  LOSS #%d  round #%d%s  [%s]  [%s]  %s  | %s\n", os.date("%m-%d %H:%M:%S"), t17.losses, t17.round, a529 and "  (bot off, not counted)" or "", a533, a532, a530, fn41()))
	fn38("LOSS", "[" .. a533 .. "] " .. a530)
end
local conn4 = nil
local attribute = localPlayer:GetAttribute("InRound")
conn4 = localPlayer:GetAttributeChangedSignal("InRound"):Connect(function()
	local attribute3 = localPlayer:GetAttribute("InRound")
	if attribute3 and not attribute then
		t17.round = t17.round + 1
		t17.roundStart = os.clock()
		t17.winsAtStart = fn65()
		t17.wonRound, t17.outRound = false, false
		t17.frames, t17.lastAbility, t17.lastDead = {}, nil, nil
		t17.botRound = (t25.autoBot or t25.aggroBot or t25.desyncBot) and not v388 and req2 ~= nil and req ~= nil or false
		t17.rs = {swings = 0, sent = 0, hits = 0, spikes = 0, sets = 0, rejected = 0, touched = false}
		fn38("ROUND", string.format("start #%d arena=%s players=%d mode=%s/%s bot=%s", t17.round, tostring(attribute3), #Players:GetPlayers(), tostring(Workspace:GetAttribute("Gamemode")), tostring(Workspace:GetAttribute("Teammode")), tostring(t17.botRound)))
	elseif not attribute3 and attribute then
		local v1140, v1141 = table.clone(t17.frames), (table.clone(t17.events))
		local round = t17.round
		local v1142 = fn41()
		local v1143, v1144 = os.clock() - t17.roundStart, (table.clone(t17.rs))
		local v1145 = attribute == "Practice"
		local v1146 = t17.botRound and not v1145
		local winsAtStart = t17.winsAtStart
		task.delay(2, function()
			if not v387 then
				return
			end
			local v1147, v1148, v1149 = t17.wonRound, t17.outRound, (os.clock())
			while v387 and t17.round == round and not v1147 and not v1148 and fn65() <= winsAtStart and os.clock() - v1149 < 4 do
				task.wait(0.25)
				if t17.round == round then
					v1147, v1148 = t17.wonRound, t17.outRound
				end
			end
			if not v387 then
				return
			end
			if v1147 and not v1148 or not v1148 and fn65() > winsAtStart then
				t17.lastVerdict = "WIN"
				fn38("WIN", "round #" .. round .. " · " .. v1142)
				fn34(v625 .. "/summary.txt", string.format("%s  WIN  round #%d%s  | %s\n", os.date("%m-%d %H:%M:%S"), round, v1146 and "" or "  (bot off, not counted)", v1142))
				if v1146 then
					t17.wins = t17.wins + 1
					t8.add(true, nil, v1143)
					t8.save()
					t7.win(v1143, v1144)
				end
			elseif not v1145 then
				if v1146 then
					t17.losses = t17.losses + 1
				end
				fn68(v1140, v1141, v1143, v1144, not v1146)
			end
		end)
	end
	attribute = attribute3
end)
fn38("SESSION", string.format("start %s place=%d version=%s direct=%s", os.date("%Y-%m-%d %H:%M:%S"), game.PlaceId, v384, tostring(t25.direct)))
local t6 = {
	busy = false,
	status = "idle",
	last = "-",
	spent = 0,
	new = 0,
	opened = {Balls = 0, Explosions = 0},
	best = {Balls = nil, Explosions = nil},
	NAMES = {Balls = "Basic Ball Pack", Explosions = "Basic Explosions Pack"},
	OWNED = {Balls = "OwnedBalls", Explosions = "OwnedExplosions"},
	KINDS = {"Balls", "Explosions"},
	ACC = Color3.fromRGB(255, 110, 150)
}
pcall(function()
	t6.info = v385.req(ReplicatedStorage:WaitForChild("Data", 5):WaitForChild("Info", 5):WaitForChild("Packs", 5))
end)
local function fn69()
	if t6.data then
		return t6.data
	end
	pcall(function()
		local req3 = v385.req(ReplicatedStorage:WaitForChild("Packages"):FindFirstChild("replion"))
		t6.data = req3 and req3:GetReplion("Pack.data")
	end)
	return t6.data
end
local function fn70()
	local v1150 = fn69()
	local v1151 = {pcall(function()
		return v1150:Get("Money")
	end)}
	return v1151[1] and tonumber(v1151[2]) or 0
end
local function fn71(a534)
	return t6.info and t6.info[t6.NAMES[a534]]
end
local function fn72(a535)
	local v1152 = fn69()
	local v1153 = {pcall(function()
		return v1152:Get(t6.OWNED[a535])
	end)}
	local v1154, v1155 = v1153[2], v1153[1]
	return v1155 and type(v1154) == "table" and v1154 or {}
end
local function fn73(a536, a537)
	local v1157 = fn71(a536)
	if not (v1157 and type(v1157.Items) == "table") then
		return 0, 0
	end
	local v1158 = 0
	local v1159 = 0
	local v1160 = fn72(a536)
	local v1161 = v1158
	local v1162 = v1159
	for v1156 in pairs(v1157.Items) do
		v1162 = v1162 + 1
		if v1160[v1156] or a537 and a537[v1156] then
			v1161 = v1161 + 1
		end
	end
	return v1161, v1162
end
local function fn74(a538)
	local v1163, v1164 = fn73(a538, t6.got and t6.got[a538])
	local v1165 = t6.best[a538]
	return string.format("%s: opened %d · collection %d/%d · best %s", a538 == "Balls" and "Ball Pack" or "Explosions Pack", t6.opened[a538], v1163, v1164, v1165 and string.format("%s (%.1f%%)", v1165.item, v1165.chance * 100) or "-")
end
local function fn75(a539)
	t6.status = a539
	t6.busy = false
	if t25.packAuto then
		pcall(function()
			new:set("packAuto", false)
		end)
	end
	fn34(v625 .. "/packs.txt", string.format("%s  STOP: %s | %s | %s | spent %d, coins left %d\n\n", os.date("%m-%d %H:%M:%S"), a539, fn74("Balls"), fn74("Explosions"), t6.spent, fn70()))
	pcall(function()
		new:toast("Packs", a539 .. " · spent " .. t6.spent, t6.ACC, 6)
	end)
end
local function fn76()
	if t6.busy then
		return
	end
	t6.busy = true
	t6.got = t6.got or {Balls = {}, Explosions = {}}
	task.spawn(function()
		local RFBuyPack = Net:FindFirstChild("RF/BuyPack")
		if not (RFBuyPack and t6.info and fn69()) then
			fn75("pack remote / data not found")
			return
		end
		local min3 = fn70() - t25.packReserve
		local v1167 = 0
		fn34(v625 .. "/packs.txt", string.format("%s  START coins %d, keep %d\n", os.date("%m-%d %H:%M:%S"), fn70(), t25.packReserve))
		while v387 and t25.packAuto do
			min3 = math.min(min3, fn70() - t25.packReserve)
			local t79 = {}
			for k97, v1166 in ipairs(t6.KINDS) do
				local v1168 = fn71(v1166)
				local v1169 = {fn73(v1166, t6.got[v1166])}
				local v1170 = v1169[2]
				local v1171 = v1169[1]
				local v1172 = v1170
				if v1168 and tonumber(v1168.Price) and not (t25.packSkipDone and v1172 > 0 and v1171 >= v1172) then
					t79[#t79 + 1] = v1166
				end
			end
			if #t79 == 0 then
				fn75("both collections complete")
				return
			end
			table.sort(t79, function(a540, a541)
				return t6.opened[a540] < t6.opened[a541]
			end)
			local v1173 = t79[1]
			local v1174 = fn71(v1173)
			if min3 < v1174.Price then
				fn75("out of coins")
				return
			end
			t6.status = "opening " .. t6.NAMES[v1173]
			local v1175 = {pcall(function()
				return RFBuyPack:InvokeServer(t6.NAMES[v1173])
			end)}
			local v1176, v1177 = v1175[2], v1175[1]
			if v1177 and type(v1176) == "string" then
				v1167 = 0
				min3 = min3 - v1174.Price
				t6.spent = t6.spent + v1174.Price
				t6.opened[v1173] = t6.opened[v1173] + 1
				local v1178 = tonumber(v1174.Items[v1176]) or 1
				local v1179 = not (fn72(v1173)[v1176] or t6.got[v1173][v1176])
				t6.got[v1173][v1176] = true
				if v1179 then
					t6.new = t6.new + 1
				end
				local v1180 = t6.best[v1173]
				if not v1180 or v1178 < v1180.chance then
					t6.best[v1173] = {item = v1176, chance = v1178}
				end
				t6.last = string.format("%s (%.1f%%)%s", v1176, v1178 * 100, v1179 and " NEW" or "")
				fn34(v625 .. "/packs.txt", string.format("%s  %-22s #%-3d %-22s %5.1f%%%s\n", os.date("%m-%d %H:%M:%S"), t6.NAMES[v1173], t6.opened[v1173], v1176, v1178 * 100, v1179 and "  NEW" or ""))
				if v1179 and v1178 <= 0.03 then
					pcall(function()
						new:toast("Rare drop!", string.format("%s · %.1f%%", v1176, v1178 * 100), t6.ACC, 6)
					end)
				end
			else
				v1167 = v1167 + 1
				if v1167 >= 3 then
					fn75("server refused the purchase (" .. tostring(v1176) .. ")")
					return
				end
				task.wait(1)
			end
			task.wait(math.max(t25.packDelay, 0.05))
		end
		fn75("stopped")
	end)
end
local t5 = {spins = 0, eventSpins = 0, last = "-", status = "idle", nextFree = 0, nextEvent = 0}
pcall(function()
	t5.spinner = v385.req(ReplicatedStorage.Data.Info:FindFirstChild("Spinner"))
end)
pcall(function()
	t5.bounty = v385.req(ReplicatedStorage.Data.Events:FindFirstChild("BountyEvent"))
end)
local function fn77(a542)
	local v1181 = fn69()
	local v1182 = {pcall(function()
		return v1181:Get(a542)
	end)}
	return v1182[1] and v1182[2] or nil
end
local function fn78(a543)
	t5.last = a543
	fn34(v625 .. "/packs.txt", string.format("%s  WHEEL  %s\n", os.date("%m-%d %H:%M:%S"), a543))
end
local function fn79()
	local RFRequestSpin = Net:FindFirstChild("RF/RequestSpin")
	local v1183 = Net
	local v1184, v1185 = v1183:FindFirstChild("RF/RequestRewardFromSpin"), RFRequestSpin
	if not (v1185 and v1184) then
		return false
	end
	local v1186 = {pcall(function()
		return v1185:InvokeServer()
	end)}
	local v1187, v1188 = v1186[2], v1186[1]
	if not (v1188 and type(v1187) == "number") then
		return false
	end
	pcall(function()
		v1184:InvokeServer()
	end)
	local v1189 = t5.spinner and t5.spinner.Rewards and t5.spinner.Rewards[v1187]
	t5.spins = t5.spins + 1
	fn78("spin #" .. t5.spins .. ": " .. tostring(v1189 and v1189.Description or v1187))
	return true
end
local function fn80()
	local v1190, v1191, v1192 = Net:FindFirstChild("RE/BountySpin"), Net:FindFirstChild("RE/BountySpun"), (Net:FindFirstChild("RF/ClaimBountySpin"))
	if not (v1190 and v1191 and v1192) then
		return false
	end
	local v1193 = nil
	local conn7 = v1191.OnClientEvent:Connect(function(a544)
		v1193 = a544
	end)
	v1190:FireServer()
	local clock12 = os.clock()
	while v1193 == nil and os.clock() - clock12 < 4 do
		task.wait()
	end
	conn7:Disconnect()
	if v1193 == nil then
		return false
	end
	local v1194 = {pcall(function()
		return v1192:InvokeServer()
	end)}
	local v1195, v1196 = v1194[1], v1194[2]
	local v1197 = t5.bounty and t5.bounty.Wheel and t5.bounty.Wheel.Rewards and t5.bounty.Wheel.Rewards[v1193]
	local v1198 = v1195 and type(v1196) == "string" and v1196 or v1195 and type(v1196) == "table" and v1196.Name or nil
	t5.eventSpins = t5.eventSpins + 1
	fn78("event spin #" .. t5.eventSpins .. ": " .. tostring(v1197 and v1197.Name or v1193) .. (v1198 and v1198 ~= (v1197 and v1197.Name) and " → " .. tostring(v1198) or ""))
	return true
end
task.spawn(function()
	while v387 do
		if t25.wheelAuto and fn69() then
			local v1199 = (tonumber(fn77("Spins")) or 0) + (tonumber(fn77("LuckySpins")) or 0)
			if v1199 > 0 then
				t5.status = "spinning (" .. v1199 .. " left)"
				if not fn79() then
					task.wait(2)
				end
			elseif os.clock() >= t5.nextFree then
				t5.nextFree = os.clock() + 60
				fn79()
			end
			local v1200 = fn77({"Events", "Bounty"})
			local v1201 = t5.bounty and t5.bounty.Wheel
			if type(v1200) == "table" and v1201 and (not t5.bounty.EndTime or os.time() < t5.bounty.EndTime) then
				if (tonumber(v1200.Spins) or 0) + (tonumber(v1200.PaidSpins) or 0) > 0 or (tonumber(v1200.Coins) or 0) >= (v1201.Cost or 250) and (tonumber(v1200.CoinSpinsUsed) or 0) < (v1201.DailyCoinSpins or 3) then
					if not fn80() then
						task.wait(2)
					end
				elseif os.clock() >= t5.nextEvent and (tonumber(v1200.Coins) or 0) >= (v1201.Cost or 250) then
					t5.nextEvent = os.clock() + 600
					fn80()
				end
			end
			if v1199 <= 0 then
				t5.status = "waiting for spins"
			end
			task.wait(0.3)
		else
			t5.status = "idle"
			task.wait(1)
		end
	end
end)
local t4 = {count = 0, last = "-", tried = {}}
pcall(function()
	t4.ach = v385.req(ReplicatedStorage.Data.Info:FindFirstChild("AchievementConfig"))
end)
pcall(function()
	t4.quests = v385.req(ReplicatedStorage.Data.Info:FindFirstChild("Quests"))
end)
pcall(function()
	t4.days = v385.req(ReplicatedStorage.Data:FindFirstChild("DailyRewards"))
end)
pcall(function()
	t4.turkey = v385.req(ReplicatedStorage.Data:WaitForChild("Events", 5):FindFirstChild("TurkeyEvent"))
end)
t4.tAt, t4.tState = -100, nil
function t4.turkeyStep()
	local turkey = t4.turkey
	if type(turkey) ~= "table" or not turkey.EndTime then
		return
	end
	local serverTimeNow = Workspace:GetServerTimeNow()
	if serverTimeNow < (turkey.StartTime or 0) or serverTimeNow > turkey.EndTime then
		return
	end
	if os.clock() - t4.tAt < 60 then
		return
	end
	t4.tAt = os.clock()
	local RFTurkeyEventState = Net:FindFirstChild("RF/TurkeyEventState")
	local v1202 = Net
	local v1203, v1204 = v1202:FindFirstChild("RF/TurkeyEventClaim"), RFTurkeyEventState
	if not v1204 then
		return
	end
	local v1205 = {pcall(function()
		return v1204:InvokeServer()
	end)}
	local v1206, v1207 = v1205[2], v1205[1]
	if not (v1207 and type(v1206) == "table" and type(v1206.Days) == "table") then
		return
	end
	t4.tState = v1206
	local v1208 = 1
	local v1209 = 1
	local v1210
	while v1210 do
		local v1211 = v1208
		local v1212 = v1206.Days[v1211]
		if v1203 and type(v1212) == "table" and v1212.State == "Ready" then
			local v1213 = {pcall(function()
				return v1203:InvokeServer(v1211, false)
			end)}
			local v1214 = v1213[2]
			local v1215 = v1213[1]
			local v1216 = v1214
			t4.count = t4.count + 1
			local reward = turkey.Days[v1211].Reward
			t4.last = string.format("Turkey's Challenge day %d (%s)", v1211, tostring(reward and reward.Name or "?"))
			fn34(v625 .. "/packs.txt", string.format("%s  CLAIM  %s\n", os.date("%m-%d %H:%M:%S"), t4.last))
			if v1215 and type(v1216) == "table" and type(v1216.State) == "table" then
				t4.tState = v1216.State
			end
			task.wait(0.5)
		end
		v1208 = v1208 + v1209
	end
end
function t4.turkeyLine()
	local v1218, v1219 = t4.turkey, t4.tState
	if type(v1218) ~= "table" or not v1218.EndTime then
		return "Turkey's Challenge: not in this game version"
	end
	if Workspace:GetServerTimeNow() > v1218.EndTime then
		return "Turkey's Challenge: event ended"
	end
	if not v1219 then
		return t25.claimAuto and "Turkey's Challenge: checking…" or "Turkey's Challenge: turn on Auto claim rewards"
	end
	local v1220 = tonumber(v1219.CurrentDay) or 1
	local v1221, v1222 = v1219.Days[v1220], v1218.Days and v1218.Days[v1220]
	if type(v1221) ~= "table" or type(v1222) ~= "table" then
		return "Turkey's Challenge: -"
	end
	local t80 = {}
	for k98, v1217 in ipairs(v1222.Objectives or {}) do
		local v1223 = tonumber(type(v1221.Progress) == "table" and v1221.Progress[v1217.Id]) or 0
		t80[#t80 + 1] = string.format("%s %d/%d", tostring(v1217.Id), math.min(v1223, v1217.Target or v1223), v1217.Target or 0)
	end
	return string.format("Turkey day %d · %s · %s: %s", v1220, tostring(v1222.Reward and v1222.Reward.Name or "?"), v1221.State == "Active" and "in progress" or tostring(v1221.State), table.concat(t80, " · "))
end
local function fn81(a545, a546, a547, a548)
	local v1224 = a545 .. ":" .. tostring(a546)
	if t4.tried[v1224] and os.clock() - t4.tried[v1224] < 300 then
		return
	end
	local v1225 = Net:FindFirstChild("RE/" .. a545)
	if not v1225 then
		return
	end
	t4.tried[v1224] = os.clock()
	v1225:FireServer(a547)
	t4.count = t4.count + 1
	t4.last = a548
	fn34(v625 .. "/packs.txt", string.format("%s  CLAIM  %s\n", os.date("%m-%d %H:%M:%S"), a548))
	task.wait(0.25)
end
local function fn82()
	if type(t4.ach) == "table" then
		local v1229 = fn77("ClaimedAchievements") or {}
		for k99, v1226 in ipairs(t4.ach) do
			for k100, v1227 in ipairs(v1226.Achievements or {}) do
				if not v1229[v1227.Id] then
					local v1230 = fn77(string.split(tostring(v1227.Stat), "."))
					if type(v1230) == "number" and v1230 >= (v1227.Goal or 1) then
						fn81("ClaimAchievement", v1227.Id, v1227.Id, string.format("achievement %s (+%s)", tostring(v1227.DisplayName or v1227.Id), tostring(v1227.Reward)))
					end
				end
			end
		end
	end
	if type(t4.quests) == "table" then
		local v1231 = fn77("DailyQuests") or {}
		local v1232 = fn77("ClaimedQuests") or {}
		for k101, v1228 in pairs(v1231) do
			local v1233 = t4.quests[k101]
			if v1233 and not v1232[k101] and type(v1228) == "number" and v1228 >= (v1233.Goal or 1) then
				fn81("ClaimQuest", k101, k101, string.format("quest %s (+%s)", k101, tostring(v1233.Reward)))
			end
		end
	end
	if type(t4.days) == "table" then
		local v1234, v1235 = fn77("FirstJoinTime"), fn77("ClaimedDailyRewards") or {}
		if type(v1234) == "number" then
			local v1236 = 1
			local v1237 = #t4.days
			local v1238 = 1
			for i24 = v1236, v1237, v1238 do
				if v1234 + (i24 - 1) * 86400 <= Workspace:GetServerTimeNow() and not table.find(v1235, i24) then
					fn81("ClaimDayReward", i24, i24, string.format("daily reward day %d (+%s)", i24, tostring(t4.days[i24].Amount)))
				end
				v1236 = v1236 + v1238
			end
		end
	end
end
task.spawn(function()
	task.wait(5)
	while v387 do
		if t25.claimAuto and fn69() then
			pcall(fn82)
		end
		if t25.claimAuto then
			pcall(t4.turkeyStep)
		end
		task.wait(20)
	end
end)
local t3 = {
	lowSince = nil,
	busy = false,
	last = "-",
	SCRIPT = "SOLOscripts/volleybomb.lua",
	FLAG = "SOLOscripts/volleybomb.autorun"
}
local function fn83()
	pcall(function()
		if t25.autoHop then
			if not (isfile and isfile(t3.FLAG)) then
				writefile(t3.FLAG, "1")
			end
		elseif isfile and isfile(t3.FLAG) and delfile then
			delfile(t3.FLAG)
		end
	end)
end
fn83()
local function fn84()
	local format6 = string.format("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Desc&limit=100&excludeFullGames=true", game.PlaceId)
	local v1239 = {pcall(function()
		return game:HttpGet(format6)
	end)}
	local v1240 = v1239[2]
	local v1241 = v1239[1]
	local v1242 = v1240
	if not v1241 or type(v1242) ~= "string" then
		return nil
	end
	local v1243 = {pcall(function()
		return HttpService:JSONDecode(v1242)
	end)}
	local v1244, v1245 = v1243[2], v1243[1]
	return v1245 and type(v1244) == "table" and v1244.data or nil
end
local function fn85(a549)
	if t3.busy then
		return
	end
	t3.busy = true
	task.spawn(function()
		local v1247 = fn84()
		if not v1247 or #v1247 == 0 then
			t3.last = "server list failed"
			fn38("HOP", "server list failed")
			t3.busy = false
			return
		end
		table.sort(v1247, function(a550, a551)
			return (a550.playing or 0) > (a551.playing or 0)
		end)
		if queue_on_teleport then
			pcall(queue_on_teleport, string.format("task.wait(8) if not _G.SoloState then pcall(function() if isfile(%q) then loadstring(readfile(%q))() end end) end", t3.SCRIPT, t3.SCRIPT))
		end
		if config.dirty then
			pcall(config.save, true)
		end
		local TeleportService = game:GetService("TeleportService")
		for k102, v1246 in ipairs(v1247) do
			local v1248, v1249 = tonumber(v1246.playing) or 0, tonumber(v1246.maxPlayers) or Players.MaxPlayers
			if v1246.id ~= game.JobId and v1248 > #Players:GetPlayers() and v1248 >= t25.hopMin and v1248 <= v1249 - 1 then
				t3.last = string.format("→ %d/%d players", v1248, v1249)
				fn38("HOP", string.format("%s · from %d players to server %s (%d/%d)", a549 or "manual", #Players:GetPlayers(), tostring(v1246.id), v1248, v1249))
				if pcall(function()
					TeleportService:TeleportToPlaceInstance(game.PlaceId, v1246.id, localPlayer)
				end) then
					task.wait(15)
				end
				if not v387 then
					return
				end
			end
		end
		t3.last = "no better server found"
		fn38("HOP", "no better server found")
		t3.busy = false
	end)
end
v385.loop(5, function()
	if not (t25.autoHop and v387) then
		t3.lowSince = nil
		return
	end
	if localPlayer:GetAttribute("InRound") then
		t3.lowSince = nil
		return
	end
	if #Players:GetPlayers() < t25.hopMin then
		t3.lowSince = t3.lowSince or os.clock()
		if os.clock() - t3.lowSince > 40 then
			fn85("auto: only " .. #Players:GetPlayers() .. " players")
		end
	else
		t3.lowSince = nil
	end
end, function()
	return v387
end)
local CoreGui = nil
pcall(function()
	CoreGui = gethui and gethui()
end)
if typeof(CoreGui) ~= "Instance" then
	CoreGui = game:GetService("CoreGui")
end
local t2 = {
	lines = {},
	dots = {},
	N = 44,
	SAKURA = Color3.fromRGB(255, 150, 200),
	PEARL = Color3.fromRGB(255, 240, 248),
	CRIMSON = Color3.fromRGB(235, 30, 70),
	GOLD = Color3.fromRGB(255, 205, 90)
}
local function fn86(a552, a553)
	local instance = Instance.new(a552)
	instance.Adornee = Workspace.Terrain
	instance.AlwaysOnTop = true
	for k103, v1250 in pairs(a553) do
		instance[k103] = v1250
	end
	instance.Parent = CoreGui
	return instance
end
local function fn87()
	if t2.ring and t2.ring.Parent then
		return
	end
	for i25 = 1, t2.N do
		t2.lines[i25] = fn86("LineHandleAdornment", {Thickness = 4, ZIndex = 3, Visible = false})
	end
	for i26 = 1, v419 do
		t2.dots[i26] = fn86("SphereHandleAdornment", {Radius = 0.7, ZIndex = 4, Color3 = t2.GOLD, Transparency = 0.15, Visible = false})
	end
	t2.ring = fn86("CylinderHandleAdornment", {Height = 0.12, Radius = 3.2, InnerRadius = 2.7, ZIndex = 5, Visible = false})
	t2.pulse = fn86("CylinderHandleAdornment", {Height = 0.08, Radius = 1, InnerRadius = 0.6, ZIndex = 5, Visible = false})
	t2.core = fn86("CylinderHandleAdornment", {Height = 0.06, Radius = 0.8, ZIndex = 5, Transparency = 0.1, Visible = false})
	t2.beam = fn86("CylinderHandleAdornment", {Height = 7, Radius = 0.12, ZIndex = 4, Transparency = 0.35, Visible = false})
	local billboardGui = Instance.new("BillboardGui")
	billboardGui.Adornee = Workspace.Terrain
	billboardGui.AlwaysOnTop = true
	billboardGui.Size = UDim2.fromOffset(140, 44)
	billboardGui.LightInfluence = 0
	billboardGui.Enabled = false
	local textLabel4 = Instance.new("TextLabel")
	textLabel4.BackgroundTransparency = 1
	textLabel4.Size = UDim2.new(1, 0, 0.62, 0)
	textLabel4.Font = Enum.Font.GothamBlack
	textLabel4.TextScaled = true
	textLabel4.TextColor3 = t2.PEARL
	textLabel4.TextStrokeTransparency = 0.4
	textLabel4.Parent = billboardGui
	local textLabel3 = Instance.new("TextLabel")
	textLabel3.BackgroundTransparency = 1
	textLabel3.Position = UDim2.fromScale(0, 0.62)
	textLabel3.Size = UDim2.new(1, 0, 0.38, 0)
	textLabel3.Font = Enum.Font.GothamBold
	textLabel3.TextScaled = true
	textLabel3.TextColor3 = t2.PEARL
	textLabel3.TextStrokeTransparency = 0.5
	textLabel3.Parent = billboardGui
	billboardGui.Parent = CoreGui
	t2.bb, t2.tl, t2.sl = billboardGui, textLabel4, textLabel3
end
local function fn88()
	if not t2.ring then
		return
	end
	for k104, v1251 in ipairs(t2.lines) do
		v1251.Visible = false
	end
	for k105, v1252 in ipairs(t2.dots) do
		v1252.Visible = false
	end
	t2.ring.Visible, t2.pulse.Visible, t2.core.Visible, t2.beam.Visible = false, false, false, false
	t2.bb.Enabled = false
end
local function fn89(a554)
	for k106, v1253 in ipairs(Players:GetPlayers()) do
		local v1254 = v1253.Character and v1253.Character:FindFirstChild("HumanoidRootPart")
		if v1254 and req.ZoneAt({a554}, v1254.Position) then
			return v1253 == localPlayer and "YOU" or v1253.DisplayName
		end
	end
	return nil
end
local v1255 = nil
local function fn90()
	if not v387 then
		return
	end
	local v1256 = {fn27(req2 and req2._state)}
	local v1257, v1258, v1259 = v1256[1], v1256[2], v1256[3]
	local v1260, v1261 = fn4()
	if t25.espLanding and v1257 and v1259 then
		fn87()
		local v1262 = fn2()
		local v1263 = fn5()
		local v1264 = v1261 and (req.ZoneAt(v1263, v1261.Position) or v762)
		local zoneAt15 = req.ZoneAt(v1263, v1257)
		local v1265 = v1264 ~= nil and zoneAt15 == v1264
		local v1266 = v1265 and t2.CRIMSON or t2.SAKURA
		local max6 = math.max(v1258 - v1262, 0.05)
		local v1267 = fn25(v1259, v1262)
		for i27 = 1, t2.N do
			local v1268 = t2.lines[i27]
			local v1269 = fn25(v1259, v1262 + max6 * i27 / t2.N)
			local v1270 = v1269 - v1267
			if t25.espPath and v1270.Magnitude > 0.05 then
				local v1271 = i27 / t2.N
				v1268.CFrame = CFrame.lookAt(v1267, v1269)
				v1268.Length = v1270.Magnitude
				v1268.Color3 = t2.PEARL:Lerp(v1266, v1271)
				v1268.Transparency = 0.15 + 0.45 * (1 - v1271)
				v1268.Visible = true
			else
				v1268.Visible = false
			end
			v1267 = v1269
		end
		local v1272 = 1
		local v1273 = v419
		local v1274 = 1
		for i28 = v1272, v1273, v1274 do
			local v1275 = t2.dots[i28]
			local v1276 = t25.espPath and v1259[i28 + 1] and v1259[i28]
			if v1276 and v1276.EndTime > v1262 then
				local v1277 = {pcall(req.At, v1276, v1276.EndTime)}
				local v1278, v1279 = v1277[2], v1277[1]
				if v1279 and v1278 then
					v1275.CFrame = CFrame.new(v1278)
					v1275.Visible = true
				else
					v1275.Visible = false
				end
			else
				v1275.Visible = false
			end
			v1272 = v1272 + v1274
		end
		local v1280 = req.Ground(v1257) + Vector3.new(0, 0.12, 0)
		local v1281 = CFrame.new(v1280) * CFrame.Angles(math.pi / 2, 0, 0)
		local v1282 = os.clock() * 1.6 % 1
		t2.ring.CFrame, t2.ring.Color3, t2.ring.Transparency, t2.ring.Visible = v1281, v1266, 0.1, true
		t2.pulse.CFrame = v1281
		t2.pulse.Radius = 0.8 + 2.6 * v1282
		t2.pulse.InnerRadius = math.max(t2.pulse.Radius - 0.35, 0)
		t2.pulse.Color3, t2.pulse.Transparency, t2.pulse.Visible = v1266, 0.2 + 0.75 * v1282, true
		t2.core.CFrame, t2.core.Color3, t2.core.Visible = v1281, v1266, true
		t2.beam.CFrame = CFrame.new(v1280 + Vector3.new(0, 3.5, 0)) * CFrame.Angles(math.pi / 2, 0, 0)
		t2.beam.Color3, t2.beam.Visible = v1266, true
		t2.bb.StudsOffsetWorldSpace = v1280 + Vector3.new(0, 8.5, 0)
		t2.tl.Text = string.format("%.1fs", math.max(v1258 - v1262, 0))
		t2.tl.TextColor3 = v1265 and t2.CRIMSON or t2.PEARL
		local v1283 = zoneAt15 and fn89(zoneAt15)
		t2.sl.Text = v1265 and "YOUR ZONE" or v1283 and "→ " .. v1283 or ""
		t2.bb.Enabled = true
	else
		fn88()
	end
	local v1284 = req2 and req2._part
	if t25.espBall and v1284 and v1284.Parent then
		if not (v1255 and v1255.Parent) then
			v1255 = Instance.new("Highlight")
			v1255.FillColor, v1255.FillTransparency = t2.SAKURA, 0.55
			v1255.OutlineColor = t2.PEARL
			v1255.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			v1255.Parent = CoreGui
		end
		if v1255.Adornee ~= v1284 then
			v1255.Adornee = v1284
		end
		v1255.Enabled = true
	elseif v1255 then
		v1255.Enabled = false
	end
end
local conn2 = RunService.Heartbeat:Connect(function()
	local clock13 = os.clock()
	if t17.botRound and not (t25.autoBot or t25.aggroBot or t25.desyncBot) then
		t17.botRound = false
	end
	pcall(fn44)
	pcall(fn48)
	pcall(t14.step)
	pcall(fn62)
	local v1285 = {pcall(fn64)}
	local v1286 = v1285[2]
	if not v1285[1] then
		t17.frameErrN = (t17.frameErrN or 0) + 1
		if not t17.frameErr then
			t17.frameErr = tostring(v1286)
		end
	end
	local v1287 = os.clock() - clock13
	local v1288 = t22
	local v1289 = "cpuN"
	local v1290 = t22
	local v1291 = "cpuSum"
	local v1292 = (t22.cpuN or 0) + 1
	v1290[v1291] = (t22.cpuSum or 0) + v1287
	v1288[v1289] = v1292
	if v1287 > (t22.cpuMax or 0) then
		t22.cpuMax = v1287
	end
end)
local conn = RunService.RenderStepped:Connect(function()
	pcall(fn90)
end)
v385.antiAfk(function()
	return t25.antiAfk
end, function()
	return v387
end)
local t = {}
local function fn91(a555)
	if a555 then
		if #t > 0 or not getconnections then
			return
		end
		pcall(function()
			for k108, v1294 in ipairs(getconnections(localPlayer.Idled)) do
				if v1294.Enabled ~= false and v1294.Disable then
					v1294:Disable()
					t[#t + 1] = v1294
				end
			end
		end)
	else
		for k107, v1293 in ipairs(t) do
			pcall(function()
				v1293:Enable()
			end)
		end
		t = {}
	end
end
task.spawn(function()
	while v387 do
		fn91(t25.antiAfk)
		task.wait(5)
	end
end)
local function fn92()
	if t25.desyncBot then
		return "DESYNC · " .. t22.status
	end
	if not (v389.autoHit or v389.autoServe) then
		return "Idle"
	end
	if t25.aggroBot then
		return "AGGRO · " .. t22.status
	end
	if t25.autoBot then
		return "BOT · " .. t22.status
	end
	return t22.status
end
local fn93 = nil
new = v386.new({
	name = "Volley Bomb",
	discord = {code = t26.discord, always = true, text = "Our Discord: every SOLO script, live status and help."},
	version = v384,
	accent = Color3.fromRGB(255, 110, 150),
	hotkey = Enum.KeyCode.Insert,
	settings = t25,
	onChange = function()
		config.touch()
	end,
	onUnload = function()
		fn93()
	end,
	status = function()
		return fn92()
	end,
	footer = {
		top = function()
			return string.format("Hits %d  ·  Spikes %d  ·  Dives %d", t22.hits, t22.spikes, t22.dives)
		end,
		bottom = function()
			return string.format("Last %s (q %.2f)  ·  rejected %d  ·  missed %d", t22.lastKind, t22.lastQ, t22.rejected, t22.misses)
		end,
		busy = function()
			return t25.autoBot or t25.aggroBot or t25.desyncBot or t25.autoHit
		end
	},
	hud = function()
		if not t25.statusHud then
			return false
		end
		return string.format("%s%s%s", new:hudBrand(), new.hudSep, fn92())
	end
})
local colors = new.colors
function t18.pingLine()
	local floor3 = math.floor(fn40() * 1000 + 0.5)
	return string.format("Ping %d ms (%s) · ping matters more than anything else for the bot", floor3, floor3 < 120 and "good" or floor3 < 200 and "OK" or "BAD — expect lost balls")
end
function t18.pingHint()
	return "High ping = the server sees the ball late. On bad ping don't expect the bot to win every round"
end
local v1295 = new:tab("Win Bot", "trophy", "Plays to WIN: smart aim, safe plays")
new:cards(v1295, {
	{
		title = "HITS",
		value = function()
			return tostring(t22.hits)
		end,
		sub = function()
			return "Server-confirmed · rejected " .. t22.rejected .. " · missed " .. t22.misses
		end
	},
	{
		title = "STATUS",
		value = function()
			return fn92()
		end,
		sub = function()
			return "Serves " .. t22.serves
		end
	}
})
new:section(v1295, "Auto Bot")
new:toggle(v1295, "Auto Bot", "autoBot", {
	desc = "One switch: serves, reads every bounce, runs to the intercept, spikes and dives by itself, aims where they can't reach",
	cb = function(a556)
		if a556 and t25.desyncBot then
			pcall(function()
				new:set("desyncBot", false)
			end)
		end
	end
})
new:info(v1295, function()
	return "Everything turns on by itself: hits, serves, moves, spikes, dives, ability. The Auto tab is only for playing without the bot"
end)
new:info(v1295, t18.pingLine)
new:info(v1295, t18.pingHint)
if t7.onDelta then
	new:info(v1295, function()
		return "You are on Delta: the bot wins much less here than on PC executors"
	end)
end
v1295 = new:tab("Desync Bot", "skull", "Takes every ball standing still")
new:cards(v1295, {
	{
		title = "HITS",
		value = function()
			return tostring(t22.hits)
		end,
		sub = function()
			return string.format("Standing spikes %d · bumps %d · rejected %d", t14.spikes, t14.bumps, t22.rejected)
		end
	},
	{
		title = "REACH",
		value = function()
			return string.format("%.0f st", t14.reach())
		end,
		sub = function()
			return string.format("Desync %.0f of 15 st · %s", t14.cap(), t14.last)
		end
	}
})
new:section(v1295, "Desync Bot")
new:info(v1295, function()
	return "Not confirmed, but a ban risk is possible. No bans reported so far"
end)
if t7.onDelta then
	new:info(v1295, function()
		return "You are on Delta: Desync Bot wins far less here too"
	end)
end
new:info(v1295, function()
	return fn9() and "Tested on Potassium only. Your executor: direct mode ON, all good" or "Tested on Potassium only. Your executor: no direct mode (" .. tostring(t21.why) .. ") — keys instead"
end)
new:toggle(v1295, "Desync Bot", "desyncBot", {
	desc = "Stands in one spot and takes every ball in your zone: no running, no jumping, no turning",
	cb = function(a557)
		if a557 then
			if t25.autoBot then
				pcall(function()
					new:set("autoBot", false)
				end)
			end
			t14.start()
		else
			t14.stop()
		end
	end
})
new:info(v1295, function()
	return "Every hit carries your position, and the server trusts it within 15 studs of the real one"
end)
new:info(v1295, function()
	local v1296, v1297 = fn4()
	local v1298 = v1297 and req.ZoneAt(fn5(), v1297.Position)
	if not v1298 then
		return string.format("Reach %.0f st · waiting for a round", t14.reach())
	end
	return string.format("Zone %.0f×%.0f st: farthest corner %.0f st from the middle, you reach %.0f", v1298.Size.X, v1298.Size.Z, math.sqrt((v1298.Size.X / 2) ^ 2 + (v1298.Size.Z / 2) ^ 2), t14.reach())
end)
new:slider(v1295, "Desync", "dsyLie", 0, 14, 1, {
	suffix = " st",
	desc = "How far a hit may claim you stand from your real spot. Past 15 the server drops it"
})
new:toggle(v1295, "Full-power spikes from the ground", "dsySpike", {desc = "Claims the jump and the ball right over your head: every spike leaves at top speed"})
new:toggle(v1295, "Step for balls out of reach", "dsyWalk", {desc = "Walks the few studs that bring a corner ball in reach, then stops. Off = never moves"})
new:toggle(v1295, "Auto serve", "dsyServe")
new:info(v1295, function()
	return string.format("Aim is the Auto Bot one: where they can't get to it. Last: %s", t14.last)
end)
v1295 = new:tab("Good stuff", "star", "Free aim: the ball goes where you look")
new:section(v1295, "Free aim")
new:toggle(v1295, "Free aim", "freeAim", {
	desc = "The ball flies where your camera looks, whichever way your body is turned — aiming never spins your character"
})
new:info(v1295, function()
	return "The game reads the hit direction off your character once, inside the hit itself. Free aim hands it the camera vector there and puts your body back in the same frame, so nothing turns on screen and nothing is replicated"
end)
new:info(v1295, function()
	return "This is for the balls you hit yourself. With Auto Bot on the bot keeps its own aim — free aim only stops the turn"
end)
v1295 = new:tab("Auto", "bot", "Helpers for playing yourself — Auto Bot ignores these and turns everything on")
new:section(v1295, "Style (without the bot)")
new:toggle(v1295, "Team play (2v2 / 3v3)", "teamPlay", {desc = "Waits in the other half from your teammate — but always takes every ball itself"})
new:toggle(v1295, "Flee shockwaves", "fleeShockwave", {desc = "Shockwave passive kills everyone it touches (even its owner) — run out of the ring"})
new:toggle(v1295, "Emotes after hits", "emotes", {
	desc = "Plays one of your emotes for a second or two after a hit while the ball is away — stops the moment the ball comes back"
})
new:slider(v1295, "Emote chance", "emoteChance", 5, 100, 5, {suffix = "%"})
new:toggle(v1295, "Human-like moves", "humanize", {desc = "Walks around its zone now and then and watches the ball — doesn't stand like a bot"})
new:section(v1295, "Auto hit · manual (when Auto Bot is off)")
new:toggle(v1295, "Auto hit", "autoHit", {desc = "Swings for you the moment the ball is in reach — the game does the hit itself"})
new:toggle(v1295, "Bump (on ground)", "hitBump")
new:toggle(v1295, "Spike (in air)", "hitSpike")
new:toggle(v1295, "Full-power spike timing", "perfectSpike", {desc = "Wait until the ball is in the sweet spot above your head"})
new:slider(v1295, "Reaction delay", "humanDelay", 0, 0.3, 0.01, {suffix = " s", desc = "Small random delay before the click"})
new:slider(v1295, "Range margin", "hitMargin", 0, 2, 0.1, {suffix = " st", desc = "Click only this far inside your legit range"})
pcall(function()
	new:dropdown(v1295, "Aim", "aimMode", {"smart", "enemy", "far", "facing"}, {
		smart = "Smart (unreachable)",
		enemy = "Open enemy",
		far = "Farthest zone",
		facing = "Where I face"
	})
end)
new:toggle(v1295, "Use ability on spike", "useAbility", {desc = "Superspike and Adrenaline only: the aim counts their speed"})
new:section(v1295, "Serve · manual")
new:toggle(v1295, "Auto serve", "autoServe")
new:slider(v1295, "Serve delay", "serveDelay", 0, 3, 0.1, {suffix = " s"})
new:section(v1295, "Movement · manual")
new:toggle(v1295, "Auto move to ball", "autoMove", {desc = "Runs to the intercept point (counts bounces and your speed)"})
new:toggle(v1295, "Only when it's coming to me", "moveOnlyMine")
new:toggle(v1295, "Auto dive", "autoDive", {desc = "Dives when the ball is out of reach on foot (needs Auto move)"})
new:toggle(v1295, "Auto jump for spikes", "autoJump", {desc = "Times the jump so the ball meets you at the top"})
v1295 = new:tab("Visuals", "eye", "See the whole flight")
new:toggle(v1295, "Prediction", "espLanding", {desc = "Landing ring with pulse, light beam, countdown. Crimson = your zone"})
new:toggle(v1295, "Path + bounce points", "espPath", {desc = "Glowing trajectory and gold dots where it hits walls"})
new:toggle(v1295, "Ball highlight", "espBall", {desc = "See the ball through everything"})
v1295 = new:tab("Packs", "package", "Open Ball + Explosions packs for coins")
new:cards(v1295, {
	{
		title = "COINS",
		value = function()
			return v385.fmt(fn70())
		end,
		sub = function()
			return "Spent " .. v385.fmt(t6.spent)
		end
	},
	{
		title = "OPENED",
		value = function()
			return tostring(t6.opened.Balls + t6.opened.Explosions)
		end,
		sub = function()
			return string.format("Ball %d · Explosions %d · new %d", t6.opened.Balls, t6.opened.Explosions, t6.new)
		end
	}
})
new:toggle(v1295, "Auto open packs", "packAuto", {
	desc = "Opens Basic Ball Pack and Basic Explosions Pack in equal numbers until the coins run out. No animation, works from anywhere",
	cb = function()
		if t25.packAuto then
			fn76()
		end
	end
})
new:toggle(v1295, "Skip a finished collection", "packSkipDone", {desc = "Once you own every skin from a pack, the rest of the coins go to the other pack"})
new:slider(v1295, "Keep coins", "packReserve", 0, 20000, 500, {desc = "Never spend below this amount"})
new:slider(v1295, "Delay", "packDelay", 0.05, 1, 0.05, {suffix = " s", desc = "Pause between purchases"})
new:info(v1295, function()
	return "Status: " .. t6.status .. " · last: " .. t6.last
end)
new:info(v1295, function()
	return fn74("Balls")
end)
new:info(v1295, function()
	return fn74("Explosions")
end)
new:section(v1295, "Rewards")
new:toggle(v1295, "Auto claim rewards", "claimAuto", {
	desc = "Collects finished achievements, daily quests, daily login and Turkey's Challenge rewards as soon as they are ready"
})
new:info(v1295, t4.turkeyLine)
new:info(v1295, function()
	return string.format("Claimed this session: %d · last: %s", t4.count, t4.last)
end)
new:section(v1295, "Wheels")
new:toggle(v1295, "Auto spin wheels", "wheelAuto", {
	desc = "Spins the regular wheel (all stored spins + the free one every 15 min) and the event wheel (3 coin spins a day), no animation"
})
new:info(v1295, function()
	local v1299 = fn77({"Events", "Bounty"})
	return string.format("Wheel: %s · spins left %d · done %d · event done %d (used today %s/%s)", t5.status, (tonumber(fn77("Spins")) or 0) + (tonumber(fn77("LuckySpins")) or 0), t5.spins, t5.eventSpins, tostring(type(v1299) == "table" and v1299.CoinSpinsUsed or "?"), tostring(t5.bounty and t5.bounty.Wheel and t5.bounty.Wheel.DailyCoinSpins or "?"))
end)
new:info(v1295, function()
	return "Last wheel: " .. t5.last
end)
new:info(v1295, function()
	return "Every drop: workspace/" .. v625 .. "/packs.txt"
end)
v1295 = new:tab("Stats", "activity", "Wins, losses, streaks")
new:cards(v1295, {
	{
		title = "THIS RUN",
		value = function()
			return string.format("%d-%d", t17.wins, t17.losses)
		end,
		sub = function()
			return string.format("%d bot rounds · %s", t17.wins + t17.losses, t8.pctTxt(t17.wins, t17.losses))
		end
	},
	{
		title = "ALL TIME",
		value = function()
			return t8.pctTxt(t8.all.wins, t8.all.losses)
		end,
		sub = function()
			return string.format("%d W · %d L · %d rounds", t8.all.wins, t8.all.losses, t8.all.rounds)
		end
	},
	{
		title = "STREAK",
		value = function()
			return tostring(t8.all.streak or 0)
		end,
		sub = function()
			return string.format("best %d · sessions %d", t8.all.best or 0, t8.all.sessions or 0)
		end
	}
})
new:info(v1295, function()
	return "Last round: " .. (t17.lastVerdict == "WIN" and "WIN" or t17.lastVerdict)
end)
new:info(v1295, function()
	return "Why it lost (all time): " .. t8.codesLine(t8.all.codes)
end)
new:info(v1295, function()
	return "This run: " .. t8.codesLine(t8.sess.codes)
end)
new:info(v1295, function()
	return "Round: " .. fn41()
end)
new:info(v1295, function()
	if t17.botRound then
		return string.format("Counting this round: %s is playing it", t25.desyncBot and "Desync Bot" or "Auto Bot")
	end
	return "Only rounds Auto Bot played from the start are counted"
end)
new:section(v1295, "Help the bot (beta)")
new:toggle(v1295, "Send anonymous match results", "telemetry", {
	desc = "Sends only the result, the loss verdict, the mode and the script version — no nickname, no user id, no server. This is what makes the bot stop losing"
})
new:info(v1295, function()
	return string.format("Reports sent %d · failed %d · last: %s", t7.sent, t7.fail, t7.last)
end)
new:info(v1295, function()
	if t7.fail == 0 then
		return "Every result reached the server"
	end
	return string.format("%d report(s) did not go through — tell SOLO scripts on Discord", t7.fail)
end)
new:button(v1295, "Send my results now", function()
	t7.flush(true)
	t7.session("manual")
	t8.save(true)
	new:toast("Thanks", "Results sent · " .. string.format("%d W / %d L all time", t8.all.wins, t8.all.losses), colors.good, 5)
end)
v1295 = new:tab("Misc", "sliders", "Anti-AFK, server hop, HUD")
new:section(v1295, "Server")
new:toggle(v1295, "Auto server hop", "autoHop", {
	desc = "Too few players for 40s (outside a round) → jumps to the fullest public server and reloads itself",
	cb = function()
		fn83()
	end
})
new:slider(v1295, "Min players", "hopMin", 2, 10, 1)
new:button(v1295, "Hop now", function()
	fn85("manual")
end)
new:info(v1295, function()
	return string.format("Players %d/%d · hop: %s", #Players:GetPlayers(), Players.MaxPlayers, t3.last)
end)
new:section(v1295, "Background mode")
new:toggle(v1295, "Direct mode", "direct", {
	desc = "Hits, serves, dives and the ability go straight through the game's own functions — no key presses, Roblox doesn't have to be the active window"
})
new:info(v1295, function()
	if fn9() then
		return "Direct: ON · window focus not needed"
	end
	return "Direct: off (" .. (t25.direct and t21.why or "disabled") .. ") · using key presses"
end)
new:toggle(v1295, "Use Roblox Pin helper", "focusHelper", {desc = "Only for key-press mode: scripts/tools/roblox_pin.py focuses Roblox for each press"})
new:info(v1295, function()
	if fn9() then
		return "Helper: not needed in Direct mode"
	end
	local v1300 = fn13("HitBall")
	return string.format("Helper: %s · Hit key: %s", fn14() and "ON" or "off", v1300 and string.char(v1300) or "MOUSE (set a key!)")
end)
new:section(v1295, "Community")
new:discord(v1295)
new:info(v1295, function()
	return "discord.gg/" .. t26.discord .. " - releases, live status and help"
end)
new:section(v1295, "Session")
new:toggle(v1295, "Anti-AFK", "antiAfk", {desc = "Blocks the idle kick"})
new:toggle(v1295, "Status HUD", "statusHud", {desc = "Compact line at the top"})
new:toggle(v1295, "Save settings", "saveConfig", {
	cb = function()
		config.save(true)
	end
})
new:button(v1295, "Rejoin server", function()
	v385.rejoin()
end)
new:button(v1295, "Unload SOLO scripts", function()
	new:destroy()
end, true)
function fn93()
	if not v387 then
		return
	end
	if config.dirty then
		config.save()
	end
	v387 = false
	pcall(function()
		conn2:Disconnect()
	end)
	for k109, v1301 in ipairs({"addCon", "fpsCon", "inCon"}) do
		pcall(function()
			if t7[v1301] then
				t7[v1301]:Disconnect()
			end
		end)
	end
	pcall(function()
		conn:Disconnect()
	end)
	pcall(function()
		conn4:Disconnect()
	end)
	pcall(fn91, false)
	pcall(function()
		conn3:Disconnect()
	end)
	pcall(function()
		if delfile and isfile and isfile(t3.FLAG) then
			delfile(t3.FLAG)
		end
	end)
	for k110, v1302 in ipairs(t9) do
		pcall(function()
			v1302:Disconnect()
		end)
	end
	pcall(function()
		fn38("SESSION", string.format("end · rounds %d W %d L %d", t17.round, t17.wins, t17.losses))
	end)
	pcall(function()
		if v1255 then
			v1255:Destroy()
		end
	end)
	for k111, v1303 in ipairs(t2.lines) do
		pcall(function()
			v1303:Destroy()
		end)
	end
	for k112, v1304 in ipairs(t2.dots) do
		pcall(function()
			v1304:Destroy()
		end)
	end
	for k113, v1305 in ipairs({"ring", "pulse", "core", "beam", "bb"}) do
		pcall(function()
			if t2[v1305] then
				t2[v1305]:Destroy()
			end
		end)
	end
	pcall(function()
		local v1306 = {fn4()}
		local v1307 = v1306[3]
		local v1308 = v1306[2]
		local v1309 = v1307
		if v1309 then
			v1309.AutoRotate = true
			if v763 then
				v1309:MoveTo(v1308.Position)
			end
		end
	end)
	pcall(t7.flush, true)
	pcall(t7.session, "unload")
	pcall(t8.save, true)
	_G.SoloUnload = nil
	_G.SoloState = nil
end
function _G.SoloUnload()
	new:destroy()
end
_G.SoloState = {
	S = t25,
	Stat = t22,
	E = v389,
	set = function(a558, a559)
		new:set(a558, a559)
	end,
	show = function(a560)
		pcall(function()
			new:show(a560)
		end)
	end,
	info = function()
		local v1310 = req2 and req2._state
		return {
			status = fn92(),
			hits = t22.hits,
			spikes = t22.spikes,
			serves = t22.serves,
			misses = t22.misses,
			lastKind = t22.lastKind,
			lastQ = t22.lastQ,
			round = localPlayer:GetAttribute("InRound"),
			dead = v1310 and v1310.Dead,
			sent = t22.sent,
			rejected = t22.rejected,
			roundStats = fn41(),
			emotes = string.format("%d | last %s | tracks %d", t15.count, t15.last, (function()
				local v1311 = 0
				pcall(function()
					for v1312 in pairs(v635._tracks) do
						v1311 = v1311 + 1
					end
				end)
				return v1311
			end)()),
			claim = string.format("%d | %s", t4.count, t4.last),
			turkey = t4.turkeyLine(),
			wheel = string.format("%s | spins %d | event %d | last %s", t5.status, t5.spins, t5.eventSpins, t5.last),
			packs = string.format("%s | %s | %s | spent %d | coins %d", t6.status, fn74("Balls"), fn74("Explosions"), t6.spent, fn70()),
			stats = string.format("run %dW/%dL | all %dW/%dL %s | streak %d (best %d) | %s", t17.wins, t17.losses, t8.all.wins, t8.all.losses, t8.pctTxt(t8.all.wins, t8.all.losses), t8.all.streak or 0, t8.all.best or 0, t8.codesLine(t8.all.codes)),
			telemetry = string.format("%s | sent %d fail %d | %s", tostring(t25.telemetry), t7.sent, t7.fail, t7.last),
			cpu = t7.cpu(false),
			exec = t7.exec,
			onDelta = t7.onDelta,
			free = t26.line(),
			locked = v388,
			kills = t22.kills,
			aggro = t25.aggroBot,
			direct = fn9(),
			directWhy = t21.why,
			directErr = t21.err,
			idleOff = #t,
			version = v384
		}
	end
}
new:select("Win Bot")
new:show(true)
if not (req2 and req) then
	new:toast("Bot can't start", "Your executor couldn't load the game's modules", colors.bad, 12)
	new:announce({
		tag = "vbnomod",
		version = v384,
		once = false,
		dur = 40,
		button = "Got it",
		header = "The bot can't play here",
		title = "Your executor couldn't load Volley Bomb's game modules, so Auto Bot and Desync Bot stand still.",
		items = {
			{
				icon = "alert-triangle",
				title = "Not a bug in your settings",
				text = "The executor can't require the game's scripts"
			},
			{
				icon = "power",
				title = "What works",
				text = "A PC executor that can. Rounds here are not counted as bot losses"
			}
		}
	})
elseif v388 then
	new:toast("Free access ended", string.format("Was free until %s · discord.gg/%s", t26.label, t26.discord), colors.bad, 16)
	new:announce({
		tag = "vbfree",
		version = v384,
		once = false,
		dur = 40,
		button = "Got it",
		header = "Free access ended",
		title = string.format("The free day is over (%s). Menu and stats still work — Auto Bot does not.", t26.label),
		items = {
			{icon = "power", title = "Auto Bot is off", text = "This build was the one-day free beta"},
			{
				icon = "activity",
				title = "Your stats stay",
				text = "Stats tab · " .. string.format("%d W / %d L", t8.all.wins, t8.all.losses)
			},
			{icon = "gift", title = "Paid version", text = "discord.gg/" .. t26.discord}
		}
	})
else
	new:toast("SOLO scripts " .. v384, "Volley Bomb Auto Bot · FREE · Insert = menu", colors.acc, 7)
	if t7.onDelta then
		new:announce({
			tag = "vbdelta",
			version = v384,
			once = false,
			dur = 30,
			button = "Got it",
			header = "You are on Delta",
			title = "Auto Bot and Desync Bot win much less on Delta. Don't count on strong results here.",
			items = {
				{
					icon = "alert-triangle",
					title = "Delta: far fewer wins",
					text = "The same bot wins a lot more on PC executors"
				},
				{icon = "skull", title = "New: Desync Bot", text = "Its own tab. Takes every ball standing still"}
			}
		})
	else
		new:announce({
			tag = "vbfree",
			version = "v6.0",
			dur = 28,
			button = "Let's play",
			header = "New: Desync Bot",
			title = "Takes every ball in your zone standing still.",
			items = {
				{
					icon = "skull",
					title = "Desync Bot",
					text = "Its own tab. No running, no jumping: full-power spikes from the ground"
				}
			}
		})
	end
end
