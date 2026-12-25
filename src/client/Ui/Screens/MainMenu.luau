--!strict
-- The main menu in the Comic War look (Bruno, 2026-12-24: style B;
-- art/ui-directions, "Main menu" and "Play: pick a map"): a painted world,
-- the title, and a few big things to press. One layout for phones and PCs,
-- in the mock-up's units (Ui/Comic), rebuilt when the screen changes size.
--   - top left   the title, clear of Roblox's buttons
--   - top right  your stars, music, settings
--   - left       PLAY (the big public match), SOLO, WITH FRIENDS; the
--                starter pack's starburst beside them while it is on offer
--   - bottom     SHOP, LOCKER, FLAGS, GENERAL; the Campaign Pass
--   - right      the other public matches
--   - the foot   "Fork of OpenFront ..." (LICENSING_PLAN: first screen),
--                which opens the credits
-- SOLO opens a page of its own: a map, how hard, START.
-- It only shows things and calls `actions`; MenuController owns the remotes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CreditsText = require(Shared.CreditsText)
local Catalog = require(Shared.Store.Catalog)
local MapCatalog = require(Shared.MapCatalog)
local MenuModel = require(Shared.MenuModel)

local Comic = require(script.Parent.Parent.Comic)
local Dossier = require(script.Parent.Parent.Dossier)
local Kit = require(script.Parent.Parent.Kit)
local CampaignPass = require(script.Parent.CampaignPass)
local UiAssets = require(script.Parent.Parent.UiAssets)

local at, px = Comic.at, Comic.px

local MainMenu = {}
MainMenu.__index = MainMenu

export type Actions = {
	startSolo: (mapFolder: string, difficulty: string) -> (),
	-- A private server's match for everyone on it (2026-11-23; the owner only).
	startPrivate: ((mapFolder: string, kind: string) -> ())?,
	joinQueue: (id: string) -> (),
	leaveQueue: () -> (),
	watchQueue: (id: string) -> (),
	openSettings: () -> (),
	-- The credits and licence window (the credits bar).
	openCredits: (() -> ())?,
	toggleMusic: () -> (),
	openArsenal: () -> (),
	-- The Shop on a shelf (2026-11-23; nil = Featured).
	openShop: ((tab: string?) -> ())?,
	openLocker: () -> (),
	openFlagShop: () -> (),
	openParty: () -> (),
	-- The starter pack's offer (the red tag under the stars note).
	openStarter: (() -> ())?,
	-- The launch event's free starter pack (the same tag, gold, while claimable).
	openGift: (() -> ())?,
	-- Conquest General's window (the gold-edged card under it).
	openGeneral: (() -> ())?,
	-- The Campaign Pass window (the card under General's).
	openPass: (() -> ())?,
}

-- A private match's modes, on the difficulty buttons (Easy, Medium, Hard).
local PRIVATE_KIND: { [string]: string } = { Easy = "ffa", Medium = "team", Hard = "blitz" }
local PRIVATE_LABEL: { [string]: string } = { ffa = "FREE FOR ALL", team = "TEAMS", blitz = "BLITZ" }

function MainMenu.new(host: Frame, root: any, actions: Actions)
	local self = setmetatable({
		actions = actions,
		host = host,
		root = root,
		connections = {} :: { RBXScriptConnection },
		queued = nil :: string?,
		lobbyAt = nil :: number?,
		soloMap = "World",
		soloTab = "featured",
		difficulty = "Medium",
		flagShopEndsAt = 0,
		flagId = nil :: string?,
		musicOn = true,
		builtFor = "",
	}, MainMenu)

	local frame = Kit.new("Frame", { Name = "MainMenu", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = host })
	self.frame = frame
	Dossier.preload()

	self:_build()
	table.insert(self.connections, root.Changed.Event:Connect(function()
		if self:_shape() ~= self.builtFor then
			self:_rebuild()
		end
	end))

	-- Countdowns tick locally between server updates.
	local acc = 0
	table.insert(self.connections, game:GetService("RunService").Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.25 then
			return
		end
		acc = 0
		self:_tick()
	end))
	return self
