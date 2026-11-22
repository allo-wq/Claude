--!native
-- Extracts the Policy module from Wolvot scripts, loads a synthetic model with
-- the real 30 MB layout, checks that every script's forward pass agrees with
-- the first one, and times it.
--   luaurun policy_bench.luau [nojit] <scriptA> [scriptB ...]
local files = {}
for i = 1, #ARGS do if ARGS[i] ~= "nojit" and ARGS[i] ~= "jit" then table.insert(files, ARGS[i]) end end

local function extractPolicy(path)
    local src = assert(hostread(path), "cannot read " .. path)
    local a = assert(string.find(src, "local Policy=(function()", 1, true), "Policy start not found")
    local b = assert(string.find(src, "\n    Controller=(function()", a, true), "Policy end not found")
    local body = string.sub(src, a + #"local Policy=(function()", b - 1)
    body = string.gsub(body, "end%)%(%)%s*$", "")
    return assert(loadnative("--!native\n--!optimize 2\n" .. body, "@" .. path .. ":Policy"))()
end

local specs = { { 109, 1024 }, { 1024, 1024 }, { 1024, 1024 }, { 1024, 1024 }, { 1024, 1024 },
    { 1024, 1024 }, { 1024, 1024 }, { 1024, 1024 }, { 1024, 90 } }

local function syntheticModel(bytes, seed)
    local b = buffer.create(bytes)
    local state = seed
    local function rnd() -- xorshift32 in [-1, 1)
        state = bit32.bxor(state, bit32.lshift(state, 13))
        state = bit32.bxor(state, bit32.rshift(state, 17))
        state = bit32.bxor(state, bit32.lshift(state, 5))
        return state / 2147483648 - 1
    end
    local offset = 0
    for index, spec in specs do
        local inputs, outputs = spec[1], spec[2]
        local scale = 1.7 / math.sqrt(inputs)
        for _ = 1, inputs * outputs do buffer.writef32(b, offset, rnd() * scale); offset += 4 end
        for _ = 1, outputs do buffer.writef32(b, offset, rnd() * 0.1); offset += 4 end
        if index < #specs then
            for _ = 1, outputs do buffer.writef32(b, offset, 1 + rnd() * 0.2); offset += 4 end
            for _ = 1, outputs do buffer.writef32(b, offset, rnd() * 0.1); offset += 4 end
        end
    end
    assert(offset == bytes, "layout size " .. offset)
    return b
end

local observations = {}
math.randomseed(42)
for n = 1, 40 do
    local o = table.create(109)
    for i = 1, 109 do o[i] = (math.random() * 2 - 1) * (i % 7 == 0 and 2 or 0.7) end
    observations[n] = o
end

local reference
local results = {}
for _, path in files do
    local Policy = extractPolicy(path)
    local t0 = os.clock()
    local model = syntheticModel(Policy.bytes, 2463534242)
    local t1 = os.clock()
    local network = Policy.load(model)
    local t2 = os.clock()
    model = nil
    -- warm up
    for n = 1, 3 do network:forward(observations[n]) end
    local outputs = {}
    local t3 = os.clock()
    for n = 1, #observations do outputs[n] = table.clone(network:forward(observations[n])) end
    local per = (os.clock() - t3) / #observations * 1000
    local agree, maxDiff = 0, 0
    if reference then
        for n = 1, #observations do
            local ra, rb = 1, 1
            for i = 1, 90 do
                maxDiff = math.max(maxDiff, math.abs(outputs[n][i] - reference[n][i]))
                if outputs[n][i] > outputs[n][ra] then ra = i end
                if reference[n][i] > reference[n][rb] then rb = i end
            end
            if ra == rb then agree += 1 end
        end
    else
        reference = outputs
        agree = #observations
    end
    print(string.format("%-48s load %.0f ms | forward %.2f ms | argmax agree %d/%d | max |dlogit| %.2e",
        path, (t2 - t1) * 1000, per, agree, #observations, maxDiff))
    results[#results + 1] = per
    network = nil
end
