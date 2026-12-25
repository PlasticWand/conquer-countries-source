--!strict
-- Screen UI for the confirmed wonders and night board. The renderer owns map ink.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Kit = require(script.Parent.Parent.Kit)
local HudStyle = require(script.Parent.Parent.HudStyle)
local Theme = require(script.Parent.Parent.Theme)
local Comic = require(script.Parent.Parent.Comic)
local UiAssets = require(script.Parent.Parent.UiAssets)
local Format = require(game:GetService("ReplicatedStorage").Shared.OpenFront.Format)

local F = Theme.font

local ExtrasOverlay = {}
ExtrasOverlay.__index = ExtrasOverlay

local TONES: { [string]: Color3 } = {
	steal = Color3.fromHex("#FFD23E"),
	home = Color3.fromHex("#8CF09A"),
	danger = Color3.fromHex("#FF5A4A"),
	night = Color3.fromHex("#C9A6FF"),
	info = Color3.fromHex("#FFFFFF"),
}
local NIGHT_PIC = { zombies = "zombie", meteors = "meteor", kraken = "kraken" }

-- Between two orders, a little over the server's 3 s (WondersExecution).
local ORDER_WAIT_S = 3.2

-- `ctx`: renderer() -> the map's renderer or nil, state, visible() -> bool,
-- phone() -> bool, sound(key).
function ExtrasOverlay.new(playerGui: Instance, ctx: any): any
	local gui = Kit.new("ScreenGui", {
		Name = "ConquestExtras",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.None,
		ClipToDeviceSafeArea = false,
		SafeAreaCompatibility = Enum.SafeAreaCompatibility.None,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 6,
		Enabled = false,
		Parent = playerGui,
	}) :: ScreenGui
	local self = setmetatable({
		gui = gui,
		ctx = ctx,
		newsSeen = 0,
		newsQueue = {} :: { any },
		newsUntil = 0,
		holders = {} :: { [string]: number },
		sentUntil = 0,
		shown = {} :: { [string]: string },
	}, ExtrasOverlay)
	self.headline = Kit.new("TextLabel", {
		Name = "Headline", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.2), Size = UDim2.new(0.5, 0, 0, 60),
		FontFace = F.stencil, TextSize = 38, TextWrapped = true, TextColor3 = Color3.new(1, 1, 1), Text = "", Visible = false, ZIndex = 5, Parent = gui,
	})
	self.headlineStroke = Kit.new("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 4, Parent = self.headline })
	self.headlineScale = Kit.new("UIScale", { Parent = self.headline })
	self.snapshot = ctx.state.Snapshot:Connect(function()
		self:_clear()
		self.newsSeen = 0
	end)
	self.rebound = ctx.state.Rebound:Connect(function()
		self:_clear()
		for _, n in if ctx.state.extras then ctx.state.extras.news else {} do
			self.newsSeen = math.max(self.newsSeen, n.n)
		end
	end)

	-- Studio: N shows the next night look (by day, for eight seconds).
	if RunService:IsStudio() then
		self.keys = game:GetService("UserInputService").InputBegan:Connect(function(input: InputObject, typing: boolean)
			if input.KeyCode == Enum.KeyCode.N and not typing and self.gui.Enabled then
				local renderer = ctx.renderer()
				local look = renderer and renderer:cycleNightLook()
				if not look then return end
				table.insert(self.newsQueue, 1, { n = 0, text = "NIGHT LOOK: " .. look, tone = "night" })
				self.newsUntil = 0
			end
		end)
	end
	self.conn = RunService.RenderStepped:Connect(function()
		self:_frame()
	end)
	return self
end

-- The night and wonders panel: on desktop beside WORLD CONTROL, in its row
-- and style; on a phone under the rank pill.
function ExtrasOverlay._panel(self: any): boolean
	local hud = self.ctx.hud()
	if hud == nil then
		return false
	end
	if self.card and self.card.Parent then
		return true
	end
	local phone = self.ctx.phone()
	-- (a phone: under the rank pill, clear of the notes at the left)
	local host = if phone then hud.pill.Parent else hud.top
	if host == nil then
		return false
	end
	-- One line, as thin as the rest of the top: the night's picture and its
	-- clock, the trophy and your wonders.
	local h, p, size = if phone then 44 else 54, if phone then 30 else 40, if phone then 23 else 30
	local card = HudStyle.panel("Frame", { Name = "NightAndWonders", LayoutOrder = if phone then 2 else 3, Size = UDim2.fromOffset(0, h), AutomaticSize = Enum.AutomaticSize.X, Parent = host }, 10)
	self.card = card
	Kit.padding(0, 10).Parent = card
	Kit.list(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center).Parent = card
	local function word(order: number): TextLabel
		return Kit.new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromOffset(0, h), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = order, FontFace = F.stencil, TextSize = size, TextColor3 = HudStyle.TEXT, Text = "", ZIndex = 2, Parent = card }) :: TextLabel
	end
	-- (words only while there is a countdown to win or stop)
	self.caption = word(1)
	self.nightPic = Comic.pic("moon", { Size = UDim2.fromOffset(p, p), LayoutOrder = 2, ZIndex = 2, Parent = card })
	self.nightText = word(3)
	self.wonderPic = Comic.pic("trophy", { Size = UDim2.fromOffset(p, p), LayoutOrder = 4, ZIndex = 2, Parent = card })
	self.wonderText = word(5)
	return true
