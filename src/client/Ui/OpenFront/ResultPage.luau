--!strict
-- The end of a match as a comic page (Bruno, 2026-12-24; the mock-ups "Win"
-- and "Lose"): the little country (the game's
-- face; Bruno, 2026-12-25) crowned, sulking or knocked out, the verdict, four numbers, the
-- stars it paid, and one big PLAY AGAIN that starts the next match by itself
-- unless you do something else. ResultModel has the numbers' meaning; OfHud
-- decides what is offered and calls the setters here.
--   Under the stars, at most two of: Takeover, Second Spawn, the free crate,
--   the next weapon, 2x Stars. Beside them, stars for watching an ad.

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Comic = require(script.Parent.Parent.Comic)
local Kit = require(script.Parent.Parent.Kit)
local UiAssets = require(script.Parent.Parent.UiAssets)

local at, px = Comic.at, Comic.px

local ResultPage = {}
ResultPage.__index = ResultPage

-- Seconds until PLAY AGAIN presses itself, and with an offer to come back.
ResultPage.AUTO_S = 15
ResultPage.AUTO_OFFER_S = 25
-- Only for someone who is there: a key, click or tap this recently.
local PRESENT_S = 60

export type Actions = {
	again: () -> (),
	menu: () -> (),
	shop: () -> (),
	locker: () -> (),
	takeover: () -> (),
	respawn: () -> (),
	ad: () -> (),
}

local FACE = {
	won = { pic = "mate_win", title = "YOU WIN!", color = Comic.YELLOW },
	lost = { pic = "mate_sulk", title = "SO CLOSE!", color = Color3.new(1, 1, 1) },
	died = { pic = "mate_knocked", title = "KNOCKED OUT!", color = Color3.new(1, 1, 1) },
}

function ResultPage.new(parent: Instance, actions: Actions): any
	local self = setmetatable({ actions = actions, parent = parent, autoAt = nil :: number?, inputAt = os.clock(), offers = {} :: { [string]: any }, said = {} :: { [string]: any } }, ResultPage)
	self.conn = UserInputService.InputBegan:Connect(function()
		self.inputAt = os.clock()
	end)
	self:_build()
	return self
end

-- What the layout depends on (the first HUD is built before the window has
-- its size).
local function shape(): string
	local w, h = Comic.screen()
	return `{math.round(w)}x{math.round(h)}`
end

