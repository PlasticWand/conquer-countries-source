-- lune run scripts/simulate-extras [Map] [Difficulty] [seed] [minutes] [max seconds]
-- PROTOTYPE check: a solo-size match with wonders and nights and no human.
-- Prints each minute who holds the most wonders at home, the zombies' peak,
-- the mean and worst tick, and how the match ended.
local process = require("@lune/process")
local Harness = require("../tests/harness")
local OF = Harness.shared().OpenFront
local Runner = Harness.require(OF.Runner)
local HumanProtection = Harness.require(OF.HumanProtection)

local mapName, difficulty = process.args[1] or "Europe", process.args[2] or "Easy"
local seed, minutes, cap = tonumber(process.args[3]) or 1, tonumber(process.args[4]) or 10, tonumber(process.args[5]) or 55
local folder = (Harness.mount("src/maps", "OpenFrontMaps") :: any)[mapName]
local config: { [string]: any } = {
	gameMap = mapName, gameMapSize = "Normal", gameMode = "Free For All", gameType = "Singleplayer", difficulty = difficulty,
	bots = 400, nations = "default", donateGold = false, donateTroops = false, infiniteGold = false, infiniteTroops = false,
	instantBuild = false, randomSpawn = true, extraWeapons = true, wonders = true, nights = true,
}
HumanProtection.enable(config)
local runner = Runner.new({ gameID = string.format("ext%05d", seed), mapFolder = folder, gameConfig = config })
runner:addHuman("sim", "Idle")
runner:start()
local game = runner.game
local begun, worst, peak = os.clock(), 0, 0
local countdowns, last = 0, nil :: any
local tick = 0
while tick < minutes * 600 and os.clock() - begun < cap do
	local t = os.clock()
	runner:step()
	worst = math.max(worst, os.clock() - t)
	tick += 1
	local b = game.extras
	if b then
		if b.countdown and (last == nil or last.id ~= b.countdown.id) then
			countdowns += 1
			print(string.format("  %.1f min: %s starts the countdown", tick / 600, game:player(b.countdown.id):displayName()))
		end
		last = b.countdown
	end
	local z = game._players["zombies0"]
	if z then
		peak = math.max(peak, z:numTilesOwned())
	end
	if tick % 600 == 0 and b then
		local best, n = "nobody", 0
		for _, p in game:players() do
			if ((p :: any).wonders or 0) > n then
				best, n = p:displayName(), (p :: any).wonders
			end
		end
		print(string.format("  %d min: %s holds %d of %d (need %d); zombie peak %d", tick // 600, best, n, #b.wonders, b.need, peak))
	end
	if game:getWinner() then
		print(string.format("  WON at %.1f min by %s", tick / 600, game:getWinner():displayName()))
		break
	end
end
print(string.format("%s %s s%d: %.1f min played, %d countdowns, %.1f ms mean, %.0f ms worst", mapName, difficulty, seed, tick / 600, countdowns, (os.clock() - begun) / tick * 1000, worst * 1000))