end

-- What the layout depends on.
function MainMenu._shape(self: any): string
	local r = self.root
	return `{r.compact},{math.round(r.width)},{math.round(r.height)},{math.round(r.topLeft)}`
end

function MainMenu._build(self: any)
	local actions = self.actions
	local phone = self.root.compact == true
	self.builtFor = self:_shape()
	local W, H = Comic.screen()
	local layer = Kit.new("Frame", { Name = "Layout", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = self.frame })
	self.layer = layer
	local M = 22 -- the side margin

	-- Europe, Africa and Asia: today's countries, one soft colour each, and open
	-- sea behind the title, the buttons and the match list. It stands still (Bruno, 2026-12-25: eight colours
	-- were a "sensory overload", and a slow drift steps a whole pixel at a time).
	local sea = Kit.new("Frame", { Name = "World", BackgroundColor3 = Color3.fromHex("#4CC2FF"), BorderSizePixel = 0, ClipsDescendants = true, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = at(W + 220, H + 60), ZIndex = 1, Parent = layer })
	local world = Kit.new("Frame", { Name = "Land", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.55), SizeConstraint = Enum.SizeConstraint.RelativeXX, Size = UDim2.fromScale(1, 0.5), Parent = sea })
	-- (the west a pixel over the east, so no seam shows)
	Comic.pic("world_e", { Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(0.5, 1), ScaleType = Enum.ScaleType.Stretch, Parent = world })
	-- (Greenland only on a PC, where it has room beside the title; Bruno)
	Comic.pic(if Dossier.phone() then "world_w" else "world_w_pc", { Size = UDim2.new(0.5, 1, 1, 0), ScaleType = Enum.ScaleType.Stretch, ZIndex = 2, Parent = world })

	-- The title.
	-- (a phone: right of Roblox's buttons; a PC: under them)
	local titleX = if phone then math.max(M, self.root.topLeft / Comic.unit()) else M + 2
	local size, top = if phone then 54 else 62, if phone then 10 else 44
	local title = Kit.new("Frame", { Name = "Title", BackgroundTransparency = 1, Position = at(titleX, top), Size = at(size * 4.6, size * 2), Rotation = -3, ZIndex = 3, Parent = layer })
	Comic.title({ Text = "CONQUER", TextColor3 = Comic.YELLOW, Position = at(0, 0), ZIndex = 2, Parent = title }, size, 5)
	Comic.title({ Text = "COUNTRIES!", TextColor3 = Comic.RED, Position = at(0, size * 0.88), ZIndex = 1, Parent = title }, size, 5)
	local playY = if phone then 138 else 178

	-- Stars, music, settings.
	local corner = Kit.new("Frame", { Name = "Corner", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -px(16), 0, px(12)), Size = UDim2.fromOffset(0, px(48)), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 4, Parent = layer })
	Kit.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, px(10)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = corner })
	local _, stars = Comic.counter("star", "...", { LayoutOrder = 1, Parent = corner })
	self.starsText = stars
	local music = Comic.plate("white", 48, { Name = "Music", LayoutOrder = 2, Size = at(54, 48), Parent = corner }, actions.toggleMusic)
	Kit.glyph("music", { ImageColor3 = Comic.INK, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = at(26, 26), Parent = music.body })
	self.music = music
	self:setMusicOn(self.musicOn)
	local gear = Comic.plate("white", 48, { Name = "Settings", LayoutOrder = 3, Size = at(54, 48), Parent = corner }, actions.openSettings)
	Comic.pic("gear", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = at(34, 34), Parent = gear.body })

	-- PLAY: the big public match, and what it is doing now.
	local play = Comic.plate("tom", 104, { Name = "Play", Position = at(M, playY), Size = at(410, 104), ZIndex = 3, Parent = layer }, function()
		if self.privateMode or self.front == nil then
			self:showSolo(true)
		else
			self:_press(self.front)
		end
	end)
	self.play = play
	self.playText = Comic.follow(Comic.title({ Name = "Word", Text = "PLAY", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), ZIndex = 2, Parent = play.body }, 62), play)
	self.playLine = Comic.follow(Comic.small({ Name = "Line", Text = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.82), ZIndex = 2, Parent = play.body }, 15), play)
	Comic.button("SOLO", "navy", 25, 56, { Name = "Solo", Position = at(M, playY + 116), Size = at(130, 56), ZIndex = 3, Parent = layer }, function()
		self:showSolo(true)
	end)
	Comic.button("WITH FRIENDS", "navy", 25, 56, { Name = "Friends", Position = at(M + 142, playY + 116), Size = at(268, 56), ZIndex = 3, Parent = layer }, actions.openParty)
	self.partyText = Comic.small({ Name = "Squad", Text = "", TextColor3 = Color3.new(1, 1, 1), Position = at(M + 4, playY + 179), Visible = false, ZIndex = 3, Parent = layer }, 14, 2.5)

	-- The four doors, each its own colour; one tag at a time (_paintTag).
	local foot, tall, gap = 34, 94, 10
	local tileW = math.min(116, (W - 2 * M - 230 - 3 * gap) / 4)
	local function door(i: number, name: string, text: string, pic: string, tone: string, press: () -> ()): (Comic.Button, TextLabel)
		local b = Comic.plate(tone, tall, { Name = name, Position = at(M + (i - 1) * (tileW + gap), H - foot - tall), Size = at(tileW, tall), ZIndex = 3, Parent = layer }, press)
		Comic.pic(pic, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, px(8)), Size = at(52, 52), ZIndex = 2, Parent = b.body })
		local label = Comic.follow(Comic.title({ Name = "Name", Text = text, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.81), ZIndex = 2, Parent = b.body }, 19), b)
		return b, label
	end
	self.tags = {}
	local function tagOn(key: string, b: Comic.Button, text: string, tone: string)
		local f, label = Comic.sticker(text, tone, { Position = UDim2.new(1, -px(20), 0, px(2)), Visible = false, Parent = b.body })
		self.tags[key] = { frame = f, label = label }
	end
	local shop = door(1, "Shop", "SHOP", "crate_open", "sun", function()
		if actions.openShop then
			actions.openShop(nil)
		else
			actions.openArsenal()
		end
	end)
	tagOn("shop", shop, `-{math.round(Catalog.DEAL.off * 100)}%`, "tom")
	local locker = door(2, "Crates", "LOCKER", "crate_closed", "plum", actions.openLocker)
	tagOn("locker", locker, "FREE!", "leaf")
	door(3, "FlagShop", "FLAGS", "flag", "tom", actions.openFlagShop)
	local pass, passName = door(4, "PassCard", "CAMPAIGN", "trophy", "leaf", function()
		if actions.openPass then
			actions.openPass()
		end
	end)
	tagOn("pass", pass, "", "tom")
	self.pass = { root = pass.root, name = passName }

	-- The other public matches, at the foot (behind one button for an hour;
	-- Bruno, 2026-12-24: "leave it how it was before").
	self.reports = {}
	local listW, slimH = 300, if phone then 50 else 42
	for i = 1, 3 do
		local r: any = nil
		local b = Comic.plate("paper", slimH, { Name = `Match{i}`, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -px(M), 1, -px(foot + (3 - i) * (slimH + 9))), Size = at(listW, slimH), Visible = false, ZIndex = 3, Parent = layer }, function()
			self:_press(r.data)
		end)
		local icon = Comic.pic("swords", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, px(12), 0.5, 0), Size = at(30, 30), ZIndex = 2, Parent = b.body })
		local name = Comic.follow(Comic.title({ Name = "Name", Text = "", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, px(48), 0.5, 0), ZIndex = 2, Parent = b.body }, 19), b)
		local count = Comic.follow(Comic.small({ Name = "Count", Text = "", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -px(16), 0.5, 0), ZIndex = 2, Parent = b.body }, 14), b)
		r = { root = b.root, plate = b, icon = icon, name = name, count = count, data = nil :: any }
		self.reports[i] = r
	end

	-- A launch gift's starburst, while one runs. (The starter pack waits in
	-- the Shop: the menu stays calm.)
	local burst = Kit.new("TextButton", { Name = "StarterTag", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = at(M + 410 + (if phone then 12 else 100), playY + (if phone then 48 else 56)), Size = at(if phone then 122 else 172, if phone then 122 else 172), Rotation = 7, Visible = false, ZIndex = 4, Parent = layer })
	local star = Comic.pic("burst", { Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = burst })
	Comic.pic("gift", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.fromScale(0.36, 0.36), ZIndex = 2, Parent = burst })
	self.starterTitle = Comic.title({ Text = "STARTER PACK", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.6), ZIndex = 2, Parent = burst }, if phone then 15 else 20)
	self.starterTimer = Comic.small({ Text = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.73), ZIndex = 2, Parent = burst }, if phone then 10 else 13)
	Dossier.clicky(burst, 1.06)
	burst.Activated:Connect(function()
		Dossier.click()
		local view = self.lastView
		if view and view.gift == "claimable" then
			if actions.openGift then
				actions.openGift()
			end
		elseif actions.openStarter then
			actions.openStarter()
		end
	end)
	self.starterTag, self.starterBurst = burst, star

	-- The credits line (LICENSING_PLAN 7(b) and 7(c); CC BY-SA attribution),
	-- which opens the credits and source window (Bruno, 2026-11-08).
	local bar = Kit.new("TextButton", { Name = "Credits", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, px(28)), ZIndex = 3, Parent = layer })
	Comic.small({ Text = CreditsText.BAR, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, px(M + 2), 0.5, px(1)), Parent = bar }, 12)
	bar.Activated:Connect(function()
		if Kit.covered(bar) then
			return
		end
		Dossier.thud()
		if actions.openCredits then
			actions.openCredits()
		end
	end)
