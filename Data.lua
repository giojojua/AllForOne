-- AllForOne: spell data for WotLK 3.3.5
-- Spells are listed by one spell ID and matched by localized NAME at login,
-- so every rank of a spell is covered and the addon works on any client language.
local _, ns = ...

----------------------------------------------------------------------
-- Crowd control: DR category, PvP duration, dispel type
----------------------------------------------------------------------
-- category priority: higher = more important to show as the "big" icon
ns.ccPriority = {
	cyclone = 9, mc = 9, banish = 9,
	stun = 8, kidney = 8, incap = 8, fear = 8, horror = 8,
	disorient = 7, sleep = 7,
	silence = 6, disarm = 4, root = 3,
}

-- Text for the loss-of-control alert
ns.ccLabel = {
	cyclone = "CYCLONED", mc = "CHARMED", banish = "BANISHED",
	stun = "STUNNED", kidney = "STUNNED", incap = "INCAPACITATED", fear = "FEARED",
	horror = "HORRIFIED", disorient = "DISORIENTED", sleep = "ASLEEP",
	silence = "SILENCED", disarm = "DISARMED", root = "ROOTED",
}

-- categories that share diminishing returns (shown on enemy arena frames)
ns.drCategories = {
	stun = true, kidney = true, incap = true, fear = true, horror = true,
	disorient = true, cyclone = true, silence = true, disarm = true, root = true,
	mc = true, banish = true, sleep = true,
}

local ccList = {
	-- { category, duration, dispel type or false, spellIDs... }
	{ "stun", 6, "Magic", 10308 },            -- Hammer of Justice
	{ "kidney", 6, false, 8643 },             -- Kidney Shot
	{ "stun", 4, false, 1833 },               -- Cheap Shot
	{ "stun", 4, false, 8983 },               -- Bash
	{ "stun", 5, false, 49802 },              -- Maim
	{ "stun", 3, false, 49803 },              -- Pounce
	{ "stun", 1.5, false, 20253 },            -- Intercept
	{ "stun", 1.5, false, 7922 },             -- Charge Stun
	{ "stun", 5, false, 12809 },              -- Concussion Blow
	{ "stun", 4, false, 46968 },              -- Shockwave
	{ "stun", 2, false, 20549 },              -- War Stomp
	{ "stun", 5, "Magic", 44572 },            -- Deep Freeze
	{ "stun", 3, false, 47481 },              -- Gnaw
	{ "stun", 3, false, 24394 },              -- Intimidation
	{ "stun", 3, "Magic", 47847 },            -- Shadowfury
	{ "stun", 2, false, 12355 },              -- Impact
	{ "incap", 10, "Magic", 118, 28271, 28272, 61305, 61721, 61780 }, -- Polymorph (all)
	{ "incap", 10, false, 51724 },            -- Sap
	{ "incap", 4, false, 1776 },              -- Gouge
	{ "incap", 10, "Curse", 51514 },          -- Hex
	{ "incap", 6, "Magic", 20066 },           -- Repentance
	{ "incap", 10, "Magic", 14309 },          -- Freezing Trap Effect
	{ "incap", 10, "Magic", 60210 },          -- Freezing Arrow Effect
	{ "incap", 6, "Poison", 49012 },          -- Wyvern Sting
	{ "sleep", 10, "Magic", 18658 },          -- Hibernate
	{ "disorient", 4, false, 19503 },         -- Scatter Shot
	{ "disorient", 5, "Magic", 42950 },       -- Dragon's Breath
	{ "fear", 8, "Magic", 6215 },             -- Fear
	{ "fear", 8, "Magic", 10890 },            -- Psychic Scream
	{ "fear", 8, "Magic", 17928 },            -- Howl of Terror
	{ "fear", 8, false, 5246, 20511 },        -- Intimidating Shout
	{ "fear", 10, "Magic", 6358 },            -- Seduction
	{ "fear", 10, false, 2094 },              -- Blind
	{ "fear", 10, "Magic", 10326 },           -- Turn Evil
	{ "horror", 3, "Magic", 47860 },          -- Death Coil
	{ "horror", 3, "Magic", 64044 },          -- Psychic Horror
	{ "cyclone", 6, false, 33786 },           -- Cyclone
	{ "banish", 10, "Magic", 18647 },         -- Banish
	{ "mc", 10, "Magic", 605 },               -- Mind Control
	{ "silence", 5, "Magic", 15487 },         -- Silence
	{ "silence", 5, "Magic", 47476 },         -- Strangulate
	{ "silence", 2, false, 28730 },           -- Arcane Torrent
	{ "silence", 3, false, 1330 },            -- Garrote - Silence
	{ "silence", 3, "Magic", 24259 },         -- Spell Lock
	{ "silence", 3, "Magic", 34490 },         -- Silencing Shot
	{ "silence", 4, "Magic", 55021, 18469 },  -- Silenced - Improved Counterspell
	{ "silence", 3, "Magic", 18498 },         -- Silenced - Gag Order
	{ "silence", 3, "Magic", 63529 },         -- Silenced - Shield of the Templar
	{ "disarm", 10, false, 676 },             -- Disarm
	{ "disarm", 10, false, 51722 },           -- Dismantle
	{ "disarm", 10, false, 53543 },           -- Snatch
	{ "root", 8, "Magic", 42917 },            -- Frost Nova
	{ "root", 10, "Magic", 53308 },           -- Entangling Roots
	{ "root", 8, "Magic", 33395 },            -- Freeze (Water Elemental)
	{ "root", 5, "Magic", 12494 },            -- Frostbite
	{ "root", 8, "Magic", 55080 },            -- Shattered Barrier
	{ "root", 5, false, 23694 },              -- Improved Hamstring
}

