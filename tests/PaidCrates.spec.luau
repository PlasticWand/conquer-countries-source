-- Roblox's paid random items rules (2026-12-24): the odds shown are the odds
-- rolled, and a barred player never gets a random item for money.
return function(t: any)
	local Profile = t.require("Store.Profile")
	local Catalog = t.require("Store.Catalog")
	local Pass = t.require("Store.Pass")

	local function never(): number
		error("a barred player's crate was rolled")
	end

	local function sum(odds: any): (number, number)
		local percent, names = 0, 0
		for _, g in odds.groups do
			t.near(g.each * #g.names, g.percent, 1e-9, g.rarity)
			percent += g.percent
			names += #g.names
		end
		return percent, names
	end

	t.test("the blank flag is never a crate's item", function()
		local Cat = t.require("Store.Catalog")
		t.ok(Cat.get("f_xx") ~= nil, "OpenFront's None flag is still in the list")
		t.eq(Cat.crateable(Cat.get("f_xx")), false)
	end)

	t.test("a new player's odds list every crate item and sum to 100", function()
		local odds = Profile.crateOdds({})
		local percent, names = sum(odds)
		t.near(percent, 100, 1e-9)
		t.eq(names, odds.total)
		local count = 0
		for _, c in Catalog.cosmetics() do
			if Catalog.crateable(c) then
				count += 1
			end
		end
		t.eq(odds.total, count)
	end)

	t.test("the odds match what openCrate really rolls, with a rarity complete", function()
		local owned: { [string]: boolean } = {}
		for _, c in Catalog.cosmetics() do
			if c.rarity == "epic" then
				owned[c.id] = true
			end
		end
		local odds = Profile.crateOdds(owned)
		t.near((sum(odds)), 100, 1e-9)
		-- One first roll inside each rarity's band, weighted by the band, and
		-- a grid of second rolls that divides its pool evenly: exact.
		local got: { [string]: number } = {}
		local p = Profile.new()
		p.owned = owned
		local from = 0
		for _, band in Profile.CRATE_ODDS do
			local first = (from + band.percent / 2) / 100
			from += band.percent
			local size = odds.total
			for _, g in odds.groups do
				if g.rarity == band.rarity then
					size = #g.names
				end
			end
			for b = 0, size - 1 do
				local rolls, i = { first, (b + 0.5) / size }, 0
				local item = Profile.openCrate(p, function()
					i += 1
					return rolls[i]
				end)
				owned[item.id] = nil
				got[item.rarity] = (got[item.rarity] or 0) + band.percent / size
			end
		end
		for _, g in odds.groups do
			t.near(got[g.rarity] or 0, g.percent, 1e-6, g.rarity)
		end
	end)

	t.test("nothing left: no odds", function()
		local owned = {}
		for _, c in Catalog.cosmetics() do
			owned[c.id] = true
		end
		t.eq(Profile.crateOdds(owned).total, 0)
	end)

	t.test("a barred player's paid crates pay the crate's stars, never a roll", function()
		for product, crates in { crate1 = 1, crateFirst = 1, crate3 = 3, crate5 = 5 } do
			local p = Profile.new()
			p.noRandom = true
			local g = Profile.grant(p, product, "r-" .. product, never, 0)
			t.eq(#g.items, 0, product)
			t.eq(p.stars, crates * Profile.CRATE_STARS, product)
			t.eq(g.stars, p.stars, product)
		end
		local gifted = Profile.new()
		gifted.noRandom = true
		t.eq(Profile.receiveGift(gifted, "giftCrate3", never, 0).stars, 3 * Profile.CRATE_STARS)
		local rich = Profile.new()
		rich.noRandom, rich.stars = true, 100000
		local item, reason = Profile.crateWithStars(rich, never)
		t.eq(item, nil)
		t.eq(reason, "restricted")
		t.eq(rich.stars, 100000, "not charged")
	end)

	t.test("the free crate still opens for a barred player: nobody paid for it", function()
		local p = Profile.new()
		p.noRandom, p.matches = true, 1
		local item = Profile.openFreeCrate(p, function()
			return 0.1
		end)
		t.ok(item ~= nil)
	end)

	t.test("the view says so, and the mark is never saved", function()
		local p = Profile.new()
		t.eq(Profile.view(p, true, false).noRandom, nil)
		p.noRandom = true
		t.eq(Profile.view(p, true, false).noRandom, true)
		t.eq(Profile.encode(p).noRandom, nil)
	end)

	t.test("a rewarded ad pays a fixed star pack, not a crate", function()
		local p = Profile.new()
		p.noRandom = true
		local g = Profile.grant(p, Catalog.AD_REWARD, "ad1", never, 0)
		t.eq(#g.items, 0)
		t.eq(p.stars, Catalog.AD_STARS)
	end)
	local _ = Pass
end
