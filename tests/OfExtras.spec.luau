-- Wonders and nights (Extras, WondersExecution, NightExecution).
local cached: any = nil

return function(t: any)
	local Runner = t.require("OpenFront.Runner")
	local Extras = t.require("OpenFront.Extras")
	local Night = t.require("OpenFront.Executions.NightExecution")
	local Wonders = t.require("OpenFront.Executions.WondersExecution")
	local Replication = t.require("OpenFront.Replication")

	local function match(extra: { [string]: any }): (any, any, any)
		local folder = t.mount("src/maps", "OpenFrontMaps").Europe
		local config: { [string]: any } = {
			gameMap = "Europe", gameMapSize = "Normal", gameMode = "Free For All", gameType = "Singleplayer",
			difficulty = "Easy", bots = 0, nations = "default", donateGold = false, donateTroops = false,
			infiniteGold = false, infiniteTroops = false, instantBuild = false, randomSpawn = false, extraWeapons = false,
		}
		for k, v in extra do
			config[k] = v
		end
		local runner = Runner.new({ gameID = "extras01", mapFolder = folder, gameConfig = config })
		runner:addHuman("sim-human", "Tester")
		runner:start()
		local game = runner.game
		local human = game:playerByClientID("sim-human")
		-- Portugal's corner: near nobody's wonder.
		local cell
		for _, n in game.allNationCells or {} do
			if n.name == "Portugal" then
				cell = n
			end
		end
		cell = cell or { x = 400, y = 1100 }
		local tile
		for r = 0, 60 do
			local c = game:ref(cell.x + r, cell.y)
			if game:isLand(c) and not game:hasOwner(c) then
				tile = c
				break
			end
		end
		runner:intent("sim-human", { type = "spawn", tile = tile })
		for _ = 1, 40 do
			runner:step()
		end
		return runner, game, human
	end

	local function shared(): (any, any, any)
		if cached == nil then
			cached = table.pack(match({ wonders = true, nights = true }))
		end
		return table.unpack(cached, 1, 3)
	end

	local function give(game: any, human: any, tile: number)
		for _, c in game:circleSearch(tile, 6) do
			if game:isLand(c) and not game:isImpassable(c) then
				human:conquer(c)
			end
		end
	end

	t.test("off by default: no board, nothing on the wire", function()
		local runner, game = match({})
		t.eq(game.extras, nil)
		t.eq(Replication.newReplicator(runner):snapshot("sim-human").extras, nil)
	end)

	t.test("wonders stand on their countries' land", function()
		local _, game = shared()
		local b = game.extras
		t.ok(#b.wonders >= Extras.MIN_WONDERS, "enough wonders")
		for _, w in b.wonders do
			t.ok(game:isLand(w.tile), w.name)
		end
		t.ok(b.need >= 2 and b.need <= Extras.WIN_COUNT, "need")
	end)

	t.test("taking a wonder's tile hauls it to your capital", function()
		local runner, game, human = shared()
		t.ok(human:isAlive(), "spawned")
		local w = game.extras.wonders[1]
		give(game, human, w.tile)
		for _ = 1, 6 do
			runner:step()
		end
		t.eq(w.holder, human:id(), "holder")
		t.ok(w.path ~= nil, "on its way")
		for _ = 1, 3000 do
			if w.path == nil then
				break
			end
			runner:step()
		end
		t.eq(w.path, nil, "arrived somewhere")
	end)

	-- A convoy of wonder `w` crawling over `tile`, held by `holder`.
	local function convoy(game: any, w: any, holder: any, tile: number, guard: number)
		w.holder, w.holderSmall, w.tile, w.x, w.y = holder:id(), holder:smallID(), tile, game:x(tile), game:y(tile)
		w.path, w.at, w.guard, w.near, w.water = table.create(400, tile), 1, guard, {}, false
	end

	local function rival(game: any, human: any): any
		for _, p in game:players() do
			if p ~= human and p:type() == "NATION" and not p:isFriendly(human) then
				return p
			end
		end
		return nil
	end

	t.test("an ambush with more raiders than guards takes the wonder", function()
		local runner, game, human = shared()
		give(game, human, human:spawnTile())
		human:setTroops(100000)
		local w = game.extras.wonders[2]
		local nation = rival(game, human)
		convoy(game, w, nation, human:spawnTile(), 500)
		for _ = 1, 6 do
			runner:step()
		end
		t.ok(table.find(w.near, human:smallID()) ~= nil, "in reach")
		w.guard = 500
		t.ok(runner:intent("sim-human", { type = "wonder", id = w.id, defend = false }), "accepted")
		for _ = 1, 30 do
			runner:step()
			if w.holder == human:id() then
				break
			end
		end
		t.eq(w.holder, human:id(), "stolen")
	end)

	t.test("defending adds guards, and guards beat a smaller raid", function()
		local runner, game, human = shared()
		local w = game.extras.wonders[3]
		give(game, human, human:spawnTile())
		human:setTroops(100000)
		game.wondersExec.readyAt = {}
		convoy(game, w, human, human:spawnTile(), 0)
		runner:intent("sim-human", { type = "wonder", id = w.id, defend = true })
		runner:step()
		t.ok(w.guard >= 9000, `guards ({w.guard})`)
		local nation = rival(game, human)
		nation:setTroops(1000)
		t.ok(game.wondersExec:order(nation, w.id, false), "raid sent")
		local target = nil
		for _, thing in Extras.wire(game.extras).things do
			if thing.kind == "raid" then
				target = thing.wonder
			end
		end
		t.eq(target, w.id, "the wire says which convoy the raiders are after")
		local before = w.guard
		for _ = 1, 400 do
			runner:step()
			local raids = 0
			for _, thing in game.extras.things do
				if thing.kind == "raid" then
					raids += 1
				end
			end
			if raids == 0 or w.path == nil then
				break
			end
		end
		t.eq(w.holder, human:id(), "still mine")
		t.ok(w.guard <= before, "guards spent, not gained")
	end)

	t.test("orders on a convoy out of reach, at home or malformed do nothing", function()
		local runner, game, human = shared()
		game.wondersExec.readyAt = {}
		local w = game.extras.wonders[2]
		convoy(game, w, rival(game, human), game.extras.wonders[1].tile, 500)
		w.near = {}
		t.eq(game.wondersExec:order(human, w.id, false), false, "out of reach")
		t.eq(game.wondersExec:order(human, w.id, true), false, "not mine to defend")
		w.path = nil
		t.eq(game.wondersExec:order(human, w.id, false), false, "standing still")
		t.eq((runner:intent("sim-human", { type = "wonder", id = 5, defend = false })), false)
		t.eq((runner:intent("sim-human", { type = "wonder", id = w.id })), false)
	end)

	t.test("holding enough at home counts down, then wins", function()
		local runner, game, human = shared()
		local b = game.extras
		local home = human:spawnTile()
		give(game, human, home)
		for i = 1, b.need do
			local w = b.wonders[i]
			w.path, w.guard, w.near, w.holder, w.holderSmall = nil, 0, {}, human:id(), human:smallID()
			w.tile, w.x, w.y = home, game:x(home), game:y(home)
		end
		for _ = 1, 12 do
			give(game, human, home)
			runner:step()
		end
		t.ok(b.countdown ~= nil, "countdown")
		t.eq(b.countdown.id, human:id())
		-- (the headline speaks to its holder as YOU, to the others by name)
		local headline = nil
		for _, n in b.news do
			if n.mine then
				headline = n
			end
		end
		t.ok(headline ~= nil and headline.me == human:smallID(), "a line of their own")
		t.ok(string.find(headline.mine, "YOU HAVE", 1, true) ~= nil and string.find(headline.text, "TESTER HAS", 1, true) ~= nil, headline.text)
		t.eq(human.wonders, b.need, "bonus count")
		b.countdown.endsAt = game:ticks()
		for _ = 1, 11 do
			give(game, human, home)
			runner:step()
		end
		local winner = game:getWinner()
		t.ok(winner ~= nil and winner:id() == human:id(), "won")
	end)

	t.test("a team game: the holder's team wins, and only the others are told to stop them", function()
		local runner, game, human = match({ wonders = true, gameMode = "Team", playerTeams = 4, gameType = "Public" })
		for _ = 1, 400 do
			if not game:inSpawnPhase() and game.extras then
				break
			end
			runner:step()
		end
		local b = game.extras
		t.ok(b ~= nil and human:isAlive(), "started")
		t.ok(human:team() ~= nil, "on a team")
		local home = human:spawnTile()
		local function hold()
			give(game, human, home)
			for i = 1, b.need do
				local w = b.wonders[i]
				w.path, w.guard, w.near, w.holder, w.holderSmall = nil, 0, {}, human:id(), human:smallID()
				w.tile, w.x, w.y = home, game:x(home), game:y(home)
			end
		end
		for _ = 1, 12 do
			hold()
			runner:step()
		end
		t.ok(b.countdown ~= nil and b.countdown.id == human:id(), "countdown")
		for _, n in b.news do
			if string.find(n.text, "PROTECT THEM", 1, true) then
				t.ok(table.find(n.who, human:smallID()) ~= nil, "their side is asked to help")
			elseif string.find(n.text, "STOP THEM", 1, true) then
				t.eq(table.find(n.who, human:smallID()), nil, "their side is not told to stop them")
			end
		end
		b.countdown.endsAt = game:ticks()
		for _ = 1, 11 do
			hold()
			runner:step()
		end
		t.eq(game:getWinner(), human:team(), "the team is the winner")
	end)

	t.test("zombies never win a match on time, however much land they hold", function()
		local _, game, human = match({ nights = true })
		local zombies = game:addPlayer({ name = "ZOMBIES", playerType = "BOT", clientID = nil, id = "zombies0" })
		zombies.isZombie = true
		local left = 60000
		for tile = 0, game:width() * game:height() - 1 do
			if left > 0 and game:isLand(tile) and not game:isImpassable(tile) and not game:hasOwner(tile) then
				zombies:conquer(tile)
				left -= 1
			end
		end
		for _, p in game:players() do
			t.ok(p == zombies or p:numTilesOwned() < zombies:numTilesOwned(), "the zombies hold the most")
		end
		game:config():gameConfig().maxTimerValue = 0
		local check = t.require("OpenFront.Executions.WinCheckExecution").new()
		check:init(game, 0)
		check:tick(10)
		local winner = game:getWinner()
		t.ok(winner ~= nil and winner ~= zombies, "a nation wins")
		t.ok(human ~= nil)
	end)

	t.test("the tutorial's match: nothing until its steps are over, then a night, then a card", function()
		local ClientState = t.require("OpenFront.ClientState")
		local runner, game, human = match({ wonders = true, nights = true, doctrines = true, tutorial = true, extrasLater = true })
		local repl = Replication.newReplicator(runner)
		local client = ClientState.new()
		client:applySnapshot(repl:snapshot("sim-human"))
		local function go(n: number)
			for _ = 1, n do
				if game.doctrineExec and game.doctrineExec:waiting() then
					return
				end
				give(game, human, human:spawnTile())
				runner:step()
				client:applyDelta(repl:forViewer(repl:collect(), "sim-human", game:drainMessages()))
			end
		end
		go(1000) -- longer than a day
		t.eq(game.extras, nil, "no wonders, no night")
		t.eq(game.doctrineExec, nil, "no cards")
		t.eq(client.extras, nil)
		t.ok(runner:openExtras(), "opened")
		t.eq(runner:openExtras(), false, "once")
		go(3)
		t.ok(client.extras ~= nil and #client.extras.wonders >= Extras.MIN_WONDERS, "the client has the board")
		t.eq(client.extras.night.phase, "day", "a warning first")
		go(Runner.EXTRAS_NIGHT)
		t.eq(client.extras.night.phase, "night")
		t.eq(client.extras.night.kind, "zombies")
		t.eq(#(game.doctrineExec.records["sim-human"].picks), 0)
		t.eq(game.doctrineExec:waiting(), false, "no card in the middle of it")
		go(Night.NIGHT_TICKS)
		t.eq(client.extras.night.phase, "day", "sunrise")
		t.eq(game.doctrineExec:waiting(), false)
		go(400)
		t.ok(game.doctrineExec:waiting(), "then the first card")
		t.eq(game.doctrineExec.records["sim-human"].dealt, 1, "one, not a pile")
	end)

	t.test("every night runs, and zombies leave free land at sunrise", function()
		local day, night = Night.DAY_TICKS, Night.NIGHT_TICKS
		Night.DAY_TICKS, Night.NIGHT_TICKS = 20, 120
		local ok, err = pcall(function()
			local runner, game = match({ wonders = true, nights = true })
			local b = game.extras
			local seen, zombieTiles, meteors, krakens = {}, 0, 0, 0
			local z = nil
			local afterSunrise: number? = nil
			for _ = 1, 480 do
				runner:step()
				if z and b.night.phase == "night" and b.night.kind == "meteors" then
					afterSunrise = z:numTilesOwned()
				end
				if b.night.phase == "night" then
					seen[b.night.kind] = true
				end
				z = z or game._players["zombies0"]
				if z then
					zombieTiles = math.max(zombieTiles, z:numTilesOwned())
				end
				for _, thing in b.things do
					if thing.kind == "meteor" then
						meteors += 1
					elseif thing.kind == "kraken" then
						krakens += 1
					end
				end
			end
			t.ok(seen.zombies and seen.meteors and seen.kraken, "all three nights")
			t.ok(zombieTiles > 300, `zombies spread ({zombieTiles})`)
			t.eq(afterSunrise, 0, "gone after sunrise")
			t.ok(meteors > 0, "meteors fell")
			t.ok(krakens > 0, "krakens swam")
		end)
		Night.DAY_TICKS, Night.NIGHT_TICKS = day, night
		if not ok then
			error(err, 0)
		end
	end)

	t.test("a convoy that only drives on sends its place, and the client's board follows", function()
		local runner, game, human = match({ wonders = true })
		local repl = Replication.newReplicator(runner)
		local ClientState = t.require("OpenFront.ClientState")
		local client = ClientState.new()
		client:applySnapshot(repl:snapshot("sim-human"))
		repl:collect()
		local w = game.extras.wonders[1]
		-- A long road, so it can't arrive while we look.
		w.holder, w.holderSmall, w.guard, w.near, w.at = human:id(), human:smallID(), 100, {}, 1
		w.path = {}
		for i = 0, 200 do
			table.insert(w.path, w.tile + i)
		end
		table.insert(game.extras.things, { id = 7, kind = "kraken", x = 3, y = 4, tile = 0 })
		game.extras.version += 1
		local whole, small = 0, 0
		for _ = 1, 12 do
			runner:step()
			local delta = repl:forViewer(repl:collect(), "sim-human", game:drainMessages())
			t.ok(delta.extras == nil or delta.extrasMoves == nil, "one or the other")
			if delta.extras then
				whole += 1
			elseif delta.extrasMoves then
				small += 1
			end
			local before = client.extras
			client:applyDelta(delta)
			local board = client.extras
			if delta.extrasMoves then
				t.ok(board ~= before and board.wonders[1] ~= before.wonders[1], "new tables")
				t.eq(board.wonders[2], before.wonders[2], "the rest is shared")
			end
			t.eq(board.wonders[1].x, w.x, "x")
			t.eq(board.wonders[1].y, w.y, "y")
			t.eq(board.wonders[1].water, w.water == true, "water")
		end
		t.ok(small > whole, `mostly small messages ({small} small, {whole} whole)`)
		local things = client.extras.things
		t.eq(things[#things].x, 3, "the kraken's place")
		t.eq(things[#things].y, 4)
	end)

	t.test("the wire copy holds only plain values", function()
		local _, game = shared()
		local wire = Extras.wire(game.extras)
		local function plain(v: any)
			if type(v) == "table" then
				for k, x in v do
					plain(k)
					plain(x)
				end
			else
				t.ok(type(v) == "number" or type(v) == "string" or type(v) == "boolean", type(v))
			end
		end
		plain(wire)
	end)
end
