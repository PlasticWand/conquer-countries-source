--!strict
-- The doctrine cards on the match screen (Bruno, 2026-12-24): the map goes
-- dark, everything else on the screen steps aside, and PICK ONE!: three comic
-- cards drop in. The two you leave fall away; yours jumps up and
-- flies to the row where your cards are kept, which bounces. A solo
-- match waits for you (Runner.isChoosing); a public one goes on behind, with a
-- bar for the time left, and the first card is taken if you leave it.
-- Reads the confirmed state (ClientState.doctrine) and sends the choice; the
-- server decides (DoctrineExecution).

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Doctrines = require(ReplicatedStorage.Shared.OpenFront.Doctrines)
local Comic = require(script.Parent.Parent.Comic)
local Dossier = require(script.Parent.Parent.Dossier)
local Kit = require(script.Parent.Parent.Kit)

local at, px = Comic.at, Comic.px
local MID = Vector2.new(0.5, 0.5)
local DoctrineCards = {}
DoctrineCards.__index = DoctrineCards

local CARD_W, CARD_H, GAP = 190, 212, 16
local TONE = { common = "sky", rare = "plum", mythic = "tang" }
local GOT = { common = "menu.gotCommon", rare = "menu.gotRare", mythic = "menu.gotLegendary" }
local TURN = { -2, 0.8, 2.2 } -- each card lies a little askew
local DIM = 0.25 -- how much of the map still shows
local SLOT = 38 -- a kept card's place in the row

-- `ctx`: visible() -> bool, solo() -> bool, choose(offer, pick?, swap?),
-- dealt(), sound(key).
function DoctrineCards.new(root: any, state: any, ctx: any): any
	local self = setmetatable({ root = root, state = state, ctx = ctx, shown = "", stage = nil :: any, picks = "", kept = {} :: { string }, chosen = nil :: number?, sentAt = 0, flight = nil :: any }, DoctrineCards)
	self.conn = RunService.Heartbeat:Connect(function()
		self:_step()
	end)
	return self
end

-- One card on its holder: the holder is a point that moves, turns and grows,
-- so the card's own hover never fights it.
function DoctrineCards._card(self: any, parent: Instance, id: string, i: number, offer: number): any
	local card = Doctrines.get(id) :: Doctrines.Card
	local tone = TONE[card.rarity]
	local ink = Comic.TONE[tone].ink
	local pop = Comic.TONE[Comic.OPPOSITE[tone]]
	local holder = Kit.new("Frame", { Name = `Holder{i}`, BackgroundTransparency = 1, AnchorPoint = MID, Size = UDim2.fromOffset(2, 2), Rotation = TURN[i], ZIndex = 4, Parent = parent })
	local grow = Kit.new("UIScale", { Scale = self.k, Parent = holder })
	local b = Comic.card("TextButton", tone, { Name = `Card{i}`, AnchorPoint = MID, Position = UDim2.fromScale(0.5, 0.5), Size = at(CARD_W, CARD_H), ZIndex = 2, Parent = holder }, 6)
	local function line(y: number, h: number): Frame
		return Kit.new("Frame", { BackgroundTransparency = 1, Position = at(8, y), Size = at(CARD_W - 16, h), ZIndex = 4, Parent = b })
	end
	if card.rarity ~= "common" then
		Comic.sticker(string.upper(Doctrines.RARITY_NAME[card.rarity]), "sun", { Position = UDim2.new(1, -px(34), 0, px(4)), Parent = b })
	end
	Comic.pic(card.pic, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, px(10)), Size = at(78, 78), ZIndex = 4, Parent = b })
	-- (not TextScaled, which kept its size while the card grew under the mouse;
	-- Bruno, 2026-12-25. Every name fits: keep new ones to 13 letters.)
	Comic.title({ Text = card.name, TextColor3 = ink, AnchorPoint = MID, Position = UDim2.fromScale(0.5, 0.5), Parent = line(90, 30) }, 26)
	Comic.small({ Text = card.line, TextColor3 = ink, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.None, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, Parent = line(121, 42) }, 15)
	local pick = Kit.new("Frame", { Name = "Pick", BackgroundColor3 = pop.base, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -px(12)), Size = at(CARD_W - 50, 32), ZIndex = 4, Parent = b })
	Kit.new("UIStroke", { Color = Comic.INK, Thickness = math.max(2, px(3)), LineJoinMode = Enum.LineJoinMode.Miter, Parent = pick })
	local word = Comic.title({ Text = "PICK", TextColor3 = pop.ink, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = pick }, 21)
	Dossier.clicky(b, 1.05)
	b.Activated:Connect(function()
		if self.chosen ~= nil then
			return
		end
		Dossier.click()
		self.chosen, self.sentAt = i, os.clock()
		self.ctx.choose(offer, i, nil)
		self.ctx.sound("menu.cardLand")
		self:_keep(i)
	end)
	return { holder = holder, grow = grow, button = b, word = word, id = id, rarity = card.rarity }
