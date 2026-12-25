--!strict
-- The Campaign Pass as a comic page (Store/Pass; the mock-up "Campaign
-- Pass", Bruno 2026-12-24): your tier and XP along the top, the thirty tiers
-- as two lanes to swipe (FREE above, PREMIUM under it), a reward's picture on
-- each card and CLAIM on what is waiting; and at the foot the missions and
-- the premium track's price. Nothing is granted here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Store.Catalog)
local Pass = require(Shared.Store.Pass)
local Profile = require(Shared.Store.Profile)

local Comic = require(script.Parent.Parent.Comic)
local Dossier = require(script.Parent.Parent.Dossier)
local Kit = require(script.Parent.Parent.Kit)
local LivePrices = require(script.Parent.Parent.LivePrices)
local OddsSheet = require(script.Parent.OddsSheet)
local GiftPicker = require(script.Parent.GiftPicker)
local Shops = require(script.Parent.Shops)
local UiAssets = require(script.Parent.Parent.UiAssets)

local at, px = Comic.at, Comic.px
local CENTRE = Vector2.new(0.5, 0.5)

local CampaignPass = {}

export type Ctx = {
	view: any,
	request: (req: { [string]: any }) -> { [string]: any }?,
	prompt: (productKey: string) -> (),
	-- What a claim gave: crate items play the crate opening, an item its reveal.
	got: (items: { string }, fromCrate: boolean) -> (),
	memo: { [string]: any }?,
}

-- A reward's card by what it is.
local TONE: { [string]: string } = { common = "sky", rare = "sky", epic = "plum", legendary = "tom", crate = "leaf", stars = "tang" }

-- A season's short name ("IRON ROAD").
function CampaignPass.title(season: number): string
	return (string.gsub(Pass.name(season), "^OPERATION ", ""))
end

local RANK = { common = 1, rare = 2, epic = 3, legendary = 4 }

local function toneOf(r: Pass.Reward): (string, Catalog.Cosmetic?)
	local best: Catalog.Cosmetic? = nil
	local items: { string } = r.items or {}
	for _, id in items do
		local c = Catalog.get(id)
		if c and (best == nil or RANK[c.rarity] > RANK[(best :: Catalog.Cosmetic).rarity]) then
			best = c
		end
	end
	if best then
		return best.rarity, best
	end
	return if (r.crates or 0) > 0 then "crate" else "stars", nil
end

-- `barred`: a paid crate this player gets as stars (Profile.paidCrate).
local function caption(r: Pass.Reward, best: Catalog.Cosmetic?, barred: boolean?): string
	if best then
		if best.kind == "title" then
			return if r.stars then "TITLE + STARS" else "TITLE"
		end
		local extra = #(r.items or {}) - 1
		return string.upper(best.name) .. (if extra > 0 then ` +{extra}` else "")
	elseif (r.crates or 0) > 0 then
		if barred then
			return Kit.commas((r.crates or 0) * Profile.CRATE_STARS + (r.stars or 0))
		end
		return if r.crates == 1 then "1 CRATE" else `{r.crates} CRATES`
	end
	return Kit.commas(r.stars or 0)
end

function CampaignPass.open(host: Instance, ctx: Ctx): Kit.Modal
	local view = ctx.view
	local pass = view.pass
	local memo: { [string]: any } = ctx.memo or {}
	local sheetK = if Dossier.phone() then 1 else 1.3 -- the older sheets' scale
	local quiet = memo.opened == true
	memo.opened = true
	local w = Comic.window(host, if pass then CampaignPass.title(pass.season) else "CAMPAIGN", "trophy", nil, nil, quiet)
	local W, H = w.width, w.height
	if pass == nil then
		local _, starts = Pass.season(os.time())
		Comic.title({ Text = `STARTS IN {string.upper(Kit.days(math.max(0, starts - os.time())))}`, AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.4), Parent = w.body }, 44)
		return (w :: any) :: Kit.Modal
	end
	Comic.counter("moon", `{math.max(1, math.ceil((pass.endsAt - os.time()) / 86400))} days left`, { LayoutOrder = 1, Parent = w.counters })
	local tier, into = Pass.tier(pass.xp)
	local claimed = { free = {} :: { [number]: boolean }, premium = {} :: { [number]: boolean } }
	for _, t in pass.free do
		claimed.free[t] = true
	end
	for _, t in pass.paid do
		claimed.premium[t] = true
	end

	-- Your tier.
	Comic.title({ Text = `TIER {tier}`, AnchorPoint = Vector2.new(0, 0.5), Position = at(2, 14), Parent = w.body }, 30)
	local _, setBar = Comic.bar({ Position = at(106, 3), Size = at(W - 106 - 150, 22), Parent = w.body }, Comic.TONE.leaf.base)
	setBar(if tier >= Pass.TIERS then 1 else into / Pass.XP_PER_TIER)
	Comic.small({ Text = if tier >= Pass.TIERS then "All done!" else `{Kit.commas(into)} / {Kit.commas(Pass.XP_PER_TIER)} XP`, AnchorPoint = Vector2.new(1, 0.5), Position = at(W - 2, 14), Parent = w.body }, 16)

	-- The lanes.
	local footH = 60
	local top, gap = 34, 10
	local laneH = (H - top - footH - gap - 22) / 2
	local cardW = math.clamp(laneH * 0.86, 108, 160)
	local step = cardW + gap
	local LABEL = 34 -- the lanes' names, on their side
	for i, name in { "FREE", "PREMIUM" } do
		local tone = if i == 1 then "sky" else "tom"
		local tag = Comic.card("Frame", tone, { Name = name, Position = at(0, top + (i - 1) * (laneH + gap)), Size = at(LABEL, laneH), Parent = w.body }, 3)
		Comic.title({ Text = name, TextColor3 = Comic.TONE[tone].ink, Rotation = -90, AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), ZIndex = 4, Parent = tag }, 21)
	end
	local road = Kit.scroll({ Name = "Road", Position = at(LABEL + 6, top - 4), Size = at(W - LABEL + 10, 2 * laneH + gap + 20), ScrollingDirection = Enum.ScrollingDirection.X, AutomaticCanvasSize = Enum.AutomaticSize.None, CanvasSize = UDim2.fromOffset(px(Pass.TIERS * step + 20), 0), ScrollBarThickness = px(7), ScrollBarImageColor3 = Comic.INK, HorizontalScrollBarInset = Enum.ScrollBarInset.ScrollBar, Parent = w.body })

	local busy = false
	local function claim(track: string, t: number)
		if busy then
			return
		end
		busy = true
		local reward = Pass.reward(track, t)
		local res = ctx.request({ op = "passClaim", track = track, tier = t })
		busy = false
		if res and res.ok and res.items and #res.items > 0 and reward then
			ctx.got(res.items, (reward.crates or 0) > 0 and #(reward.items or {}) == 0)
		end
	end

	local function tile(track: string, t: number, x: number, y: number)
		local reward = Pass.reward(track, t) :: Pass.Reward
		local kind, best = toneOf(reward)
		local tone = TONE[kind] or "sky"
		local ink = Comic.TONE[tone].ink
		local done = claimed[track][t] == true
		local locked = track == "premium" and not pass.premium
		local can = tier >= t and not done and not locked
		local cell = Comic.card("TextButton", tone, { Name = `{track}{t}`, AnchorPoint = CENTRE, Position = at(x + cardW / 2, y + laneH / 2), Size = at(cardW, laneH), Parent = road }, 4)
		local picH = laneH - 62
		local box = { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, px(8)), Size = at(cardW - 22, picH), ZIndex = 4, Parent = cell } :: { [string]: any }
		if best then
			Shops.picture(best, box)
		else
			Comic.pic(if (reward.crates or 0) >= 3 then "crate_open" elseif (reward.crates or 0) > 0 then "crate_closed" else "star", box)
		end
		local name = Comic.title({ Text = caption(reward, best, track == "premium" and view.noRandom == true), TextColor3 = ink, AutomaticSize = Enum.AutomaticSize.None, TextXAlignment = Enum.TextXAlignment.Center, Position = at(6, picH + 8), Size = at(cardW - 12, 20), ZIndex = 4, Parent = cell }, 16)
		Kit.new("UITextSizeConstraint", { MaxTextSize = name.TextSize, MinTextSize = 7, Parent = name })
		name.TextScaled = true
		if can then
			local b = Comic.button("CLAIM", "pop", 17, 28, { Name = "Claim", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -px(6)), Size = at(cardW - 24, 28), ZIndex = 5, Parent = cell }, function()
				claim(track, t)
			end)
			local _ = b
			Dossier.clicky(cell, 1.04)
			cell.Activated:Connect(function()
				Dossier.click()
				claim(track, t)
			end)
		else
			Comic.small({ Text = if done then "Got it!" else `Tier {t}`, TextColor3 = ink, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -px(9)), ZIndex = 4, Parent = cell }, 14)
		end
		if done then
			Kit.new("Frame", { Name = "Done", BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.45, BorderSizePixel = 0, Position = at(4, 4), Size = UDim2.new(1, -px(8), 1, -px(8)), ZIndex = 5, Parent = cell })
			Kit.glyph("check", { ImageColor3 = Comic.TONE.leaf.base, AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.4), Size = at(46, 46), ZIndex = 6, Parent = cell })
		elseif locked then
			Kit.glyph("lock", { ImageColor3 = Comic.INK, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -px(8), 0, px(8)), Size = at(22, 22), ZIndex = 6, Parent = cell })
			cell.Activated:Connect(function()
				Dossier.click()
				ctx.prompt("campaignPass")
			end)
		end
	end
	for t = 1, Pass.TIERS do
		local x = 6 + (t - 1) * step
		tile("free", t, x, 4)
		tile("premium", t, x, 4 + laneH + gap)
	end
	-- Start at the first prize waiting, else at your tier.
	local focus = math.max(1, tier)
	for t = 1, math.min(tier, Pass.TIERS) do
		if not claimed.free[t] or (pass.premium and not claimed.premium[t]) then
			focus = t
			break
		end
	end
	road.CanvasPosition = Vector2.new(if memo.road then memo.road else math.max(0, px((focus - 1) * step)), 0)
	road:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		memo.road = road.CanvasPosition.X
	end)

	-- The foot: missions (a tap swaps today's for the week's), then PREMIUM.
	local y = H - footH
	local buyW = if pass.premium then 0 else 210
	local sideW = if pass.premium then 150 else buyW + 10 + 104
	local showing: string = memo.passMissions or "daily"
	local missionsHost = Kit.new("Frame", { Name = "Missions", BackgroundTransparency = 1, Position = at(0, y), Size = at(W - sideW - 10, footH), Parent = w.body })
	local paint: () -> ()
	paint = function()
		for _, c in missionsHost:GetChildren() do
			c:Destroy()
		end
		local list = if showing == "weekly" then pass.weekly else pass.daily
		local mw = W - sideW - 10
		local tabW = 86
		Comic.button(if showing == "weekly" then "WEEK" else "TODAY", "sky", 20, footH - 8, { Name = "Swap", Position = at(0, 2), Size = at(tabW, footH - 8), Parent = missionsHost }, function()
			showing = if showing == "weekly" then "daily" else "weekly"
			memo.passMissions = showing
			paint()
		end)
		local n = math.max(1, #list)
		local cw = (mw - tabW - 10 - (n - 1) * 8) / n
		for i, m in list do
			local done = m.progress >= m.goal
			local tone = if done then "leaf" else "paper"
			local card = Comic.card("Frame", tone, { Name = "Mission" .. i, Position = at(tabW + 10 + (i - 1) * (cw + 8), 0), Size = at(cw, footH - 6), Parent = missionsHost }, 3)
			local text = Comic.small({ Text = m.text, TextColor3 = Comic.TONE[tone].ink, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.None, Position = at(9, 5), Size = at(cw - 18, 28), ZIndex = 4, Parent = card }, 13)
			Kit.new("UITextSizeConstraint", { MaxTextSize = text.TextSize, MinTextSize = 8, Parent = text })
			text.TextScaled = true
			if done then
				Comic.title({ Text = `DONE! +{m.xp}`, TextColor3 = Comic.TONE[tone].ink, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -px(4)), ZIndex = 4, Parent = card }, 15)
			else
				local _, set = Comic.bar({ AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, px(9), 1, -px(8)), Size = UDim2.new(1, -px(72), 0, px(11)), ZIndex = 4, Parent = card }, Comic.TONE.leaf.base)
				set(m.progress / m.goal)
				Comic.small({ Text = `+{m.xp} XP`, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -px(8), 1, -px(4)), ZIndex = 4, Parent = card }, 12)
			end
		end
	end
	paint()

	local gift = function(x: number, gy: number, gw: number, gh: number)
		Comic.button("GIFT IT", "sky", 17, gh, { Name = "GiftPass", Position = at(x, gy), Size = at(gw, gh), Parent = w.body }, function()
			GiftPicker.open(w.window, "giftPass", ctx.request, ctx.prompt, sheetK)
		end)
	end
	if pass.premium then
		gift(W - 150, y + 4, 150, footH - 12)
	else
		-- (the premium track has crates in it: their odds, before buying)
		gift(W - sideW, y, 104, if view.noRandom then footH - 8 else 26)
		if not view.noRandom then
			Comic.button("ODDS", "sky", 17, 26, { Name = "SeeAllOdds", Position = at(W - sideW, y + 31), Size = at(104, 26), Parent = w.body }, function()
				OddsSheet.open(w.window, view.owned, sheetK)
			end)
		end
		local b = Comic.plate("tom", footH, { Name = "Premium", Position = at(W - buyW, y - 2), Size = at(buyW, footH), Parent = w.body }, function()
			ctx.prompt("campaignPass")
		end)
		local row = Kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = b.body })
		Kit.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, px(7)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = row })
		Comic.title({ Text = "PREMIUM", TextColor3 = Color3.new(1, 1, 1), LayoutOrder = 1, Parent = row }, 26)
		Kit.new("ImageLabel", { BackgroundTransparency = 1, Image = UiAssets.robux, Size = at(26, 26), LayoutOrder = 2, Parent = row })
		Comic.title({ Text = tostring(LivePrices.of("campaignPass")), TextColor3 = Color3.new(1, 1, 1), LayoutOrder = 3, Parent = row }, 28)
	end
	return (w :: any) :: Kit.Modal
end

return CampaignPass
