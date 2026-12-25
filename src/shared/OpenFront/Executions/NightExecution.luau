--!strict
--!native
-- (Bruno, 2026-12-24.) Night falls: Conquest's own rule. By day you
-- grow; every DAY_TICKS the map goes dark for NIGHT_TICKS and one thing
-- comes, in turn:
--   zombies   patches rise and spread over any land; defence posts stop them,
--             attacks clear them. At sunrise they crumble and their land is
--             free for whoever gets there first.
--   meteors   each is marked before it lands; the crater is free land with
--             gold in it for the first nation to take the spot.
--   kraken    roams the seas and sinks every ship it reaches.

local Extras = require(script.Parent.Parent.Extras)
local GameTypes = require(script.Parent.Parent.GameTypes)
local PseudoRandom = require(script.Parent.Parent.PseudoRandom)
local Util = require(script.Parent.Parent.Util)

local PlayerType = GameTypes.PlayerType
local UnitType = GameTypes.UnitType

local NightExecution = {}
NightExecution.__index = NightExecution

NightExecution.DAY_TICKS = 90 * 10
NightExecution.WARN_TICKS = 10 * 10
NightExecution.NIGHT_TICKS = 40 * 10
NightExecution.ORDER = { "zombies", "meteors", "kraken" }
-- Nations smaller than this lose nothing to zombies or meteors.
NightExecution.SAFE_TILES = 150
NightExecution.ZOMBIE_PATCHES = 8 -- anywhere, plus 2 near every human
NightExecution.ZOMBIE_SPREAD = 0.06 -- of their border tiles a tick
NightExecution.ZOMBIE_MAX = 12000
NightExecution.ZOMBIE_TROOPS = 30 -- troops a tile (how hard they are to clear)
NightExecution.POST_RANGE = 30
NightExecution.METEORS = 6
NightExecution.METEOR_FALL = 8 * 10
NightExecution.METEOR_RADIUS = 7
NightExecution.METEOR_GOLD = 250_000
NightExecution.KRAKENS = 3
NightExecution.KRAKEN_SPEED = 3
NightExecution.KRAKEN_REACH = 8

local HEADLINE = {
	zombies = "NIGHT FALLS: THE DEAD ARE RISING!",
	meteors = "NIGHT FALLS: METEORS FULL OF GOLD!",
	kraken = "NIGHT FALLS: KRAKENS ARE HUNTING SHIPS!",
}

export type NightExecution = typeof(setmetatable(
	{} :: {
		active: boolean,
		mg: any,
		board: any,
		random: any,
		index: number,
		changeAt: number,
		zombies: any,
		crumble: { number }?,
		nextThing: number,
		dueMeteors: { number },
		firstDay: number,
	},
	NightExecution
))

-- `firstDay`: ticks until the first night, when not a whole day.
function NightExecution.new(gameID: string, firstDay: number?): NightExecution
	return setmetatable({
		active = true,
		mg = nil,
		board = nil,
		random = PseudoRandom.new(Util.simpleHash(gameID) + 77),
		index = 0,
		changeAt = 0,
		zombies = nil,
		crumble = nil,
		nextThing = 0,
		dueMeteors = {},
		firstDay = firstDay or NightExecution.DAY_TICKS,
	}, NightExecution)
end

function NightExecution.init(self: NightExecution, mg: any, ticks: number)
	self.mg = mg
	self.board = Extras.board(mg)
	self.changeAt = ticks + self.firstDay
	self.board.night = { phase = "day", kind = NightExecution.ORDER[1], endsAt = self.changeAt }
	Extras.touch(self.board)
end

local function isLandTile(mg: any, tile: number): boolean
	return mg:isLand(tile) and not mg:isImpassable(tile)
end

function NightExecution._randomTile(self: NightExecution, water: boolean): number?
	local mg = self.mg
	local w, h = mg:width(), mg:height()
	for _ = 1, 400 do
		local t = self.random:nextInt(0, w * h)
		if water then
			if mg:isWater(t) and mg:isOcean(t) then
				return t
			end
		elseif isLandTile(mg, t) then
			return t
		end
	end
	return nil
end

