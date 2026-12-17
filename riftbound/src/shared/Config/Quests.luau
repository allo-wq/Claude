--[[
	Config/Quests
	Main story chain plus side and repeatable quests. Data only.

	Quests.First              "q_first_steps" (active on new profiles)
	Quests.MainChain          ordered main quest ids
	Quests.Side               ordered side (one-time) quest ids
	Quests.Repeatable         ordered repeatable quest ids
	Quests.Defs[id]           definition (see docs/CONFIG_REFERENCE.md)
	Quests.Get(id)            def or nil
	Quests.Matches(def, kind, key) -> boolean   does a QuestService.Track call count for def?

	Objective: Kind/Key/Amount. Kind is one of the QuestService.Track kinds
	("Kill","BossKill","EventSurvive","Collect","OpenChest","Discover","UseAbility","Level","PvPKill").
	Key "*" matches any key. For Kind "Level" the progress is the player's level (set, not added)
	and Amount is the target level.
	profile.Quests.Active[id] = progress number. Main quests auto-accept the Next quest when
	claimed. Repeatable quests return to the board after Cooldown seconds once claimed.
]]

local Quests = {}

Quests.First = "q_first_steps"

Quests.Kinds = { "Kill", "BossKill", "EventSurvive", "Collect", "OpenChest", "Discover", "UseAbility", "Level", "PvPKill" }

Quests.MaxActive = 6 -- side + repeatable quests active at once (main quests do not count)

Quests.MainChain = {
	"q_first_steps",
	"q_scrap_and_sparks",
	"q_void_step",
	"q_neon_purge",
	"q_brute_force",
	"q_into_the_woods",
	"q_blight_cleansing",
	"q_survive_the_rift",
	"q_hollow_matriarch",
	"q_ashen_frontier",
	"q_raider_trouble",
	"q_colossus_falls",
	"q_helix_descent",
	"q_containment_breach",
	"q_omega_protocol",
	"q_the_crater",
	"q_sovereign",
	"q_beyond_the_collapse",
}

