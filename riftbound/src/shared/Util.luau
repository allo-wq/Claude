--[[
	Util
	Small pure helpers shared by server and client. No side effects at require time.

	Tables:      DeepCopy, ShallowCopy, Reconcile(target, defaults), Merge, Count, Keys, Contains, Shuffle
	Random:      WeightedPick(list, weightKey?, rng?), WeightedKey(map, rng?), RandomRange(range, rng?),
	             RandomInt(min, max, rng?), Chance(p, rng?), RandomPointInCircle(center, minR, maxR, rng?)
	Math:        Round(n, decimals?), Lerp, InverseLerp, Clamp01, ApproxEqual, IsFinite, FlatDistance, FlatDirection
	Formatting:  FormatNumber(1234) -> "1.2K", FormatComma(12345) -> "12,345", FormatTime(65) -> "1:05",
	             FormatDuration(3725) -> "1h 2m", FormatCooldown(4.26) -> "4.3", FormatPercent(0.153) -> "15.3%", FormatSigned(5) -> "+5",
	             Plural(n, word)
	Geometry:    OffsetToCFrame({x, y, z, rx, ry, rz}) (degrees), ScaledOffsetToCFrame(offset, scale),
	             CFrameToOffset, PartTypeFor(shape), NewShapePart(shape)
	Colours:     LerpColor, Darken, Lighten
	Ids:         NewUid() -> 16-char hex string
]]

local HttpService = game:GetService("HttpService")

local Util = {}

------------------------------------------------------------------------------------------
-- Tables
------------------------------------------------------------------------------------------

function Util.DeepCopy<T>(value: T): T
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in pairs(value :: any) do
		out[Util.DeepCopy(k)] = Util.DeepCopy(v)
	end
	return (out :: any) :: T
end

function Util.ShallowCopy<T>(value: T): T
	if type(value) ~= "table" then
		return value
	end
	return table.clone(value :: any) :: any
end

-- Recursively fills missing keys of `target` from `defaults` (used for profile migration).
-- Returns target.
function Util.Reconcile(target: { [any]: any }, defaults: { [any]: any }): { [any]: any }
	for k, v in pairs(defaults) do
		if target[k] == nil then
			target[k] = Util.DeepCopy(v)
		elseif type(v) == "table" and type(target[k]) == "table" then
			Util.Reconcile(target[k], v)
		end
	end
	return target
end

-- Shallow merge: returns a new table with b's keys overriding a's.
function Util.Merge(a: { [any]: any }?, b: { [any]: any }?): { [any]: any }
	local out = {}
	if a then
		for k, v in pairs(a) do
			out[k] = v
		end
	end
	if b then
		for k, v in pairs(b) do
			out[k] = v
		end
	end
	return out
end

function Util.Count(t: { [any]: any }?): number
	local n = 0
	if t then
		for _ in pairs(t) do
			n += 1
		end
	end
	return n
end

function Util.Keys(t: { [any]: any }): { any }
	local out = {}
	for k in pairs(t) do
		table.insert(out, k)
	end
	return out
end

function Util.Contains(list: { any }, value: any): boolean
	return table.find(list, value) ~= nil
end

function Util.Shuffle<T>(list: { T }, rng: Random?): { T }
	local r = rng or Random.new()
	for i = #list, 2, -1 do
		local j = r:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
	return list
end

------------------------------------------------------------------------------------------
-- Random
------------------------------------------------------------------------------------------

local defaultRng = Random.new()

local function nextNumber(rng: Random?): number
	return (rng or defaultRng):NextNumber()
end