end

-- Everything on the match screen but the cards steps aside, and comes back.
function DoctrineCards._clearTable(self: any, away: boolean)
	self.root.match.Visible = not away and not self.root.menu.Visible
end

function DoctrineCards._deal(self: any, d: any)
	self:_clear()
	self.chosen = nil
	self.ctx.dealt()
	local W, H = Comic.screen()
	local wide = 3 * CARD_W + 2 * GAP
	-- As big as the screen takes, with the title above and the foot below.
	local k = math.clamp(math.min((W - 90) / wide, (H - 150) / CARD_H), 0.8, 1.35)
	self.k = k
	local fresh = self.stage == nil
	-- (over the match and its windows; past the safe area, to the glass)
	local stage = Kit.new("Frame", { Name = "Doctrines", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 30, Parent = self.root.modal })
	self.stage = stage
	local dim = Kit.new("TextButton", { Name = "Dim", Text = "", AutoButtonColor = false, Active = true, BackgroundColor3 = Color3.fromRGB(20, 14, 26), BackgroundTransparency = 1, BorderSizePixel = 0, AnchorPoint = MID, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, px(220), 1, px(160)), ZIndex = 1, Parent = stage })
	self.dim = dim
	TweenService:Create(dim, TweenInfo.new(if fresh then 0.25 else 0), { BackgroundTransparency = DIM }):Play()
	self:_clearTable(true)
	local cardH, step = CARD_H * k, (CARD_W + GAP) * k
	local cy = H / 2 + 4
	Comic.title({ Name = "Title", Text = "PICK ONE!", TextColor3 = Comic.YELLOW, AnchorPoint = MID, Position = UDim2.new(0.5, 0, 0, px(cy - cardH / 2 - 34)), Rotation = -2, ZIndex = 3, Parent = stage }, 48, 6)
	self.cards = {}
	for i, id in d.offer do
		local card = self:_card(stage, id, i, d.n)
		card.home = UDim2.new(0.5, px((i - 2) * step), 0, px(cy))
		self.cards[i] = card
		-- In from above, one after another.
		card.holder.Position = card.home - UDim2.fromOffset(0, px(H))
		TweenService:Create(card.holder, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, (i - 1) * 0.1), { Position = card.home }):Play()
	end
	-- The foot: the time left (a solo match waits instead) and the free swap.
	local foot = Kit.new("Frame", { Name = "Foot", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, px(cy + cardH / 2 + 18)), Size = at(wide, 42), ZIndex = 3, Parent = stage })
	local swaps, solo = d.swaps > 0, self.ctx.solo()
	self.setBar = nil
	if not solo then
		local _, setBar = Comic.bar({ Position = at(if swaps then 0 else 95, 11), Size = at(wide - 190, 20), ZIndex = 3, Parent = foot }, Comic.RED)
		self.setBar = setBar
	end
	if swaps then
		Comic.button("SWAP ALL (1 FREE)", "leaf", 19, 42, { Name = "Swap", Position = if solo then UDim2.new(0.5, -px(95), 0, 0) else at(wide - 178, 0), Size = at(if solo then 190 else 178, 42), ZIndex = 3, Parent = foot }, function()
			if self.chosen == nil then
				self.ctx.choose(d.n, nil, true)
			end
		end)
	end
	self.ctx.sound("menu.cardSpin")
end

-- Where kept card `i` of `n` stands: a row under the round buttons at the top,
-- or on a phone at the right under the night counter. (Down the left edge they
-- met the event messages and the country panel.)
local function slot(phone: boolean, i: number, n: number): UDim2
	if phone then
		return UDim2.new(1, -px(8 + (n - i) * SLOT + 17), 0, px(78 + 17))
	end
	return UDim2.new(0, math.max(px(8), GuiService.TopbarInset.Min.X + 4) + px((i - 1) * SLOT + 17), 0, px(66 + 17))
end

