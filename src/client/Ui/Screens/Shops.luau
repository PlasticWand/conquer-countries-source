--!strict
-- The Locker, the "you got it" page and the in-match unlock card as comic
-- pages (Bruno, 2026-12-24; the mock-ups "Locker" and "Crate opening"). What
-- you buy is in Screens/Shop.
--   LOCKER  what you wear: skins, flags and extras, yours first; a tap wears
--           it, another takes it off. At the left how much you have, and the
--           way to more crates (or the free one).
-- Nothing is granted here: the server decides (Store) and pushes the view.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Store.Catalog)

local Art = require(script.Parent.Parent.Art)
local Comic = require(script.Parent.Parent.Comic)
local Dossier = require(script.Parent.Parent.Dossier)
local Kit = require(script.Parent.Parent.Kit)
local LivePrices = require(script.Parent.Parent.LivePrices)
local UiAssets = require(script.Parent.Parent.UiAssets)

local at, px = Comic.at, Comic.px
local CENTRE = Vector2.new(0.5, 0.5)
local WHITE = Color3.new(1, 1, 1)
-- Flag names too long to read on a card (their full name is on the big one).
local SHORT: { [string]: string } = {
	f_io = "British Indian Ocean", f_cf = "Central African Rep.", f_cd = "DR Congo", f_fm = "Micronesia", f_tf = "French Southern Lands",
	f_hm = "Heard & McDonald", f_mp = "N. Mariana Islands", f_pm = "St Pierre & Miquelon", f_vc = "St Vincent", f_gs = "South Georgia",
	f_tc = "Turks & Caicos", f_us = "United States", f_vg = "British Virgin Is.",
}

local Shops = {}