end

-- The two big buttons over the command bar: AMBUSH a convoy in reach, DEFEND
-- your own. Shown only while there is one to press.
function ExtrasOverlay._button(self: any, which: string): any
	self.buttons = self.buttons or {}
	local b = self.buttons[which]
	local hud = self.ctx.hud()
	if b and b.root.Parent then
		return b
	end
	if hud == nil then
		return nil
	end
	local phone = self.ctx.phone()
	local defend = which == "defend"
	local w, h = if phone then 230 else 290, if phone then 66 else 78
	local root = HudStyle.goldPlate({ Name = if defend then "Defend" else "Ambush", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(w, h), Visible = false, ZIndex = 20, Parent = hud.match }, 18)
	local gradient = root:FindFirstChildOfClass("UIGradient") :: UIGradient
	gradient.Color = if defend then ColorSequence.new(Color3.fromHex("#8FD0FF"), Color3.fromHex("#2E7FE0")) else ColorSequence.new(Color3.fromHex("#FF8A5C"), Color3.fromHex("#E0301E"))
	local pic = Comic.pic(if defend then "shield" else "swords", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), Size = UDim2.fromOffset(h * 0.82, h * 0.82), ZIndex = 21, Parent = root })
	local function word(y: number, size: number): TextLabel
		local l = Kit.new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.new(0, h * 0.82 + 14, y, 0), Size = UDim2.new(1, -(h * 0.82 + 22), 0.5, 0), FontFace = F.stencil, TextSize = size, TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left, Text = "", ZIndex = 21, Parent = root }) :: TextLabel
		Kit.new("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 2.5, Parent = l })
		return l
	end
	local title = word(0.06, if phone then 27 else 33)
	local sub = word(0.5, if phone then 20 else 22)
	title.Text = if defend then "DEFEND!" else "AMBUSH!"
	local scale = Kit.new("UIScale", { Parent = root })
	b = { root = root, title = title, sub = sub, scale = scale, pic = pic, id = nil, sent = false }
	root.Activated:Connect(function()
		-- (one wait for both buttons, as on the server: WondersExecution.COOLDOWN)
		if b.id == nil or not b.root.Visible or os.clock() < self.sentUntil then
			return
		end
		-- Answer the press at once; the server decides.
		self.ctx.order(b.id, defend)
		self.sentUntil = os.clock() + ORDER_WAIT_S
		for _, other in self.buttons do
			other.sent = other == b
		end
		self.ctx.sound(if defend then "wpn.reinforce" else "act.send")
		scale.Scale = 0.86
		if b.tween then b.tween:Cancel() end
		b.tween = TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		b.tween:Play()
	end)
	self.buttons[which] = b
	return b
end

function ExtrasOverlay._orders(self: any, extras: any, me: any)
	local state = self.ctx.state
	local ambush, defend = nil, nil
	for _, w in extras.wonders do
		if w.moving then
			if w.holder == state.you and w.holder ~= 0 then
				-- The convoy most in need: one with raiders on the way first.
				local hunted = false
				for _, t in extras.things do
					hunted = hunted or (t.kind == "raid" and t.wonder == w.id)
				end
				if defend == nil or (hunted and not defend.hunted) then
					defend = { w = w, hunted = hunted }
				end
			elseif table.find(w.near, state.you) then
				ambush = ambush or { w = w }
			end
		end
	end
	local now = os.clock()
	local phone = self.ctx.phone()
	local both = ambush ~= nil and defend ~= nil
	for which, pick in { ambush = ambush or false, defend = defend or false } :: { [string]: any } do
		local b = self:_button(which)
		if b == nil then
			continue
		end
		local show = pick ~= false and state.winner == nil and me ~= nil and me.alive
		if show and not b.root.Visible then
			if self.shown[which] ~= pick.w.id then
				self.ctx.sound(if which == "ambush" then "ui.ring" else "alert.attacked")
			end
		end
		self.shown[which] = if show then pick.w.id else nil
		b.root.Visible = show
		if show then
			b.id = pick.w.id
			local send = math.floor(((me and me.troops) or 0) * 0.1)
			local waiting = now < self.sentUntil
			local wait = if b.sent then "SENT!" else `WAIT {math.ceil(self.sentUntil - now)}`
			if which == "ambush" then
				b.title.Text = if waiting then wait else "AMBUSH!"
				b.sub.Text = `{Format.renderTroops(send)} vs {Format.renderTroops(pick.w.guard)}`
				b.sub.TextColor3 = if send > pick.w.guard then Color3.fromHex("#D8FFB0") else Color3.fromHex("#FFE08A")
			else
				b.title.Text = if waiting then wait elseif pick.hunted then "RAIDERS!" else "DEFEND!"
				b.sub.Text = `{Format.renderTroops(pick.w.guard)} guards +{Format.renderTroops(send)}`
			end
			b.root.Position = UDim2.new(0.5, if both then (if which == "ambush" then 1 else -1) * (b.root.Size.X.Offset / 2 + 10) else 0, 1, if phone then -172 else -200)
		end
	end
end

function ExtrasOverlay._clear(self: any)
	self.newsQueue, self.newsUntil, self.holders = {}, 0, {}
	self.shown = {}
	if self.headlineTween then self.headlineTween:Cancel(); self.headlineTween = nil end
	self.headline.Visible = false
	self.sentUntil = 0
	for _, b in self.buttons or {} do
		if b.tween then b.tween:Cancel(); b.tween = nil end
		b.scale.Scale = 1
		b.root.Visible, b.id, b.sent = false, nil, false
	end
end

local function state_paused(self: any): boolean
	return self.ctx.state.paused == true
end

function ExtrasOverlay._news(self: any, extras: any)
	for _, n in extras.news do
		if n.n > self.newsSeen then
			self.newsSeen = n.n
			-- (what happens to others stays off your screen)
			if n.who == nil or table.find(n.who, self.ctx.state.you) then
				table.insert(self.newsQueue, n)
			end
			if #self.newsQueue > 3 then
				table.remove(self.newsQueue, 1)
			end
		end
	end
	-- Under a tip's card while one is open, and on a phone under the race bar
	-- (Bruno, 2026-12-25): it lay behind them.
	local y, tall = 0.2, self.gui.AbsoluteSize.Y
	local function under(panel: any, gap: number)
		if panel and panel.Visible and tall > 0 then
			y = math.max(y, (panel.AbsolutePosition.Y + panel.AbsoluteSize.Y - self.gui.AbsolutePosition.Y + gap) / tall)
		end
	end
	local hud = self.ctx.hud()
	if self.ctx.phone() and hud then
		under(hud.top, self.headline.TextBounds.Y / 2 + 8)
	end
	under(self.ctx.tip and self.ctx.tip(), self.headline.AbsoluteSize.Y / 2 + 6)
	if math.abs(self.headline.Position.Y.Scale - y) > 0.002 then
		self.headline.Position = UDim2.fromScale(0.5, y)
	end
	local now = os.clock()
	-- (they wait while the doctrine cards or a tip have the middle)
	if self.ctx.busy() then
		self.headline.Visible = false
		return
	end
	if now < self.newsUntil then
		return
	end
	local n = table.remove(self.newsQueue, 1)
	if n == nil then
		self.headline.Visible = false
		return
	end
	self.newsUntil = now + (if #self.newsQueue > 0 then 1.7 else 2.8)
	-- (the one it is about reads it as YOU, and as good news)
	local mine = n.mine ~= nil and n.me == self.ctx.state.you
	self.headline.Text = if mine then n.mine else n.text
	self.headline.TextColor3 = if mine then TONES.home else TONES[n.tone] or TONES.info
	if n.tone == "night" and n.n > 0 then
		self.ctx.sound("alert.night")
	end
	self.headline.Visible = state_paused(self) ~= true
	self.headlineScale.Scale = 0.9
	if self.headlineTween then self.headlineTween:Cancel() end
	self.headlineTween = TweenService:Create(self.headlineScale, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 })
	self.headlineTween:Play()
end

function ExtrasOverlay._frame(self: any)
	local ctx = self.ctx
	local state = ctx.state
	local extras = state.extras
	local renderer = ctx.renderer()
	local on = extras ~= nil and renderer ~= nil and renderer:isReady() and ctx.visible()
	if self.gui.Enabled ~= on then
		self.gui.Enabled = on
		if self.card then
			self.card.Visible = on
		end
		for _, b in self.buttons or {} do
			b.root.Visible = false
		end
	end
	if not on then
		return
	end
	local phone = ctx.phone()
	local night = extras.night
	-- (a won match has no more nights: the server stops them)
	local dark = night ~= nil and night.phase == "night" and state.winner == nil
	local mine = 0
	for _, w in extras.wonders do
		local before = self.holders[w.id]
		if before ~= nil and before ~= w.holder and w.holder ~= 0 then
			if before == state.you then
				local thief = state.players[w.holder]
				table.insert(self.newsQueue, 1, { n = 0, text = `YOU WERE ROBBED BY {string.upper(if thief then thief.displayName or thief.name else "SOMEONE")}! GET IT BACK!`, tone = "danger" })
				self.newsUntil = 0
				self.ctx.sound("alert.losing")
			elseif w.holder == state.you then
				self.ctx.sound("act.gold")
			end
		end
		self.holders[w.id] = w.holder
		if not w.moving and w.holder == state.you and w.holder ~= 0 then
			mine += 1
		end
	end

	-- The panel beside WORLD CONTROL.
	if self:_panel() then
		local left = if night then math.max(0, math.ceil((night.endsAt - state.tick) / 10)) else 0
		local over = state.winner ~= nil
		local caption, clock, clockInk = "", "", HudStyle.TEXT
		local held = mine
		local c = extras.countdown
		if c and not over then
			local you = c.holder == state.you
			local me, leader = state.players[state.you], state.players[c.holder]
			local ours = you or (me ~= nil and leader ~= nil and me.team ~= nil and me.team == leader.team)
			caption = if you then "YOU WIN IN" elseif ours then "WE WIN IN" else "THEY WIN IN"
			clock = tostring(math.max(0, math.ceil((c.endsAt - state.tick) / 10)))
			clockInk = if ours then HudStyle.GOOD else HudStyle.BAD
			-- The leader's count, not ours, while they're the one to stop.
			held = 0
			for _, w in extras.wonders do
				if w.holder == c.holder and not w.moving then
					held += 1
				end
			end
		elseif night and not over then
			clock = Kit.clock(left)
			clockInk = if dark or left <= 10 then HudStyle.BAD else HudStyle.TEXT
			-- By day the moon, by night what came with it.
			local pic = UiAssets.comic[if dark then NIGHT_PIC[night.kind] else "moon"]
			if self.nightPic.Image ~= pic then
				self.nightPic.Image = pic
			end
		end
		self.nightPic.Visible = clock ~= "" and caption == ""
		self.caption.Visible, self.caption.Text = caption ~= "", caption
		self.caption.TextColor3, self.nightText.TextColor3 = clockInk, clockInk
		self.nightText.Visible, self.nightText.Text = clock ~= "", clock
		self.wonderPic.Visible = #extras.wonders > 0 and not over
		self.wonderText.Visible = self.wonderPic.Visible
		self.wonderText.Text = `{held}/{extras.need}`
		self.card.Visible = not over and (clock ~= "" or #extras.wonders > 0)
	end
	self.headline.TextSize = if phone then 23 else 27
	self.headlineStroke.Thickness = if phone then 2.5 else 3
	self:_news(extras)
	self:_orders(extras, state:me())
end

function ExtrasOverlay.destroy(self: any)
	self.conn:Disconnect()
	self.snapshot:Disconnect()
	self.rebound:Disconnect()
	self:_clear()
	if self.keys then
		self.keys:Disconnect()
	end
	if self.card then
		self.card:Destroy()
	end
	for _, b in self.buttons or {} do
		b.root:Destroy()
	end
	self.gui:Destroy()
end

return ExtrasOverlay
