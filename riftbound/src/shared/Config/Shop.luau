--[[
	Config/Shop
	Haven shop terminal offers. Data only.

	Shop.Categories           ordered category ids for UI tabs
	Shop.List                 ordered offer ids
	Shop.Offers[id]           offer definition (see docs/CONFIG_REFERENCE.md)
	Shop.Get(id)              offer or nil

	Price = { Shards = n, Cores = n, Materials = {[materialId] = n} } (missing = 0).
	Gives may contain any of:
	  Items      = { {Id, Rarity} }                       fixed items
	  Crate      = { Pool = {{Id, Weight}}, RarityWeights = {[rarity] = weight} }
	               one random item; its rarity is rolled from RarityWeights then clamped
	               into the item's allowed Rarities (Rarities.Clamp)
	  Materials  = { [materialId] = n }
	  Cores      = n,  Shards = n
	  Ability    = abilityId   unlock token: unlocks the ability at rank 1 (UnlockLevel still applies)
	Limit = nil (unlimited) or { Amount = n, Period = seconds? } - Period nil = lifetime limit.
]]

local Shop = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

Shop.Categories = { "Featured", "Crates", "Gear", "Materials", "Abilities", "Exchange" }

local STARTER_POOL = {
	{ Id = "rift_blade", Weight = 10 },
	{ Id = "pulse_knuckles", Weight = 10 },
	{ Id = "pulse_carbine", Weight = 10 },
	{ Id = "scrap_cleaver", Weight = 8 },
	{ Id = "shockmaul", Weight = 8 },
	{ Id = "neon_pike", Weight = 8 },
	{ Id = "scavenger_vest", Weight = 8 },
	{ Id = "neon_plating", Weight = 8 },
	{ Id = "static_charm", Weight = 8 },
	{ Id = "flux_capacitor", Weight = 6 },
}

local RIFT_POOL = {
	{ Id = "neon_katana", Weight = 10 },
	{ Id = "thornreaper", Weight = 8 },
	{ Id = "rift_longbow", Weight = 8 },
	{ Id = "scrap_launcher", Weight = 8 },
	{ Id = "storm_rifle", Weight = 8 },
	{ Id = "ember_fists", Weight = 8 },
	{ Id = "titan_greatsword", Weight = 6 },
	{ Id = "thornweave_mantle", Weight = 8 },
	{ Id = "arcanist_robes", Weight = 8 },
	{ Id = "phantom_shroud", Weight = 8 },
	{ Id = "vampiric_chip", Weight = 6 },
	{ Id = "predator_lens", Weight = 6 },
	{ Id = "chrono_cog", Weight = 6 },
}

local VOID_POOL = {
	{ Id = "ember_saber", Weight = 8 },
	{ Id = "magma_crusher", Weight = 8 },
	{ Id = "helix_lance", Weight = 8 },
	{ Id = "helix_repeater", Weight = 8 },
	{ Id = "whisper_bow", Weight = 8 },
	{ Id = "voidreaper", Weight = 5 },
	{ Id = "chrono_gauntlets", Weight = 5 },
	{ Id = "eclipse_greatblade", Weight = 4 },
	{ Id = "ashen_warplate", Weight = 8 },
	{ Id = "chrono_carapace", Weight = 5 },
	{ Id = "titan_heart", Weight = 5 },
	{ Id = "ember_sigil", Weight = 6 },
	{ Id = "rift_compass", Weight = 4 },
	{ Id = "void_lantern", Weight = 4 },
}

Shop.List = {
	"survivor_crate",
	"rift_crate",
	"void_crate",
	"starter_carbine",
	"warden_plating",
	"flux_capacitor_rare",
	"predator_lens_epic",
	"scrap_bundle",
	"crystal_cache",
	"spore_pack",
	"ember_cache",
	"chrono_vial",
	"void_flask",
	"cosmic_dust_vial",
	"token_energy_shield",
	"token_rift_explosion",
	"token_gravity_control",
	"core_exchange",
	"core_bundle",
}