Quests.Defs = {
	--------------------------------------------------------------------------- MAIN STORY
	q_first_steps = {
		Name = "First Steps",
		Description = "Haven's quartermaster needs eyes on the Neon Ruins. Head north out of Haven and enter the ruined city.",
		Hint = "Leave Haven heading north (towards -Z).",
		Kind = "Discover",
		Key = "neon_city",
		Amount = 1,
		Zone = "neon_city",
		Rewards = { XP = 120, Shards = 60 },
		Next = "q_scrap_and_sparks",
	},
	q_scrap_and_sparks = {
		Name = "Scrap and Sparks",
		Description = "Rogue scrap drones are stripping the ruins bare. Shoot them down before they swarm Haven.",
		Hint = "Scrap Drones hover over the Neon Ruins streets.",
		Kind = "Kill",
		Key = "scrap_drone",
		Amount = 6,
		Zone = "neon_city",
		Rewards = { XP = 260, Shards = 120, Items = { { Id = "static_charm", Rarity = "Common" } }, Materials = { scrap = 10 } },
		Next = "q_void_step",
	},
	q_void_step = {
		Name = "Step Through the Void",
		Description = "Your rift shard lets you blink through the void. Use Void Dash in combat to master it.",
		Hint = "Use Void Dash (hotbar slot 1) five times.",
		Kind = "UseAbility",
		Key = "void_dash",
		Amount = 5,
		Rewards = { XP = 300, Shards = 150, Materials = { rift_crystal = 2 } },
		Next = "q_neon_purge",
	},
	q_neon_purge = {
		Name = "Neon Purge",
		Description = "Neon Stalkers hunt anything that moves between the towers. Thin their numbers.",
		Hint = "Neon Stalkers prowl the alleys of the Neon Ruins.",
		Kind = "Kill",
		Key = "neon_stalker",
		Amount = 10,
		MinLevel = 3,
		Zone = "neon_city",
		Rewards = { XP = 650, Shards = 260, Items = { { Id = "pulse_carbine", Rarity = "Uncommon" } } },
		Next = "q_brute_force",
	},
	q_brute_force = {
		Name = "Brute Force",
		Description = "A Chrome Brute guards the old transit plaza. Take it down and Haven's engineers will teach you to shape a rift barrier.",
		Hint = "Chrome Brutes are tier 3 enemies deep in the Neon Ruins. Block their slams.",
		Kind = "Kill",
		Key = "chrome_brute",
		Amount = 1,
		MinLevel = 8,
		Zone = "neon_city",
		Rewards = { XP = 1300, Shards = 450, Cores = 1, Ability = "energy_shield" },
		Next = "q_into_the_woods",
	},
	q_into_the_woods = {
		Name = "Into the Whisperwood",
		Description = "Scouts went west into Whisperwood and never came back. Find out what happened.",
		Hint = "Whisperwood lies west of Haven.",
		Kind = "Discover",
		Key = "whisperwood",
		Amount = 1,
		MinLevel = 8,
		Zone = "whisperwood",
		Rewards = { XP = 900, Shards = 300, Materials = { bio_spore = 5 } },
		Next = "q_blight_cleansing",
	},
	q_blight_cleansing = {
		Name = "Blight Cleansing",
		Description = "Blight Shamans are spreading the corruption. Silence three of them and claim the power of a Rift Explosion.",
		Hint = "Blight Shamans keep their distance; close in fast.",
		Kind = "Kill",
		Key = "blight_shaman",
		Amount = 3,
		MinLevel = 12,
		Zone = "whisperwood",
		Rewards = { XP = 2600, Shards = 750, Cores = 1, Ability = "rift_explosion" },
		Next = "q_survive_the_rift",
	},
	q_survive_the_rift = {
		Name = "Weather the Collapse",
		Description = "Dimension events tear through the world every few minutes. Survive one to the end.",
		Hint = "Wait for a dimension event and stay alive until it ends.",
		Kind = "EventSurvive",
		Key = "*",
		Amount = 1,
		MinLevel = 10,
		Rewards = { XP = 2200, Shards = 650, Cores = 1 },
		Next = "q_hollow_matriarch",
	},
	q_hollow_matriarch = {
		Name = "The Hollow Matriarch",
		Description = "The source of the blight is the Matriarch herself. Gather allies and end her.",
		Hint = "Her grove is in the far west of Whisperwood.",
		Kind = "BossKill",
		Key = "hollow_matriarch",
		Amount = 1,
		MinLevel = 16,
		Zone = "whisperwood",
		Rewards = { XP = 6000, Shards = 1600, Cores = 3, Items = { { Id = "thornweave_mantle", Rarity = "Rare" } } },
		Next = "q_ashen_frontier",
	},
	q_ashen_frontier = {
		Name = "The Ashen Frontier",
		Description = "Smoke rises in the east. Cross into the Ashen Wastes; Haven's archivist will teach you to bend gravity once you return.",
		Hint = "The Ashen Wastes lie east of Haven.",
		Kind = "Discover",
		Key = "ashen_wastes",
		Amount = 1,
		MinLevel = 15,
		Zone = "ashen_wastes",
		Rewards = { XP = 4200, Shards = 1000, Ability = "gravity_control", Materials = { ember_core = 2 } },
		Next = "q_raider_trouble",
	},
	q_raider_trouble = {
		Name = "Raider Trouble",
		Description = "Ash Raiders are ambushing supply runs. Break their warband.",
		Kind = "Kill",
		Key = "ash_raider",
		Amount = 15,
		MinLevel = 17,
		Zone = "ashen_wastes",
		Rewards = { XP = 7500, Shards = 1800, Cores = 2, Items = { { Id = "ember_sigil", Rarity = "Rare" } } },
		Next = "q_colossus_falls",
	},
	q_colossus_falls = {
		Name = "When the Colossus Falls",
		Description = "The Rift Colossus feeds the Wastes' fires. Topple the titan and learn to split your own shadow.",
		Hint = "Its arena sits in the north-east of the Ashen Wastes.",
		Kind = "BossKill",
		Key = "rift_colossus",
		Amount = 1,
		MinLevel = 26,
		Zone = "ashen_wastes",
		Rewards = { XP = 16000, Shards = 3500, Cores = 5, Ability = "shadow_clone" },
		Next = "q_helix_descent",
	},
	q_helix_descent = {
		Name = "Helix Descent",
		Description = "Beneath the Neon Ruins lies Helix Labs, where the rifts were first studied. Find the entrance and go down.",
		Hint = "The lab elevator ramp is in the east of the Neon Ruins.",
		Kind = "Discover",
		Key = "helix_labs",
		Amount = 1,
		MinLevel = 22,
		Zone = "helix_labs",
		Rewards = { XP = 9000, Shards = 2200, Materials = { chrono_fragment = 2 } },
		Next = "q_containment_breach",
	},
	q_containment_breach = {
		Name = "Containment Breach",
		Description = "Lab Mutants have overrun the corridors. Purge them to reach the inner labs.",
		Kind = "Kill",
		Key = "lab_mutant",
		Amount = 20,
		MinLevel = 24,
		Zone = "helix_labs",
		Rewards = { XP = 14000, Shards = 3000, Cores = 3, Items = { { Id = "helix_hazard_suit", Rarity = "Rare" } } },
		Next = "q_omega_protocol",
	},
	q_omega_protocol = {
		Name = "Omega Protocol",
		Description = "Prototype Omega has rewritten its own time-loop. Shut it down and claim its control over time.",
		Hint = "Omega's chamber is at the far end of Helix Labs.",
		Kind = "BossKill",
		Key = "prototype_omega",
		Amount = 1,
		MinLevel = 32,
		Zone = "helix_labs",
		Rewards = { XP = 32000, Shards = 6000, Cores = 8, Ability = "time_freeze" },
		Next = "q_the_crater",
	},
	q_the_crater = {
		Name = "Ground Zero",
		Description = "Every trail leads south, to the crater where the first rift opened.",
		Hint = "The Rift Crater lies far south of Haven.",
		Kind = "Discover",
		Key = "rift_crater",
		Amount = 1,
		MinLevel = 38,
		Zone = "rift_crater",
		Rewards = { XP = 20000, Shards = 5000, Materials = { void_essence = 3 } },
		Next = "q_sovereign",
	},
	q_sovereign = {
		Name = "Crown of the Collapse",
		Description = "When the Void Sovereign descends, the whole server must stand together. Defeat it.",
		Hint = "The Sovereign descends on the Rift Crater periodically; the server will be warned.",
		Kind = "BossKill",
		Key = "void_sovereign",
		Amount = 1,
		MinLevel = 42,
		Zone = "rift_crater",
		Rewards = { XP = 60000, Shards = 15000, Cores = 20, Items = { { Id = "void_edge", Rarity = "Legendary" } } },
		Next = "q_beyond_the_collapse",
	},
	q_beyond_the_collapse = {
		Name = "Beyond the Collapse",
		Description = "You have seen the end of this world. Reach level 50 and you can be reborn stronger than before.",
		Hint = "Reach level 50, then Rebirth from the Stats menu.",
		Kind = "Level",
		Key = "*",
		Amount = 50,
		MinLevel = 40,
		Rewards = { XP = 0, Shards = 20000, Cores = 15, Materials = { cosmic_dust = 2 } },
		Next = nil,
	},

	--------------------------------------------------------------------------- SIDE (one-time)
	s_wanderer = {
		Name = "Wanderer",
		Description = "Discover every region of the shattered world.",
		Kind = "Discover",
		Key = "*",
		Amount = 6,
		MinLevel = 5,
		Rewards = { XP = 5000, Shards = 2000, Cores = 2, Items = { { Id = "rift_compass", Rarity = "Rare" } } },
	},
	s_secret_seeker = {
		Name = "Secret Seeker",
		Description = "Hidden caches are scattered across the world. Find any three secret areas.",
		Kind = "Discover",
		Key = "secret",
		Amount = 3,
		MinLevel = 8,
		Rewards = { XP = 4000, Shards = 2500, Cores = 2 },
	},
	s_first_blood = {
		Name = "First Blood",
		Description = "Prove yourself in the Fracture Ring. Defeat another survivor in PvP.",
		Kind = "PvPKill",
		Key = "*",
		Amount = 1,
		MinLevel = 10,
		Rewards = { XP = 1500, Shards = 800 },
	},
	s_arsenal = {
		Name = "Rift Arsenal",
		Description = "Master your full kit: use abilities 50 times.",
		Kind = "UseAbility",
		Key = "*",
		Amount = 50,
		MinLevel = 8,
		Rewards = { XP = 3000, Shards = 1200, Materials = { rift_crystal = 8 } },
	},
	s_halfway = {
		Name = "Seasoned Survivor",
		Description = "Reach level 25.",
		Kind = "Level",
		Key = "*",
		Amount = 25,
		MinLevel = 1,
		Rewards = { XP = 0, Shards = 4000, Cores = 3 },
	},
	s_treant_feller = {
		Name = "Treant Feller",
		Description = "Hollow Treants are ancient and enormous. Bring down two.",
		Kind = "Kill",
		Key = "hollow_treant",
		Amount = 2,
		MinLevel = 18,
		Rewards = { XP = 5500, Shards = 1600, Cores = 1, Items = { { Id = "thornreaper", Rarity = "Rare" } } },
	},
	s_behemoth_hunter = {
		Name = "Behemoth Hunter",
		Description = "Slay a Dune Behemoth in the deep Wastes.",
		Kind = "Kill",
		Key = "dune_behemoth",
		Amount = 1,
		MinLevel = 28,
		Rewards = { XP = 9000, Shards = 2600, Cores = 2, Materials = { ember_core = 6 } },
	},

	--------------------------------------------------------------------------- REPEATABLE
	r_drone_bounty = {
		Name = "Bounty: Scrap Drones",
		Description = "Haven pays for every drone you down.",
		Kind = "Kill",
		Key = "scrap_drone",
		Amount = 15,
		MinLevel = 1,
		Repeatable = true,
		Cooldown = 600,
		Rewards = { XP = 400, Shards = 180, Materials = { scrap = 15 } },
	},
	r_stalker_bounty = {
		Name = "Bounty: Neon Stalkers",
		Description = "Clear the alleys of stalkers again.",
		Kind = "Kill",
		Key = "neon_stalker",
		Amount = 15,
		MinLevel = 4,
		Repeatable = true,
		Cooldown = 600,
		Rewards = { XP = 800, Shards = 300, Materials = { rift_crystal = 2 } },
	},
	r_wolf_hunt = {
		Name = "Wolf Hunt",
		Description = "Thorn Wolves are circling the Whisperwood trails.",
		Kind = "Kill",
		Key = "thorn_wolf",
		Amount = 12,
		MinLevel = 9,
		Repeatable = true,
		Cooldown = 900,
		Rewards = { XP = 2200, Shards = 600, Materials = { bio_spore = 6 } },
	},
	r_hound_cull = {
		Name = "Hound Cull",
		Description = "Magma Hounds breed fast in the heat. Cull the pack.",
		Kind = "Kill",
		Key = "magma_hound",
		Amount = 12,
		MinLevel = 19,
		Repeatable = true,
		Cooldown = 900,
		Rewards = { XP = 6000, Shards = 1400, Materials = { ember_core = 3 } },
	},
	r_lab_sweep = {
		Name = "Lab Sweep",
		Description = "Security Mechs are still running lockdown. Disable them.",
		Kind = "Kill",
		Key = "security_mech",
		Amount = 8,
		MinLevel = 25,
		Repeatable = true,
		Cooldown = 900,
		Rewards = { XP = 9000, Shards = 2000, Materials = { chrono_fragment = 2 } },
	},
	r_rift_hunter = {
		Name = "Rift Hunter",
		Description = "Kill rift-spawned creatures during invasions or in the Crater.",
		Kind = "Kill",
		Key = "rift_spawn",
		Amount = 25,
		MinLevel = 6,
		Repeatable = true,
		Cooldown = 1200,
		Rewards = { XP = 3000, Shards = 900, Cores = 1, Materials = { rift_crystal = 4 } },
	},
	r_exterminator = {
		Name = "Exterminator",
		Description = "Defeat any 100 enemies.",
		Kind = "Kill",
		Key = "*",
		Amount = 100,
		MinLevel = 5,
		Repeatable = true,
		Cooldown = 1800,
		Rewards = { XP = 4000, Shards = 1200, Cores = 1 },
	},
	r_event_veteran = {
		Name = "Event Veteran",
		Description = "Survive two dimension events.",
		Kind = "EventSurvive",
		Key = "*",
		Amount = 2,
		MinLevel = 5,
		Repeatable = true,
		Cooldown = 1200,
		Rewards = { XP = 2500, Shards = 1000, Cores = 1 },
	},
	r_storm_chaser = {
		Name = "Storm Chaser",
		Description = "Survive a Void Storm.",
		Kind = "EventSurvive",
		Key = "void_storm",
		Amount = 1,
		MinLevel = 12,
		Repeatable = true,
		Cooldown = 1800,
		Rewards = { XP = 3500, Shards = 1400, Materials = { void_essence = 1 } },
	},
	r_treasure_hunter = {
		Name = "Treasure Hunter",
		Description = "Open five chests anywhere in the world.",
		Kind = "OpenChest",
		Key = "*",
		Amount = 5,
		MinLevel = 3,
		Repeatable = true,
		Cooldown = 1200,
		Rewards = { XP = 1500, Shards = 800, Materials = { rift_crystal = 3 } },
	},
	r_crystal_harvest = {
		Name = "Crystal Harvest",
		Description = "Collect rift crystals from crystal nodes or drops.",
		Kind = "Collect",
		Key = "rift_crystal",
		Amount = 15,
		MinLevel = 5,
		Repeatable = true,
		Cooldown = 900,
		Rewards = { XP = 1800, Shards = 700, Cores = 1 },
	},
	r_spore_harvest = {
		Name = "Spore Harvest",
		Description = "Haven's medics need bio spores for antidotes.",
		Kind = "Collect",
		Key = "bio_spore",
		Amount = 20,
		MinLevel = 8,
		Repeatable = true,
		Cooldown = 900,
		Rewards = { XP = 2400, Shards = 800, Materials = { rift_crystal = 3 } },
	},
	r_ember_harvest = {
		Name = "Ember Harvest",
		Description = "The forge needs ember cores to keep Haven warm.",
		Kind = "Collect",
		Key = "ember_core",
		Amount = 10,
		MinLevel = 16,
		Repeatable = true,
		Cooldown = 1200,
		Rewards = { XP = 6000, Shards = 1600, Cores = 1 },
	},
	r_scrap_haul = {
		Name = "Scrap Haul",
		Description = "Haul scrap back to Haven's workshop.",
		Kind = "Collect",
		Key = "scrap",
		Amount = 40,
		MinLevel = 1,
		Repeatable = true,
		Cooldown = 600,
		Rewards = { XP = 500, Shards = 250 },
	},
	r_boss_slayer = {
		Name = "Boss Slayer",
		Description = "Defeat any boss.",
		Kind = "BossKill",
		Key = "*",
		Amount = 1,
		MinLevel = 16,
		Repeatable = true,
		Cooldown = 1800,
		Rewards = { XP = 8000, Shards = 2500, Cores = 3 },
	},
	r_arena_champion = {
		Name = "Arena Champion",
		Description = "Win three PvP fights.",
		Kind = "PvPKill",
		Key = "*",
		Amount = 3,
		MinLevel = 10,
		Repeatable = true,
		Cooldown = 1800,
		Rewards = { XP = 3000, Shards = 1500, Cores = 1 },
	},
	r_ability_drill = {
		Name = "Ability Drill",
		Description = "Use abilities 30 times.",
		Kind = "UseAbility",
		Key = "*",
		Amount = 30,
		MinLevel = 5,
		Repeatable = true,
		Cooldown = 900,
		Rewards = { XP = 1500, Shards = 600, Materials = { rift_crystal = 2 } },
	},
}

