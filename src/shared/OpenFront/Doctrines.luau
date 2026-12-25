--!strict
-- Doctrine cards (Bruno, 2026-12-24): a few times a match you pick 1 of 3
-- cards that change how your nation plays for the rest of it. Conquest's own
-- rule, not OpenFront's: off unless gameConfig has `doctrines`, and then
-- nothing below touches a player who has none. Free, for every human, with
-- one free swap of the three a match; nothing about them is sold.
--
-- Pure data: DoctrineExecution deals and applies them, the HUD draws them
-- (Ui/OpenFront/DoctrineCards). `mods` are read where the engine computes the
-- thing: Config.troopIncreaseRate, EngineConfig (gold, costs), AttackExecution,
-- ConstructionExecution, Game.conquerPlayer.

local Doctrines = {}

export type Mods = {
	troopRate: number?, -- times troop growth
	gold: number?, -- times the gold that comes in by itself
	speed: number?, -- times how fast your attacks take land
	attackLoss: number?, -- times the troops your attacks lose
	defence: number?, -- times the troops others lose attacking you
	build: number?, -- times how long your buildings take
	loot: number?, -- times the gold from beating someone
	cost: { [string]: number }?, -- times the price, by unit type
}
export type Card = {
	id: string,
	name: string,
	line: string, -- what it does, in a child's words
	rarity: "common" | "rare" | "mythic",
	pic: string, -- UiAssets.comic
	mods: Mods?,
	goldNow: number?, -- at once, when picked
	fillArmy: boolean?, -- at once: troops up to your limit
}

Doctrines.LIST = {
	{ id = "bigarmy", name = "BIG ARMY", line = "Your army grows 25% faster", rarity = "common", pic = "reinforce", mods = { troopRate = 1.25 } },
	{ id = "blitz", name = "BLITZ", line = "You take land 25% faster", rarity = "common", pic = "lightning", mods = { speed = 1.25 } },
	{ id = "taxes", name = "TAX TIME", line = "50% more gold every second", rarity = "common", pic = "goldbag", mods = { gold = 1.5 } },
	{ id = "forts", name = "FORT SALE", line = "Forts and SAMs cost half", rarity = "common", pic = "shield", mods = { cost = { ["Defense Post"] = 0.5, ["SAM Launcher"] = 0.5 } } },
	{ id = "builders", name = "FAST BUILDERS", line = "Buildings finish twice as fast", rarity = "common", pic = "factory", mods = { build = 0.5 } },
	{ id = "megacities", name = "MEGACITIES", line = "Cities cost 25% less", rarity = "rare", pic = "city", mods = { cost = { City = 0.75 } } },
	{ id = "ironwall", name = "IRON WALL", line = "Attackers lose 30% more troops", rarity = "rare", pic = "fieldworks", mods = { defence = 1.3 } },
	{ id = "tough", name = "TOUGH TROOPS", line = "Your attacks lose 20% fewer troops", rarity = "rare", pic = "helmet", mods = { attackLoss = 0.8 } },
	{ id = "loot", name = "WAR LOOT", line = "Beat a nation, get double its gold", rarity = "rare", pic = "warchest", mods = { loot = 2 } },
	{ id = "goldrush", name = "GOLD RUSH", line = "Get 750,000 gold right now", rarity = "mythic", pic = "coin", goldNow = 750_000 },
	{ id = "surge", name = "SECRET ARMY", line = "Fill your army to the top now", rarity = "mythic", pic = "friends", fillArmy = true },
	{ id = "doomsday", name = "DOOMSDAY", line = "Nukes cost 40% less", rarity = "mythic", pic = "hydrogen", mods = { cost = { ["Atom Bomb"] = 0.6, ["Hydrogen Bomb"] = 0.6, MIRV = 0.6, ["Mega Nuke"] = 0.6, Scattershot = 0.6 } } },
} :: { Card }

-- How likely each card is to be dealt, against the others.
Doctrines.WEIGHT = { common = 10, rare = 6, mythic = 2 }
Doctrines.RARITY_NAME = { common = "Common", rare = "Rare", mythic = "Mythic" }

-- When the picks come, in ticks after the match starts (10 a second): the
-- first once you have grown a little, the last before most players leave
-- (about 7 minutes, the December review).
Doctrines.AT = { 450, 1800, 3600, 6000 }
-- How long a pick waits; then the first card is taken for you.
Doctrines.WAIT = 250
-- Free swaps of the three cards, a match.
Doctrines.SWAPS = 1

local byId: { [string]: Card } = {}
for _, card in Doctrines.LIST do
	byId[card.id] = card
end

function Doctrines.get(id: string): Card?
	return byId[id]
end

-- The mods of several cards together (rates multiply), or nil for none.
function Doctrines.combine(ids: { string }): Mods?
	local out: any = nil
	for _, id in ids do
		local mods = byId[id] and byId[id].mods :: any
		if mods then
			out = out or {}
			for key, value in mods do
				if key == "cost" then
					out.cost = out.cost or {}
					for unit, k in value do
						out.cost[unit] = (out.cost[unit] or 1) * k
					end
				else
					out[key] = (out[key] or 1) * value
				end
			end
		end
	end
	return out
end

return Doctrines