end

-- Builds the layout again and puts back what the screen was showing.
function MainMenu._rebuild(self: any)
	local party = self.partyText.Text
	local solo = self.solo ~= nil
	self:showSolo(false)
	self.layer:Destroy()
	self:_build()
	self.partyText.Text = party
	if self.lastView then
		self:setProfile(self.lastView)
	end
	if self.lastRows then
		self:setLobbies(self.lastRows, self.queued, self.queueState)
	end
	self:_tick()
	if solo then
		self:showSolo(true)
	end
end

-- SOLO's page: the maps, how hard, START. (On a private server its owner's
-- PLAY opens it too, and the buttons pick the mode; Bruno, 2026-11-23.)
function MainMenu.showSolo(self: any, on: boolean)
	if self.solo then
		local old = self.solo
		self.solo = nil
		old.window.close()
	end
	if not on then
		return
	end
	local tabs = MapCatalog.tabs()
	local solo: any = { cards = {}, chips = {} }
	local w, _ = Comic.window(self.frame, "PICK A MAP", "globe", { list = tabs :: any, on = self.soloTab, pick = function(id: string)
		self.soloTab = id
		self:_fillMaps()
	end }, function()
		if self.solo == solo then
			self.solo = nil
		end
	end)
	solo.window = w
	self.solo = solo
	local footH = 58
	-- (cards about 270 units wide: two rows and a peek at the third)
	solo.columns = math.clamp(math.round((w.width - 12) / 262), 2, 5)
	solo.grid = Kit.scroll({ Name = "Maps", Position = at(-6, -4), Size = at(w.width + 12, w.height - footH - 6), ScrollBarThickness = px(7), ScrollBarImageColor3 = Comic.INK, Parent = w.body })
	local gap = 12
	solo.cellW = (w.width - 12 - (solo.columns - 1) * gap) / solo.columns
	Kit.new("UIGridLayout", { CellSize = at(solo.cellW, solo.cellW * 0.6), CellPadding = at(gap, gap), SortOrder = Enum.SortOrder.LayoutOrder, Parent = solo.grid })
	Kit.new("UIPadding", { PaddingTop = UDim.new(0, px(5)), PaddingLeft = UDim.new(0, px(6)), PaddingBottom = UDim.new(0, px(10)), Parent = solo.grid })

	local n = #MenuModel.DIFFICULTIES
	local startW = math.min(210, w.width * 0.3)
	local chipW = (w.width - startW - n * 10) / n
	for i, d in MenuModel.DIFFICULTIES do
		local b, label = Comic.button("", "white", 21, 48, { Name = d, Position = at((i - 1) * (chipW + 10), w.height - 52), Size = at(chipW, 48), Parent = w.body }, function()
			if self.privateMode then
				self.privateKind = PRIVATE_KIND[d] or self.privateKind
			else
				self.difficulty = d
			end
			self:_refreshSolo()
		end)
		solo.chips[d] = { plate = b, label = label }
	end
	Comic.button("START", "tom", 36, footH, { Name = "Start", Position = at(w.width - startW, w.height - footH), Size = at(startW, footH), Parent = w.body }, function()
		local actions = self.actions
		if self.privateMode and actions.startPrivate then
			actions.startPrivate(self.soloMap, self.privateKind or "ffa")
		else
			actions.startSolo(self.soloMap, self.difficulty)
		end
	end)
	Comic.small({ Text = "Maps from OpenFront, CC BY-SA 4.0", Position = at(0, w.height + 1), Parent = w.body }, 10)
	self:_fillMaps()
