--!strict
-- The comic crate opening's pure timing: the track samples cleanly between
-- frames, the three taps' beats line up with it, and a 3-pack comes out
-- rarest last, going right, left, then the middle.
return function(t)
	local fs, luau = require("@lune/fs"), require("@lune/luau")
	local Harness = luau.load(fs.readFile("tests/harness.luau"))()
	local root = Harness.mount("src/client/Ui/Crate", "CrateUi")
	local CrateTimeline = Harness.require(root.CrateTimeline)
	local CrateTrack = Harness.require(root.CrateTrack)

	local function near(a: number, b: number, eps: number?): boolean
		return math.abs(a - b) <= (eps or 1e-6)
	end

	local PARTS = { "Base", "WallF", "WallB", "WallL", "WallR", "Lid", "BraceF", "BraceR", "Lock", "Glow" }
	t.test("the track covers every part and the camera for every frame", function()
		local n = #CrateTrack.camera
		t.eq(n, CrateTrack.segments.tap3[2], "frames")
		for _, name in PARTS do
			local frames = CrateTrack.parts[name]
			t.ok(frames ~= nil and #frames == n, `{name} frames`)
			for _, f in frames do
				t.ok(#f == 10, `{name} frame size`)
				local q = math.sqrt(f[4] ^ 2 + f[5] ^ 2 + f[6] ^ 2 + f[7] ^ 2)
				t.ok(near(q, 1, 2e-3), `{name} quaternion length {q}`)
			end
			t.ok(CrateTrack.offset[name] ~= nil and CrateTrack.hidden[name] ~= nil, `{name} offset`)
		end
	end)

	t.test("the segments follow on, and each hit falls in its own tap", function()
		local seg, breaks = CrateTrack.segments, CrateTrack.breaks
		local at = CrateTrack.firstFrame
		for _, name in { "drop", "wait0", "tap1", "wait1", "tap2", "wait2", "tap3" } do
			t.eq(seg[name][1], at, `{name} starts where the last ended`)
			at = seg[name][2]
		end
		t.ok(seg.drop[1] < CrateTrack.land and CrateTrack.land < seg.drop[2], "lands in the drop")
		for i = 1, 3 do
			t.ok(seg[`tap{i}`][1] < breaks[i] and breaks[i] < seg[`tap{i}`][2], `hit {i}`)
		end
		t.ok(breaks[3] + CrateTimeline.CARD_AFTER < seg.tap3[2], "the card leaves while the walls still fall")
	end)

	t.test("each tap knocks its own piece off, and a loop's ends meet", function()
		local seg, hidden = CrateTrack.segments, CrateTrack.hidden
		local function gone(name: string, frame: number): boolean
			return CrateTimeline.hidden(hidden[name], frame)
		end
		t.ok(not gone("Lock", seg.wait0[2]) and gone("Lock", seg.tap2[1]), "the lock in tap 1")
		t.ok(not gone("BraceF", seg.wait1[2]) and gone("BraceF", seg.tap3[1]), "the cross boards in tap 2")
		t.ok(not gone("Glow", seg.wait2[2]) and gone("Glow", CrateTrack.breaks[3]), "the light goes with the bang")
		t.ok(gone("Lid", seg.tap3[2]) and not gone("WallF", seg.tap3[2]) and not gone("Base", seg.tap3[2]), "the lid flies away, the walls stay")
		for _, wait in { seg.wait0, seg.wait1, seg.wait2 } do
			local a = CrateTimeline.sample(CrateTrack.parts.Base, 1, wait[1])
			local b = CrateTimeline.sample(CrateTrack.parts.Base, 1, wait[2])
			for j = 1, 10 do
				t.ok(near(a[j], b[j], 0.03), `loop at {wait[1]}, value {j}: {a[j]} and {b[j]}`)
			end
		end
	end)

	t.test("the walls end flat on the ground, outside the floor", function()
		local last = CrateTrack.segments.tap3[2]
		for _, name in { "WallF", "WallB", "WallL", "WallR" } do
			local s = CrateTimeline.sample(CrateTrack.parts[name], 1, last)
			-- Its own up now points level.
			local upY = 1 - 2 * (s[4] ^ 2 + s[6] ^ 2)
			t.ok(math.abs(upY) < 0.05, `{name} lies down ({upY})`)
			t.ok(math.sqrt(s[1] ^ 2 + s[3] ^ 2) > 0.8, `{name} is thrown clear`)
		end
	end)

	t.test("the card flies in: small to full size, its back in turns, face up at the end", function()
		local a0, s0, l0 = CrateTimeline.fly(0)
		local a1, s1, l1, w1 = CrateTimeline.fly(1)
		t.ok(a0 == 0 and s0 < 0.2 and near(l0, 0), "starts small in the crate")
		t.ok(a1 == 1 and near(s1, 1.16) and near(l1, 0, 1e-9) and near(w1, 1), "ends in place, a little big, face on")
		local backs, was = 0, false
		for k = 0, 1, 0.005 do
			local _, _, _, w = CrateTimeline.fly(k)
			if w < 0 and not was then
				backs += 1
			end
			was = w < 0
		end
		t.ok(backs >= 2, `shows its back {backs} times`)
	end)

	t.test("sampling hits the frames exactly and stays unit between them", function()
		local frames = CrateTrack.parts.Lid
		local first = CrateTrack.firstFrame
		for _, f in { 1, 40, 70, 160 } do
			local s = CrateTimeline.sample(frames, first, f)
			for j = 1, 3 do
				t.ok(near(s[j], frames[f][j], 1e-9), `frame {f} position`)
			end
		end
		for f = 150, 175, 0.37 do
			local s = CrateTimeline.sample(frames, first, f)
			t.ok(near(math.sqrt(s[4] ^ 2 + s[5] ^ 2 + s[6] ^ 2 + s[7] ^ 2), 1, 1e-9), `unit at {f}`)
		end
		local past = CrateTimeline.sample(frames, first, 500)
		t.ok(near(past[2], frames[#frames][2], 1e-9), "holds the end")
	end)

	t.test("waits loop, the rest hold their end", function()
		local wait = CrateTrack.segments.wait1
		local length = (wait[2] - wait[1]) / CrateTimeline.FPS
		t.ok(near(CrateTimeline.at(wait, length + 0.1, true), wait[1] + 0.1 * CrateTimeline.FPS, 1e-6), "wraps")
		t.ok(near(CrateTimeline.at(CrateTrack.segments.tap3, 999), CrateTrack.segments.tap3[2]), "holds")
	end)

	t.test("a 3-pack: rarest last, right, left, then the middle", function()
		local order = CrateTimeline.order({ "legendary", "common", "rare" })
		t.ok(order[1] == 2 and order[2] == 3 and order[3] == 1, "common, rare, legendary")
		local ties = CrateTimeline.order({ "rare", "rare", "common" })
		t.ok(ties[1] == 3 and ties[2] == 1 and ties[3] == 2, "ties as rolled")
		t.ok(CrateTimeline.slot(1, 3) == 1 and CrateTimeline.slot(2, 3) == -1 and CrateTimeline.slot(3, 3) == 0, "slots")
		t.ok(CrateTimeline.slot(1, 1) == 0, "a single card stays in the middle")
		t.ok(CrateTimeline.best({ "common", "epic", "rare" }) == "epic", "best of three")
	end)

	t.test("rarity looks", function()
		local LOOK = CrateTimeline.LOOK
		t.ok(LOOK.legendary.legendary and not LOOK.epic.legendary, "only Legendary turns gold")
		t.ok(LOOK.common.pieces < LOOK.rare.pieces and LOOK.rare.pieces < LOOK.epic.pieces and LOOK.epic.pieces < LOOK.legendary.pieces, "a bigger bang for a better item")
	end)

	t.test("field of view: Blender's frame always fits", function()
		local hfov, ra = CrateTrack.horizontalFov, CrateTrack.renderAspect
		local blenderV = CrateTimeline.verticalFov(hfov, ra, ra)
		t.ok(near(CrateTimeline.verticalFov(hfov, 2.3, ra), blenderV, 1e-9), "a wider screen keeps the height")
		t.ok(CrateTimeline.verticalFov(hfov, 1.2, ra) > blenderV, "a narrower one opens up to keep the width")
		t.ok(CrateTimeline.verticalFov(hfov, 0.3, ra) == 70, "capped")
	end)
end
