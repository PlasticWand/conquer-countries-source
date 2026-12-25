--!strict
-- The crate opening's timing and look, pure (tests/CrateTimeline.spec.luau):
-- sampling the Blender track between frames, the beats of the three taps, the
-- Legendary transform's order, the 3-pack's order and places, rarity colours
-- and the camera's field of view. CrateOpening turns these into instances.

local CrateTimeline = {}

CrateTimeline.FPS = 30

-- The beats (track frames in CrateTrack: land, breaks, segments). A hit's sound
-- starts a frame before its piece flies, as its first knock is the punch.
CrateTimeline.HIT_LEAD = 1
-- Everything holds still for a moment on a hit, as a comic's panel does:
-- the landing, taps 1 and 2, and the bang.
CrateTimeline.HOLD = { land = 0.05, tap = 0.06, bang = 0.1 }
-- The first card leaves the bang this many frames after it, spins to the
-- middle in FLY seconds, back and face in turn, and slams down face up.
CrateTimeline.CARD_AFTER = 7
CrateTimeline.FLY = 0.62
CrateTimeline.TURNS = 2.5

-- A Legendary turns the crate gold while it waits for the first tap: this
-- long after it settles the shine starts, and the new paint is on after SWAP
-- (the loudest moment of its sound).
CrateTimeline.GOLD_DELAY = 0.45
CrateTimeline.GOLD_SWAP = 0.36

-- Rarity: the page's colour once the crate gives it away (tap 2), the light
-- in the crate, how many splinters and stars the bang throws, its sound, and
-- whether the crate turns gold.
export type Look = { page: string, light: string, pieces: number, stars: number, sound: string, legendary: boolean }
local LOOK: { [string]: Look } = {
	common = { page = "#4FB8FF", light = "#FFF3C4", pieces = 16, stars = 0, sound = "menu.gotCommon", legendary = false },
	rare = { page = "#2F6BFF", light = "#9BE4FF", pieces = 20, stars = 6, sound = "menu.gotRare", legendary = false },
	epic = { page = "#9A35F0", light = "#F0B8FF", pieces = 24, stars = 12, sound = "menu.gotEpic", legendary = false },
	legendary = { page = "#FF9A12", light = "#FFF27A", pieces = 28, stars = 22, sound = "menu.gotLegendary", legendary = true },
}
CrateTimeline.LOOK = LOOK

-- The flying card `k` (0 to 1) of the way: how far along it is, its size, its
-- lift over the straight line (0 to 1) and how wide it looks as it turns: 1
-- is face on, 0 edge on, below 0 its back.
function CrateTimeline.fly(k: number): (number, number, number, number)
	k = math.clamp(k, 0, 1)
	local out = 1 - (1 - k) ^ 3
	local size = 0.14 + 1.02 * out
	return out, size, math.sin(math.pi * k), math.cos((1 - out) * CrateTimeline.TURNS * 2 * math.pi)
end

local RANK = { common = 1, rare = 2, epic = 3, legendary = 4 }

-- The best rarity among the items (the crate glows for its best card).
function CrateTimeline.best(rarities: { string }): string
	local best = "common"
	for _, r in rarities do
		if (RANK[r] or 0) > RANK[best] then
			best = r
		end
	end
	return best
end

-- The order the cards come out: rarest last (Bruno), ties as rolled.
function CrateTimeline.order(rarities: { string }): { number }
	local order = {}
	for i in rarities do
		order[i] = i
	end
	table.sort(order, function(a, b)
		local ra, rb = RANK[rarities[a]] or 0, RANK[rarities[b]] or 0
		if ra ~= rb then
			return ra < rb
		end
		return a < b
	end)
	return order
end

-- Where the k-th card out ends in the row, as a step from the middle: in a
-- 3-pack the first goes right, the second left, the last stays in the middle.
local PACK_SLOTS = { 1, -1, 0 }
function CrateTimeline.slot(k: number, n: number): number
	if n <= 1 then
		return 0
	end
	if n == 3 then
		return PACK_SLOTS[k]
	end
	return k - (n + 1) / 2
end

-- A part's pose at a fractional frame: position and scale lerp, the rotation
-- is a normalised lerp along the shorter arc. Frames are
-- { x, y, z, qx, qy, qz, qw, sx, sy, sz }; outside the track it holds the end.
function CrateTimeline.sample(frames: { { number } }, first: number, frame: number): { number }
	local n = #frames
	local f = math.clamp(frame - first + 1, 1, n)
	local i = math.floor(f)
	local a, b = frames[i], frames[math.min(i + 1, n)]
	local k = f - i
	local out = table.create(10, 0)
	for j = 1, 3 do
		out[j] = a[j] + (b[j] - a[j]) * k
	end
	local s = if a[4] * b[4] + a[5] * b[5] + a[6] * b[6] + a[7] * b[7] < 0 then -1 else 1
	local len = 0
	for j = 4, 7 do
		out[j] = a[j] + (s * b[j] - a[j]) * k
		len += out[j] * out[j]
	end
	len = math.sqrt(len)
	for j = 4, 7 do
		out[j] /= len
	end
	for j = 8, 10 do
		out[j] = a[j] + (b[j] - a[j]) * k
	end
	return out
end

-- Camera frames are { x, y, z, targetX, targetY, targetZ }, lerped.
function CrateTimeline.camera(frames: { { number } }, first: number, frame: number): { number }
	local n = #frames
	local f = math.clamp(frame - first + 1, 1, n)
	local i = math.floor(f)
	local a, b = frames[i], frames[math.min(i + 1, n)]
	local k = f - i
	local out = table.create(6, 0)
	for j = 1, 6 do
		out[j] = a[j] + (b[j] - a[j]) * k
	end
	return out
end

function CrateTimeline.hidden(ranges: { { number } }, frame: number): boolean
	for _, r in ranges do
		if frame >= r[1] and frame <= r[2] + 0.999 then
			return true
		end
	end
	return false
end

-- The frame `t` seconds into a segment { first, last }; a looped one wraps.
function CrateTimeline.at(segment: { number }, t: number, loop: boolean?): number
	local length = (segment[2] - segment[1]) / CrateTimeline.FPS
	local into = if loop then t % length else math.min(t, length)
	return segment[1] + into * CrateTimeline.FPS
end

-- The viewport's vertical field of view: Blender's frame (horizontal field
-- of view at `renderAspect`) always fits, so a wider screen shows more desk at
-- the sides and a narrower one more above and below. Capped so a tall window
-- doesn't fish-eye.
function CrateTimeline.verticalFov(horizontalFov: number, aspect: number, renderAspect: number): number
	local tanH = math.tan(math.rad(horizontalFov) / 2)
	local keepHeight = math.deg(2 * math.atan(tanH / renderAspect))
	local keepWidth = math.deg(2 * math.atan(tanH / math.max(aspect, 0.1)))
	return math.min(math.max(keepHeight, keepWidth), 70)
end

return CrateTimeline
