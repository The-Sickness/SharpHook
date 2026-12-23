-- SharpHook: Data
-- Reference data. Zone values are Classic Era reference numbers; WoW Forever
-- values are not officially published, so SharpHook also LEARNS each zone from
-- your own getaways and clean catches and shows the learned value beside these.

local _, ns = ...
local D = {}
ns.data = D

D.FISHING_SPELL = 7620           -- Fishing (Apprentice); name is used for casting
D.FISHING_SPELL_MODERN = 131474  -- modern client fishing spell, fallback
D.FISHING_ICON = 136245          -- Trade_Fishing
D.POLE_CLASS, D.POLE_SUBCLASS = 2, 20

-- Lures: [itemID] = { bonus, required base skill }
D.lures = {
	[6529] = { 25, 1 },   -- Shiny Bauble
	[6530] = { 50, 50 },  -- Nightcrawlers
	[6811] = { 50, 50 },  -- Aquadynamic Fish Lens
	[6532] = { 75, 100 }, -- Bright Baubles
	[7307] = { 75, 100 }, -- Flesh Eating Worm
	[6533] = { 100, 100 },-- Aquadynamic Fish Attractor
}

-- Zone fishing levels: { minimum to catch fish, skill where fish stop getting away }
local T1, T2, T3, T4, T5, T6 = { 1, 25 }, { 1, 75 }, { 55, 150 }, { 130, 225 }, { 205, 300 }, { 330, 425 }
D.zones = {
	["Dun Morogh"] = T1, ["Durotar"] = T1, ["Elwynn Forest"] = T1, ["Mulgore"] = T1,
	["Teldrassil"] = T1, ["Tirisfal Glades"] = T1, ["Stormwind City"] = T1, ["Orgrimmar"] = T1,
	["Ironforge"] = T1, ["Thunder Bluff"] = T1, ["Darnassus"] = T1, ["Undercity"] = T1,

	["The Barrens"] = T2, ["Darkshore"] = T2, ["Loch Modan"] = T2, ["Silverpine Forest"] = T2,
	["Westfall"] = T2, ["The Deadmines"] = T2, ["Wailing Caverns"] = T2, ["Blackfathom Deeps"] = T2,

	["Ashenvale"] = T3, ["Duskwood"] = T3, ["Hillsbrad Foothills"] = T3, ["Redridge Mountains"] = T3,
	["Stonetalon Mountains"] = T3, ["Wetlands"] = T3, ["Shadowfang Keep"] = T3,

	["Alterac Mountains"] = T4, ["Arathi Highlands"] = T4, ["Desolace"] = T4, ["Dustwallow Marsh"] = T4,
	["Scarlet Monastery"] = T4, ["Stranglethorn Vale"] = T4, ["Swamp of Sorrows"] = T4,
	["Thousand Needles"] = T4, ["Badlands"] = T4,

	["Azshara"] = T5, ["Felwood"] = T5, ["Feralas"] = T5, ["The Hinterlands"] = T5,
	["Maraudon"] = T5, ["Moonglade"] = T5, ["Tanaris"] = T5, ["The Temple of Atal'Hakkar"] = T5,
	["Un'Goro Crater"] = T5, ["Western Plaguelands"] = T5,

	["Burning Steppes"] = T6, ["Deadwind Pass"] = T6, ["Eastern Plaguelands"] = T6,
	["Scholomance"] = T6, ["Silithus"] = T6, ["Stratholme"] = T6, ["Winterspring"] = T6,
}

-- Training caps for the "go train" reminder
D.ranks = {
	{ cap = 75, name = "Apprentice" },
	{ cap = 150, name = "Journeyman", need = 50 },
	{ cap = 225, name = "Expert", need = 125, note = "book from Old Man Heming, Booty Bay 27.4, 77.0 (1g, level 20)" },
	{ cap = 300, name = "Artisan", need = 225, note = "quest Nat Pagle, Angler Extreme, Dustwallow Marsh (level 35)" },
}

-- Catches that deserve a callout even when they are not green or better
D.notable = {
	[13422] = true, -- Stonescale Eel
	[6522]  = true, -- Deviate Fish
	[6358]  = true, -- Oily Blackmouth
	[6359]  = true, -- Firefin Snapper
	[13757] = true, -- Lightning Eel
	[13760] = true, -- Raw Sunscale Salmon
	[13759] = true, -- Raw Nightfin Snapper
	[19807] = true, -- Speckled Tastyfish
}

-- Stranglethorn Fishing Extravaganza (Classic schedule: Sunday 14:00 to 16:00 realm time)
D.tastyfish = 19807
D.extravaganza = { weekday = 1, startHour = 14, endHour = 16 }

-- Tooltip words that identify fishing pools / nodes (English; add more locales here)
D.poolWords = { "School", "Pool", "Floating Wreckage", "Floating Debris", "Oil Spill", "Patch of Elemental Water", "Swarm" }

-- Classic skill gain: catches needed per point (community estimate, refined by observation)
function D.CatchesPerPoint(skill)
	if not skill or skill < 75 then return 1 end
	return math.floor((skill - 75) / 25) + 1
end