export type Ctx = {
	view: any, -- Store/Profile.View
	request: (req: { [string]: any }) -> { [string]: any }?,
	prompt: (productKey: string) -> (),
	reveal: (itemId: string) -> (),
	-- A crate bought with stars gave this item: play the crate opening.
	crate: (itemId: string) -> (),
	-- Kept by the controller while the shop is open, across redraws: the
	-- Locker's tab and scroll, whether its crate has dropped in.
	memo: { [string]: any }?,
	-- Opens the Shop on a shelf (the Locker's GET CRATES, 2026-11-23).
	openShop: ((tab: string) -> ())?,
}

-- The EXTRAS tab: Campaign Pass cosmetics.
local EXTRA: { [string]: string } = { title = "Title under your name", name = "Gold name", conquest = "Conquest flash", blast = "Nuke blast" }

local function owned(view: any): { [string]: boolean }
	local out: { [string]: boolean } = {}
	for _, id in view.owned or {} do
		out[id] = true
	end
	return out
end

-- A cosmetic's picture, whole.
local function picture(item: any, props: { [string]: any }): any
	if EXTRA[item.kind] then
		return Comic.pic(if item.kind == "title" then "crown" elseif item.kind == "blast" then "atom" elseif item.kind == "conquest" then "flag" else "star", props)
	end
	local pic = Art.cosmetic(item, props)
	pic.ScaleType = Enum.ScaleType.Fit
	return pic
end
Shops.picture = picture

local function shrink(label: TextLabel, min: number): TextLabel
	Kit.new("UITextSizeConstraint", { MaxTextSize = label.TextSize, MinTextSize = min, Parent = label })
	label.TextScaled = true
	return label
end

-- The Locker ---------------------------------------------------------------------------------

function Shops.locker(host: Instance, ctx: Ctx): Kit.Modal
	local view = ctx.view
	local memo: { [string]: any } = ctx.memo or {}
	memo.scroll = memo.scroll or {}
	local mine = owned(view)
	local barred = view.noRandom == true -- Roblox bars them from paid random items
	local TABS = { { id = "flag", label = "Flags" }, { id = "skin", label = "Skins" }, { id = "extra", label = "Extras" } }
	local first: string = memo.tab or "flag"
	if first ~= "flag" and first ~= "skin" then
		first = if EXTRA[first] or first == "extra" then "extra" else "flag"
	end
	local show: (string) -> ()
	local w = Comic.window(host, "LOCKER", "crate_closed", { list = TABS, on = first, pick = function(id: string)
		show(id)
	end }, nil, memo.opened == true)
	memo.opened = true
	local W, H = w.width, w.height
	Comic.counter("star", Kit.commas(view.stars or 0), { LayoutOrder = 1, Parent = w.counters })

	-- How much of it is yours, and the way to more.
	local have, total = 0, 0
	for _, c in Catalog.cosmetics() do
		if Catalog.crateable(c) then
			total += 1
			if mine[c.id] then
				have += 1
			end
		end
	end
	local sideW = math.min(210, W * 0.25)
	local side = Comic.card("Frame", "sky", { Name = "Mine", Size = at(sideW, H), Parent = w.body }, 5)
	local buttonH = 50
	Comic.pic(if view.freeCrate then "gift" else "crate_closed", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, px(12)), Size = at(sideW - 24, H - buttonH - 100), ZIndex = 4, Parent = side })
	Comic.title({ Text = `{have} OF {total}`, TextColor3 = WHITE, AnchorPoint = CENTRE, Position = at(sideW / 2, H - buttonH - 64), ZIndex = 4, Parent = side }, 27)
	local _, setBar = Comic.bar({ Position = at(16, H - buttonH - 42), Size = at(sideW - 32, 17), ZIndex = 4, Parent = side }, Comic.YELLOW)
	setBar(have / math.max(1, total))
	local busy = false
	Comic.button(if view.freeCrate then "OPEN FREE!" elseif barred then "GET FLAGS" else "GET CRATES", if view.freeCrate then "leaf" else "pop", 22, buttonH, { Name = "GetCrates", Position = at(12, H - buttonH - 12), Size = at(sideW - 24, buttonH), ZIndex = 5, Parent = side }, function()
		if view.freeCrate then
			if busy then
				return
			end
			busy = true
			local r = ctx.request({ op = "freeCrate" })
			busy = false
			if r and r.ok and r.item then
				ctx.crate(r.item)
			end
		elseif ctx.openShop then
			ctx.openShop(if barred then "flags" else "crates")
		end
	end)

	-- What there is to wear.
	local x, gridW = sideW + 16, W - sideW - 16
	local cols = math.max(3, math.floor(gridW / 138))
	local gap = 10
	local cellW = (gridW - (cols - 1) * gap) / cols
	local cellH = math.max(132, (H - gap) / math.max(2, math.floor(H / 150)) - gap / 2)
	local equipped = view.equipped or {}
	local function wear(kind: string, id: string?)
		if busy then
			return
		end
		busy = true
		ctx.request({ op = "equip", kind = kind, id = id })
		busy = false
	end

	local grids: { [string]: ScrollingFrame } = {}
	local function build(tab: string): ScrollingFrame
		local g = Kit.scroll({ Name = "Grid", Position = at(x - 6, -6), Size = at(gridW + 20, H + 14), ScrollBarThickness = px(7), ScrollBarImageColor3 = Comic.INK, Parent = w.body })
		Kit.new("UIPadding", { PaddingTop = UDim.new(0, px(6)), PaddingLeft = UDim.new(0, px(6)), PaddingBottom = UDim.new(0, px(14)), Parent = g })
		Kit.new("UIGridLayout", { CellSize = at(cellW, cellH), CellPadding = at(gap, gap + 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = g })
		local list = {}
		for _, item in Catalog.cosmetics() do
			-- (A General skin shows from its month on: they're lined up a year ahead.)
			local early = item.set == "general" and not mine[item.id] and not Catalog.generalReleased(item.id, os.time())
			local fits = if tab == "extra" then EXTRA[item.kind] ~= nil else item.kind == tab
			if fits and not early and (Catalog.crateable(item) or mine[item.id] or item.set ~= "country") then
				table.insert(list, item)
			end
		end
		-- What you wear, then yours, then by rarity and name.
		local rank = { legendary = 1, epic = 2, rare = 3, common = 4 }
		memo.lead = memo.lead or {}
		if memo.lead[tab] == nil then
			memo.lead[tab] = equipped[tab] or ""
		end
		local function place(item: any): number
			-- (what you wore when it opened leads: moving it at every change made
			-- the grid jump under your finger)
			return if memo.lead[tab] == item.id then 0 elseif mine[item.id] then 1 else 2
		end
		table.sort(list, function(a, b)
			local pa, pb = place(a), place(b)
			if pa ~= pb then
				return pa < pb
			elseif rank[a.rarity] ~= rank[b.rarity] then
				return rank[a.rarity] < rank[b.rarity]
			end
			return a.name < b.name
		end)
		for i, item in list do
			local has, worn = mine[item.id] == true, equipped[item.kind] == item.id
			local tone = if has then Comic.RARITY[item.rarity] or "sky" else "off"
			local ink = Comic.TONE[tone].ink
			local cell = Kit.new("Frame", { Name = item.id, BackgroundTransparency = 1, LayoutOrder = i, Parent = g })
			local card = Comic.card("TextButton", tone, { Name = "Card", AnchorPoint = CENTRE, Position = UDim2.new(0.5, -px(2), 0.5, -px(2)), Size = UDim2.new(1, -px(5), 1, -px(5)), Parent = cell }, 4)
			picture(item, { Name = "Pic", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, px(9)), Size = UDim2.new(1, -px(20), 1, -px(72)), ImageTransparency = if has then 0 else 0.35, ZIndex = 4, Parent = card })
			shrink(Comic.title({ Text = string.upper(SHORT[item.id] or item.name), TextColor3 = ink, AutomaticSize = Enum.AutomaticSize.None, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -px(33)), Size = UDim2.new(1, -px(22), 0, px(27)), ZIndex = 4, Parent = card }, 18), 10)
			local status = if worn then "WEARING!" elseif has then "WEAR" elseif item.set == "campaign" then "From the pass" elseif item.set == "country" or item.kind == "skin" then "From crates" else "From the shop"
			if worn then
				Comic.title({ Text = status, TextColor3 = Comic.YELLOW, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -px(9)), ZIndex = 4, Parent = card }, 19, 3)
			elseif has then
				-- (looks like a button; the whole card is the press)
				local pop = Comic.TONE[Comic.OPPOSITE[tone]]
				local b = Kit.new("Frame", { Name = "Wear", BackgroundColor3 = pop.base, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -px(9)), Size = UDim2.new(1, -px(26), 0, px(22)), ZIndex = 4, Parent = card })
				Kit.new("UIStroke", { Color = Comic.INK, Thickness = math.max(2, px(2.5)), LineJoinMode = Enum.LineJoinMode.Miter, Parent = b })
				Comic.title({ Text = status, TextColor3 = pop.ink, AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), Parent = b }, 17)
			else
				Comic.small({ Text = status, TextColor3 = ink, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -px(9)), ZIndex = 4, Parent = card }, 13)
			end
			if has then
				Dossier.clicky(card, 1.04)
				card.Activated:Connect(function()
					Dossier.click()
					wear(item.kind, if worn then nil else item.id)
				end)
			end
		end
		-- A redraw (say, after a change) keeps the page where it was.
		local saved = memo.scroll[tab]
		if saved then
			g.CanvasPosition = saved
			g:GetPropertyChangedSignal("AbsoluteCanvasSize"):Once(function()
				g.CanvasPosition = saved
			end)
		end
		g:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
			memo.scroll[tab] = g.CanvasPosition
		end)
		return g
	end
	show = function(tab: string)
		for _, g in grids do
			g.Visible = false
		end
		memo.tab = tab
		grids[tab] = grids[tab] or build(tab)
		grids[tab].Visible = true
	end
	show(first)
	return (w :: any) :: Kit.Modal
