--!strict
--!native
-- (Bruno, 2026-12-24.) Steal the Wonders: Conquest's own rule.
--
--   - Each wonder stands on its country's start. Take the tile it stands on
--     and a convoy hauls it to your capital.
--   - The convoy goes over your own land when there is a way, else in a
--     straight line. It carries guards.
--   - Ambush: anyone with land within REACH of a convoy may send raiders at
--     it (a share of their army). More raiders than guards: they take the
--     wonder and haul it home. Fewer: the guards that are left drive on.
--   - Defend: the owner adds guards from their army. Computer nations ambush
--     convoys that cross near them, so there is something to defend against.
--   - Every wonder at home gives troop growth and gold.
--   - Hold `need` at home and a countdown starts: every neighbouring nation
--     attacks you. Keep them until it ends and you win the match (in a team
--     game one player holds them, and their team wins).
-- Tribes and zombies never hold one; a wonder they overrun is up for grabs.

local AttackExecution = require(script.Parent.AttackExecution)
local Extras = require(script.Parent.Parent.Extras)
local GameTypes = require(script.Parent.Parent.GameTypes)
local PseudoRandom = require(script.Parent.Parent.PseudoRandom)

local PlayerType = GameTypes.PlayerType
local UnitType = GameTypes.UnitType

local WondersExecution = {}
WondersExecution.__index = WondersExecution

WondersExecution.SPEED = 0.8 -- tiles a tick
WondersExecution.REACH = 60 -- tiles from your border to a convoy
WondersExecution.SHARE = 0.10 -- of your army, an ambush or a defence
WondersExecution.GUARD_SHARE = 0.04 -- the guards a convoy starts with
WondersExecution.COOLDOWN = 30 -- ticks between one player's orders
WondersExecution.RAID_SPEED = 4 -- the raiders' tiles a tick
WondersExecution.AI_EVERY = 30 -- ticks between a nation's chances to ambush
WondersExecution.AI_CHANCE = 25 -- percent, each time
WondersExecution.SEARCH_LIMIT = 40000 -- tiles looked at for a way home
WondersExecution.RETURN_TICKS = 30 * 10 -- a dropped wonder goes back to its country
WondersExecution.RAID_EVERY = 60 -- ticks between the neighbours' attacks
WondersExecution.RAID_SHARE = 0.25

export type WondersExecution = typeof(setmetatable({} :: { active: boolean, mg: any, board: any, random: any, nextRaid: number, readyAt: { [string]: number } }, WondersExecution))

function WondersExecution.new(): WondersExecution
	return setmetatable({ active = true, mg = nil, board = nil, random = PseudoRandom.new(4242), nextRaid = 0, readyAt = {} }, WondersExecution)
end