function ResultPage._build(self: any)
	local actions, parent = self.actions, self.parent
	self.builtFor = shape()
	local root = Kit.new("Frame", { Name = "Result", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 20, Parent = parent }) :: Frame
	self.root = root
	Comic.page(root, 1)
	local W, H = Comic.screen()
	local phone = Kit.root.compact == true
	local side = if phone then 24 else 70
	local top = math.max(10, (H - 466) / 2)
	local page = Kit.new("Frame", { Name = "Card", BackgroundTransparency = 1, Position = at(side, top), Size = at(W - 2 * side, 466), ZIndex = 2, Parent = root })
	self.page = page
	local full = W - 2 * side
	local x = full * 0.36
	local w = full - x
	-- Who tells you.
	self.face = Comic.pic("mate_win", { Name = "Face", AnchorPoint = Vector2.new(0.5, 0.5), Position = at(x / 2 - 6, 240), Size = at(math.min(x, 390), math.min(x, 390)), Parent = page })
	-- The verdict.
	self.title = Comic.title({ Name = "Title", Text = "", TextColor3 = Comic.YELLOW, AnchorPoint = Vector2.new(0.5, 0.5), Position = at(x + w / 2, 40), Rotation = -2, ZIndex = 3, Parent = page }, if phone then 68 else 76, 6)
	self.sub = Comic.small({ Name = "Sub", Text = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = at(x + w / 2, 94), ZIndex = 3, Parent = page }, 17)
	-- Four numbers.
	self.values = {}
	local STATS = { { "flag", "most land" }, { "helmet", "biggest army" }, { "swords", "beaten" }, { "moon", "time" } }
	local gap = 10
	local cardW = (w - 3 * gap) / 4
	for i, spec in STATS do
		local tone = ({ "sky", "tang", "leaf", "plum" })[i]
		local ink = Comic.TONE[tone].ink
		local card = Comic.card("Frame", tone, { Name = "Stat" .. i, Position = at(x + (i - 1) * (cardW + gap), 114), Size = at(cardW, 100), Parent = page }, 4)
		Comic.pic(spec[1], { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, px(7)), Size = at(42, 42), ZIndex = 4, Parent = card })
		self.values[i] = Comic.title({ Name = "Value", Text = "", TextColor3 = ink, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, px(62)), ZIndex = 4, Parent = card }, 25)
		Comic.small({ Text = spec[2], TextColor3 = ink, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, px(84)), ZIndex = 4, Parent = card }, 13)
	end
	-- The stars, and more of them for an ad.
	local stars = Comic.card("TextButton", "navy", { Name = "Stars", Position = at(x, 226), Size = at(w, 56), Visible = false, Parent = page }, 4)
	Comic.pic("star", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, px(12), 0.5, 0), Size = at(44, 44), ZIndex = 4, Parent = stars })
	self.starsText = Comic.title({ Name = "Paid", Text = "", TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, px(64), 0.5, 0), ZIndex = 4, Parent = stars }, 34)
	self.xpText = Comic.small({ Name = "PassXp", Text = "", TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, px(178), 0.5, 0), Visible = false, ZIndex = 4, Parent = stars }, 14)
	self.stars = stars
	stars.Activated:Connect(function()
		self:stay()
		actions.shop()
	end)
	local ad, adText = Comic.button("", "pop", 18, 42, { Name = "Ad", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -px(12), 0.5, 0), Size = at(196, 42), Visible = false, ZIndex = 5, Parent = stars }, function()
		self:stay()
		self:setAd(nil)
		actions.ad()
	end)
	self.ad, self.adText = ad.root, adText

	-- The offers (setOffer), side by side.
	self.offerBox = { x = x, y = 294, w = w, h = 48 }
	-- Unseen copies of their words, never scaled, to measure (_fitOffers).
	local meter = Kit.new("Frame", { Name = "Meter", BackgroundTransparency = 1, Size = at(100, 10), ZIndex = 0, Parent = page })
	self.meter = meter
	for _, spec in { { "takeover", "crown", "leaf", actions.takeover }, { "respawn", "respawn", "plum", actions.respawn }, { "crate", "gift", "plum", actions.locker }, { "goal", "crate_open", "sky", actions.shop }, { "double", "star", "plum", actions.shop } } :: { { any } } do
		local b = Comic.plate(spec[3], 48, { Name = spec[1], Visible = false, ZIndex = 3, Size = at(w, 48), Parent = page }, function()
			self:stay()
			spec[4]()
		end)
		local row = Kit.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Parent = b.body })
		local size = Kit.new("UIScale", { Parent = row })
		Kit.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, px(7)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = row })
		Comic.pic(spec[2], { Size = at(34, 34), LayoutOrder = 1, Parent = row })
		-- What it is, over what you get for it.
		local words = Kit.new("Frame", { Name = "Words", BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.XY, LayoutOrder = 2, Parent = row })
		Kit.new("UIListLayout", { HorizontalAlignment = Enum.HorizontalAlignment.Left, SortOrder = Enum.SortOrder.LayoutOrder, Parent = words })
		local label = Comic.title({ Name = "Label", Text = "", TextColor3 = Color3.new(1, 1, 1), LayoutOrder = 1, Parent = words }, 19)
		local line = Comic.small({ Name = "Line", Text = "", TextColor3 = Color3.new(1, 1, 1), Visible = false, LayoutOrder = 2, Parent = words }, 13)
		local robux = Kit.new("ImageLabel", { Name = "Robux", BackgroundTransparency = 1, Image = UiAssets.robux, Size = at(20, 20), Visible = false, LayoutOrder = 3, Parent = row })
		local price = Comic.title({ Name = "Price", Text = "", TextColor3 = Color3.new(1, 1, 1), Visible = false, LayoutOrder = 4, Parent = row }, 21)
		self.offers[spec[1]] = { root = b.root, size = size, label = label, line = line, robux = robux, price = price, on = false, want = 1 }
		local one = self.offers[spec[1]]
		one.copies = {}
		for key, from in { label = label, line = line, price = price } :: { [string]: TextLabel } do
			local copy = Kit.label({ Name = spec[1] .. key, Text = "", FontFace = from.FontFace, TextSize = from.TextSize, TextTransparency = 1, Parent = meter })
			from:GetPropertyChangedSignal("Text"):Connect(function()
				copy.Text = from.Text
			end)
			copy:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
				self:_fitOffers()
			end)
			one.copies[key] = copy
		end
	end

	-- On to the next one.
	local again = Comic.plate("tom", 76, { Name = "PlayAgain", Position = at(x, 354), Size = at(w * 0.66, 76), ZIndex = 3, Parent = page }, function()
		self:stay()
		actions.again()
	end)
	self.againWord = Comic.title({ Name = "Word", Text = "PLAY AGAIN", TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 2, Parent = again.body }, 40)
	self.next = Comic.small({ Name = "Next", Text = "", TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.8), ZIndex = 2, Parent = again.body }, 14)
	Comic.button("MENU", "sky", 28, 76, { Name = "Exit", Position = at(x + w * 0.66 + 12, 354), Size = at(w * 0.34 - 12, 76), ZIndex = 3, Parent = page }, function()
		self:stay()
		actions.menu()
	end)
	-- Stay on this map (or watch it).
	local keep = Kit.new("TextButton", { Name = "Keep", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = at(x + w / 2, 434), Size = at(260, 32), ZIndex = 3, Parent = page })
	self.keepText = Comic.small({ Name = "Label", RichText = true, Text = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = keep }, 15)
	keep.Activated:Connect(function()
		self:hide()
	end)