-- Land some way outside a player's border.
function NightExecution._tileNear(self: NightExecution, player: any): number?
	local mg = self.mg
	local border = player:borderTiles():values()
	if #border == 0 then
		return nil
	end
	for _ = 1, 60 do
		local b = border[self.random:nextInt(1, #border + 1)]
		local x = mg:x(b) + self.random:nextInt(-45, 46)
		local y = mg:y(b) + self.random:nextInt(-45, 46)
		if mg:isValidCoord(x, y) then
			local t = mg:ref(x, y)
			if isLandTile(mg, t) and mg:owner(t) ~= player then
				return t
			end
		end
	end
	return nil
end

function NightExecution._humans(self: NightExecution): { any }
	local out = {}
	for _, p in self.mg:players() do
		if p:type() == PlayerType.Human then
			table.insert(out, p)
		end
	end
	return out
end

-- Whether the night may take this tile.
function NightExecution._open(self: NightExecution, tile: number): boolean
	local mg = self.mg
	if not isLandTile(mg, tile) then
		return false
	end
	local owner = mg:owner(tile)
	if not owner:isPlayer() then
		return true
	end
	return owner ~= self.zombies and owner:numTilesOwned() > NightExecution.SAFE_TILES
end

-- Zombies ------------------------------------------------------------------------------

function NightExecution._zombiePlayer(self: NightExecution): any
	if self.zombies == nil then
		local p = self.mg:addPlayer({ name = "ZOMBIES", playerType = PlayerType.Bot, clientID = nil, id = "zombies0" })
		p.isZombie = true
		self.zombies = p
	end
	return self.zombies
end

function NightExecution._rise(self: NightExecution)
	local mg = self.mg
	local z = self:_zombiePlayer()
	local seeds = {}
	for _ = 1, NightExecution.ZOMBIE_PATCHES do
		local t = self:_randomTile(false)
		if t then
			table.insert(seeds, t)
		end
	end
	for _, human in self:_humans() do
		for _ = 1, 2 do
			local t = self:_tileNear(human)
			if t then
				table.insert(seeds, t)
			end
		end
	end
	for _, seed in seeds do
		for _, t in mg:circleSearch(seed, 5) do
			if self:_open(t) then
				z:conquer(t)
			end
		end
		-- A picture on the patch while it stands.
		if mg:owner(seed) == z then
			self:_thing("zombie", seed, nil)
		end
	end
end

function NightExecution._spread(self: NightExecution, ticks: number)
	local mg, z = self.mg, self.zombies
	if z == nil then
		return
	end
	local size = z:numTilesOwned()
	z:setTroops(size * NightExecution.ZOMBIE_TROOPS)
	if size == 0 or size > NightExecution.ZOMBIE_MAX then
		return
	end
	local border = z:borderTiles():values()
	local n = math.max(4, math.floor(#border * NightExecution.ZOMBIE_SPREAD))
	for _ = 1, n do
		local from = border[self.random:nextInt(1, #border + 1)]
		if from and mg:owner(from) == z then
			local around = mg:neighbors(from)
			local to = around[self.random:nextInt(1, #around + 1)]
			if to and self:_open(to) then
				local owner = mg:owner(to)
				local held = owner:isPlayer() and mg:hasUnitNearby(to, NightExecution.POST_RANGE, UnitType.DefensePost, owner:id())
				if not held then
					z:conquer(to)
				end
			end
		end
	end
	if ticks % 100 == 0 then
		self:_razeUnits()
	end
end

-- Buildings on zombie land are lost.
function NightExecution._razeUnits(self: NightExecution)
	local z = self.zombies
	local units: { any } = table.clone(z:units())
	for _, u in units do
		if u:isActive() then
			u:delete(false)
		end
	end
end

-- Sunrise: their land comes free, a slice a tick.
function NightExecution._crumble(self: NightExecution)
	local list = self.crumble
	if list == nil then
		return
	end
	local mg, z = self.mg, self.zombies
	for _ = 1, math.max(100, math.ceil(#list / 10)) do
		local t = table.remove(list)
		if t == nil then
			self.crumble = nil
			self:_razeUnits()
			return
		end
		if mg:owner(t) == z then
			mg:relinquish(t)
		end
	end
end

-- Meteors ------------------------------------------------------------------------------

function NightExecution._thing(self: NightExecution, kind: string, tile: number, at: number?): any
	self.nextThing += 1
	local t = { id = self.nextThing, kind = kind, tile = tile, x = self.mg:x(tile), y = self.mg:y(tile), at = at }
	table.insert(self.board.things, t)
	Extras.touch(self.board)
	return t
end

function NightExecution._drop(self: NightExecution, thing: any)
	local at = table.find(self.board.things, thing)
	if at then
		table.remove(self.board.things, at)
		Extras.touch(self.board)
	end
end

function NightExecution._impact(self: NightExecution, m: any)
	local mg = self.mg
	for _, t in mg:circleSearch(m.tile, NightExecution.METEOR_RADIUS) do
		if self:_open(t) and mg:hasOwner(t) then
			mg:relinquish(t)
		end
	end
	m.kind, m.at = "gold", nil
	Extras.touch(self.board)
end

function NightExecution._gold(self: NightExecution, g: any)
	local owner = self.mg:owner(g.tile)
	if owner:isPlayer() and owner:type() ~= PlayerType.Bot then
		owner:addGold(NightExecution.METEOR_GOLD)
		if owner:type() == PlayerType.Human then
			Extras.say(self.board, "YOU GRABBED THE METEOR GOLD! +250K", "home", { owner:smallID() })
		end
		self:_drop(g)
	end
end

-- Krakens ------------------------------------------------------------------------------

function NightExecution._hunt(self: NightExecution, k: any)
	local mg = self.mg
	local bestD, target = 260 * 260, nil :: number?
	for _, u in mg:units(UnitType.TransportShip, UnitType.TradeShip, UnitType.Warship) do
		if u:isActive() then
			local d = mg:euclideanDistSquared(k.tile, u:tile())
			if d <= NightExecution.KRAKEN_REACH * NightExecution.KRAKEN_REACH then
				local owner = u:owner()
				u:delete(false)
				if owner:type() == PlayerType.Human then
					Extras.say(self.board, "A KRAKEN ATE YOUR SHIP!", "danger", { owner:smallID() })
				end
			elseif d < bestD then
				bestD, target = d, u:tile()
			end
		end
	end
	local x, y = mg:x(k.tile), mg:y(k.tile)
	if target then
		local dx, dy = mg:x(target) - x, mg:y(target) - y
		local len = math.max(1, math.sqrt(dx * dx + dy * dy))
		k.dx, k.dy = dx / len, dy / len
	end
	for try = 1, 6 do
		if k.dx == nil or try > 1 then
			local a = self.random:nextInt(0, 360) * math.pi / 180
			k.dx, k.dy = math.cos(a), math.sin(a)
		end
		local nx = math.round(x + k.dx * NightExecution.KRAKEN_SPEED * 2)
		local ny = math.round(y + k.dy * NightExecution.KRAKEN_SPEED * 2)
		if mg:isValidCoord(nx, ny) and mg:isWater(mg:ref(nx, ny)) then
			k.tile, k.x, k.y = mg:ref(nx, ny), nx, ny
			break
		end
	end
	self.board.moved += 1
end

-- The cycle ------------------------------------------------------------------------------

function NightExecution._sunset(self: NightExecution, ticks: number)
	local kind = self.board.night.kind
	self.changeAt = ticks + NightExecution.NIGHT_TICKS
	self.board.night = { phase = "night", kind = kind, endsAt = self.changeAt }
	Extras.say(self.board, HEADLINE[kind], "night")
	if kind == "zombies" then
		self.crumble = nil
		self:_rise()
	elseif kind == "meteors" then
		self.dueMeteors = {}
		for i = 1, NightExecution.METEORS do
			table.insert(self.dueMeteors, ticks + i * 45)
		end
	else
		for _ = 1, NightExecution.KRAKENS do
			local t = self:_randomTile(true)
			if t then
				self:_thing("kraken", t, nil)
			end
		end
	end
end

function NightExecution._sunrise(self: NightExecution, ticks: number)
	local kind = self.board.night.kind
	if kind == "zombies" and self.zombies then
		self.crumble = table.clone(self.zombies:tiles():values())
		Extras.say(self.board, "SUNRISE! THE ZOMBIES CRUMBLE. GRAB THEIR LAND!", "home")
	else
		for i = #self.board.things, 1, -1 do
			if self.board.things[i].kind == "kraken" then
				table.remove(self.board.things, i)
			end
		end
		Extras.touch(self.board)
	end
	self.index += 1
	self.mg.nightsSeen = self.index -- (Analytics.extras)
	self.changeAt = ticks + NightExecution.DAY_TICKS
	self.board.night = { phase = "day", kind = NightExecution.ORDER[self.index % #NightExecution.ORDER + 1], endsAt = self.changeAt }
	Extras.touch(self.board)
end

function NightExecution.tick(self: NightExecution, ticks: number)
	local board = self.board
	if self.mg:getWinner() ~= nil then
		self.active = false
		return
	end
	local night = board.night
	if ticks >= self.changeAt then
		if night.phase == "day" then
			self:_sunset(ticks)
		else
			self:_sunrise(ticks)
		end
	elseif night.phase == "night" then
		if night.kind == "zombies" then
			self:_spread(ticks)
		elseif night.kind == "meteors" and self.dueMeteors[1] and ticks >= self.dueMeteors[1] then
			table.remove(self.dueMeteors, 1)
			-- Every other one falls near a human.
			local humans = self:_humans()
			local near = #self.dueMeteors % 2 == 0 and #humans > 0
			local tile = if near then self:_tileNear(humans[self.random:nextInt(1, #humans + 1)]) else nil
			tile = tile or self:_randomTile(false)
			if tile then
				self:_thing("meteor", tile, ticks + NightExecution.METEOR_FALL)
			end
		end
	end
	self:_crumble()
	local things: { any } = table.clone(board.things)
	for _, t in things do
		if t.kind == "meteor" and ticks >= t.at then
			self:_impact(t)
		elseif t.kind == "gold" and ticks % 5 == 0 then
			self:_gold(t)
		elseif t.kind == "zombie" and ticks % 5 == 0 and self.mg:owner(t.tile) ~= self.zombies then
			self:_drop(t)
		elseif t.kind == "kraken" and ticks % 2 == 0 then
			self:_hunt(t)
		end
	end
end

function NightExecution.isActive(self: NightExecution): boolean
	return self.active
end

function NightExecution.activeDuringSpawnPhase(_self: NightExecution): boolean
	return false
end

return NightExecution