end

function MainMenu._fillMaps(self: any)
	local solo = self.solo
	if solo == nil then
		return
	end
	for _, child in solo.grid:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	solo.cards = {}
	solo.grid.CanvasPosition = Vector2.zero
	for i, entry in MapCatalog.inTab(self.soloTab) do
		local tone = Comic.TONE[({ "sky", "tang", "leaf", "plum", "tom" })[(i - 1) % 5 + 1]]
		local cell = Kit.new("Frame", { Name = entry.folder, BackgroundTransparency = 1, LayoutOrder = i, Parent = solo.grid })
		local card, look = Comic.card("TextButton", "paper", { Name = "Card", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, -px(2), 0.5, -px(2)), Size = UDim2.new(1, -px(6), 1, -px(6)), Parent = cell }, 4)
		local ink = math.max(2, px(4))
		local nameH = px(30)
		Comic.map(entry.folder, { Position = UDim2.fromOffset(ink, ink), Size = UDim2.new(1, -2 * ink, 1, -nameH - 2 * ink), ZIndex = 4, Parent = card })
		local strip = Kit.new("Frame", { Name = "Strip", BackgroundColor3 = tone.base, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, ink, 1, -ink), Size = UDim2.new(1, -2 * ink, 0, nameH), ZIndex = 5, Parent = card })
		local name = Comic.title({ Text = string.upper(entry.name), TextColor3 = tone.ink, TextTruncate = Enum.TextTruncate.AtEnd, TextXAlignment = Enum.TextXAlignment.Center, AutomaticSize = Enum.AutomaticSize.None, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -px(12), 1, 0), Parent = strip }, 22)
		local edge = Kit.new("UIStroke", { Color = Comic.RED, Thickness = px(6), LineJoinMode = Enum.LineJoinMode.Miter, Enabled = false, Parent = card:FindFirstChild("Edge") })
		local tick, _ = Comic.sticker("THIS ONE!", "tom", { Position = UDim2.new(1, -px(44), 0, px(8)), Visible = false, Parent = card })
		solo.cards[entry.folder] = { edge = edge, tick = tick, name = name, look = look }
		Dossier.clicky(card, 1.03)
		card.Activated:Connect(function()
			Dossier.click()
			self.soloMap = entry.folder
			self:_refreshSolo()
		end)
	end
	self:_refreshSolo()