end

-- You got it ---------------------------------------------------------------------------------

-- `wear`: puts it on (nil: nothing to wear, or a weapon).
function Shops.reveal(host: Instance, itemId: string, wear: (() -> ())?): Kit.Modal
	local item = Catalog.get(itemId)
	local wpn = Catalog.weapon(itemId)
	local w = Comic.window(host, "YOU GOT IT!", "gift", nil)
	local W, H = w.width, w.height
	local footH = 66
	local picH = H - footH - 104
	local stage = Kit.new("Frame", { Name = "Stage", BackgroundTransparency = 1, AnchorPoint = CENTRE, Position = at(W / 2, 60 + picH / 2), Size = at(picH * 1.5, picH), Parent = w.body })
	local burst = Comic.pic("burst", { AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), Size = at(picH * 1.35, picH * 1.35), ImageColor3 = Comic.TONE[if item then Comic.RARITY[item.rarity] or "sky" else "tom"].base, Parent = stage })
	local props = { Name = "Item", AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.72, 0.72), ZIndex = 2, Parent = stage }
	if item then
		picture(item, props)
	elseif wpn then
		Art.card(itemId, props)
	end
	Comic.title({ Text = if item then `{string.upper(Catalog.RARITY_NAME[item.rarity])}!` else "NEW WEAPON!", TextColor3 = Comic.YELLOW, AnchorPoint = CENTRE, Position = at(W / 2, 28), Rotation = -2, ZIndex = 3, Parent = w.body }, 56, 6)
	Comic.title({ Text = string.upper(if item then item.name elseif wpn then wpn.name else itemId), TextColor3 = WHITE, AnchorPoint = CENTRE, Position = at(W / 2, H - footH - 26), ZIndex = 3, Parent = w.body }, 36, 5)
	local canWear = item ~= nil and wear ~= nil
	local bw = 230
	if canWear then
		Comic.button("WEAR IT", "leaf", 32, footH, { Name = "Wear", Position = at(W / 2 - bw - 8, H - footH), Size = at(bw, footH), Parent = w.body }, function()
			local put = wear :: () -> ()
			put()
			w.close()
		end)
	end
	Comic.button("NICE!", "tom", 32, footH, { Name = "Nice", Position = at(if canWear then W / 2 + 8 else W / 2 - bw / 2, H - footH), Size = at(bw, footH), Parent = w.body }, w.close)
	-- It lands with a pop, and the burst turns behind it.
	local pop = Kit.new("UIScale", { Scale = 0.3, Parent = stage })
	TweenService:Create(pop, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(burst, TweenInfo.new(14, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1), { Rotation = 360 }):Play()
	return (w :: any) :: Kit.Modal
end

-- The unlock card in a match -----------------------------------------------------------------

-- One Arsenal weapon, opened by a locked one in the match's ARSENAL fly-out:
-- its picture and line, the stars it takes and how far you are, or Robux
-- (today's price when it is the deal). Over the match, not a whole page.
function Shops.unlock(host: Instance, ctx: Ctx, weaponId: string): Kit.Modal?
	local wpn = Catalog.weapon(weaponId)
	if wpn == nil then
		return nil
	end
	local view = ctx.view
	local mine = owned(view)
	local root = Kit.new("Frame", { Name = "Modal", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = host }) :: Frame
	local function close()
		root:Destroy()
	end
	local dim = Kit.new("TextButton", { Name = "Scrim", Text = "", AutoButtonColor = false, BackgroundColor3 = Comic.INK, BackgroundTransparency = 0.5, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = root })
	dim.Activated:Connect(close)
	local W, H = 380, 430
	local card = Comic.card("TextButton", "paper", { Name = "Window", AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), Size = at(W, H), Parent = root }, 7)
	Art.card(wpn.id, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, px(14)), Size = at(W - 60, 190), ScaleType = Enum.ScaleType.Fit, ZIndex = 4, Parent = card })
	Comic.title({ Text = string.upper(wpn.name), AnchorPoint = CENTRE, Position = at(W / 2, 226), ZIndex = 4, Parent = card }, 34)
	Comic.small({ Text = wpn.desc, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.None, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, Position = at(20, 248), Size = at(W - 40, 44), ZIndex = 4, Parent = card }, 16)
	Comic.close({ AnchorPoint = CENTRE, Position = at(W - 10, 10), ZIndex = 8, Parent = card }, close)
	if mine[wpn.id] then
		Comic.button("YOURS!", "leaf", 30, 58, { Position = at(20, H - 78), Size = at(W - 40, 58), ZIndex = 5, Parent = card }, close)
		return ({ root = root, window = card, close = close } :: any) :: Kit.Modal
	end
	if wpn.stars then
		local stars = view.stars or 0
		if stars >= wpn.stars then
			local busy = false
			Comic.button(`UNLOCK: {Kit.commas(wpn.stars)}`, "sun", 26, 52, { Name = "Stars", Position = at(20, 296), Size = at(W - 40, 52), ZIndex = 5, Parent = card }, function()
				if busy then
					return
				end
				busy = true
				local r = ctx.request({ op = "unlock", id = wpn.id })
				busy = false
				if r and r.ok then
					close()
					ctx.reveal(wpn.id)
				end
			end, "star")
		else
			local _, set = Comic.bar({ Position = at(20, 322), Size = at(W - 40, 20), ZIndex = 5, Parent = card }, Comic.YELLOW)
			set(stars / wpn.stars)
			Comic.small({ Text = `{Kit.commas(stars)} of {Kit.commas(wpn.stars)} stars`, AnchorPoint = CENTRE, Position = at(W / 2, 308), ZIndex = 5, Parent = card }, 15)
		end
	end
	local player = Players.LocalPlayer
	local deal = Catalog.todaysDeal(if player then player.UserId else 0, os.time(), mine, view.dealDay)
	local dealKey = if deal == wpn then Catalog.dealProduct(wpn) else nil
	local key = dealKey or wpn.product or wpn.pass
	if key and Catalog.product(key) then
		local b = Comic.plate("tom", 60, { Name = "Robux", Position = at(20, H - 78), Size = at(W - 40, 60), ZIndex = 5, Parent = card }, function()
			ctx.prompt(key)
		end)
		local row = Kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = b.body })
		Kit.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, px(8)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = row })
		Comic.title({ Text = "GET IT NOW", TextColor3 = WHITE, LayoutOrder = 1, Parent = row }, 27)
		Kit.new("ImageLabel", { BackgroundTransparency = 1, Image = UiAssets.robux, Size = at(28, 28), LayoutOrder = 2, Parent = row })
		Comic.title({ Text = tostring(LivePrices.of(key)), TextColor3 = WHITE, LayoutOrder = 3, Parent = row }, 31)
		if dealKey then
			Comic.sticker(`-{math.round(Catalog.DEAL.off * 100)}% TODAY`, "sun", { Position = UDim2.new(1, -px(56), 0, px(2)), Parent = b.body })
		end
	end
	return ({ root = root, window = card, close = close } :: any) :: Kit.Modal
end

return Shops
