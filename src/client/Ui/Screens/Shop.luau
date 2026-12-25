--!strict
-- The Shop as a comic page (Bruno, 2026-12-24; the mock-ups "Shop: featured"
-- to "Shop: flags"): five shelves down the left side, big painted pictures,
-- few words, and ONE price on every tile (YOURS!; a star price once you can
-- afford it; else Robux, with a bar for how far your stars have got).
--   FEATURED  the starter pack (or today's deal) big at the left, four offers
--   WEAPONS   the Arsenal; a tap opens its card with both ways to pay
--   CRATES    five crates big, the other ways to a crate, and the odds
--   FLAGS     the limited event's flags and today's
--   BOOSTS    stars faster, and help in a match
-- Laid out in the mock-ups' units (Ui/Comic), once for phones and PCs; two
-- rows fit a page and the rest scrolls. Nothing is granted here: the server
-- decides (Store) and pushes the view, which redraws the page.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Store.Catalog)
local FlagShop = require(Shared.Store.FlagShop)
local Profile = require(Shared.Store.Profile)

local Art = require(script.Parent.Parent.Art)
local Comic = require(script.Parent.Parent.Comic)
local Dossier = require(script.Parent.Parent.Dossier)
local Kit = require(script.Parent.Parent.Kit)
local UiAssets = require(script.Parent.Parent.UiAssets)
local Shops = require(script.Parent.Shops)
local GiftPicker = require(script.Parent.GiftPicker)
local OddsSheet = require(script.Parent.OddsSheet)
local LivePrices = require(script.Parent.Parent.LivePrices)

local at, px = Comic.at, Comic.px
local CENTRE = Vector2.new(0.5, 0.5)

local Shop = {}

Shop.TABS = { "featured", "weapons", "crates", "flags", "boosts" }

