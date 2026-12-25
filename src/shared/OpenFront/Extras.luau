--!strict
-- Wonders and nights (Bruno, 2026-12-24): Conquest's own rules, not
-- OpenFront's. Off unless gameConfig has `wonders` / `nights`, which the
-- server sets for every match but the tutorial (Bruno, 2026-12-25).
--
-- This module is the shared board both executions write to: `game.extras`,
-- a plain table the Replicator sends whole whenever `version` moves. Convoys,
-- raiders and krakens that only drove on move `moved` instead: then just their
-- places go out (`moves`), since the whole board is about 3 KB.

local Extras = {}

-- A landmark stands on the start of its country's nation, on every map that
-- has that country.
Extras.WONDERS = {
	{ id = "eiffel", name = "EIFFEL TOWER", the = "THE EIFFEL TOWER", icon = "🗼", nations = { "France" } },
	{ id = "liberty", name = "STATUE OF LIBERTY", the = "THE STATUE OF LIBERTY", icon = "🗽", nations = { "United States", "New York" } },
	{ id = "pyramids", name = "PYRAMIDS", the = "THE PYRAMIDS", many = true, icon = "🐪", nations = { "Egypt", "Kingdom of Egypt" } },
	{ id = "colosseum", name = "COLOSSEUM", the = "THE COLOSSEUM", icon = "🏛️", nations = { "Italy" } },
	{ id = "wall", name = "GREAT WALL", the = "THE GREAT WALL", icon = "🐉", nations = { "China" } },
	{ id = "taj", name = "TAJ MAHAL", the = "THE TAJ MAHAL", icon = "🕌", nations = { "India" } },
	{ id = "bigben", name = "BIG BEN", the = "BIG BEN", icon = "🕰️", nations = { "United Kingdom", "England" } },
	{ id = "castle", name = "ICE CASTLE", the = "THE ICE CASTLE", icon = "🏰", nations = { "Russia", "Russian State" } },
	{ id = "fuji", name = "MOUNT FUJI", the = "MOUNT FUJI", icon = "🗻", nations = { "Japan" } },
	{ id = "stadium", name = "GOLDEN STADIUM", the = "THE GOLDEN STADIUM", icon = "🏟️", nations = { "Brazil" } },
	{ id = "opera", name = "OPERA HOUSE", the = "THE OPERA HOUSE", icon = "🎭", nations = { "Australia" } },
	{ id = "acropolis", name = "ACROPOLIS", the = "THE ACROPOLIS", icon = "🏺", nations = { "Greece" } },
}
-- Fewer than this many on a map: no wonders there.
Extras.MIN_WONDERS = 3
-- Hold this many (or 60% of a smaller set) to start the last countdown.
Extras.WIN_COUNT = 5
Extras.COUNTDOWN_TICKS = 60 * 10
-- Each wonder at home: troop growth, and gold a second.
Extras.TROOP_BONUS = 0.10
Extras.GOLD_PER_SECOND = 200

-- `me`, `mine`: the player (small ID) who reads `mine` instead of `text`.
export type News = { n: number, text: string, tone: string, who: { number }?, me: number?, mine: string? }
export type Board = {
	version: number,
	moved: number,
	need: number,
	wonders: { any },
	things: { any },
	night: any,
	countdown: any,
	news: { News },
	newsCount: number,
}

function Extras.board(game: any): Board
	local b = game.extras
	if b == nil then
		b = { version = 1, moved = 0, need = 0, wonders = {}, things = {}, night = nil, countdown = nil, news = {}, newsCount = 0 }
		game.extras = b
	end
	return b
end

function Extras.touch(board: Board)
	board.version += 1
end

-- A headline (the client shows each `n` once): for everyone, or only on the
-- screens of the players in `who`, by small ID (Bruno, 2026-12-24: every
-- wonder and convoy shouting at everybody was too much). A headline speaks to
-- you as YOU, never by your name (Bruno, 2026-12-25): one for a single player
-- is written that way; for one that others read too, player `me` gets `mine`.
function Extras.say(board: Board, text: string, tone: string?, who: { number }?, me: number?, mine: string?)
	board.newsCount += 1
	table.insert(board.news, { n = board.newsCount, text = text, tone = tone or "info", who = who, me = me, mine = mine })
	if #board.news > 8 then
		table.remove(board.news, 1)
	end
	board.version += 1
end

-- A copy for the wire: numbers and strings only.
function Extras.wire(board: Board): { [string]: any }
	local wonders = table.create(#board.wonders)
	for i, w in board.wonders do
		wonders[i] = { id = w.id, name = w.name, icon = w.icon, x = w.x, y = w.y, holder = w.holderSmall or 0, moving = w.path ~= nil, water = w.water == true, guard = w.guard or 0, near = table.clone(w.near or {}) }
	end
	local things = table.create(#board.things)
	for i, t in board.things do
		things[i] = { id = t.id, kind = t.kind, x = t.x, y = t.y, at = t.at, owner = t.owner, wonder = t.wonder }
	end
	return {
		version = board.version,
		need = board.need,
		wonders = wonders,
		things = things,
		night = if board.night then table.clone(board.night) else nil,
		countdown = if board.countdown then table.clone(board.countdown) else nil,
		news = table.clone(board.news),
	}
end

-- The places of everything that moves by itself: a count, then each convoy
-- (place in the list u8, on water u8, x u16, y u16), then each raider and
-- kraken (id u32, x u16, y u16).
function Extras.moves(board: Board): buffer
	local convoys, movers = {}, {}
	for i, w in board.wonders do
		if w.path ~= nil then
			table.insert(convoys, i)
		end
	end
	for _, t in board.things do
		if t.kind == "raid" or t.kind == "kraken" then
			table.insert(movers, t)
		end
	end
	local out = buffer.create(1 + #convoys * 6 + #movers * 8)
	buffer.writeu8(out, 0, #convoys)
	local at = 1
	for _, i in convoys do
		local w = board.wonders[i]
		buffer.writeu8(out, at, i)
		buffer.writeu8(out, at + 1, if w.water then 1 else 0)
		buffer.writeu16(out, at + 2, w.x)
		buffer.writeu16(out, at + 4, w.y)
		at += 6
	end
	for _, t in movers do
		buffer.writeu32(out, at, t.id)
		buffer.writeu16(out, at + 4, math.max(0, math.round(t.x)))
		buffer.writeu16(out, at + 6, math.max(0, math.round(t.y)))
		at += 8
	end
	return out
end

-- The client's board (Extras.wire's shape) with those places: a new table,
-- with new rows for what moved, because the renderer compares tables.
function Extras.applyMoves(wire: { [string]: any }, moves: buffer): { [string]: any }
	local out = table.clone(wire)
	out.wonders, out.things = table.clone(wire.wonders), table.clone(wire.things)
	local at = 1
	for _ = 1, buffer.readu8(moves, 0) do
		local i = buffer.readu8(moves, at)
		if out.wonders[i] then
			local w = table.clone(out.wonders[i])
			w.water, w.x, w.y = buffer.readu8(moves, at + 1) == 1, buffer.readu16(moves, at + 2), buffer.readu16(moves, at + 4)
			out.wonders[i] = w
		end
		at += 6
	end
	local index: { [number]: number } = {}
	for i, t in out.things do
		index[t.id] = i
	end
	while at < buffer.len(moves) do
		local i = index[buffer.readu32(moves, at)]
		if i then
			local t = table.clone(out.things[i])
			t.x, t.y = buffer.readu16(moves, at + 4), buffer.readu16(moves, at + 6)
			out.things[i] = t
		end
		at += 8
	end
	return out
end

return Extras
