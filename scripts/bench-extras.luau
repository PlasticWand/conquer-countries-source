-- lune run scripts/bench-extras [on|off] [humans] [max seconds]
-- What wonders and nights cost a public match: a full-size World free-for-all
-- with `humans` idle players and 400 tribes, days and nights shortened so all
-- three nights come, and every wonder sent off in a convoy again and again
-- (much busier than a real match). Prints the server step's mean and worst,
-- and the board's size on the wire to one player. Run `on` and `off` at the
-- same time and compare. Lune timings are relative, not Roblox server numbers.
local process = require("@lune/process")
local Harness = require("../tests/harness")
local OF = Harness.shared().OpenFront
local Runner = Harness.require(OF.Runner)
local Replication = Harness.require(OF.Replication)
local Night = Harness.require(OF.Executions.NightExecution)

local on = process.args[1] ~= "off"
local humans, cap = tonumber(process.args[2]) or 20, tonumber(process.args[3]) or 45
Night.DAY_TICKS, Night.NIGHT_TICKS = 100, 200

-- Roblox's remote encoding, as scripts/measure-net.luau estimates it.
local function wire(v: any): number
	local t = type(v)
	if t == "number" then
		return 9
	elseif t == "boolean" then
		return 2
	elseif t == "string" then
		return 2 + #v
	elseif t == "table" then
		local total = 2
		if #v > 0 then
			for _, x in v do
				total += wire(x)
			end
		else
			for k, x in v do
				total += wire(k) + wire(x)
			end
		end
		return total
	end
	return 1
end

local runner = Runner.new({
	gameID = "bench-extras",
	mapFolder = (Harness.mount("src/maps", "OpenFrontMaps") :: any).World,
	gameConfig = {
		gameMap = "World", gameMapSize = "Normal", gameMode = "Free For All", gameType = "Public", difficulty = "Medium",
		bots = 400, nations = "default", extraWeapons = true, autoSpawnUnplaced = true, wonders = on, nights = on,
	},
})
for i = 1, humans do
	runner:addHuman(tostring(i), `Player {i}`)
end
runner:start()
local game = runner.game
while game:inSpawnPhase() do
	runner:step()
end
local replicator = Replication.newReplicator(runner)
local begun = os.clock()
local sum, worst, collect, bytes, sends, ticks, over, moves, moveBytes = 0, 0, 0, 0, 0, 0, 0, 0, 0
while ticks < 1200 and os.clock() - begun < cap do
	if on and ticks % 150 == 20 then
		local people = {}
		for _, p in game:players() do
			if p:clientID() then
				table.insert(people, p)
			end
		end
		for i, w in game.extras.wonders do
			if w.path == nil and #people > 0 then
				game.wondersExec:_haul(w, people[(i + ticks) % #people + 1])
			end
		end
	end
	local t0 = os.clock()
	runner:step()
	local t1 = os.clock()
	local public = replicator:collect()
	local t2 = os.clock()
	local delta = replicator:forViewer(public, "1", game:drainMessages())
	if delta.extras then
		sends += 1
		bytes += wire(delta.extras)
	elseif delta.extrasMoves then
		moves += 1
		moveBytes += 2 + buffer.len(delta.extrasMoves)
	end
	ticks += 1
	sum += t1 - t0
	worst = math.max(worst, t1 - t0)
	collect += t2 - t1
	if t1 - t0 > 0.1 then
		over += 1
	end
end
print(string.format("%s, %d humans, %d ticks: step %.1f ms mean, %.0f worst, %d ticks over 100 ms; collect %.2f ms; board %d sends, %.1f KB each, %.1f KB/s, and %d moves, %.1f KB/s; nights seen %d",
	if on then "ON " else "OFF", humans, ticks, sum / ticks * 1000, worst * 1000, over, collect / ticks * 1000, sends, bytes / math.max(1, sends) / 1024, bytes / 1024 / (ticks / 10), moves, moveBytes / 1024 / (ticks / 10), game.nightsSeen or 0))
