--!strict
-- Deals the doctrine cards (Doctrines.luau) to every human and applies what
-- they pick. One runs per match with gameConfig.doctrines. Records are kept
-- by clientID, so a Takeover brings your cards to your new nation.

local Doctrines = require(script.Parent.Parent.Doctrines)
local GameTypes = require(script.Parent.Parent.GameTypes)
local PseudoRandom = require(script.Parent.Parent.PseudoRandom)
local Util = require(script.Parent.Parent.Util)

local DoctrineExecution = {}
DoctrineExecution.__index = DoctrineExecution

export type Record = { random: any, picks: { string }, dealt: number, offer: { string }?, endsAt: number, swaps: number, player: any }

-- `after`: the picks count from this many ticks after it is added, not from the
-- match's start (the tutorial's match gets its cards later).
function DoctrineExecution.new(gameID: string, after: number?): any
	return setmetatable({ active = true, after = after, from = nil :: number?, mg = nil :: any, gameID = gameID, records = {} :: { [string]: Record } }, DoctrineExecution)
end

function DoctrineExecution.init(self: any, mg: any, ticks: number)
	self.mg = mg
	self.from = if self.after then ticks + self.after else nil
	mg.doctrineExec = self
end

-- Three different cards the player doesn't have, by weight; `not_`: cards to
-- leave out as well (the ones being swapped).
function DoctrineExecution._deal(_self: any, r: Record, not_: { string }?): { string }
	local pool = {}
	for _, card in Doctrines.LIST do
		if table.find(r.picks, card.id) == nil and (not_ == nil or table.find(not_, card.id) == nil) then
			table.insert(pool, card)
		end
	end
	local out = {}
	for _ = 1, math.min(3, #pool) do
		local total = 0
		for _, card in pool do
			total += Doctrines.WEIGHT[card.rarity]
		end
		local at = r.random:nextInt(0, total)
		for i, card in pool do
			at -= Doctrines.WEIGHT[card.rarity]
			if at < 0 then
				table.insert(out, card.id)
				table.remove(pool, i)
				break
			end
		end
	end
	return out
end

function DoctrineExecution._take(self: any, r: Record, player: any, id: string)
	r.offer = nil
	table.insert(r.picks, id)
	player.mods = Doctrines.combine(r.picks)
	local card = Doctrines.get(id) :: Doctrines.Card
	if card.goldNow then
		player:addGold(card.goldNow)
	end
	if card.fillArmy then
		local room = self.mg:config():maxTroops(player) - player:troops()
		if room > 0 then
			player:addTroops(math.floor(room))
		end
	end
end

-- The player's choice: card `pick` (1 to 3) of offer number `offer`, or a
-- `swap` of all three. Returns whether it did anything.
function DoctrineExecution.choose(self: any, player: any, offer: number, pick: number?, swap: boolean?): boolean
	local r = self.records[player:clientID() or ""]
	if r == nil or r.offer == nil or r.dealt ~= offer or not player:isAlive() then
		return false
	end
	if swap then
		if r.swaps <= 0 then
			return false
		end
		r.swaps -= 1
		r.offer = self:_deal(r, r.offer)
		return true
	end
	local id = r.offer[pick or 0]
	if id == nil then
		return false
	end
	self:_take(r, player, id)
	return true
end

function DoctrineExecution.tick(self: any, ticks: number)
	local mg = self.mg
	if mg:getWinner() ~= nil then
		-- (cards on the table go; what was picked stays for Keep playing)
		for _, r in self.records do
			r.offer = nil
		end
		self.active = false
		return
	end
	local start = self.from or mg.startTick
	if start == nil then
		return
	end
	local due = 0
	for i, at in Doctrines.AT do
		if ticks - start >= at then
			due = i
		end
	end
	for _, player in mg:players() do
		local id = player:clientID()
		if id == nil or player:type() ~= GameTypes.PlayerType.Human then
			continue
		end
		local r = self.records[id]
		if r == nil then
			r = { random = PseudoRandom.new(Util.simpleHash(self.gameID .. id .. "doctrine")), picks = {}, dealt = 0, offer = nil, endsAt = 0, swaps = Doctrines.SWAPS, player = player }
			self.records[id] = r
		end
		if r.player ~= player then
			r.player = player -- a Takeover, or a Second Spawn
			player.mods = Doctrines.combine(r.picks)
		end
		if r.offer and ticks >= r.endsAt then
			self:_take(r, player, r.offer[1])
		elseif r.offer == nil and r.dealt < due then
			r.dealt += 1
			local cards = self:_deal(r)
			if #cards > 0 then
				r.offer, r.endsAt = cards, ticks + Doctrines.WAIT
			end
		end
	end
end

-- What the player may see of theirs (Replication: never anyone else's).
function DoctrineExecution.viewOf(self: any, player: any): { [string]: any }?
	local r = self.records[player:clientID() or ""]
	if r == nil then
		return nil
	end
	return { n = r.dealt, offer = if r.offer and player:isAlive() then table.clone(r.offer) else nil, endsAt = r.endsAt, swaps = r.swaps, picks = table.clone(r.picks) }
end

-- Whether a living player has cards on the table.
function DoctrineExecution.waiting(self: any): boolean
	if not self.active then
		return false
	end
	for _, r in self.records do
		if r.offer and r.player:isAlive() then
			return true
		end
	end
	return false
end

function DoctrineExecution.isActive(self: any): boolean
	return self.active
end

function DoctrineExecution.activeDuringSpawnPhase(_self: any): boolean
	return false
end

return DoctrineExecution
