-- lune run scripts/simulate-milestones [Map] [Difficulty] [seed] [maxTicks] [max seconds]
-- When does a solo player reach each land share? Set up like
-- simulate-human: the nation AI plays the human, at the difficulty's own
-- pace. Prints the minute the player first holds each share of the land that
-- counts for the win, and how many players it had eliminated by then. Used to
-- place the doctrine drafts (docs/design/DOCTRINES.md).

local process = require("@lune/process")
local Harness = require("../tests/harness")
local Shared = Harness.shared()
local OF = Shared.OpenFront
local Runner = Harness.require(OF.Runner)
local HumanProtection = Harness.require(OF.HumanProtection)
local NationExecution = Harness.require(OF.Executions.NationExecution)

local mapName = process.args[1] or "World"
local difficulty = process.args[2] or "Easy"
local seed = tonumber(process.args[3]) or 1
local maxTicks = tonumber(process.args[4]) or 6000
local SHARES = { 0.1, 0.25, 0.5, 1, 2, 3, 5, 10, 15, 25 }

local folder = (Harness.mount("src/maps", "OpenFrontMaps") :: any)[mapName]
assert(folder, `no map {mapName} in src/maps`)
local gameID = string.format("mil%05d", seed)
local gameConfig: { [string]: any } = {
	gameMap = mapName, gameMapSize = "Normal", gameMode = "Free For All", gameType = "Singleplayer",
	difficulty = difficulty, bots = 400, nations = "default", donateGold = false, donateTroops = false,
	infiniteGold = false, infiniteTroops = false, instantBuild = false, randomSpawn = false, extraWeapons = false,
}
HumanProtection.enable(gameConfig)
local runner = Runner.new({ gameID = gameID, mapFolder = folder, gameConfig = gameConfig })
runner:addHuman("sim-human", "Tester")
runner:start()
local game = runner.game
local human = game:playerByClientID("sim-human")
assert(human, "the human wasn't added")
game:addExecution(NationExecution.new(gameID, { playerInfo = human:info(), spawnCell = nil }))

-- Solo waits for the player's own pick: a seeded land tile.
do
	math.randomseed(seed)
	local total = game:width() * game:height()
	for _ = 1, 100000 do
		local tile = math.random(0, total - 1)
		if game:isLand(tile) and not game:hasOwner(tile) then
			runner:intent("sim-human", { type = "spawn", tile = tile })
			break
		end
	end
end
local at, i, startTick, budget = {}, 1, nil :: number?, os.clock() + (tonumber(process.args[5]) or 50)
local out = ""
for tick = 1, maxTicks do
	runner:step()
	if startTick == nil and human:hasSpawned() then
		startTick = tick
	end
	if startTick then
		local share = human:numTilesOwned() / math.max(1, game:numLandTiles() - game:numTilesWithFallout()) * 100
		while SHARES[i] and share >= SHARES[i] do
			table.insert(at, string.format("%g%%@%.1fm", SHARES[i], (tick - startTick) / 600))
			i += 1
		end
		if not human:isAlive() and tick > (startTick :: number) + 10 then
			out = string.format(" DIED %.1fm", (tick - startTick) / 600)
			break
		end
	end
	if SHARES[i] == nil or os.clock() > budget then
		out = string.format(" stopped %.1fm at %.2f%%", (tick - (startTick or tick)) / 600, human:numTilesOwned() / game:numLandTiles() * 100)
		break
	end
end
print(`{mapName} {difficulty} s{seed}: {table.concat(at, " ")}{out}`)