Shop.Offers = {
	-- Crates -------------------------------------------------------------------------------
	survivor_crate = {
		Name = "Survivor Crate",
		Description = "A random starter weapon, armor or trinket. Mostly Common, sometimes much better.",
		Category = "Crates",
		Icon = "▣",
		Color = rgb(148, 163, 184),
		MinLevel = 1,
		Price = { Shards = 400 },
		Gives = { Crate = { Pool = STARTER_POOL, RarityWeights = { Common = 60, Uncommon = 30, Rare = 8.5, Epic = 1.5 } } },
		Featured = true,
	},
	rift_crate = {
		Name = "Rift Crate",
		Description = "Gear from the Whisperwood and Ashen frontier. Guaranteed Uncommon or better.",
		Category = "Crates",
		Icon = "◈",
		Color = rgb(139, 92, 246),
		MinLevel = 12,
		Price = { Shards = 1800, Cores = 1 },
		Gives = { Crate = { Pool = RIFT_POOL, RarityWeights = { Uncommon = 52, Rare = 34, Epic = 11, Legendary = 3 } } },
		Featured = true,
	},
	void_crate = {
		Name = "Void Crate",
		Description = "High-tier gear sealed in void glass. Guaranteed Rare or better, with a sliver of a chance at Cosmic.",
		Category = "Crates",
		Icon = "◉",
		Color = rgb(34, 211, 238),
		MinLevel = 28,
		Price = { Shards = 6000, Cores = 5 },
		Gives = { Crate = { Pool = VOID_POOL, RarityWeights = { Rare = 50, Epic = 35, Legendary = 12, Mythic = 2.7, Cosmic = 0.3 } } },
		Featured = true,
	},

	-- Gear ---------------------------------------------------------------------------------
	starter_carbine = {
		Name = "Pulse Carbine (Uncommon)",
		Description = "A reliable ranged option for new survivors.",
		Category = "Gear",
		Icon = "⌁",
		Color = rgb(74, 222, 128),
		MinLevel = 4,
		Price = { Shards = 600 },
		Gives = { Items = { { Id = "pulse_carbine", Rarity = "Uncommon" } } },
		Limit = { Amount = 1 },
	},
	warden_plating = {
		Name = "Warden Neon Plating (Rare)",
		Description = "Haven warden issue armor, tuned for the Neon Ruins.",
		Category = "Gear",
		Icon = "⛨",
		Color = rgb(59, 130, 246),
		MinLevel = 6,
		Price = { Shards = 1800, Materials = { scrap = 20 } },
		Gives = { Items = { { Id = "neon_plating", Rarity = "Rare" } } },
		Limit = { Amount = 1 },
	},
	flux_capacitor_rare = {
		Name = "Flux Capacitor (Rare)",
		Description = "More energy, faster. Ideal for ability-focused builds.",
		Category = "Gear",
		Icon = "⚡",
		Color = rgb(59, 130, 246),
		MinLevel = 8,
		Price = { Shards = 2500, Materials = { rift_crystal = 5 } },
		Gives = { Items = { { Id = "flux_capacitor", Rarity = "Rare" } } },
		Limit = { Amount = 1 },
	},
	predator_lens_epic = {
		Name = "Predator Lens (Epic)",
		Description = "Marks weak points on everything you look at.",
		Category = "Gear",
		Icon = "◎",
		Color = rgb(168, 85, 247),
		MinLevel = 20,
		Price = { Shards = 9000, Cores = 4, Materials = { ember_core = 5 } },
		Gives = { Items = { { Id = "predator_lens", Rarity = "Epic" } } },
		Limit = { Amount = 1 },
	},

	-- Materials ----------------------------------------------------------------------------
	scrap_bundle = {
		Name = "Scrap Bundle",
		Description = "20 Scrap for early upgrades.",
		Category = "Materials",
		Icon = "⚙",
		Color = rgb(148, 163, 184),
		MinLevel = 1,
		Price = { Shards = 60 },
		Gives = { Materials = { scrap = 20 } },
	},
	crystal_cache = {
		Name = "Crystal Cache",
		Description = "8 Rift Crystals.",
		Category = "Materials",
		Icon = "◆",
		Color = rgb(139, 92, 246),
		MinLevel = 5,
		Price = { Shards = 320 },
		Gives = { Materials = { rift_crystal = 8 } },
	},
	spore_pack = {
		Name = "Spore Pack",
		Description = "10 Bio Spores, freshly harvested.",
		Category = "Materials",
		Icon = "✿",
		Color = rgb(163, 230, 53),
		MinLevel = 8,
		Price = { Shards = 320 },
		Gives = { Materials = { bio_spore = 10 } },
	},
	ember_cache = {
		Name = "Ember Cache",
		Description = "6 Ember Cores, still warm.",
		Category = "Materials",
		Icon = "✹",
		Color = rgb(249, 115, 22),
		MinLevel = 15,
		Price = { Shards = 800, Cores = 1 },
		Gives = { Materials = { ember_core = 6 } },
	},
	chrono_vial = {
		Name = "Chrono Vial",
		Description = "3 Chrono Fragments suspended in stasis gel.",
		Category = "Materials",
		Icon = "⧗",
		Color = rgb(45, 212, 191),
		MinLevel = 22,
		Price = { Shards = 1500, Cores = 2 },
		Gives = { Materials = { chrono_fragment = 3 } },
	},
	void_flask = {
		Name = "Void Flask",
		Description = "2 Void Essence. Handle with care.",
		Category = "Materials",
		Icon = "◉",
		Color = rgb(91, 33, 182),
		MinLevel = 28,
		Price = { Shards = 2500, Cores = 3 },
		Gives = { Materials = { void_essence = 2 } },
	},
	cosmic_dust_vial = {
		Name = "Cosmic Dust Vial",
		Description = "A single mote of Cosmic Dust. Limited to 3 per day.",
		Category = "Materials",
		Icon = "✦",
		Color = rgb(34, 211, 238),
		MinLevel = 40,
		Price = { Shards = 8000, Cores = 10 },
		Gives = { Materials = { cosmic_dust = 1 } },
		Limit = { Amount = 3, Period = 86400 },
	},

	-- Ability unlock tokens ----------------------------------------------------------------
	token_energy_shield = {
		Name = "Shield Matrix Token",
		Description = "Unlocks Energy Shield (requires level 5).",
		Category = "Abilities",
		Icon = "⬡",
		Color = rgb(34, 211, 238),
		MinLevel = 5,
		Price = { Shards = 900 },
		Gives = { Ability = "energy_shield" },
		Limit = { Amount = 1 },
	},
	token_rift_explosion = {
		Name = "Rift Detonator Token",
		Description = "Unlocks Rift Explosion (requires level 8).",
		Category = "Abilities",
		Icon = "✸",
		Color = rgb(244, 63, 94),
		MinLevel = 8,
		Price = { Shards = 1800, Cores = 1 },
		Gives = { Ability = "rift_explosion" },
		Limit = { Amount = 1 },
	},
	token_gravity_control = {
		Name = "Graviton Token",
		Description = "Unlocks Gravity Control (requires level 15).",
		Category = "Abilities",
		Icon = "◎",
		Color = rgb(99, 102, 241),
		MinLevel = 15,
		Price = { Shards = 3500, Cores = 2 },
		Gives = { Ability = "gravity_control" },
		Limit = { Amount = 1 },
	},

	-- Exchange -----------------------------------------------------------------------------
	core_exchange = {
		Name = "Core Exchange",
		Description = "Convert shards into a Rift Core. Limited to 5 per day.",
		Category = "Exchange",
		Icon = "⬢",
		Color = rgb(251, 191, 36),
		MinLevel = 10,
		Price = { Shards = 2500 },
		Gives = { Cores = 1 },
		Limit = { Amount = 5, Period = 86400 },
	},
	core_bundle = {
		Name = "Scrap Recycler",
		Description = "Turn 200 Scrap and 10 Rift Crystals into a Rift Core.",
		Category = "Exchange",
		Icon = "♻",
		Color = rgb(251, 191, 36),
		MinLevel = 10,
		Price = { Materials = { scrap = 200, rift_crystal = 10 } },
		Gives = { Cores = 1 },
		Limit = { Amount = 3, Period = 86400 },
	},
}

do
	for id, offer in pairs(Shop.Offers) do
		offer.Id = id
		offer.MinLevel = offer.MinLevel or 1
		offer.Featured = offer.Featured == true
		local price = offer.Price
		price.Shards = price.Shards or 0
		price.Cores = price.Cores or 0
		price.Materials = price.Materials or {}
	end
end

function Shop.Get(id: string?)
	if type(id) ~= "string" then
		return nil
	end
	return Shop.Offers[id]
end

return Shop