----------------------------------------------------------------------
-- Cooldowns tracked on arena and team frames
-- { spellID, cooldown seconds, when shown, cooldown by spec }
--   when shown: true = always (every player of the class has it); "Spec" or { "Spec", ... } =
--   once the unit's spec is known to be one of those (talent spells, so a Frost mage never
--   shows Dragon's Breath); nothing = only after it's been used.
--   cooldown by spec: talents that shorten it, e.g. { Frost = 240 } (Ice Floes)
-- Six icons fit under a frame: anything on cooldown is always shown first, the rest fill in.
----------------------------------------------------------------------
local cdList = {
	WARRIOR = {
		{ 6552, 10, true },            -- Pummel
		{ 5246, 120, true },           -- Intimidating Shout
		{ 676, 60, true, { Protection = 40 } }, -- Disarm (Improved Disarm)
		{ 23920, 10, true },           -- Spell Reflection
		{ 46924, 90, "Arms" },         -- Bladestorm
		{ 12292, 180, "Fury", { Fury = 120 } }, -- Death Wish (Intensify Rage)
		{ 46968, 20, "Protection" },   -- Shockwave
		{ 12809, 30, "Protection" },   -- Concussion Blow
		{ 72, 12 },                    -- Shield Bash
		{ 20252, 15 },                 -- Intercept
		{ 3411, 30 },                  -- Intervene
		{ 18499, 30, nil, { Fury = 20 } },  -- Berserker Rage (Intensify Rage)
		{ 64382, 300 },                -- Shattering Throw
		{ 1719, 300, nil, { Fury = 200 } }, -- Recklessness (Intensify Rage)
		{ 20230, 300 },                -- Retaliation
		{ 871, 300 },                  -- Shield Wall
		{ 55694, 180 },                -- Enraged Regeneration
		{ 57755, 60 },                 -- Heroic Throw
	},
	PALADIN = {
		{ 642, 300, true, { Protection = 240 } }, -- Divine Shield (Sacred Duty)
		{ 10308, 40, true },           -- Hammer of Justice
		{ 1044, 25, true },            -- Hand of Freedom
		{ 10278, 300, true, { Holy = 180 } }, -- Hand of Protection (Guardian's Favor)
		{ 31821, 120, "Holy" },        -- Aura Mastery
		{ 31842, 180, "Holy" },        -- Divine Illumination
		{ 20066, 60, "Retribution" },  -- Repentance
		{ 31884, 180, "Retribution", { Retribution = 120 } }, -- Avenging Wrath (Sanctified Wrath)
		{ 48827, 30, "Protection" },   -- Avenger's Shield
		{ 6940, 120 },                 -- Hand of Sacrifice
		{ 64205, 120 },                -- Divine Sacrifice
		{ 20216, 120 },                -- Divine Favor
		{ 498, 180, nil, { Protection = 120 } }, -- Divine Protection (Sacred Duty)
		{ 54428, 60 },                 -- Divine Plea
		{ 48788, 1200 },               -- Lay on Hands
	},
	HUNTER = {
		{ 19503, 30, { "Marksmanship", "Survival" } }, -- Scatter Shot (Marksmanship talent)
		{ 19263, 90, true },           -- Deterrence
		{ 14311, 28, true, { Survival = 24 } }, -- Freezing Trap (Resourcefulness)
		{ 53271, 60, true },           -- Master's Call
		{ 34490, 20, "Marksmanship" }, -- Silencing Shot
		{ 23989, 180, "Marksmanship" },-- Readiness
		{ 19574, 120, "Beast Mastery", { ["Beast Mastery"] = 84 } }, -- Bestial Wrath (Longevity)
		{ 19577, 60, "Beast Mastery", { ["Beast Mastery"] = 42 } }, -- Intimidation (Longevity)
		{ 49012, 60, "Survival" },     -- Wyvern Sting
		{ 60192, 28, nil, { Survival = 24 } },  -- Freezing Arrow
		{ 13809, 28, nil, { Survival = 24 } },  -- Frost Trap
		{ 34600, 28, nil, { Survival = 24 } },  -- Snake Trap
		{ 781, 25, nil, { Survival = 21 } },   -- Disengage (Survival Tactics)
		{ 5384, 30 },                  -- Feign Death
		{ 3045, 300, nil, { Marksmanship = 180 } }, -- Rapid Fire (Rapid Killing)
	},
	ROGUE = {
		{ 1766, 10, true },            -- Kick
		{ 2094, 120, true },           -- Blind
		{ 31224, 60, true },           -- Cloak of Shadows (Elusiveness)
		{ 26889, 120, true },          -- Vanish
		{ 36554, 20, "Subtlety" },     -- Shadowstep
		{ 51713, 60, "Subtlety" },     -- Shadow Dance
		{ 13750, 180, "Combat" },      -- Adrenaline Rush
		{ 51690, 120, "Combat" },      -- Killing Spree
		{ 14177, 180, "Assassination" },-- Cold Blood
		{ 8643, 20 },                  -- Kidney Shot
		{ 51722, 60 },                 -- Dismantle
		{ 26669, 180, nil, { Combat = 120 } }, -- Evasion (Endurance)
		{ 11305, 180, nil, { Combat = 120 } }, -- Sprint (Endurance)
		{ 14185, 300 },                -- Preparation
		{ 13877, 120 },                -- Blade Flurry
		{ 14183, 20 },                 -- Premeditation
	},
	PRIEST = {
		{ 10890, 30, true, { Shadow = 26 } }, -- Psychic Scream (Improved Psychic Scream)
		{ 6346, 180, true },           -- Fear Ward
		{ 34433, 300, true, { Shadow = 180 } }, -- Shadowfiend (Veiled Shadows)
		{ 47585, 75, "Shadow" },       -- Dispersion (glyphed)
		{ 64044, 120, "Shadow" },      -- Psychic Horror
		{ 15487, 45, "Shadow" },       -- Silence
		{ 33206, 144, "Discipline" },  -- Pain Suppression
		{ 10060, 96, "Discipline" },   -- Power Infusion (Aspiration)
		{ 47788, 180, "Holy" },        -- Guardian Spirit
		{ 14751, 144 },                -- Inner Focus
		{ 64901, 360 },                -- Hymn of Hope
		{ 64843, 480 },                -- Divine Hymn
		{ 48173, 120 },                -- Desperate Prayer
	},
	DRUID = {
		{ 29166, 180, true },          -- Innervate
		{ 22812, 60, true },           -- Barkskin
		{ 8983, 60, true, { Feral = 30 } }, -- Bash (Brutal Impact)
		{ 17116, 180, "Restoration" }, -- Nature's Swiftness
		{ 53312, 60, "Restoration" },  -- Nature's Grasp
		{ 49376, 30, "Feral" },        -- Feral Charge - Cat
		{ 50334, 180, "Feral" },       -- Berserk
		{ 61336, 180, "Feral" },       -- Survival Instincts
		{ 22842, 180, "Feral" },       -- Frenzied Regeneration
		{ 61384, 20, "Balance" },      -- Typhoon
		{ 53201, 90, "Balance" },      -- Starfall
		{ 33831, 180, "Balance" },     -- Force of Nature
		{ 16979, 15 },                 -- Feral Charge - Bear
		{ 49802, 10 },                 -- Maim
		{ 33357, 180 },                -- Dash
		{ 48447, 480 },                -- Tranquility
	},
	SHAMAN = {
		{ 57994, 6, true },            -- Wind Shear
		{ 8177, 15, true },            -- Grounding Totem
		{ 51514, 45, true },           -- Hex
		{ 16188, 120, "Restoration" }, -- Nature's Swiftness
		{ 16190, 300, "Restoration" }, -- Mana Tide Totem
		{ 55198, 180, "Restoration" }, -- Tidal Force
		{ 30823, 60, "Enhancement" },  -- Shamanistic Rage
		{ 51533, 180, "Enhancement" }, -- Feral Spirit
		{ 59159, 35, "Elemental" },    -- Thunderstorm (glyphed)
		{ 16166, 180, "Elemental" },   -- Elemental Mastery
		{ 32182, 300 },                -- Heroism
		{ 2825, 300 },                 -- Bloodlust
		{ 2484, 15 },                  -- Earthbind Totem
		{ 58582, 30 },                 -- Stoneclaw Totem
		{ 2894, 600 },                 -- Fire Elemental Totem
		{ 2062, 600 },                 -- Earth Elemental Totem
	},
	MAGE = {
		{ 2139, 24, true },            -- Counterspell
		{ 45438, 300, true, { Frost = 240 } }, -- Ice Block (Ice Floes)
		{ 1953, 15, true },            -- Blink
		{ 42917, 25, true, { Frost = 20 } },   -- Frost Nova (Ice Floes)
		{ 44572, 30, "Frost" },        -- Deep Freeze
		{ 11958, 384, "Frost" },       -- Cold Snap
		{ 42950, 20, "Fire" },         -- Dragon's Breath
		{ 42945, 30, "Fire" },         -- Blast Wave
		{ 12043, 120, "Arcane", { Arcane = 84 } }, -- Presence of Mind (Arcane Flows)
		{ 12042, 120, "Arcane", { Arcane = 84 } }, -- Arcane Power (Arcane Flows)
		{ 43039, 30, nil, { Frost = 24 } },    -- Ice Barrier (Cold as Ice)
		{ 12472, 180, nil, { Frost = 144 } },  -- Icy Veins (Ice Floes)
		{ 33395, 25 },                 -- Freeze (Water Elemental)
		{ 11129, 120 },                -- Combustion
		{ 55342, 180 },                -- Mirror Image
		{ 66, 180, nil, { Arcane = 126 } },   -- Invisibility (Arcane Flows)
		{ 12051, 240, nil, { Arcane = 120 } },  -- Evocation (Arcane Flows)
	},
	WARLOCK = {
		{ 47860, 120, true },          -- Death Coil
		{ 17928, 32, true },           -- Howl of Terror
		{ 19647, 24, { "Affliction", "Destruction" } }, -- Spell Lock (Felhunter; Demonology has the Felguard)
		{ 47847, 20, "Destruction" },  -- Shadowfury
		{ 47241, 180, "Demonology", { Demonology = 126 } }, -- Metamorphosis (Nemesis)
		{ 47996, 30, "Demonology" },   -- Intercept (Felguard)
		{ 48020, 30 },                 -- Demonic Circle: Teleport
		{ 18708, 180, nil, { Demonology = 126 } }, -- Fel Domination (Nemesis)
		{ 47193, 60, nil, { Demonology = 42 } }, -- Demonic Empowerment (Nemesis)
		{ 48011, 8 },                  -- Devour Magic
	},
	DEATHKNIGHT = {
		{ 47528, 10, true },           -- Mind Freeze
		{ 47476, 120, true },          -- Strangulate
		{ 48707, 45, true },           -- Anti-Magic Shell
		{ 48792, 120, true },          -- Icebound Fortitude
		{ 49576, 35, true, { Unholy = 25 } }, -- Death Grip (Unholy Command)
		{ 49203, 60, "Frost" },        -- Hungering Cold
		{ 49206, 180, "Unholy" },      -- Summon Gargoyle
		{ 49028, 90, "Blood" },        -- Dancing Rune Weapon
		{ 49039, 120 },                -- Lichborne
		{ 51271, 60 },                 -- Unbreakable Armor
		{ 51052, 120 },                -- Anti-Magic Zone
		{ 47481, 60 },                 -- Gnaw (Ghoul)
		{ 55233, 60 },                 -- Vampiric Blood
		{ 49222, 60 },                 -- Bone Shield
		{ 48743, 120 },                -- Death Pact
		{ 47568, 300 },                -- Empower Rune Weapon
	},
}

-- Racials: tracked for anyone
local racialList = {
	{ 7744, 120 },   -- Will of the Forsaken
	{ 20594, 120 },  -- Stoneform
	{ 20589, 105 },  -- Escape Artist
	{ 20549, 120 },  -- War Stomp
	{ 28730, 120 },  -- Arcane Torrent
	{ 58984, 120 },  -- Shadowmeld
	{ 20572, 120 },  -- Blood Fury
	{ 26297, 180 },  -- Berserking
}

-- Party members' talents are read (inspect), so their cooldowns are exact: a cooldown then
-- starts from its untalented length and the talents below shorten it. Enemies can't be
-- inspected: they get the usual PvP values for their spec (the numbers in cdList).
-- Untalented length where it differs from the default above:
local baseCd = {
	[26889] = 180, [2094] = 180, [31224] = 90,      -- Vanish, Blind, Cloak of Shadows
	[14185] = 480, [36554] = 30,                    -- Preparation, Shadowstep
	[11958] = 480,                                  -- Cold Snap
	[33206] = 180, [10060] = 120, [14751] = 180,    -- Pain Suppression, Power Infusion, Inner Focus
	[10308] = 60,                                   -- Hammer of Justice
	[14311] = 30, [13809] = 30, [60192] = 30, [34600] = 30, -- traps
}
-- { talent name (as the game shows it), { spells }, sec = seconds off per rank, or
--   pct = { % off at rank 1, 2, 3 } }
local talentList = {
	{ "Elusiveness", { 26889, 2094 }, sec = 30 },
	{ "Elusiveness", { 31224 }, sec = 15 },
	{ "Endurance", { 11305, 26669 }, sec = 30 },
	{ "Filthy Tricks", { 36554 }, sec = 5 },
	{ "Filthy Tricks", { 14185 }, sec = 90 },
	{ "Ice Floes", { 45438, 12472, 42917 }, pct = { 7, 14, 20 } },
	{ "Cold as Ice", { 11958, 43039 }, pct = { 10, 20 } },
	{ "Arcane Flows", { 12043, 12042, 66 }, pct = { 15, 30 } },
	{ "Arcane Flows", { 12051 }, sec = 60 },
	{ "Veiled Shadows", { 34433 }, sec = 60 },
	{ "Aspiration", { 14751, 10060, 33206 }, pct = { 10, 20 } },
	{ "Improved Psychic Scream", { 10890 }, sec = 2 },
	{ "Guardian's Favor", { 10278 }, sec = 60 },
	{ "Sanctified Wrath", { 31884 }, sec = 30 },
	{ "Improved Hammer of Justice", { 10308 }, sec = 10 },
	{ "Sacred Duty", { 642, 498 }, sec = 30 },
	{ "Improved Lay on Hands", { 48788 }, sec = 120 },
	{ "Longevity", { 19574, 19577 }, pct = { 10, 20, 30 } },
	{ "Resourcefulness", { 14311, 13809, 60192, 34600 }, sec = 2 },
	{ "Rapid Killing", { 3045 }, sec = 60 },
	{ "Survival Tactics", { 781 }, sec = 2 },
	{ "Improved Disarm", { 676 }, sec = 10 },
	{ "Intensify Rage", { 18499, 1719, 12292 }, pct = { 11, 22, 33 } },
	{ "Improved Disciplines", { 871, 20230, 1719 }, sec = 30 },
	{ "Brutal Impact", { 8983 }, sec = 15 },
	{ "Unholy Command", { 49576 }, sec = 5 },
	{ "Nemesis", { 47241, 47193, 18708 }, pct = { 10, 20, 30 } },
	{ "Guardian Totems", { 8177 }, sec = 1 },
}

-- Spells on one shared cooldown: using any of them starts the others too
local shareList = {
	{ 14311, 13809, 60192 }, -- Freezing Trap, Frost Trap, Freezing Arrow
}

-- Spells that reset other cooldowns: { reset spell, list of spells it resets } ("all" = every tracked
-- cooldown of that class, not racials; a third list = spells it leaves alone)
local resetList = {
	{ 14185, { 26669, 11305, 26889, 14177, 36554, 14183 } },               -- Preparation: Evasion, Sprint, Vanish, Cold Blood, Shadowstep, Premeditation
	{ 11958, { 45438, 42917, 43039, 42931, 44572, 12472, 31687 } },        -- Cold Snap: Ice Block, Frost Nova, Ice Barrier, Cone of Cold, Deep Freeze, Icy Veins, Water Elemental
	{ 23989, "all", { 19574 } },                                           -- Readiness (not Bestial Wrath)
}

-- PvP trinket and the Human racial that does the same thing
ns.trinketSpells = { 42292, 59752 }
ns.trinketCooldown = 120

----------------------------------------------------------------------
-- Spec detection: a spell seen from a player tells us their spec
----------------------------------------------------------------------
-- (talent-only casts, talent buffs / procs / forms, and talent pets; any event from the
-- player or their pet counts: casts, damage, heals, auras, summons)
-- Only deep talents (31 / 41 / 51-point talents and procs from the bottom of a tree): a hybrid
-- build can't reach them, so seeing one means that tree has most of the points. Low talents that
-- other specs often pick up (Soul Link, Preparation, Readiness...) are deliberately left out.
local specList = {
	WARRIOR = {
		Arms = { 12294, 47486, 46924, 52437 },                    -- Mortal Strike, Bladestorm, Sudden Death
		Fury = { 23881, 60970, 46916 },                           -- Bloodthirst, Heroic Fury, Bloodsurge
		Protection = { 20243, 47498, 46968, 50720, 50227 },       -- Devastate, Shockwave, Vigilance, Sword and Board
	},
	PALADIN = {
		Holy = { 20473, 48825, 53563, 31842, 54149 },             -- Holy Shock, Beacon of Light, Divine Illumination, Infusion of Light
		Retribution = { 35395, 53385, 20066, 59578 },             -- Crusader Strike, Divine Storm, Repentance, The Art of War
		Protection = { 31935, 48827, 53595, 20925 },              -- Avenger's Shield, Hammer of the Righteous, Holy Shield
	},
	HUNTER = {
		["Beast Mastery"] = { 19574, 34471 },                     -- Bestial Wrath, The Beast Within
		Marksmanship = { 53209, 34490, 19506, 53220 },            -- Chimera Shot, Silencing Shot, Trueshot Aura, Improved Steady Shot
		Survival = { 53301, 60053, 19386, 49012, 3674, 56453 },   -- Explosive Shot, Wyvern Sting, Black Arrow, Lock and Load
	},
	ROGUE = {
		Assassination = { 1329, 48666, 51662, 58426 },            -- Mutilate, Hunger for Blood, Overkill
		Combat = { 51690, 13750 },                                -- Killing Spree, Adrenaline Rush
		Subtlety = { 51713, 36554 },                              -- Shadow Dance, Shadowstep
	},
	PRIEST = {
		Discipline = { 47540, 53007, 33206, 10060, 59888, 47753, 47930 }, -- Penance, Pain Suppression, Power Infusion, Borrowed Time, Divine Aegis, Grace
		Holy = { 47788, 34861, 48089, 724, 63735, 34754 },        -- Guardian Spirit, Circle of Healing, Lightwell, Serendipity, Holy Concentration
		Shadow = { 15473, 34914, 48160, 47585, 64044 },           -- Shadowform, Vampiric Touch, Dispersion, Psychic Horror
	},
	DRUID = {
		Restoration = { 18562, 33891, 34123, 48438, 53251 },      -- Swiftmend, Tree of Life (form + aura), Wild Growth
		Feral = { 33876, 33878, 48566, 48564, 50334, 24932, 69369 }, -- Mangle, Berserk, Leader of the Pack, Predator's Swiftness
		Balance = { 24858, 24907, 48505, 53201, 50516, 61384, 33831 }, -- Moonkin Form / Aura, Starfall, Typhoon, Force of Nature
	},
	SHAMAN = {
		Restoration = { 974, 49284, 61295, 61301, 16190, 53390 }, -- Earth Shield, Riptide, Mana Tide, Tidal Waves
		Enhancement = { 17364, 51533, 60103, 30823, 53817 },      -- Stormstrike, Feral Spirit, Lava Lash, Shamanistic Rage, Maelstrom Weapon
		Elemental = { 51490, 59159, 30706, 57722 },               -- Thunderstorm, Totem of Wrath
	},
	MAGE = {
		Arcane = { 44425, 44781, 12042, 44401 },                  -- Arcane Barrage, Arcane Power, Missile Barrage
		Fire = { 44457, 55360, 31661, 42950, 11129, 48108, 54741 }, -- Living Bomb, Dragon's Breath, Combustion, Hot Streak, Firestarter
		Frost = { 44572, 11426, 43039, 31687, 44544, 57761 },     -- Deep Freeze, Ice Barrier, Water Elemental, Fingers of Frost, Brain Freeze
	},
	WARLOCK = {
		Affliction = { 48181, 59164, 30108, 47843, 31117, 64371 }, -- Haunt, Unstable Affliction (+ silence), Eradication
		Demonology = { 47241, 30146, 71165, 63167 },              -- Metamorphosis, Felguard, Molten Core, Decimation
		Destruction = { 50796, 59172, 30283, 47847, 17962, 54277, 47283 }, -- Chaos Bolt, Shadowfury, Conflagrate, Backdraft, Empowered Imp
	},
	DEATHKNIGHT = {
		Blood = { 55050, 55262, 49028 },                          -- Heart Strike, Dancing Rune Weapon
		Frost = { 49184, 51411, 49203, 49143, 55268 },            -- Howling Blast, Hungering Cold, Frost Strike
		Unholy = { 55090, 55271, 49206, 51052, 63560 },           -- Scourge Strike, Gargoyle, Anti-Magic Zone, Ghoul Frenzy
	},
}


-- talent tree names per class (used to check inspected talents belong to that class)
ns.specNames = {}
for class, specs in pairs(specList) do
	ns.specNames[class] = {}
	for spec in pairs(specs) do ns.specNames[class][spec] = true end
end

----------------------------------------------------------------------
-- Procs shown next to your character
----------------------------------------------------------------------
-- Proc suggestions shown in the /afo procs window (nothing is tracked until you add it)
local procSuggestions = {
	MAGE = { 48108, 64343, 54741, 44544, 57761, 44401, 12536 }, -- Hot Streak, Impact, Firestarter, Fingers of Frost, Brain Freeze, Missile Barrage, Clearcasting
	DRUID = { 69369, 48517, 48518, 16870 },           -- Predator's Swiftness, Eclipse (Solar/Lunar), Clearcasting
	WARLOCK = { 17941, 34936, 71165, 63167, 54277 },  -- Shadow Trance, Backlash, Molten Core, Decimation, Backdraft
	PALADIN = { 59578, 54149 },                       -- The Art of War, Infusion of Light
	SHAMAN = { 53817, 53390, 16246 },                 -- Maelstrom Weapon, Tidal Waves, Clearcasting
	PRIEST = { 33151, 63735, 59888 },                 -- Surge of Light, Serendipity, Borrowed Time
	WARRIOR = { 52437, 46916, 60503, 50227 },         -- Sudden Death, Bloodsurge, Taste for Blood, Sword and Board
	DEATHKNIGHT = { 51124, 59052 },                   -- Killing Machine, Freezing Fog
	HUNTER = { 56453, 53220 },                        -- Lock and Load, Improved Steady Shot
	ROGUE = {},
}

----------------------------------------------------------------------
-- Build name-keyed lookups (runs at login, when spell names are known)
----------------------------------------------------------------------
ns.CC, ns.CD, ns.Racial, ns.Spec, ns.ProcSuggest, ns.Trinket, ns.Resets = {}, {}, {}, {}, {}, {}, {}
ns.ResetKeeps = {}      -- reset spell name -> { [name] = true } it does NOT reset (Readiness: Bestial Wrath)

-- The game's talent tree names, as the spec names used everywhere else ("Feral Combat" -> "Feral")
ns.SPEC_ALIAS = { ["Feral Combat"] = "Feral" }
function ns:SpecName(tree)
	return tree and (ns.SPEC_ALIAS[tree] or tree)
end

-- Dual spec: the talent group someone is playing right now. Always pass it to the talent API:
-- for an inspected player the game reads group 1 (primary) unless told otherwise, so a
-- paladin with Ret as primary and Holy as secondary, playing Holy, came out Retribution.
function ns:TalentGroup(inspect)
	return (GetActiveTalentGroup and GetActiveTalentGroup(inspect and true or false, false)) or 1
end

-- The talent tree with the most points in that active group (inspect = the inspected player).
-- nil when no points are there (talents not loaded yet).
function ns:TopTree(inspect)
	inspect = inspect and true or false
	local group = ns:TalentGroup(inspect)
	local best, bestPts = nil, 0
	for i = 1, (GetNumTalentTabs(inspect, false) or 0) do
		local name, _, pts = GetTalentTabInfo(i, inspect, false, group)
		if name and pts and pts > bestPts then best, bestPts = name, pts end
	end
	return best, bestPts
end
ns.Shares = {}          -- spell name -> names of every spell on that shared cooldown
ns.classCooldowns = {}  -- class -> ordered list of cooldown records

-- Shaman totems: the totem NPC has the same name as the spell that drops it, so the
-- nameplate can show the right icon. (Ranked totems end in "VI", "X"...; we strip that.)
local totemSpells = {
	8143,  -- Tremor Totem
	8177,  -- Grounding Totem
	2484,  -- Earthbind Totem
	8170,  -- Cleansing Totem
	16190, -- Mana Tide Totem
	5394,  -- Healing Stream Totem
	5675,  -- Mana Spring Totem
	3599,  -- Searing Totem
	8190,  -- Magma Totem
	30706, -- Totem of Wrath
	8227,  -- Flametongue Totem
	5730,  -- Stoneclaw Totem
	8071,  -- Stoneskin Totem
	8075,  -- Strength of Earth Totem
	8512,  -- Windfury Totem
	3738,  -- Wrath of Air Totem
	8181,  -- Frost Resistance Totem
	8184,  -- Fire Resistance Totem
	10595, -- Nature Resistance Totem
	6495,  -- Sentry Totem
	2062,  -- Earth Elemental Totem
	2894,  -- Fire Elemental Totem
}
-- English names work even before spell data is cached
ns.Totems = {
	["Tremor Totem"] = "Interface\\Icons\\Spell_Nature_TremorTotem",
	["Grounding Totem"] = "Interface\\Icons\\Spell_Nature_GroundingTotem",
	["Earthbind Totem"] = "Interface\\Icons\\Spell_Nature_StrengthOfEarthTotem02",
	["Cleansing Totem"] = "Interface\\Icons\\Spell_Nature_DiseaseCleansingTotem",
	["Mana Tide Totem"] = "Interface\\Icons\\Spell_Frost_SummonWaterElemental",
}

-- "Frost" or { "Marksmanship", "Survival" } -> { Frost = true } / { Marksmanship = true, ... }
local function SpecSet(v)
	if type(v) == "string" then return { [v] = true } end
	if type(v) == "table" then
		local set = {}
		for _, n in ipairs(v) do set[n] = true end
		return set
	end
end

local function Info(id)
	local name, _, icon = GetSpellInfo(id)
	return name, icon
end

ns:Listen("LOGIN", function()
	for _, e in ipairs(ccList) do
		for i = 4, #e do
			local name, icon = Info(e[i])
			if name and not ns.CC[name] then
				ns.CC[name] = { cat = e[1], dur = e[2], dispel = e[3] or nil, icon = icon, id = e[i] }
			end
		end
	end
	local byId = {}
	for class, list in pairs(cdList) do
		local ordered = {}
		for _, e in ipairs(list) do
			local name, icon = Info(e[1])
			if name then
				local rec = { name = name, icon = icon, cd = e[2], always = e[3] == true, class = class,
					spec = SpecSet(e[3]), cdBySpec = e[4], base = baseCd[e[1]] }
				ns.CD[class .. ":" .. name] = rec
				ordered[#ordered + 1] = rec
				byId[e[1]] = rec
			end
		end
		ns.classCooldowns[class] = ordered
	end
	for _, t in ipairs(talentList) do
		for _, id in ipairs(t[2]) do
			local rec = byId[id]
			if rec then
				rec.talents = rec.talents or {}
				rec.talents[#rec.talents + 1] = { talent = t[1], sec = t.sec, pct = t.pct }
			end
		end
	end
	for _, group in ipairs(shareList) do
		local names = {}
		for _, id in ipairs(group) do
			local name = Info(id)
			if name then names[#names + 1] = name end
		end
		for _, n in ipairs(names) do ns.Shares[n] = names end
	end
	for _, e in ipairs(racialList) do
		local name, icon = Info(e[1])
		if name then ns.Racial[name] = { name = name, icon = icon, cd = e[2] } end
	end
	-- a name that points at two different specs tells us nothing: drop it
	local clash = {}
	for class, specs in pairs(specList) do
		for spec, ids in pairs(specs) do
			for _, id in ipairs(ids) do
				local name = Info(id)
				if name then
					local had = ns.Spec[name]
					if had and (had.class ~= class or had.spec ~= spec) then clash[name] = true end
					ns.Spec[name] = { class = class, spec = spec }
				end
			end
		end
	end
	for name in pairs(clash) do ns.Spec[name] = nil end
	for class, ids in pairs(procSuggestions) do
		local list = {}
		for _, id in ipairs(ids) do
			local name, icon = Info(id)
			if name then list[#list + 1] = { name = name, icon = icon, id = id } end
		end
		ns.ProcSuggest[class] = list
	end
	for _, e in ipairs(resetList) do
		local name = Info(e[1])
		if name then
			if e[2] == "all" then
				ns.Resets[name] = "all"
				local keep = {}
				for _, id in ipairs(e[3] or {}) do
					local n = Info(id)
					if n then keep[n] = true end
				end
				ns.ResetKeeps[name] = keep
			else
				local list = {}
				for _, id in ipairs(e[2]) do
					local n = Info(id)
					if n then list[#list + 1] = n end
				end
				ns.Resets[name] = list
			end
		end
	end
	for _, id in ipairs(ns.trinketSpells) do
		local name = Info(id)
		if name then ns.Trinket[name] = true end
	end
	for _, id in ipairs(totemSpells) do
		local name, icon = Info(id)
		if name then ns.Totems[name] = icon end
	end
end)

-- The PvP trinket *spell* has a dispel-style icon in 3.3.5, so show the actual item:
-- Medallion of the Alliance / Medallion of the Horde, by the player's faction.
ns.trinketIcons = {
	Alliance = "Interface\\Icons\\INV_Jewelry_TrinketPVP_01",
	Horde = "Interface\\Icons\\INV_Jewelry_TrinketPVP_02",
}
ns.trinketIcon = ns.trinketIcons.Alliance

function ns:TrinketIcon(faction)
	return ns.trinketIcons[faction or ""] or ns.trinketIcon
end

----------------------------------------------------------------------
-- Icons for non-players, by creature type (UnitCreatureType); skull when unknown
----------------------------------------------------------------------
ns.creatureIcons = {
	Beast = "Interface\\Icons\\Ability_Hunter_Pet_Wolf",
	Humanoid = "Interface\\Icons\\INV_Misc_Head_Human_01",
	Undead = "Interface\\Icons\\Spell_Shadow_RaiseDead",
	Demon = "Interface\\Icons\\Spell_Shadow_SummonFelHunter",
	Elemental = "Interface\\Icons\\Spell_Frost_SummonWaterElemental",
	Dragonkin = "Interface\\Icons\\INV_Misc_Head_Dragon_01",
	Mechanical = "Interface\\Icons\\INV_Gizmo_02",
	Giant = "Interface\\Icons\\Ability_Racial_Avatar",
	Totem = "Interface\\Icons\\Spell_Nature_StoneClawTotem",
	Critter = "Interface\\Icons\\Ability_Hunter_Pet_Rat",
	["Non-combat Pet"] = "Interface\\Icons\\INV_Box_PetCarrier_01",
	["Gas Cloud"] = "Interface\\Icons\\Spell_Nature_Cyclone",
}
ns.creatureFallback = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01"

function ns:CreatureIcon(unit)
	local kind = unit and UnitCreatureType(unit)
	return (kind and ns.creatureIcons[kind]) or ns.creatureFallback
end