-- The nearest land to a cell (the map's nation cells are land already).
local function landNear(mg: any, x: number, y: number): number?
	for r = 0, 12 do
		for dy = -r, r do
			for dx = -r, r do
				if math.max(math.abs(dx), math.abs(dy)) == r and mg:isValidCoord(x + dx, y + dy) then
					local t = mg:ref(x + dx, y + dy)
					if mg:isLand(t) and not mg:isImpassable(t) then
						return t
					end
				end
			end
		end
	end
	return nil
end

function WondersExecution.init(self: WondersExecution, mg: any, _ticks: number)
	self.mg = mg
	local board = Extras.board(mg)
	self.board = board
	;(mg :: any).wondersExec = self -- the orders come through the Runner
	local cells: { [string]: { x: number, y: number } } = {}
	for _, n in (mg :: any).allNationCells or {} do
		cells[n.name] = n
	end
	for _, def in Extras.WONDERS do
		for _, nation in def.nations do
			local cell = cells[nation]
			local tile = if cell then landNear(mg, cell.x, cell.y) else nil
			if tile then
				table.insert(board.wonders, { id = def.id, name = def.name, the = def.the, many = (def :: any).many == true, icon = def.icon, origin = tile, tile = tile, x = mg:x(tile), y = mg:y(tile), holder = nil, holderSmall = 0, path = nil })
				break
			end
		end
	end
	if #board.wonders < Extras.MIN_WONDERS then
		board.wonders = {}
		self.active = false
	end
	board.need = math.min(Extras.WIN_COUNT, math.ceil(#board.wonders * 0.6))
	Extras.touch(board)
end

local function mayHold(owner: any): boolean
	return owner:isPlayer() and owner:type() ~= PlayerType.Bot
end

-- Where a nation keeps its wonders: its capital, else a City, else where the
-- wonder stands now.
function WondersExecution._vault(self: WondersExecution, player: any, here: number): number
	local mg = self.mg
	local spawn = player:spawnTile()
	if spawn and mg:owner(spawn) == player then
		return spawn
	end
	for _, city in player:units(UnitType.City) do
		if mg:owner(city:tile()) == player then
			return city:tile()
		end
	end
	return here
end

-- A way over the player's own land, or nil.
function WondersExecution._ownRoad(self: WondersExecution, player: any, from: number, to: number): { number }?
	local mg = self.mg
	local me = player:smallID()
	local prev: { [number]: number } = { [from] = from }
	local queue, head = { from }, 1
	while head <= #queue and #queue < WondersExecution.SEARCH_LIMIT do
		local t = queue[head]
		head += 1
		if t == to then
			local back = { t }
			while t ~= from do
				t = prev[t]
				table.insert(back, t)
			end
			local path = table.create(#back)
			for i = #back, 1, -1 do
				table.insert(path, back[i])
			end
			return path
		end
		for _, n in mg:neighbors(t) do
			if prev[n] == nil and mg:ownerID(n) == me then
				prev[n] = t
				table.insert(queue, n)
			end
		end
	end
	return nil
end

local function straight(mg: any, from: number, to: number): { number }
	local x0, y0, x1, y1 = mg:x(from), mg:y(from), mg:x(to), mg:y(to)
	local steps = math.max(math.abs(x1 - x0), math.abs(y1 - y0))
	local path = table.create(steps + 1)
	for i = 0, steps do
		local f = if steps == 0 then 0 else i / steps
		table.insert(path, mg:ref(math.round(x0 + (x1 - x0) * f), math.round(y0 + (y1 - y0) * f)))
	end
	return path
end

function WondersExecution._haul(self: WondersExecution, w: any, by: any)
	local mg, board = self.mg, self.board
	local from = if w.holder and mg:hasPlayer(w.holder) then mg:player(w.holder) else nil
	if from ~= by then
		by.wondersTaken = (by.wondersTaken or 0) + 1 -- (Analytics.extras)
	end
	w.holder, w.holderSmall, w.returnAt = by:id(), by:smallID(), nil
	w.guard, w.near = math.floor(by:troops() * WondersExecution.GUARD_SHARE), {}
	local vault = self:_vault(by, w.tile)
	if from and from ~= by then
		Extras.say(board, `YOU STOLE {w.the} FROM {string.upper(from:displayName())}!`, "steal", { by:smallID() })
	elseif by:type() == PlayerType.Human then
		Extras.say(board, `YOU FOUND {w.the}!`, "steal", { by:smallID() })
	end
	if vault == w.tile then
		w.path = nil
	else
		w.path = self:_ownRoad(by, w.tile, vault) or straight(mg, w.tile, vault)
		w.at = 1
	end
	Extras.touch(board)
end

function WondersExecution._place(self: WondersExecution, w: any, tile: number)
	w.tile, w.x, w.y = tile, self.mg:x(tile), self.mg:y(tile)
	w.water = self.mg:isWater(tile)
end

function WondersExecution._move(self: WondersExecution, w: any)
	local mg, board = self.mg, self.board
	local carrier = if mg:hasPlayer(w.holder) then mg:player(w.holder) else nil
	if carrier == nil or not carrier:isAlive() then
		-- The thief is gone: it drops where it is (on land).
		w.holder, w.holderSmall, w.path = nil, 0, nil
		if mg:isWater(w.tile) then
			self:_place(w, w.lastLand or w.tile)
		end
		w.returnAt = mg:ticks() + WondersExecution.RETURN_TICKS
		Extras.touch(board)
		return
	end
	w.at = math.min(#w.path, w.at + WondersExecution.SPEED)
	local tile = w.path[math.floor(w.at)]
	if tile ~= w.tile then
		self:_place(w, tile)
		board.moved += 1
	end
	if not w.water then
		w.lastLand = tile
	end
	if mg:ticks() % 5 == 0 then
		self:_watchers(w, carrier)
	end
	if w.at >= #w.path then
		w.path, w.near = nil, {}
		carrier:addTroops(w.guard) -- the guards go home
		w.guard = 0
		if mg:owner(tile) == carrier then
			Extras.say(board, `YOU BROUGHT {w.the} HOME!`, "home", { carrier:smallID() })
		else
			Extras.touch(board)
		end
	end
end

-- Who could ambush this convoy now; computer nations sometimes do.
function WondersExecution._watchers(self: WondersExecution, w: any, carrier: any)
	local mg = self.mg
	local cx, cy = w.x, w.y
	local r2 = WondersExecution.REACH * WondersExecution.REACH
	local near = {}
	for _, p in mg:players() do
		if p == carrier or p:type() == PlayerType.Bot or p:isFriendly(carrier) then
			continue
		end
		local human = p:type() == PlayerType.Human
		if not human and mg:ticks() % WondersExecution.AI_EVERY ~= 0 then
			continue
		end
		local close = mg:owner(w.tile) == p
		if not close then
			for _, t in p:borderTiles():values() do
				local dx, dy = mg:x(t) - cx, mg:y(t) - cy
				if dx * dx + dy * dy <= r2 then
					close = true
					break
				end
			end
		end
		if close and human then
			table.insert(near, p:smallID())
		elseif close and self.random:nextInt(0, 100) < WondersExecution.AI_CHANCE then
			self:order(p, w.id, false)
		end
	end
	if #near ~= #w.near or table.concat(near, ",") ~= table.concat(w.near, ",") then
		w.near = near
		Extras.touch(self.board)
	end
end

-- An ambush, or a defence (`defend`), by `player` on the convoy of wonder
-- `id`. Returns whether it went.
function WondersExecution.order(self: WondersExecution, player: any, id: string, defend: boolean): boolean
	local mg, board = self.mg, self.board
	local w = nil
	for _, one in board.wonders do
		if one.id == id then
			w = one
		end
	end
	if w == nil or w.path == nil or not player:isAlive() or mg:ticks() < (self.readyAt[player:id()] or 0) then
		return false
	end
	local mine = w.holder == player:id()
	if defend ~= mine then
		return false
	end
	local troops = math.floor(player:troops() * WondersExecution.SHARE)
	if troops < 1 then
		return false
	end
	if defend then
		player:removeTroops(troops)
		w.guard += troops
	else
		if player:type() == PlayerType.Human and table.find(w.near, player:smallID()) == nil then
			return false
		end
		local carrier = if mg:hasPlayer(w.holder) then mg:player(w.holder) else nil
		if carrier and player:isFriendly(carrier) then
			return false
		end
		-- From the player's nearest border tile.
		local from, best = w.tile, math.huge
		for _, t in player:borderTiles():values() do
			local d = mg:euclideanDistSquared(t, w.tile)
			if d < best then
				from, best = t, d
			end
		end
		player:removeTroops(troops)
		self.nextRaid += 1
		table.insert(board.things, { id = 100000 + self.nextRaid, kind = "raid", tile = from, x = mg:x(from), y = mg:y(from), owner = player:smallID(), by = player:id(), troops = troops, wonder = id })
		if carrier and carrier:type() == PlayerType.Human then
			Extras.say(board, `{string.upper(player:displayName())} IS AMBUSHING YOU!`, "danger", { carrier:smallID() })
		end
	end
	self.readyAt[player:id()] = mg:ticks() + WondersExecution.COOLDOWN
	Extras.touch(board)
	return true
end

function WondersExecution._raiders(self: WondersExecution)
	local mg, board = self.mg, self.board
	for i = #board.things, 1, -1 do
		local r = board.things[i]
		if r.kind ~= "raid" then
			continue
		end
		local w = nil
		for _, one in board.wonders do
			if one.id == r.wonder then
				w = one
			end
		end
		local raider = if mg:hasPlayer(r.by) then mg:player(r.by) else nil
		if raider == nil or not raider:isAlive() or w == nil or w.path == nil or w.holder == r.by then
			-- Too late (or already theirs): the raiders go home.
			if raider then
				raider:addTroops(r.troops)
			end
			table.remove(board.things, i)
			Extras.touch(board)
			continue
		end
		local dx, dy = w.x - r.x, w.y - r.y
		local d = math.sqrt(dx * dx + dy * dy)
		if d > WondersExecution.RAID_SPEED + 1 then
			r.x += dx / d * WondersExecution.RAID_SPEED
			r.y += dy / d * WondersExecution.RAID_SPEED
			board.moved += 1
			continue
		end
		table.remove(board.things, i)
		if r.troops > w.guard then
			raider:addTroops(r.troops - w.guard)
			self:_haul(w, raider)
		else
			w.guard -= r.troops
			local carrier = if mg:hasPlayer(w.holder) then mg:player(w.holder) else nil
			if raider:type() == PlayerType.Human or (carrier and carrier:type() == PlayerType.Human) then
				Extras.say(board, "THE GUARDS BEAT YOUR RAIDERS!", "danger", { raider:smallID() })
				if carrier then
					Extras.say(board, `YOUR GUARDS BEAT {string.upper(raider:displayName())}!`, "home", { carrier:smallID() })
				end
			end
		end
		Extras.touch(board)
	end
end

-- Neighbours of the leader attack while the countdown runs.
function WondersExecution._raid(self: WondersExecution, leader: any)
	for _, p in self.mg:players() do
		if p:type() == PlayerType.Nation and p ~= leader and not p:isFriendly(leader) and p:sharesBorderWith(leader) then
			self.mg:addExecution(AttackExecution.new(math.floor(p:troops() * WondersExecution.RAID_SHARE), p, leader:id(), nil))
		end
	end
end

function WondersExecution._score(self: WondersExecution, ticks: number)
	local mg, board = self.mg, self.board
	local count: { [string]: number } = {}
	for _, p in mg:players() do
		p.wonders = nil
	end
	local best: string?, bestN = nil, 0
	for _, w in board.wonders do
		if w.holder and w.path == nil and mg:hasPlayer(w.holder) then
			local p = mg:player(w.holder)
			count[w.holder] = (count[w.holder] or 0) + 1
			p.wonders = count[w.holder]
			p:addGold(Extras.GOLD_PER_SECOND)
			if count[w.holder] > bestN then
				best, bestN = w.holder, count[w.holder]
			end
		end
	end
	local c = board.countdown
	if best and bestN >= board.need then
		if c == nil or c.id ~= best then
			local p = mg:player(best)
			board.countdown = { id = best, holder = p:smallID(), endsAt = ticks + Extras.COUNTDOWN_TICKS }
			local name = string.upper(p:displayName())
			local team = p:team()
			local mine = `YOU HAVE {bestN} WONDERS! KEEP THEM TO WIN!`
			if team == nil then
				Extras.say(board, `{name} HAS {bestN} WONDERS! STOP THEM!`, "danger", nil, p:smallID(), mine)
			else
				-- Their own side is asked to help, not to stop them.
				local ours, others = {}, {}
				for _, q in mg:players() do
					if q:clientID() ~= nil then
						table.insert(if q:team() == team then ours else others, q:smallID())
					end
				end
				Extras.say(board, `{name} HAS {bestN} WONDERS! PROTECT THEM!`, "home", ours, p:smallID(), mine)
				Extras.say(board, `{name} HAS {bestN} WONDERS! STOP THEM!`, "danger", others)
			end
		elseif ticks >= c.endsAt then
			-- As WinCheckExecution: a player, or in a team game the team's name.
			local p = mg:player(best)
			mg:setWinner(p:team() or p)
			self.active = false
			return
		end
		if ticks % WondersExecution.RAID_EVERY < 10 then
			self:_raid(mg:player(best))
		end
	elseif c then
		board.countdown = nil
		Extras.say(board, "THE COUNTDOWN IS BROKEN!", "home")
	end
end

function WondersExecution.tick(self: WondersExecution, ticks: number)
	if self.mg:getWinner() ~= nil then
		self.active = false
		return
	end
	local mg = self.mg
	for _, w in self.board.wonders do
		if w.path then
			self:_move(w)
		elseif ticks % 5 == 0 then
			local owner = mg:owner(w.tile)
			if mayHold(owner) then
				if owner:id() ~= w.holder then
					self:_haul(w, owner)
				end
			elseif w.holder ~= nil then
				w.holder, w.holderSmall = nil, 0
				w.returnAt = ticks + WondersExecution.RETURN_TICKS
				Extras.touch(self.board)
			elseif w.returnAt and ticks >= w.returnAt then
				-- Nobody came for it: back to its own country.
				w.returnAt = nil
				self:_place(w, w.origin)
				Extras.touch(self.board)
			end
		end
	end
	self:_raiders()
	if ticks % 10 == 0 then
		self:_score(ticks)
	end
end

function WondersExecution.isActive(self: WondersExecution): boolean
	return self.active
end

function WondersExecution.activeDuringSpawnPhase(_self: WondersExecution): boolean
	return false
end

return WondersExecution
