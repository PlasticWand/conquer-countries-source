-- Doctrine cards (Doctrines, DoctrineExecution): dealt, picked, swapped,
-- taken by themselves, private, and nothing at all when they are off.
return function(t: any)
	local Runner = t.require("OpenFront.Runner")
	local Doctrines = t.require("OpenFront.Doctrines")
	local Replication = t.require("OpenFront.Replication")
	local ClientState = t.require("OpenFront.ClientState")

	local folder = nil
	local function match(on: boolean?): (any, any, any)
		folder = folder or t.mount("src/maps", "OpenFrontMaps").FourIslands
		local runner = Runner.new({ gameID = "doctrine1", mapFolder = folder, gameConfig = {
			gameMap = "Four Islands", gameMapSize = "Compact", gameMode = "Free For All", gameType = "Singleplayer",
			difficulty = "Easy", bots = 0, nations = "disabled", donateGold = false, donateTroops = false,
			infiniteGold = false, infiniteTroops = false, instantBuild = false, randomSpawn = false, extraWeapons = false,
			doctrines = on,
		} })
		runner:addHuman("ada", "Ada")
		runner:start()
		local game = runner.game
		for tile = 0, game:width() * game:height() - 1, 7 do
			if game:isLand(tile) and not game:isImpassable(tile) and not game:hasOwner(tile) then
				runner:intent("ada", { type = "spawn", tile = tile })
				break
			end
		end
		for _ = 1, 60 do
			runner:step()
			if game.startTick then
				break
			end
		end
		return runner, game, game:playerByClientID("ada")
	end
	local function to(runner: any, game: any, after: number)
		while game:ticks() - game.startTick < after do
			runner:step()
		end
	end
	local FIRST = Doctrines.AT[1]

	t.test("every card has a name, a line, a picture and does something", function()
		local seen = {}
		for _, card in Doctrines.LIST do
			t.ok(seen[card.id] == nil and #card.name > 0 and #card.line > 0 and #card.pic > 0, card.id)
			t.ok(card.mods ~= nil or card.goldNow ~= nil or card.fillArmy == true, card.id .. " does something")
			t.ok(Doctrines.WEIGHT[card.rarity] ~= nil, card.id .. " rarity")
			seen[card.id] = true
		end
		t.ok(#Doctrines.LIST >= 3 * 2 + #Doctrines.AT, "enough for every offer and a swap")
		t.eq(Doctrines.combine({}), nil)
		t.eq(Doctrines.combine({ "goldrush" }), nil, "an at-once card leaves no mods")
		local both = Doctrines.combine({ "forts", "megacities", "bigarmy" })
		t.eq(both.cost.City, 0.75)
		t.eq(both.cost["SAM Launcher"], 0.5)
		t.eq(both.troopRate, 1.25)
	end)

	t.test("off: no cards, no mods, and the intent is refused", function()
		local runner, game, ada = match(nil)
		t.eq(game.doctrineExec, nil)
		t.eq((runner:intent("ada", { type = "doctrine", offer = 1, pick = 1 })), false)
		t.eq(ada.mods, nil)
		t.eq(Replication.newReplicator(runner):snapshot("ada").doctrine, nil)
	end)

	t.test("three cards come, one swap, one pick, and a late pick is taken", function()
		local runner, game, ada = match(true)
		local rep = Replication.newReplicator(runner)
		local client = ClientState.new()
		client:applySnapshot(rep:snapshot("ada"))
		local function sync()
			runner:step()
			client:applyDelta(rep:forViewer(rep:collect(), "ada", game:drainMessages()))
		end
		to(runner, game, FIRST - 1)
		t.eq(game.doctrineExec:viewOf(ada).offer, nil, "not before its time")
		sync()
		sync()
		local offer = client.doctrine.offer
		t.eq(#offer, 3)
		t.ok(offer[1] ~= offer[2] and offer[2] ~= offer[3] and offer[1] ~= offer[3], "three different cards")
		t.eq(client.doctrine.swaps, 1)
		-- Malformed or stale picks do nothing.
		t.eq((runner:intent("ada", { type = "doctrine", offer = 1, pick = 4 })), false)
		t.eq((runner:intent("ada", { type = "doctrine", offer = 1 })), false)
		runner:intent("ada", { type = "doctrine", offer = 9, pick = 1 })
		sync()
		t.eq(#client.doctrine.picks, 0, "another offer's number")
		-- The swap: three others, once.
		runner:intent("ada", { type = "doctrine", offer = 1, swap = true })
		sync()
		local swapped = client.doctrine.offer
		for _, id in swapped do
			t.eq(table.find(offer, id), nil, "a new card")
		end
		t.eq(client.doctrine.swaps, 0)
		runner:intent("ada", { type = "doctrine", offer = 1, swap = true })
		sync()
		t.eq(table.concat(client.doctrine.offer, ","), table.concat(swapped, ","), "only one swap")
		runner:intent("ada", { type = "doctrine", offer = 1, pick = 2 })
		sync()
		t.eq(client.doctrine.picks[1], swapped[2])
		t.eq(client.doctrine.offer, nil)
		runner:intent("ada", { type = "doctrine", offer = 1, pick = 1 })
		sync()
		t.eq(#client.doctrine.picks, 1, "one pick an offer")
		-- The next offer, left alone: its first card is taken.
		to(runner, game, Doctrines.AT[2] + 1)
		local second = game.doctrineExec:viewOf(ada).offer
		t.eq(table.find(second, swapped[2]), nil, "never one you have")
		to(runner, game, Doctrines.AT[2] + Doctrines.WAIT + 2)
		t.eq(game.doctrineExec:viewOf(ada).picks[2], second[1])
	end)

	t.test("a solo match waits for the pick, a public one doesn't", function()
		local runner, game = match(true)
		t.eq(runner:isChoosing(), false, "no cards yet")
		to(runner, game, FIRST + 1)
		t.eq(runner:isChoosing(), true, "cards on the table")
		runner.gameConfig.gameType = "Public"
		t.eq(runner:isChoosing(), false, "public goes on")
		runner.gameConfig.gameType = "Singleplayer"
		-- A swap, then the pick: each is carried out in one step.
		runner:intent("ada", { type = "doctrine", offer = 1, swap = true })
		t.eq(runner:isChoosing(), false, "an order is let through")
		runner:step()
		t.eq(runner:isChoosing(), true, "new cards: it waits again")
		runner:intent("ada", { type = "doctrine", offer = 1, pick = 2 })
		runner:step()
		t.eq(runner:isChoosing(), false, "picked: on it goes")
	end)

	t.test("the cards change what they say", function()
		local _, game, ada = match(true)
		local exec, config = game.doctrineExec, game:config()
		local r = { picks = {}, offer = nil }
		ada:setTroops(20000)
		local growth, gold = config:troopIncreaseRate(ada), config:goldAdditionRate(ada)
		local city, silo = game:unitInfo("City").cost(game, ada), game:unitInfo("Missile Silo").cost(game, ada)
		exec:_take(r, ada, "bigarmy")
		t.near(config:troopIncreaseRate(ada), growth * 1.25, 1e-6)
		exec:_take(r, ada, "taxes")
		t.eq(config:goldAdditionRate(ada), math.floor(gold * 1.5))
		exec:_take(r, ada, "megacities")
		t.eq(game:unitInfo("City").cost(game, ada), city * 0.75)
		t.eq(game:unitInfo("Missile Silo").cost(game, ada), silo, "only what the card names")
		local before = ada:gold()
		exec:_take(r, ada, "goldrush")
		t.eq(ada:gold(), before + 750_000)
		exec:_take(r, ada, "surge")
		t.near(ada:troops(), config:maxTroops(ada), 1)
		t.near(config:troopIncreaseRate(ada), 0, 1, "never past the limit")
	end)

	t.test("a blitz takes land faster", function()
		local function land(card: string?): number
			local runner, game, ada = match(true)
			if card then
				game.doctrineExec:_take({ picks = {}, offer = nil }, ada, card)
			end
			ada:setTroops(60000)
			runner:intent("ada", { type = "attack", targetID = nil, troops = 40000 })
			for _ = 1, 25 do
				runner:step()
			end
			return ada:numTilesOwned()
		end
		local plain, fast = land(nil), land("blitz")
		t.ok(fast > plain * 1.05, `{fast} tiles against {plain}`)
	end)
end