-- Yours comes to the middle while the rest fall; it jumps up,
-- hangs there a moment, and flies to its place in the row.
function DoctrineCards._keep(self: any, i: number)
	local H = select(2, Comic.screen())
	local stage, mine = self.stage, self.cards[i]
	local flight = {}
	self.flight = flight
	for _, name in { "Title", "Foot" } do
		local o = stage:FindFirstChild(name)
		if o then
			o:Destroy()
		end
	end
	self.setBar = nil
	local function to(info: TweenInfo, o: Instance, props: { [string]: any })
		TweenService:Create(o, info, props):Play()
	end
	for n, card in self.cards do
		card.button.Interactable = false
		if n ~= i then
			to(TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), card.holder, { Position = card.home + UDim2.fromOffset(0, px(H)), Rotation = TURN[n] * 9 })
		end
	end
	mine.holder.ZIndex = 6
	mine.word.Text = "YOURS!"
	local middle = UDim2.new(0.5, 0, 0.5, 0)
	to(TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), mine.holder, { Position = middle, Rotation = 0 })
	local function live(): boolean
		return self.flight == flight and stage.Parent ~= nil
	end
	task.spawn(function()
		task.wait(0.3)
		if not live() then
			return
		end
		-- The jump (Bruno, 2026-12-25: nothing behind it, it doesn't need it).
		self.ctx.sound(GOT[mine.rarity])
		to(TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), mine.grow, { Scale = self.k * 0.9 })
		task.wait(0.1)
		if not live() then
			return
		end
		to(TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), mine.grow, { Scale = self.k * 1.28 })
		task.wait(0.7)
		if not live() then
			return
		end
		-- Off to its place; the match comes back under it.
		self:_clearTable(false)
		local n = #self.kept + 1
		local info = TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		to(info, self.dim, { BackgroundTransparency = 1 })
		to(info, mine.holder, { Position = slot(self.root.compact, n, n), Rotation = 20 })
		to(info, mine.grow, { Scale = 34 / CARD_H })
		task.wait(0.42)
		if not live() then
			return
		end
		self:_clear()
		self:_shelf(table.move(self.kept, 1, #self.kept, 1, {}), mine.id)
		self.ctx.sound("menu.stars")
	end)
end

function DoctrineCards._clear(self: any)
	self.flight = nil
	if self.stage then
		self.stage:Destroy()
		self.stage, self.setBar, self.dim = nil, nil, nil
		self:_clearTable(false)
	end
end

-- The cards you have, as pictures in a row; `new` lands with a bounce.
function DoctrineCards._shelf(self: any, picks: { string }, new: string?)
	if new then
		table.insert(picks, new)
	end
	self.kept, self.picks = picks, table.concat(picks, ",")
	if self.shelf then
		self.shelf:Destroy()
		self.shelf = nil
	end
	if #picks == 0 then
		return
	end
	local shelf = Kit.new("Frame", { Name = "MyDoctrines", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = self.root.match })
	for i, id in picks do
		local card = Doctrines.get(id)
		if card then
			local pic = Comic.pic(card.pic, { Name = id, AnchorPoint = MID, Position = slot(self.root.compact, i, #picks), Size = at(34, 34), Parent = shelf })
			if new and i == #picks then
				local s = Kit.new("UIScale", { Scale = 1.9, Parent = pic })
				TweenService:Create(s, TweenInfo.new(0.55, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			end
		end
	end
	self.shelf = shelf
end

function DoctrineCards._step(self: any)
	local d = self.state.doctrine
	local on = d ~= nil and self.ctx.visible()
	if not on then
		if self.stage then
			self:_clear()
		end
		self.shown = ""
		if self.picks ~= "" then
			self:_shelf({})
		end
		return
	end
	local offer = if d.offer and self.state.winner == nil then `{self.state.gameID}|{d.n}|{table.concat(d.offer, ",")}` else ""
	-- Time ran out: the first card is yours all the same.
	if self.stage and self.flight == nil and offer == "" and #d.picks > #self.kept then
		for i, card in self.cards do
			if card.id == d.picks[#d.picks] then
				self.chosen, self.sentAt = i, os.clock()
				self:_keep(i)
				break
			end
		end
	end
	if self.flight then
		-- (a pick the server never took: the cards come back once it lands)
		if offer ~= self.shown and offer ~= "" then
			self.flight = nil
		else
			return
		end
	end
	local picks = table.concat(d.picks, ",")
	if picks ~= self.picks and (self.chosen == nil or offer == "" or os.clock() - self.sentAt > 3) then
		self:_shelf(table.clone(d.picks))
	end
	if offer ~= self.shown or (offer ~= "" and self.stage == nil and os.clock() - self.sentAt > 3) then
		self.shown = offer
		if offer ~= "" then
			self:_deal(d)
		else
			self:_clear()
		end
	end
	if self.setBar then
		self.setBar((d.endsAt - self.state.tick) / Doctrines.WAIT)
	end
end

function DoctrineCards.destroy(self: any)
	self.conn:Disconnect()
	self:_clear()
	self:_shelf({})
end

return DoctrineCards