end

-- Lays it out again for the screen it opens on, saying what it said.
function ResultPage._fit(self: any)
	if self.builtFor == shape() then
		return
	end
	self.root:Destroy()
	self.offers = {}
	self:_build()
	local said = self.said
	if said.set then
		self:set(table.unpack(said.set, 1, 3))
	end
	self:setStars(said.stars)
	for name, offer in said.offers or {} do
		self:setOffer(name, offer[1], offer[2], offer[3])
	end
	self:setXp(said.xp)
	self:setAd(said.ad)
end

-- The verdict and the numbers ({ land, army, beaten, time } as text).
function ResultPage.set(self: any, kind: string, sub: string, values: { string })
	self.said.set = { kind, sub, values } :: { any }
	local face = (FACE :: any)[kind]
	self.face.Image = UiAssets.comic[face.pic]
	self.title.Text, self.title.TextColor3 = face.title, face.color
	self.sub.Text = sub
	for i, v in values do
		self.values[i].Text = v
	end
end

function ResultPage.visible(self: any): boolean
	return self.root.Visible
end

-- Opens it. `keep`: the words of the way back to the map. `auto`: PLAY AGAIN
-- may press itself.
function ResultPage.show(self: any, keep: string, auto: boolean)
	self:_fit()
	self.root.Visible = true
	self:_fitOffers()
	self.keepText.Text = `<u>{keep}</u>`
	local offered = self.offers.takeover.on or self.offers.respawn.on
	self.autoAt = if auto and os.clock() - self.inputAt < PRESENT_S then os.clock() + (if offered then ResultPage.AUTO_OFFER_S else ResultPage.AUTO_S) else nil
	self:step(nil)
	local home = self.face.Position
	self.face.Position = home + UDim2.fromOffset(0, px(500))
	TweenService:Create(self.face, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = home }):Play()
	local pop = self.title:FindFirstChild("Pop") or Kit.new("UIScale", { Name = "Pop", Parent = self.title })
	if self.title:FindFirstChild("Grow") then
		pop:Destroy() -- (one scale a label: the big size has its own)
	else
		pop.Scale = 0.4
		TweenService:Create(pop, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end

function ResultPage.hide(self: any)
	self.autoAt = nil
	self.root.Visible = false
end

-- The player did something else: no match starts by itself.
function ResultPage.stay(self: any)
	self.autoAt = nil
	self:_sayNext("")
end

-- Ten times a second. `serverNext`: seconds until the server starts the next
-- public match itself, if it said so.
function ResultPage.step(self: any, serverNext: number?)
	if not self.root.Visible then
		return
	end
	if serverNext then
		self.autoAt = nil
		self:_sayNext(if serverNext > 0 then `Next match in {math.ceil(serverNext)}` else "Starting now")
	elseif self.autoAt then
		local left = self.autoAt - os.clock()
		self:_sayNext(`Next match in {math.max(0, math.ceil(left))}`)
		if left <= 0 then
			self.autoAt = nil
			self.actions.again()
		end
	else
		self:_sayNext("")
	end
end

function ResultPage.setStars(self: any, text: string?)
	self.said.stars = text
	self.stars.Visible = text ~= nil
	self.starsText.Text = text or ""
	self:_layOffers()
end

function ResultPage.setXp(self: any, text: string?)
	self.said.xp = text
	self.xpText.Visible = text ~= nil and not self.ad.Visible
	self.xpText.Text = text or ""
end

function ResultPage.setAd(self: any, text: string?)
	self.said.ad = text
	self.ad.Visible = text ~= nil
	self.adText.Text = text or ""
	self.xpText.Visible = self.xpText.Text ~= "" and text == nil
end

-- An offer's words (nil: off), price ({ robux = 25 } or { text = "FREE" }) and
-- what you get, in a few words (anything sold here says it: Bruno, 2026-12-24).
function ResultPage.setOffer(self: any, name: string, text: string?, price: { robux: number?, text: string? }?, line: string?)
	self.said.offers = self.said.offers or {}
	self.said.offers[name] = { text, price, line } :: { any }
	local o = self.offers[name]
	o.on = text ~= nil
	if text then
		o.label.Text = text
	end
	o.line.Visible = line ~= nil
	o.line.Text = line or ""
	o.robux.Visible = price ~= nil and price.robux ~= nil
	o.price.Visible = price ~= nil
	o.price.Text = if price then (if price.robux then tostring(price.robux) else price.text or "") else ""
	self:_layOffers()
end

-- The words, pictures and prices of the offers shown, all at one size: as big
-- as wanted, or as fits between the leaning ends of every plate (Bruno,
-- 2026-12-25). Measured on the unscaled copies: measuring the scaled words
-- changed the scale, which changed the words again, without end (they
-- flickered).
function ResultPage._fitOffers(self: any)
	local k = self.meter.AbsoluteSize.X / self.meter.Size.X.Offset
	if k <= 0 then
		return
	end
	local scale = math.huge
	for _, one in self.offers do
		if not one.root.Visible or one.copies == nil then
			continue
		end
		local function wide(key: string): number
			return one.copies[key].AbsoluteSize.X / k
		end
		local gap = px(7)
		local need = px(34) + gap + math.max(wide("label"), if one.line.Visible then wide("line") else 0)
		if one.robux.Visible then
			need += gap + px(20)
		end
		if one.price.Visible then
			need += gap + wide("price")
		end
		local plate = one.root.Size
		local room = plate.X.Offset - plate.Y.Offset * 0.28 - px(14)
		-- (a little spare: letters don't shrink evenly)
		scale = math.min(scale, one.want, room / need * 0.97)
	end
	for _, one in self.offers do
		if one.root.Visible then
			one.size.Scale = scale
		end
	end
end

-- The countdown under PLAY AGAIN, which stands in the middle without one.
function ResultPage._sayNext(self: any, text: string)
	self.next.Text = text
	self.againWord.Position = UDim2.fromScale(0.5, if text == "" then 0.5 else 0.4)
end

-- Side by side; without a star plate above them they are taller and bigger.
function ResultPage._layOffers(self: any)
	-- A way back into the match hides the shopping; then the first two.
	local shown = {}
	local back = self.offers.takeover.on or self.offers.respawn.on
	for _, key in { "takeover", "respawn", "crate", "goal", "double" } do
		local one = self.offers[key]
		local show = one.on and #shown < 2 and (not back or key == "takeover" or key == "respawn")
		one.root.Visible = show
		if show then
			table.insert(shown, one)
		end
	end
	local box = self.offerBox
	local tall = not self.stars.Visible
	local h = if tall then 90 else box.h
	for i, one in shown do
		local w = (box.w - (#shown - 1) * 12) / #shown
		one.root.Size = at(w, h)
		one.root.Position = at(box.x + (i - 1) * (w + 12), box.y + box.h - h)
		one.want = if not tall then 1 elseif #shown == 1 then 1.6 else 1.15
	end
	self:_fitOffers()
end

function ResultPage.reset(self: any)
	self:hide()
	self:setStars(nil)
	self.ad.Visible = false
	self:setXp(nil)
	self.said = {}
	for name in self.offers do
		self:setOffer(name, nil)
	end
end

function ResultPage.destroy(self: any)
	self.conn:Disconnect()
	self.root:Destroy()
end

return ResultPage