end

function MainMenu._refreshSolo(self: any)
	local solo = self.solo
	if solo == nil then
		return
	end
	for folder, card in solo.cards do
		local on = folder == self.soloMap
		card.edge.Enabled = on
		card.tick.Visible = on
	end
	local private = self.privateMode == true
	for d, chip in solo.chips do
		local kind = PRIVATE_KIND[d]
		local on = if private then kind == (self.privateKind or "ffa") else d == self.difficulty
		chip.plate.root.Visible = not private or kind ~= nil
		chip.label.Text = if private and kind then PRIVATE_LABEL[kind] else string.upper(MenuModel.difficultyName(d))
		chip.plate.setTone(if on then "leaf" else "white")
	end
end

function MainMenu.setPrivateMode(self: any, on: boolean)
	self.privateMode = on
	self.privateKind = self.privateKind or "ffa"
	self:_refreshSolo()
	self:_tick()
end

function MainMenu._press(self: any, row: any)
	if row == nil then
		return
	end
	if row.live then
		self.actions.watchQueue(row.id)
	elseif self.queued == row.id then
		self.actions.leaveQueue()
	else
		self.actions.joinQueue(row.id)
	end
end

-- Public match rows from the server ({ rows, queued, queueState }). The
-- World queue is PLAY; the others are the plates at the right.
-- `state`: "line" (every match full: finding a seat), "joining" (on the way
-- to the match's server) or "waiting" (seated, for the start).
function MainMenu.setLobbies(self: any, rows: { any }, queued: string?, state: string?)
	self.lastRows = rows
	self.queued = queued
	self.queueState = state
	self.lobbyAt = os.clock()
	local featured = nil
	for _, row in rows do
		if row.id == "world" then
			featured = row
		end
	end
	featured = featured or rows[1]
	self.front = featured
	local others = {}
	for _, row in rows do
		if row ~= featured then
			table.insert(others, row)
		end
	end
	for i, r in self.reports do
		r.data = others[i]
	end
	self:_tick()
end

-- Seconds left on a row's countdown.
function MainMenu._seconds(self: any, row: any): number?
	local since = os.clock() - (self.lobbyAt or os.clock())
	return if row.seconds then math.max(0, row.seconds - since) else nil
end

-- What a match I'm in the queue of is doing, or nil.
function MainMenu._mine(self: any, row: any): string?
	if self.queued ~= row.id then
		return nil
	end
	local seconds = self:_seconds(row)
	return if self.queueState == "line"
		then "Finding you a seat..."
		elseif self.queueState == "joining" then "Joining the match..."
		elseif seconds then `Starts in {Kit.clock(seconds)}`
		else "Waiting for players..."
end

function MainMenu._paintPlay(self: any)
	local row = self.front
	local mine = if row then self:_mine(row) else nil
	local text, line = "PLAY", ""
	if self.privateMode then
		line = "Set up a match for everyone here"
	elseif row and mine then
		text, line = "LEAVE", mine
	elseif row then
		local seconds = self:_seconds(row)
		line = if row.live then `{row.mapName} is on: tap to watch` else `{row.mapName}: {row.players}/{row.capacity} players` .. (if seconds then `, starts in {Kit.clock(seconds)}` else "")
	end
	self.playText.Text, self.playLine.Text = text, line
	local tone = if mine then "sun" else "tom"
	if self.play.tone() ~= tone then
		self.play.setTone(tone)
	end
end

function MainMenu._paintReport(self: any, r: any)
	local row = r.data
	r.root.Visible = row ~= nil
	if row == nil then
		return
	end
	local mine = self:_mine(row)
	local seconds = self:_seconds(row)
	r.icon.Image = UiAssets.comic[if row.mode then "friends" elseif row.minutes then "lightning" else "swords"]
	r.name.Text = if mine then "LEAVE" elseif row.mode then string.upper(row.mode) elseif row.minutes then `{string.upper(row.mapName)} BLITZ` else string.upper(row.mapName)
	r.count.Text = if mine then mine elseif row.live then "Watch" elseif seconds then Kit.clock(seconds) else `{row.players}/{row.capacity}`
	local tone = if mine then "sun" else "paper"
	if r.plate.tone() ~= tone then
		r.plate.setTone(tone)
	end
end

function MainMenu._tick(self: any)
	self:_paintPlay()
	for _, r in self.reports do
		self:_paintReport(r)
	end
	self.partyText.Visible = self.partyText.Text ~= ""
	if self.dealDay ~= nil and os.time() // 86400 ~= self.dealDay then
		self:_paintDeal()
	end
	if self.giftEndsAt then
		self.starterTimer.Text = `FREE! {Kit.days(math.max(0, self.giftEndsAt - os.time()))}`
	elseif self.starterEndsAt then
		self.starterTimer.Text = `Ends in {Kit.clock(math.max(0, self.starterEndsAt - os.time()))}`
	end
	-- (one thing here wiggles now and then: the offer)
	if self.starterTag.Visible then
		local t = os.clock() % 5
		self.starterTag.Rotation = 7 + (if t < 0.75 then 7 * math.sin(t * 25) else 0)
	end
end

-- The doors' one tag (again at midnight UTC, when the deal changes).
function MainMenu._paintDeal(self: any)
	local view = self.lastView
	if view == nil then
		return
	end
	local mine = {}
	for _, id in view.owned or {} do
		mine[id] = true
	end
	local player = Players.LocalPlayer
	self.dealDay = os.time() // 86400
	-- One tag at a time: something free, then rewards waiting, then a deal.
	local show = if view.freeCrate == true
		then "locker"
		elseif (self.waiting or 0) > 0 then "pass"
		elseif Catalog.todaysDeal(if player then player.UserId else 0, os.time(), mine, view.dealDay) ~= nil then "shop"
		else nil
	for key, tag in self.tags do
		tag.frame.Visible = key == show
	end
	self.tags.pass.label.Text = tostring(self.waiting or 0)
end

-- How many tiers up to `tier` aren't claimed yet.
local function unclaimed(claimed: { number }, tier: number): number
	local n = 0
	for t = 1, tier do
		if table.find(claimed, t) == nil then
			n += 1
		end
	end
	return n
end

-- The player's profile view.
function MainMenu.setProfile(self: any, view: { [string]: any })
	self.lastView = view
	self.starsText.Text = Kit.commas(view.stars or 0)
	-- The starter pack: "ready" (not started: NEW) or "active" (counting);
	-- during a launch event, its free claim instead.
	local gift = view.gift == "claimable"
	self.starterTag.Visible = gift
	self.starterBurst.ImageColor3 = if gift then Comic.TONE.leaf.base else Comic.YELLOW
	self.starterTitle.Text = if gift then "FREE GIFT!" else "STARTER PACK"
	self.giftEndsAt = if gift and view.giftLeft then os.time() + view.giftLeft else nil
	self.starterEndsAt = if view.starter == "active" and view.starterLeft then os.time() + view.starterLeft else nil
	self.starterTimer.Text = if gift then "FREE!" elseif view.starter == "ready" then "New!" else ""
	local pass = view.pass
	self.pass.root.Visible = pass ~= nil
	self.waiting = 0
	if pass then
		local tier = math.min(30, pass.xp // 1000)
		self.waiting = unclaimed(pass.free, tier) + (if pass.premium == true then unclaimed(pass.paid, tier) else 0)
		self.pass.name.Text = CampaignPass.title(pass.season)
	end
	self:_paintDeal()
end

-- The sound button goes grey while music is off.
function MainMenu.setMusicOn(self: any, on: boolean)
	self.musicOn = on
	if self.music then
		self.music.setTone(if on then "white" else "off")
	end
end

-- The flag shop's next rotation (os.time of the next UTC midnight) and the
-- event it is running, if any.
function MainMenu.setFlagShop(self: any, newAt: number, eventName: string?)
	self.flagShopEndsAt = newAt
	self.flagEventName = eventName
end

-- The flag on offer.
function MainMenu.setFlagCard(self: any, flagId: string)
	self.flagId = flagId
end

function MainMenu.setVisible(self: any, visible: boolean)
	self.frame.Visible = visible
	if visible then
		self:showSolo(false)
	end
end

function MainMenu.destroy(self: any)
	for _, c in self.connections do
		c:Disconnect()
	end
	self:showSolo(false)
	self.frame:Destroy()
end

return MainMenu