Quests.Side = { "s_wanderer", "s_secret_seeker", "s_first_blood", "s_arsenal", "s_halfway", "s_treant_feller", "s_behemoth_hunter" }

Quests.Repeatable = {
	"r_drone_bounty",
	"r_scrap_haul",
	"r_stalker_bounty",
	"r_treasure_hunter",
	"r_crystal_harvest",
	"r_exterminator",
	"r_event_veteran",
	"r_ability_drill",
	"r_rift_hunter",
	"r_spore_harvest",
	"r_wolf_hunt",
	"r_arena_champion",
	"r_storm_chaser",
	"r_ember_harvest",
	"r_boss_slayer",
	"r_hound_cull",
	"r_lab_sweep",
}

-- Fill defaults so every def has the full shape.
do
	local mainIndex = {}
	for i, id in ipairs(Quests.MainChain) do
		mainIndex[id] = i
	end
	for id, def in pairs(Quests.Defs) do
		def.Id = id
		def.Category = if mainIndex[id] then "Main" elseif def.Repeatable then "Repeatable" else "Side"
		def.Order = mainIndex[id] or 0
		def.MinLevel = def.MinLevel or 1
		def.Repeatable = def.Repeatable == true
		def.Cooldown = def.Cooldown or 0
		def.Hint = def.Hint or ""
		local r = def.Rewards
		r.XP = r.XP or 0
		r.Shards = r.Shards or 0
		r.Cores = r.Cores or 0
		r.Items = r.Items or {}
		r.Materials = r.Materials or {}
	end
end

function Quests.Get(id: string?)
	if type(id) ~= "string" then
		return nil
	end
	return Quests.Defs[id]
end

-- True when a Track(kind, key) event should advance this quest.
-- "secret" keys: Discover events for secret areas are tracked with key "secret:<id>" or "secret".
function Quests.Matches(def, kind: string, key: string): boolean
	if not def or def.Kind ~= kind then
		return false
	end
	if def.Key == "*" then
		if kind == "Discover" then
			-- "*" discovery counts zones only, not secrets
			return string.sub(key, 1, 6) ~= "secret"
		end
		return true
	end
	if def.Key == key then
		return true
	end
	if def.Key == "secret" and string.sub(key, 1, 6) == "secret" then
		return true
	end
	return false
end

return Quests