-- Picks one entry from an array of tables with a weight field (default "Weight").
-- Returns (entry, index) or nil when the list is empty / all weights are <= 0.
function Util.WeightedPick<T>(list: { T }, weightKey: string?, rng: Random?): (T?, number?)
	local key = weightKey or "Weight"
	local total = 0
	for _, e in ipairs(list) do
		local w = tonumber((e :: any)[key]) or 0
		if w > 0 then
			total += w
		end
	end
	if total <= 0 then
		return nil, nil
	end
	local roll = nextNumber(rng) * total
	local acc = 0
	for i, e in ipairs(list) do
		local w = tonumber((e :: any)[key]) or 0
		if w > 0 then
			acc += w
			if roll <= acc then
				return e, i
			end
		end
	end
	return list[#list], #list
end

-- Picks a key from a {[key] = weight} map. Iteration order is made deterministic by sorting keys.
function Util.WeightedKey(map: { [any]: number }, rng: Random?): any
	local keys = {}
	local total = 0
	for k, w in pairs(map) do
		if type(w) == "number" and w > 0 then
			table.insert(keys, k)
			total += w
		end
	end
	if total <= 0 then
		return nil
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	local roll = nextNumber(rng) * total
	local acc = 0
	for _, k in ipairs(keys) do
		acc += map[k]
		if roll <= acc then
			return k
		end
	end
	return keys[#keys]
end

-- range = {Min = a, Max = b} (numbers). Returns a float in [Min, Max].
function Util.RandomRange(range: { Min: number, Max: number }, rng: Random?): number
	return range.Min + (range.Max - range.Min) * nextNumber(rng)
end

function Util.RandomInt(min: number, max: number, rng: Random?): number
	if max < min then
		min, max = max, min
	end
	return (rng or defaultRng):NextInteger(math.floor(min), math.floor(max))
end

function Util.Chance(p: number, rng: Random?): boolean
	if p <= 0 then
		return false
	end
	if p >= 1 then
		return true
	end
	return nextNumber(rng) < p
end

-- Uniform random point on the XZ plane in a ring around center (Y kept).
function Util.RandomPointInCircle(center: Vector3, minRadius: number, maxRadius: number, rng: Random?): Vector3
	local angle = nextNumber(rng) * math.pi * 2
	local r = math.sqrt(minRadius * minRadius + (maxRadius * maxRadius - minRadius * minRadius) * nextNumber(rng))
	return center + Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r)
end

------------------------------------------------------------------------------------------
-- Math
------------------------------------------------------------------------------------------

function Util.Round(n: number, decimals: number?): number
	local m = 10 ^ (decimals or 0)
	return math.floor(n * m + 0.5) / m
end

function Util.Lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function Util.InverseLerp(a: number, b: number, v: number): number
	if a == b then
		return 0
	end
	return (v - a) / (b - a)
end

function Util.Clamp01(n: number): number
	return math.clamp(n, 0, 1)
end

function Util.ApproxEqual(a: number, b: number, epsilon: number?): boolean
	return math.abs(a - b) <= (epsilon or 1e-4)
end

function Util.IsFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function Util.FlatDistance(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

-- Unit XZ direction from a to b (zero vector when equal).
function Util.FlatDirection(a: Vector3, b: Vector3): Vector3
	local d = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	if d.Magnitude < 1e-4 then
		return Vector3.zero
	end
	return d.Unit
end

------------------------------------------------------------------------------------------
-- Formatting
------------------------------------------------------------------------------------------

local SUFFIXES = { "K", "M", "B", "T", "Qa", "Qi" }

-- 950 -> "950", 1234 -> "1.2K", 15300 -> "15.3K", 3400000 -> "3.4M". Negative numbers keep sign.
function Util.FormatNumber(n: number): string
	if not Util.IsFinite(n) then
		return "0"
	end
	local sign = if n < 0 then "-" else ""
	local v = math.abs(n)
	if v < 1000 then
		if v == math.floor(v) then
			return sign .. string.format("%d", v)
		end
		return sign .. string.format("%.1f", v):gsub("%.0$", "")
	end
	local idx = 0
	while v >= 1000 and idx < #SUFFIXES do
		v /= 1000
		idx += 1
	end
	local s
	if v >= 100 then
		s = string.format("%d", math.floor(v))
	else
		s = string.format("%.1f", math.floor(v * 10) / 10):gsub("%.0$", "")
	end
	return sign .. s .. SUFFIXES[idx]
end

-- 1234567 -> "1,234,567"
function Util.FormatComma(n: number): string
	if not Util.IsFinite(n) then
		return "0"
	end
	local sign = if n < 0 then "-" else ""
	local s = tostring(math.floor(math.abs(n)))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return sign .. out
end

-- Clock style: 65 -> "1:05", 3725 -> "1:02:05". Negative values clamp to 0.
function Util.FormatTime(seconds: number): string
	local s = math.max(0, math.floor(tonumber(seconds) or 0))
	local h = s // 3600
	local m = (s % 3600) // 60
	local sec = s % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, sec)
	end
	return string.format("%d:%02d", m, sec)
end

-- Words style: 45 -> "45s", 125 -> "2m 5s", 3725 -> "1h 2m", 90000 -> "1d 1h".
function Util.FormatDuration(seconds: number): string
	local s = math.max(0, math.floor(tonumber(seconds) or 0))
	local d = s // 86400
	local h = (s % 86400) // 3600
	local m = (s % 3600) // 60
	local sec = s % 60
	if d > 0 then
		return string.format("%dd %dh", d, h)
	elseif h > 0 then
		return string.format("%dh %dm", h, m)
	elseif m > 0 then
		return if sec > 0 then string.format("%dm %ds", m, sec) else string.format("%dm", m)
	end
	return string.format("%ds", sec)
end

-- Cooldown text: 4.26 -> "4.3", 12 -> "12".
function Util.FormatCooldown(seconds: number): string
	local s = math.max(0, tonumber(seconds) or 0)
	if s < 10 then
		return string.format("%.1f", s)
	end
	return tostring(math.ceil(s))
end

function Util.FormatPercent(fraction: number, decimals: number?): string
	local d = decimals or 1
	local v = Util.Round((tonumber(fraction) or 0) * 100, d)
	if v == math.floor(v) then
		return string.format("%d%%", v)
	end
	return string.format("%." .. d .. "f%%", v)
end

function Util.FormatSigned(n: number, decimals: number?): string
	local v = Util.Round(n, decimals or 0)
	local s = if v == math.floor(v) then string.format("%d", v) else tostring(v)
	return if v >= 0 then "+" .. s else s
end

function Util.Plural(n: number, word: string, pluralWord: string?): string
	if n == 1 then
		return "1 " .. word
	end
	return Util.FormatComma(n) .. " " .. (pluralWord or (word .. "s"))
end

------------------------------------------------------------------------------------------
-- Geometry
------------------------------------------------------------------------------------------

-- {x, y, z, rxDeg, ryDeg, rzDeg} -> CFrame (rotation applied X then Y then Z, CFrame.Angles order).
function Util.OffsetToCFrame(offset: { number }?): CFrame
	if not offset then
		return CFrame.identity
	end
	local x, y, z = offset[1] or 0, offset[2] or 0, offset[3] or 0
	local rx, ry, rz = offset[4] or 0, offset[5] or 0, offset[6] or 0
	return CFrame.new(x, y, z) * CFrame.Angles(math.rad(rx), math.rad(ry), math.rad(rz))
end

-- Same as OffsetToCFrame but scales the position part.
function Util.ScaledOffsetToCFrame(offset: { number }?, scale: number): CFrame
	if not offset then
		return CFrame.identity
	end
	local x, y, z = (offset[1] or 0) * scale, (offset[2] or 0) * scale, (offset[3] or 0) * scale
	local rx, ry, rz = offset[4] or 0, offset[5] or 0, offset[6] or 0
	return CFrame.new(x, y, z) * CFrame.Angles(math.rad(rx), math.rad(ry), math.rad(rz))
end

function Util.CFrameToOffset(cf: CFrame): { number }
	local rx, ry, rz = cf:ToEulerAnglesXYZ()
	return { cf.X, cf.Y, cf.Z, math.deg(rx), math.deg(ry), math.deg(rz) }
end

-- PartType for a visual spec Shape string ("Block", "Ball", "Cylinder", "Wedge", "CornerWedge").
-- Wedge / CornerWedge are not PartTypes: build them as WedgePart / CornerWedgePart instead.
function Util.PartTypeFor(shape: string): Enum.PartType
	if shape == "Ball" then
		return Enum.PartType.Ball
	elseif shape == "Cylinder" then
		return Enum.PartType.Cylinder
	end
	return Enum.PartType.Block
end

-- Creates an unparented part for a visual spec shape (WedgePart for "Wedge").
function Util.NewShapePart(shape: string): BasePart
	if shape == "Wedge" then
		return Instance.new("WedgePart")
	elseif shape == "CornerWedge" then
		return Instance.new("CornerWedgePart")
	end
	local p = Instance.new("Part")
	p.Shape = Util.PartTypeFor(shape)
	return p
end

------------------------------------------------------------------------------------------
-- Colours
------------------------------------------------------------------------------------------

function Util.LerpColor(a: Color3, b: Color3, t: number): Color3
	return a:Lerp(b, math.clamp(t, 0, 1))
end

function Util.Darken(c: Color3, amount: number): Color3
	return c:Lerp(Color3.new(0, 0, 0), math.clamp(amount, 0, 1))
end

function Util.Lighten(c: Color3, amount: number): Color3
	return c:Lerp(Color3.new(1, 1, 1), math.clamp(amount, 0, 1))
end

------------------------------------------------------------------------------------------
-- Ids
------------------------------------------------------------------------------------------

-- 16 hex chars, unique enough for inventory uids.
function Util.NewUid(): string
	local guid = HttpService:GenerateGUID(false):gsub("-", "")
	return string.lower(string.sub(guid, 1, 16))
end

return Util