-- The Arsenal's shelves, cheapest first (Bruno's tiers, 2026-11-23).
Shop.SHELVES = {
	{ title = "STRIKE", line = "bombs and air power", ids = { "w_scatter", "w_mega", "w_airstrike", "w_railgun" } },
	{ title = "ARMY", line = "more troops, new fronts", ids = { "w_fieldworks", "w_reinforce", "w_paratroopers" } },
	{ title = "DEFENCE", line = "hold the line, slow them down", ids = { "w_coastal", "w_sabotage", "w_artillery", "w_rapidreload" } },
}
-- A card's one line, verb first, in the player's terms.
Shop.DOES = {
	w_reinforce = "Call in +20% of your troop limit every 30 s",
	w_mega = "The biggest blast in the game",
	w_scatter = "An Atom Bomb that drops 4 to 6 extra warheads",
	w_artillery = "Batteries shell every enemy within 45 tiles",
	w_airstrike = "Airfields bomb a 15-tile circle 156 tiles away",
	w_railgun = "Hit anywhere; knocks a building down a level",
	w_fieldworks = "Dig in at a front: defends like a post for 60 s",
	w_coastal = "Shore guns sink enemy boats within 40 tiles",
	w_sabotage = "Switch off an enemy SAM, silo, gun or port",
	w_paratroopers = "Fly troops 120 tiles to strike behind the front",
	w_rapidreload = "Every reload of yours takes half as long",
	b_double = "Every match pays double stars, forever",
	w_general = "A crate a day, +50% stars and the month's skin",
}
-- The first weapon we point a new player to (while they don't own it).
Shop.START_HERE = "w_reinforce"
-- About what a match pays (a 9-minute Medium match, now and then a win),
-- for "about N matches".
Shop.STARS_PER_MATCH = 800

export type Ctx = Shops.Ctx & {
	tab: string?,
	adReady: boolean?,
	openStarter: () -> (),
	openGeneral: () -> (),
	openLocker: () -> (),
	shelf: ((tab: string) -> ())?,
}

local GAP = 12
local PRICE_H = 40
local TOP = 18 -- above the first row, for the tags on its corners
local SHELF_TONE: { [string]: string } = { STRIKE = "tom", ARMY = "leaf", DEFENCE = "sky" }
local RARITY_TONE = Comic.RARITY

-- "about 12 matches" for what a player is short of (at least 1).
function Shop.matchesFor(short: number): number
	return math.max(1, math.round(short / Shop.STARS_PER_MATCH))
end

type Price = { kind: string, amount: number?, was: number?, ok: boolean?, text: string?, pic: string? }
type Spec = {
	name: string,
	tone: string, -- the card's colour
	draw: (props: { [string]: any }) -> any, -- the picture, from its box
	note: string?,
	tag: string?,
	tagTone: string?,
	bar: number?, -- how far your stars have got
	price: Price?,
	onBuy: (() -> ())?,
	onOpen: (() -> ())?, -- a tap on the tile itself (nil: it buys)
	gift: string?, -- a gift product: a small GIFT button on the picture
	big: boolean?,
}

local function pic(name: string): (props: { [string]: any }) -> any
	return function(props)
		return Comic.pic(name, props)
	end
end
local function weaponPic(id: string): (props: { [string]: any }) -> any
	return function(props)
		return Art.card(id, props)
	end
end

function Shop.open(host: Instance, ctx: Ctx): Kit.Modal
	local view = ctx.view
	local memo: { [string]: any } = ctx.memo or {}
	memo.scroll = memo.scroll or {}
	local mine: { [string]: boolean } = {}
	for _, id in view.owned or {} do
		mine[id] = true
	end
	local player = Players.LocalPlayer
	local deal = Catalog.todaysDeal(if player then player.UserId else 0, os.time(), mine, view.dealDay)
	local starter = view.starter == "ready" or view.starter == "active"
	local barred = view.noRandom == true -- Roblox bars them from paid random items
	local sheetK = if Dossier.phone() then 1 else 1.3 -- the older sheets' scale

	local first = ctx.tab or memo.tab or "featured"
	if table.find(Shop.TABS, first) == nil then
		first = "featured"
	end
	-- (Featured with nothing to feature opens on Weapons.)
	if first == "featured" and not starter and deal == nil then
		first = "weapons"
	end

	local show: (string) -> ()
	local list = {}
	for _, id in Shop.TABS do
		table.insert(list, { id = id, label = id })
	end
	local w, paintTabs = Comic.window(host, "SHOP", "crate_open", { list = list, on = first, pick = function(id: string)
		show(id)
	end }, nil, memo.opened == true)
	memo.opened = true
	local W, H = w.width, w.height
	Comic.counter("star", Kit.commas(view.stars or 0), { LayoutOrder = 1, Parent = w.counters })

	-- Timers repaint once a second while open.
	local tickers: { () -> () } = {}
	local acc = 0
	local conn = RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 1 then
			acc = 0
			for _, f in tickers do
				f()
			end
		end
	end)
	w.root.Destroying:Connect(function()
		conn:Disconnect()
	end)

	-- One press at a time: a request to the server takes a moment.
	local busy = false
	local function once(f: () -> ()): () -> ()
		return function()
			if busy then
				return
			end
			busy = true
			f()
			busy = false
		end
	end

	-- Pieces ----------------------------------------------------------------------------------

	-- The one price, on a leaning plate `pw` x `ph` centred at (cx, cy).
	local function priceTag(parent: GuiObject, cx: number, cy: number, pw: number, ph: number, price: Price, onBuy: (() -> ())?)
		if price.kind == "owned" then
			-- (nothing to press: words, not a button)
			Comic.title({ Name = "Owned", Text = price.text or "YOURS!", TextColor3 = Color3.new(1, 1, 1), AnchorPoint = CENTRE, Position = at(cx, cy), ZIndex = 6, Parent = parent }, ph * 0.6, 3)
			return
		end
		-- (the card's opposite; grey while you can't afford it)
		local tone = if price.kind == "stars" and not price.ok then "off" else "pop"
		local b = Comic.plate(tone, ph, { Name = "Price", AnchorPoint = CENTRE, Position = at(cx, cy), Size = at(pw, ph), ZIndex = 6, Parent = parent }, if onBuy then once(onBuy) else nil)
		if onBuy == nil then
			b.root.Interactable = false
		end
		local row = Kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = b.body })
		Kit.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, px(5)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = row })
		local words = price.text or Kit.commas(price.amount or 0)
		-- (a long price on a narrow tile gets smaller letters)
		local size = math.min(ph * 0.58, (pw - 44) / (0.5 * math.max(3, #words + (if price.was then 3 else 0))))
		local ink = Comic.TONE[b.tone()].ink
		if price.was then
			local old = Comic.title({ Text = tostring(price.was), TextColor3 = ink, TextTransparency = 0.35, LayoutOrder = 1, Parent = row }, size * 0.7)
			Kit.new("Frame", { BackgroundColor3 = Comic.RED, BorderSizePixel = 0, AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.new(1.15, 0, 0, px(3)), Rotation = -8, Parent = old })
		end
		if price.kind == "robux" then
			Kit.new("ImageLabel", { BackgroundTransparency = 1, Image = UiAssets.robux, ImageColor3 = ink, Size = at(size * 0.9, size * 0.9), LayoutOrder = 2, Parent = row })
		elseif price.kind == "stars" then
			Comic.pic("star", { Size = at(size * 1.2, size * 1.2), LayoutOrder = 2, Parent = row })
		elseif price.pic then
			Comic.pic(price.pic, { Size = at(size * 1.2, size * 1.2), LayoutOrder = 2, Parent = row })
		end
		Comic.title({ Text = words, TextColor3 = ink, LayoutOrder = 3, Parent = row }, size)
	end

	-- A tile: the picture as big as it can be, the name, a line, the price.
	local function tile(parent: Instance, x: number, y: number, tw: number, th: number, spec: Spec): GuiObject
		local ink = Comic.TONE[spec.tone].ink
		local cell = Comic.card("TextButton", spec.tone, { Name = spec.name, AnchorPoint = CENTRE, Position = at(x + tw / 2, y + th / 2), Size = at(tw, th), Parent = parent }, 5)
		local big = spec.big == true
		local foot = if spec.price then (if big then 62 else PRICE_H + 10) else 8
		local nameH = if big then 38 else 26
		local noteH = if spec.note then (if big then 24 else 18) else 0
		local picH = th - foot - nameH - noteH - 14 - (if spec.bar then 10 else 0)
		spec.draw({ Name = "Pic", AnchorPoint = Vector2.new(0.5, 0), Position = at(tw / 2, 8), Size = at(math.min(tw - 20, picH * 1.5), picH), ScaleType = Enum.ScaleType.Fit, ZIndex = 4, Parent = cell })
		local name = Comic.title({ Name = "Name", Text = string.upper(spec.name), TextColor3 = ink, AutomaticSize = Enum.AutomaticSize.None, AnchorPoint = Vector2.new(0.5, 0), Position = at(tw / 2, 10 + picH), Size = at(tw - 16, nameH), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5, Parent = cell }, if big then 34 else 21)
		Kit.new("UITextSizeConstraint", { MaxTextSize = name.TextSize, MinTextSize = 9, Parent = name })
		name.TextScaled = true
		if spec.note then
			local note = Comic.small({ Name = "Note", Text = spec.note, TextColor3 = ink, AutomaticSize = Enum.AutomaticSize.None, AnchorPoint = Vector2.new(0.5, 0), Position = at(tw / 2, 10 + picH + nameH), Size = at(tw - 16, noteH), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 5, Parent = cell }, if big then 17 else 13)
			Kit.new("UITextSizeConstraint", { MaxTextSize = note.TextSize, MinTextSize = 8, Parent = note })
			note.TextScaled = true
		end
		if spec.bar then
			local _, set = Comic.bar({ Position = at(12, th - foot - 11), Size = at(tw - 24, 11), ZIndex = 5, Parent = cell }, Comic.YELLOW)
			set(math.max(0.03, spec.bar))
		end
		if spec.price then
			priceTag(cell, tw / 2, th - foot / 2 - 1, if big then math.min(tw - 40, 260) else math.min(tw - 20, 190), if big then 50 else PRICE_H, spec.price, spec.onBuy)
		end
		if spec.tag then
			Comic.sticker(spec.tag, spec.tagTone or "tom", { Position = UDim2.new(1, -px(38), 0, px(4)), Parent = cell })
		end
		if spec.gift then
			local key = spec.gift
			Comic.button("GIFT", "white", 14, 30, { Name = "Gift", Position = at(8, 8), Size = at(78, 30), ZIndex = 7, Parent = cell }, function()
				GiftPicker.open(w.window, key, ctx.request, ctx.prompt, sheetK)
			end, "gift")
		end
		local tap = (spec.onOpen or spec.onBuy) :: (() -> ())?
		if tap ~= nil then
			local press: () -> () = tap
			Dossier.clicky(cell, 1.03)
			cell.Activated:Connect(once(function()
				Dossier.click()
				press()
			end))
		end
		return cell
	end

	local function page(name: string): ScrollingFrame
		-- (wider than the body, so a tile's edge, tag and shadow aren't cut)
		return Kit.scroll({ Name = name, Position = at(-8, -TOP), Size = at(W + 22, H + TOP + 12), ScrollBarThickness = px(7), ScrollBarImageColor3 = Comic.INK, AutomaticCanvasSize = Enum.AutomaticSize.None, Parent = w.body })
	end
	local function finish(s: ScrollingFrame, bottom: number)
		-- (no scrolling for what already fits)
		s.CanvasSize = UDim2.fromOffset(0, if bottom <= H + 1 then 0 else px(bottom + TOP + 18))
	end
	-- Tiles in a grid from (x0, y0) of the page, `cols` across; returns its foot.
	local rowH = (H - GAP) / 2
	local function grid(s: Instance, x0: number, y0: number, gw: number, cols: number, th: number, specs: { Spec }): number
		local tw = (gw - (cols - 1) * GAP) / cols
		for i, spec in specs do
			tile(s, 8 + x0 + ((i - 1) % cols) * (tw + GAP), TOP + y0 + ((i - 1) // cols) * (th + GAP), tw, th, spec)
		end
		return y0 + math.ceil(#specs / cols) * (th + GAP) - GAP
	end

	-- Weapons --------------------------------------------------------------------------------

	local function has(wpn: Catalog.Weapon): boolean
		return mine[wpn.id] == true or (wpn.pass ~= nil and view.doubleStars == true) or (wpn.subscription == true and view.general == true)
	end

	local function robuxPrice(wpn: Catalog.Weapon): (Price?, (() -> ())?)
		if wpn.subscription then
			return { kind = "robux", amount = LivePrices.of("general") }, ctx.openGeneral
		end
		local key = wpn.product or wpn.pass
		local regular = if key then Catalog.product(key) else nil
		local dealKey = if wpn == deal then Catalog.dealProduct(wpn) else nil
		local product = (if dealKey then Catalog.product(dealKey) else nil) or regular
		if product == nil then
			return nil, nil
		end
		return { kind = "robux", amount = LivePrices.of(product.key), was = if dealKey and regular then LivePrices.of(regular.key) else nil }, function()
			ctx.prompt(product.key)
		end
	end
	local function unlock(wpn: Catalog.Weapon, done: (() -> ())?): () -> ()
		return function()
			local r = ctx.request({ op = "unlock", id = wpn.id })
			if r and r.ok then
				if done then
					done()
				end
				ctx.reveal(wpn.id)
			end
		end
	end

	-- A weapon's own card: what it does, and both ways to pay.
	local function openSheet(wpn: Catalog.Weapon)
		local layer = Kit.new("TextButton", { Name = "Sheet", Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.fromHex("#0A3F86"), BackgroundTransparency = 0.35, BorderSizePixel = 0, AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, px(220), 1, px(80)), ZIndex = 20, Parent = w.window })
		local function close()
			layer:Destroy()
		end
		layer.Activated:Connect(close)
		local pw, ph = math.min(760, W + 100), 330
		local panel = Comic.card("TextButton", "paper", { Name = "Panel", AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), Size = at(pw, ph), ZIndex = 2, Parent = layer }, 7)
		local stage = Comic.card("Frame", "sky", { Position = at(18, 18), Size = at(270, ph - 36), ZIndex = 4, Parent = panel }, 0)
		Art.card(wpn.id, { AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.9, 0.9), ScaleType = Enum.ScaleType.Fit, ZIndex = 4, Parent = stage })
		local x, tw = 308, pw - 308 - 22
		Comic.title({ Text = string.upper(wpn.name), Position = at(x, 16), ZIndex = 4, Parent = panel }, 38)
		Comic.small({ Text = Shop.DOES[wpn.id] or wpn.desc, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.None, TextYAlignment = Enum.TextYAlignment.Top, Position = at(x, 62), Size = at(tw - 40, 50), ZIndex = 4, Parent = panel }, 18)
		for i, bullet in wpn.bullets do
			Comic.small({ Text = "• " .. bullet, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.None, Position = at(x, 116 + (i - 1) * 28), Size = at(tw, 26), ZIndex = 4, Parent = panel }, 16)
		end
		local payY = ph - 60
		if has(wpn) then
			priceTag(panel, x + tw / 2, payY, tw, 56, { kind = "owned", text = if wpn.subscription then "ON!" else "YOURS!" })
		else
			local price, buy = robuxPrice(wpn)
			local half = (tw - 14) / 2
			if wpn.stars then
				local stars = view.stars or 0
				local ok = stars >= wpn.stars
				priceTag(panel, x + half / 2, payY, half, 56, { kind = "stars", amount = wpn.stars, ok = ok }, if ok then unlock(wpn, close) else nil)
				Comic.small({ Text = if ok then "You can afford it!" else `About {Shop.matchesFor(wpn.stars - stars)} more matches`, AnchorPoint = CENTRE, Position = at(x + half / 2, payY - 42), ZIndex = 4, Parent = panel }, 14)
			end
			if price then
				local rw = if wpn.stars then half else tw
				priceTag(panel, x + tw - rw / 2, payY, rw, 56, price, buy)
				Comic.small({ Text = "Yours for good", AnchorPoint = CENTRE, Position = at(x + tw - rw / 2, payY - 42), ZIndex = 4, Parent = panel }, 14)
			end
		end
		Comic.close({ AnchorPoint = CENTRE, Position = at(pw - 12, 12), ZIndex = 8, Parent = panel }, close)
	end

	local function weaponSpec(wpn: Catalog.Weapon, tone: string): Spec
		local stars = view.stars or 0
		local price: Price?, buy: (() -> ())? = nil, nil
		if has(wpn) then
			price = { kind = "owned", text = if wpn.subscription then "ON!" else nil }
		elseif wpn.stars and stars >= wpn.stars then
			price, buy = { kind = "stars", amount = wpn.stars, ok = true }, unlock(wpn)
		else
			price, buy = robuxPrice(wpn)
		end
		return {
			name = wpn.name,
			tone = tone,
			draw = weaponPic(wpn.id),
			tag = if wpn == deal then `-{math.round(Catalog.DEAL.off * 100)}% TODAY` elseif wpn.id == Shop.START_HERE and not has(wpn) then "START HERE" else nil,
			tagTone = if wpn == deal then (if tone == "tom" then "sun" else "tom") else "sun",
			bar = if not has(wpn) and wpn.stars and stars < wpn.stars then stars / wpn.stars else nil,
			price = price,
			onBuy = buy,
			onOpen = if wpn.subscription then ctx.openGeneral else function()
				openSheet(wpn)
			end,
		}
	end

	local function weaponsPage(): ScrollingFrame
		local s = page("Weapons")
		local specs = {}
		for _, shelf in Shop.SHELVES do
			for _, id in shelf.ids do
				local wpn = Catalog.weapon(id)
				if wpn then
					-- (where to start comes first)
					table.insert(specs, if id == Shop.START_HERE then 1 else #specs + 1, weaponSpec(wpn, SHELF_TONE[shelf.title] or "sky"))
				end
			end
		end
		finish(s, grid(s, 0, 0, W, if W > 960 then 4 else 3, rowH, specs))
		return s
	end

	-- Crates ---------------------------------------------------------------------------------

	local function save(key: string, n: number): number
		return math.round((1 - LivePrices.of(key) / n / LivePrices.of("crate1")) * 100)
	end

	local function oddsCard(s: Instance, x: number, y: number, tw: number, th: number)
		local card = Comic.card("Frame", "paper", { Name = "Odds", Position = at(x, y), Size = at(tw, th), Parent = s }, 5)
		local groups = Profile.crateOdds(mine).groups -- (this player's real odds)
		local step = (th - 20) / math.max(4, #groups)
		for i, o in groups do
			local yy = 10 + (i - 0.5) * step
			Kit.new("Frame", { BackgroundColor3 = Comic.TONE[RARITY_TONE[o.rarity]].base, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = at(14, yy), Size = at(14, 14), ZIndex = 4, Parent = card })
			Comic.small({ Text = Catalog.RARITY_NAME[o.rarity], AnchorPoint = Vector2.new(0, 0.5), Position = at(34, yy), ZIndex = 4, Parent = card }, 15)
			Comic.small({ Text = `{math.floor(o.percent * 100 + 0.5) / 100}%`, AnchorPoint = Vector2.new(1, 0.5), Position = at(tw - 14, yy), ZIndex = 4, Parent = card }, 15)
		end
	end

	local function cratesPage(): ScrollingFrame
		local s = page("Crates")
		local heroW = W * 0.44
		if barred then
			tile(s, 8, TOP, heroW, H, { name = "Pick your flag", note = "Crates aren't sold where you play", tone = "sky", big = true, draw = pic("flag"), price = { kind = "go", text = "SEE FLAGS" }, onBuy = function()
				show("flags")
			end })
		else
			tile(s, 8, TOP, heroW, H - 52, { name = "5 crates", note = `Save {save("crate5", 5)}%`, tone = "tom", big = true, draw = pic("crate_open"), tag = "BEST VALUE", tagTone = "sun", price = { kind = "robux", amount = LivePrices.of("crate5") }, onBuy = function()
				ctx.prompt("crate5")
			end, gift = "giftCrate5" })
		end
		if not barred then
			-- (their odds in plain sight, before any price)
			Comic.button(OddsSheet.BUTTON, "sky", 20, 42, { Name = "SeeAllOddsTop", Position = at(8, TOP + H - 42), Size = at(heroW, 42), Parent = s }, function()
				OddsSheet.open(w.window, view.owned, sheetK)
			end)
		end
		local specs: { Spec } = {}
		if view.freeCrate then
			table.insert(specs, { name = "Free crate", note = "One on us", tone = "leaf", draw = pic("gift"), tag = "FREE!", price = { kind = "free", text = "OPEN" }, onBuy = function()
				local r = ctx.request({ op = "freeCrate" })
				if r and r.ok and r.item then
					ctx.crate(r.item)
				end
			end })
		end
		if not barred then
			table.insert(specs, { name = "3 crates", note = `Save {save("crate3", 3)}%`, tone = "sky", draw = pic("crate_closed"), price = { kind = "robux", amount = LivePrices.of("crate3") }, onBuy = function()
				ctx.prompt("crate3")
			end, gift = "giftCrate3" })
			local stars = view.stars or 0
			local ok = stars >= Profile.CRATE_STARS
			table.insert(specs, { name = "1 crate", note = if ok then nil else `About {Shop.matchesFor(Profile.CRATE_STARS - stars)} more matches`, tone = "plum", draw = pic("crate_closed"), price = { kind = "stars", amount = Profile.CRATE_STARS, ok = ok }, onBuy = if ok then function()
				local r = ctx.request({ op = "crate" })
				if r and r.ok and r.item then
					ctx.crate(r.item)
				end
			end else nil })
			if view.crateKey == "crateFirst" then
				table.insert(specs, { name = "Your first", note = "Once only", tone = "tang", draw = pic("crate_closed"), price = { kind = "robux", amount = LivePrices.of("crateFirst"), was = LivePrices.of("crate1") }, onBuy = function()
					ctx.prompt("crateFirst")
				end })
			end
		end
		if ctx.adReady then
			table.insert(specs, { name = `{Kit.commas(Catalog.AD_STARS)} stars`, note = "For one ad", tone = "leaf", draw = pic("star"), tag = "FREE!", price = { kind = "free", text = "WATCH AD" }, onBuy = function()
				ctx.request({ op = "adReward" })
			end })
		end
		-- The odds take the next place in the grid.
		local x0, gw = heroW + GAP, W - heroW - GAP
		local tw = (gw - GAP) / 2
		local n = #specs
		local foot = grid(s, x0, 0, gw, 2, rowH, specs)
		oddsCard(s, 8 + x0 + (n % 2) * (tw + GAP), TOP + (n // 2) * (rowH + GAP), tw, rowH)
		foot = math.max(foot, (n // 2) * (rowH + GAP) + rowH)
		-- What crates hold lives in the Locker.
		Comic.button("MY LOCKER", "sky", 20, 42, { Name = "Locker", Position = at(8 + x0, TOP + foot + GAP), Size = at(gw, 42), Parent = s }, ctx.openLocker)
		finish(s, foot + GAP + 42)
		return s
	end

	-- Flags ----------------------------------------------------------------------------------

	local function flagsPage(): ScrollingFrame
		local s = page("Flags")
		local offers = FlagShop.offers(os.time())
		local cols = if W > 960 then 5 else 4
		local y = 0
		local function heading(title: string, endsAt: number, prefix: string)
			Comic.title({ Text = title, Position = at(10, TOP + y), Parent = s }, 28)
			local clock = Comic.small({ Text = "", AnchorPoint = Vector2.new(1, 0), Position = at(8 + W - 4, TOP + y + 6), Parent = s }, 16)
			local function paint()
				local left = endsAt - os.time()
				clock.Text = `{prefix} {if left > 86400 then Kit.days(left) else Kit.clock(math.max(0, left))}`
			end
			paint()
			table.insert(tickers, paint)
			y += 36
		end
		local function flagRows(ids: { string })
			local specs: { Spec } = {}
			for _, id in ids do
				local item = Catalog.get(id)
				if item then
					local product = Catalog.product(Catalog.flagProduct(item.rarity)) :: Catalog.Product
					local owned = mine[id] == true
					table.insert(specs, {
						name = item.name,
						note = Catalog.RARITY_NAME[item.rarity],
						tone = RARITY_TONE[item.rarity] or "sky",
						draw = function(props)
							return Art.flag(id, props)
						end,
						price = if owned then { kind = "owned" } else { kind = "robux", amount = LivePrices.of(product.key) },
						onBuy = if owned then nil else function()
							local r = ctx.request({ op = "chooseFlag", id = id })
							if r and r.ok then
								ctx.prompt(product.key)
							end
						end,
					})
				end
			end
			y = grid(s, 0, y, W, cols, rowH - 18, specs) + GAP + 6
		end
		if offers.event then
			heading(string.upper(offers.event.name), offers.event.endsAt, "Gone in")
			flagRows(offers.event.flags)
		end
		heading("TODAY'S FLAGS", offers.nextDailyAt, "New ones in")
		flagRows(offers.daily)
		Comic.small({ Text = "Flags from OpenFront (CC BY-SA 4.0) and our own", Position = at(10, TOP - 4 + y), Parent = s }, 11)
		finish(s, y + 10)
		return s
	end

	-- Featured -------------------------------------------------------------------------------

	local function featuredPage(): ScrollingFrame
		local s = page("Featured")
		local heroW = W * 0.48
		if starter then
			local hero = tile(s, 8, TOP, heroW, H, { name = "Starter pack", note = "", tone = "tom", big = true, draw = pic("crate_open"), tag = "ONCE ONLY", tagTone = "sun", price = { kind = "robux", amount = LivePrices.of(Catalog.STARTER.product), was = LivePrices.starterRegular() }, onBuy = ctx.openStarter })
			local note = hero:FindFirstChild("Note") :: TextLabel
			local drawnAt = os.clock()
			local function paint()
				note.Text = "Two big bombs and double stars, for good" .. (if view.starter == "active" then `. Ends in {Kit.clock(math.max(0, (view.starterLeft or 0) - (os.clock() - drawnAt)))}` else "")
			end
			paint()
			table.insert(tickers, paint)
		elseif deal then
			local spec = weaponSpec(deal, "tom")
			spec.big, spec.note, spec.bar = true, Shop.DOES[deal.id] or deal.desc, nil
			tile(s, 8, TOP, heroW, H, spec)
		end
		local specs: { Spec } = {}
		if deal and starter then
			table.insert(specs, weaponSpec(deal, "sky"))
		end
		if Catalog.SUBSCRIPTION.id ~= "" and view.general ~= true then
			table.insert(specs, { name = "General", note = if barred then "More stars every day" else "A crate a day", tone = "plum", draw = pic("general"), price = { kind = "robux", amount = LivePrices.of("general") }, onBuy = ctx.openGeneral })
		end
		if not barred then
			table.insert(specs, { name = "Crates", note = "Skins and flags", tone = "leaf", draw = pic("crate_closed"), price = { kind = "go", text = "LOOK" }, onBuy = function()
				show("crates")
			end })
		end
		local event = FlagShop.offers(os.time()).event
		if event and event.flags[1] then
			local id = event.flags[1]
			table.insert(specs, { name = `{event.name}`, note = `Gone in {Kit.days(event.endsAt - os.time())}`, tone = "tang", tag = "LIMITED", draw = function(props)
				return Art.flag(id, props)
			end, price = { kind = "go", text = "LOOK" }, onBuy = function()
				show("flags")
			end })
		end
		table.insert(specs, { name = "Star boost", note = "Double stars for an hour", tone = "tang", draw = pic("star"), price = { kind = "robux", amount = LivePrices.of("starBoost") }, onBuy = function()
			ctx.prompt("starBoost")
		end })
		while #specs > 4 do
			table.remove(specs)
		end
		-- An odd one out takes the whole row, so no corner is empty.
		local tall = grid(s, heroW + GAP, 0, W - heroW - GAP, 2, rowH, if #specs % 2 == 1 then table.move(specs, 1, #specs - 1, 1, {}) else specs)
		if #specs % 2 == 1 then
			grid(s, heroW + GAP, #specs // 2 * (rowH + GAP), W - heroW - GAP, 1, rowH, { specs[#specs] })
			tall = math.ceil(#specs / 2) * (rowH + GAP) - GAP
		end
		finish(s, math.max(H, tall))
		return s
	end

	-- Boosts ---------------------------------------------------------------------------------

	local function boostsPage(): ScrollingFrame
		local s = page("Boosts")
		local specs: { Spec } = {}
		for _, id in { "b_double", "w_general" } do
			local wpn = Catalog.weapon(id)
			if wpn and (not wpn.subscription or Catalog.SUBSCRIPTION.id ~= "") then
				local spec = weaponSpec(wpn, if id == "b_double" then "tang" else "plum")
				spec.note = if id == "b_double" then "Every match, for good" elseif barred then "+50% stars" else "A crate a day, +50% stars"
				table.insert(specs, spec)
			end
		end
		local left = view.starBoostLeft or 0
		table.insert(specs, { name = "Star boost", note = if left > 0 then `{math.ceil(left / 60)} min left` else "Double stars for an hour", tone = "sky", draw = pic("star"), price = { kind = "robux", amount = LivePrices.of("starBoost") }, onBuy = function()
			ctx.prompt("starBoost")
		end })
		-- Kept until you use one, in any match; also offered there when they help.
		local have = view.boosts or {}
		for _, b in { { "warChest", "War chest", "Gold right now", "warchest", "tom" }, { "rearm", "Instant rearm", "All your launchers reload", "rapidreload", "leaf" }, { "secondSpawn", "Revive", "Knocked out early? Come back", "respawn", "sky" } } do
			local key, n = b[1], have[b[1]] or 0
			table.insert(specs, { name = b[2], note = b[3], tone = b[5], draw = pic(b[4]), tag = if n > 0 then `YOU HAVE {n}` else nil, tagTone = "sun", price = { kind = "robux", amount = LivePrices.of(key) }, onBuy = function()
				ctx.prompt(key)
			end })
		end
		finish(s, grid(s, 0, 0, W, 3, rowH, specs))
		return s
	end

	-- The shelves ----------------------------------------------------------------------------

	local builders: { [string]: () -> ScrollingFrame } = { featured = featuredPage, weapons = weaponsPage, crates = cratesPage, flags = flagsPage, boosts = boostsPage }
	local pages: { [string]: ScrollingFrame } = {}
	local current: string? = nil
	show = function(tab: string)
		if current == tab then
			return
		end
		if current then
			memo.scroll[current] = pages[current].CanvasPosition.Y
			pages[current].Visible = false
		end
		current = tab
		memo.tab = tab
		local s = pages[tab] or builders[tab]()
		pages[tab] = s
		s.Visible = true
		s.CanvasPosition = Vector2.new(0, memo.scroll[tab] or 0)
		paintTabs(tab)
		if ctx.shelf then
			ctx.shelf(tab)
		end
	end
	memo.switchTo = show

	-- Something waiting on a shelf: a sticker on its tab.
	local tags: { [string]: string } = {}
	if deal then
		tags.weapons = "DEAL"
	end
	if view.freeCrate or ctx.adReady then
		tags.crates = "FREE!"
	end
	if FlagShop.offers(os.time()).event then
		tags.flags = "LIMITED"
	end
	for tab, text in tags do
		local b = w.window:FindFirstChild("Tab_" .. tab)
		if b then
			Comic.sticker(text, "tang", { Position = UDim2.new(1, -px(16), 0, px(2)), Parent = b })
		end
	end
	show(first)
	return (w :: any) :: Kit.Modal
end

return Shop
