--!strict
-- The in-match HUD on the 1920x1080 canvas, in the classified-dossier look
-- after Bruno's reference (2026-10-27, docs/design/dossier-ui/hud-reference.png):
-- framed manila plaques on dark riveted rails, a pinned paper leaderboard,
-- paper notes and cards. OpenFront's in-game information, laid out as before
-- (docs/design/rofront-ui-pass.md, screen 16). Reads the confirmed
-- ClientState only; actions go out through the callbacks the client adapter
-- supplies.
--   - top-left icon row: music, how to play, leaderboard, fit the map,
--     settings, pause (solo), exit
--   - top centre: PROTECTED (spawn immunity) or the match clock, and WORLD
--     CONTROL: your share, the leader's (crown) and the goal marker
--   - top right: your rank pill, which opens the leaderboard (Tab); the
--     attacks list under it, with retreat
--   - left: notifications (EventsDisplay lines and diplomacy), repeats
--     collapse to "x3", danger lines stay longer
--   - the hover card: who owns the land under the mouse, its terrain, and
--     what a click would do
--   - one bottom command bar: you, troops and their growth, the attack share
--     chips with "Sends N troops", gold and its rate, build slots 1-0
--     (OfActions draws them in `slotsHost`) and the SHOP button
--   - the spawn prompt, the pause menu (solo) and the win / death card
-- Information sources (OpenFront v0.35.2, src/client/hud/layers):
--   ControlPanel.ts  troop rate, troops/max, gold, attack ratio (default 20%)
--   GameLeftSidebar/PlayerStats  leaderboard (# · name · land % · gold · troops)
--   AttacksDisplay.ts  outgoing/incoming attacks with retreat
--   SpawnTimer.ts / WinModal.ts / EventsDisplay.ts / GameRightSidebar.ts
-- The leaderboard refreshes once a second (GameLeftSidebar's tick interval);
-- clicking a row flies the camera to that player (GoToPlayerEvent).

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local OF = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("OpenFront")
local Config = require(OF.Config)
local DetMath = require(OF.DetMath)
local Format = require(OF.Format)
local HudModel = require(OF.HudModel)
local Lang = require(OF.Lang)
local ResultModel = require(OF.ResultModel)
local Catalog = require(ReplicatedStorage.Shared.Store.Catalog)
local MenuModel = require(ReplicatedStorage.Shared.MenuModel)

local Dossier = require(script.Parent.Parent.Dossier)
local HudStyle = require(script.Parent.Parent.HudStyle)
local Kit = require(script.Parent.Parent.Kit)
local LivePrices = require(script.Parent.Parent.LivePrices)
local Theme = require(script.Parent.Parent.Theme)
local UiAssets = require(script.Parent.Parent.UiAssets)

local C = Theme.color
local F = Theme.font
local W = HudStyle.WASH

-- Style B (Bruno, 2026-11-24): the HUD is dark panels with light words.
local INK = HudStyle.TEXT
local INK_SOFT = HudStyle.MUTED
local GOOD = HudStyle.GOOD
local GOOD_LIGHT = HudStyle.GOOD
local RED = HudStyle.BAD
local GOLD_INK = HudStyle.GOLD
local INSET = HudStyle.INSET

-- Condensed caps and typewriter lines, light by default on the dark HUD.
local function stencil(props: { [string]: any }): TextLabel
	if props.TextColor3 == nil then
		props.TextColor3 = INK
	end
	return Dossier.stencil(props)
end
local function typed(props: { [string]: any }): TextLabel
	if props.TextColor3 == nil then
		props.TextColor3 = HudStyle.SOFT
	end
	return Dossier.typed(props)
end

local Comic = require(script.Parent.Parent.Comic)
local ResultPage = require(script.Parent.ResultPage)

local OfHud = {}

-- Plays a HUD sound when the client gave a player.
local function cue(self: any, key: string)
	if self.actions.sound then
		self.actions.sound(key)
	end
end
OfHud.__index = OfHud

export type Actions = {
	-- In-match boosts (2026-11-23): use a credit, else prompt the product.
	useBoost: ((which: string, tile: number?) -> ())?,
	-- For the funnels: an offer to buy came up in the match; the ad button.
	offered: (() -> ())?,
	adShown: (() -> ())?,
	-- A HUD sound by sound board key (Ui/OpenFront/SoundPicks).
	sound: ((key: string) -> ())?,
	cancelAttack: (attackID: string) -> (),
	cancelBoat: ((unitID: number) -> ())?,
	backToMenu: () -> (),
	goToPlayer: ((smallID: number) -> ())?,
	togglePause: (paused: boolean) -> (),
	restartSolo: (() -> ())?,
	playAgain: (() -> ())?, -- a public match's PLAY AGAIN (the next of its kind)
	fitMap: (() -> ())?,
	openHowToPlay: (() -> ())?,
	openSettings: (() -> ())?,
	toggleMusic: (() -> ())?,
	openShop: (() -> ())?,
	-- The Locker (the result card's free crate line).
	openLocker: (() -> ())?,
	-- The territory colour of a player (the renderer's palette), if known.
	playerColor: ((smallID: number) -> Color3?)?,
	-- The tile under the mouse and its terrain byte, if over the map.
	hoverTile: (() -> (number?, number?))?,
	-- The chosen build type (a click builds it), if any.
	chosenBuild: (() -> string?)?,
	-- Conquest's Arsenal: call Reinforcements (the reinforce intent).
	reinforce: (() -> ())?,
	takeover: (() -> ())?, -- the Arsenal's Takeover
	watchAd: (() -> ())?, -- the result card's stars for a rewarded video ad
}

local BOARD_ROWS = 10
local BOARD_INTERVAL = 1 -- seconds (GameLeftSidebar.getTickIntervalMs)
local DEFAULT_RATIO = 0.2 -- ControlPanel.ts attackRatio default
local CHIPS = { 0.1, 0.2, 0.35, 0.5, 0.75 }
local NOTE_SECONDS = 8
local DANGER_SECONDS = 14
-- 2026-11-10 review: five wide slips covered the Atlantic and Europe, and a
-- line that kept repeating stayed for minutes.
local MAX_NOTES = 2
local NOTE_LIFE = 20 -- seconds a repeating line may stay at most
local SPAWN_SEGMENTS = 16 -- the deploying dial's ring
local EXPAND_NOTE_TICKS = 150 -- how long EXPAND NOW waits for a first expansion (10 a second)
-- In few groups (Bruno, 2026-12-24: "smaller and a bit more organized"): one
-- line along the top, one along the foot, a picture on every part instead of
-- headings. HUD_MAX brings them back up where the screen has room: at 1 they
-- were "way too small now".
local BAR_W = 1650
local BAR_H = 92
local TOP_H = 54 -- the top line's panels
-- How far the HUD may grow on wide screens (Bruno, 2026-10-27: roomier).
local HUD_MAX = 1.33
-- How big a phone's match HUD is drawn (Bruno, 2026-10-27: smaller, for
-- more map).
local PHONE_HUD = 0.8
-- The top row (icons, rank pill, attacks) is smaller still, for the race bar.
local PHONE_TOP = PHONE_HUD * 0.85

-- Config.ts troopIncreaseRate for a human, from the replicated troops and cap.
local function troopRate(troops: number, max: number): number
	if max <= 0 then
		return 0
	end
	local toAdd = (10 + DetMath.pow(troops, 0.73) / 4) * (1 - troops / max)
	return math.min(troops + toAdd, max) - troops
end

-- OpenFront's terrain classes from a terrain byte (land bit 7, magnitude 0..4).
local function terrainName(byte: number?): string?
	if byte == nil then
		return nil
	end
	if bit32.band(byte, 0x80) == 0 then
		return if bit32.band(byte, 0x20) ~= 0 then "Ocean" else "Lake"
	end
	local mag = bit32.band(byte, 0x1f)
	return if mag < 10 then "Plains" elseif mag < 20 then "Highland" else "Mountain"
end

-- A card over the map (notes, the hover card): a dark panel, edged.
local function paper(props: { [string]: any }): ImageLabel
	local p = Kit.new("ImageLabel", Dossier.merge({ BackgroundColor3 = HudStyle.BG, BorderSizePixel = 0, Image = "" }, props)) :: ImageLabel
	Kit.corner(6).Parent = p
	Kit.stroke(HudStyle.EDGE, 3, 0).Parent = p
	HudStyle.shadow(p, 4)
	return p
end

-- The style-B panels' header height and corner radius (the mock-up's 24 and
-- 12 at the bar's 0.7 scale).
local HEAD = 34
local RADIUS = 16

function OfHud.new(state: any, host: Frame, root: any, actions: Actions)
	local self: any = setmetatable({
		state = state,
		actions = actions,
		root = root,
		ratio = DEFAULT_RATIO,
		boardAt = 0,
		boardOpen = false,
		incomingBoats = {} :: { [number]: boolean },
		attackRows = {} :: { [string]: any },
		-- Game feel: counting numbers, flashes' base colours, retreats pressed
		-- but not yet confirmed (row key -> os.clock()).
		counters = {} :: { [string]: any },
		flashBase = {} :: { [Instance]: Color3 },
		recalling = {} :: { [string]: number },
		countConn = nil :: RBXScriptConnection?,
		notes = {} :: { any },
		connections = {} :: { RBXScriptConnection },
		inMatch = false,
		pauseModal = nil :: any,
	}, OfHud)

	local match = Kit.new("Frame", { Name = "Hud", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = host })
	self.match = match
	local function hold(c: any)
		table.insert(self.connections, c)
	end

	-- Top-left icon row ------------------------------------------------------------
	-- Style B: square tiles, each tinted by what it opens; pause green and
	-- leave red.
	local icons = Kit.new("Frame", { Name = "Icons", BackgroundTransparency = 1, Position = UDim2.fromOffset(root.topLeft, 12), Size = UDim2.fromOffset(500, 46), Parent = match })
	Kit.list(Enum.FillDirection.Horizontal, 8).Parent = icons
	local function iconButton(name: string, order: number, tip: string, fn: (() -> ())?, tint: string, hot: string?): TextButton
		local b = HudStyle.iconButton(name, Color3.fromHex(tint), { LayoutOrder = order, Parent = icons }, if hot then Color3.fromHex(hot) else nil)
		if fn then
			b.Activated:Connect(fn)
			-- Taller on a phone; as wide as the row's spacing allows (audit F12).
			Dossier.hitPad(b, fn, 54, nil)
		end
		Kit.tip(b, function(card)
			Kit.text({ Text = tip, FontFace = F.uiBold, Parent = card })
		end)
		return b
	end
	self.icons = icons
	self.musicIcon = iconButton("music", 1, "Music", actions.toggleMusic, "#22343F")
	self.musicSlash = Kit.slash(self.musicIcon)
	iconButton("question", 2, "How to play (H)", actions.openHowToPlay, "#2E5A36")
	-- (music, how to play and the leaderboard are in Settings and the rank
	-- plate; their keys still work)
	self.boardIcon = iconButton("leaderboard", 3, "Leaderboard (Tab)", function()
		self:_setBoardOpen(not self.boardOpen)
	end, "#5A4612")
	iconButton("globe", 4, "Show the whole map", actions.fitMap, "#165A5A")
	iconButton("settings", 5, "Settings", actions.openSettings, "#264B78")
	self.pauseButton = iconButton("pause", 6, "Pause", function()
		actions.togglePause(not state.paused)
	end, "#17A34A", "#17A34A")
	iconButton("exit", 7, "Leave the match", function()
		self:_confirmLeave()
	end, "#F2261E", "#F2261E")
	self.musicIcon.Visible, self.boardIcon.Visible = false, false
	for _, b in icons:GetChildren() do
		local painted = ({ globe = "globe", settings = "gear" } :: { [string]: string })[b.Name]
		if b.Name == "question" then
			(b :: GuiObject).Visible = false
		elseif painted then
			(b:FindFirstChild("Icon") :: ImageLabel).Visible = false
			Comic.pic(painted, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(36, 36), Parent = b })
		end
	end
	hold(root.Changed.Event:Connect(function()
		icons.Position = UDim2.fromOffset(root.topLeft, 12)
	end))

	-- Top centre: protection or clock, and world control -----------------------------
	-- One line: the time; the race to the goal (you, the bar, whoever leads,
	-- the goal); and what the wonders and the night add (ExtrasOverlay).
	local top = Kit.new("Frame", { Name = "TopBar", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10), Size = UDim2.fromOffset(0, TOP_H), AutomaticSize = Enum.AutomaticSize.X, Parent = match })
	self.top = top
	Kit.list(Enum.FillDirection.Horizontal, 14, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center).Parent = top
	local inset = HudStyle.panel("Frame", { Name = "Clock", Size = UDim2.fromOffset(124, TOP_H), LayoutOrder = 1, Parent = top }, RADIUS)
	self.clockHead = nil
	self.clockIcon = Kit.glyph("clock", { Name = "Icon", ImageColor3 = INK, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), Size = UDim2.fromOffset(28, 28), Parent = inset })
	self.clockCaption = Kit.label({ Text = "", Parent = nil })
	self.clockText = Kit.label({ Name = "Time", Text = "0:00", FontFace = F.stencil, TextSize = 34, TextColor3 = GOOD_LIGHT, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 48, 0.5, 0), Parent = inset })
	self.clockInset = inset
	local world = HudStyle.panel("Frame", { Name = "World", Size = UDim2.fromOffset(610, TOP_H), LayoutOrder = 2, Parent = top }, RADIUS)
	local mid = TOP_H / 2
	self.mySwatch = Kit.new("Frame", { BackgroundColor3 = C.red, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(14, mid), Size = UDim2.fromOffset(20, 20), Parent = world })
	Kit.stroke(HudStyle.EDGE, 2, 0).Parent = self.mySwatch
	self.myShare = Kit.label({ Text = "You 0%", FontFace = F.stencil, TextSize = 23, TextColor3 = INK, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(42, mid), Parent = world })
	-- Your share fills the bar in your colour, the leader's is the paler fill
	-- behind with a tick at its end, and the goal is a bold line.
	local race = Kit.new("Frame", { Name = "Race", BackgroundColor3 = INSET, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(152, mid), Size = UDim2.fromOffset(230, 18), Parent = world })
	Kit.stroke(HudStyle.EDGE, 2.5, 0).Parent = race
	self.leaderFill = Kit.new("Frame", { BackgroundColor3 = Color3.fromHex("#8D8876"), BackgroundTransparency = 0.35, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = race })
	self.myFill = Kit.new("Frame", { BackgroundColor3 = C.red, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 2, Parent = race })
	self.leaderTick = Kit.new("Frame", { BackgroundColor3 = HudStyle.TEXT, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(0, 4, 1, 6), ZIndex = 3, Parent = race })
	self.goalMark = Kit.new("Frame", { BackgroundColor3 = HudStyle.BAD, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.8, 0.5), Size = UDim2.new(0, 5, 1, 10), ZIndex = 4, Parent = race })
	self.goalText = Kit.label({ Text = "GOAL 80%", FontFace = F.stencil, TextSize = 19, TextColor3 = HudStyle.BAD, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(392, mid), Parent = world })
	local leaderRow = Kit.new("Frame", { Name = "Leader", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0, mid), Size = UDim2.fromOffset(126, 26), ClipsDescendants = true, Parent = world })
	Kit.list(Enum.FillDirection.Horizontal, 5, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center).Parent = leaderRow
	self.leaderCrown = Comic.pic("crown", { Size = UDim2.fromOffset(26, 26), LayoutOrder = 1, Parent = leaderRow })
	self.leaderSwatch = Kit.new("Frame", { BackgroundColor3 = C.fgMuted, BorderSizePixel = 0, Size = UDim2.fromOffset(18, 18), LayoutOrder = 2, Parent = leaderRow })
	Kit.stroke(HudStyle.EDGE, 2, 0).Parent = self.leaderSwatch
	self.leaderShare = Kit.label({ Text = "", FontFace = F.stencil, TextSize = 21, TextColor3 = INK, LayoutOrder = 3, Parent = leaderRow })

	-- Spawn prompt (replaces the top bar until you spawn) ----------------------------
	-- The deploying card (Bruno, 2026-10-28, mockup B): a green-washed panel
	-- with the dark dial, its red ring draining with the seconds left.
	local spawn = HudStyle.panel("Frame", { Name = "SpawnPrompt", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 12), Size = UDim2.fromOffset(0, 80), AutomaticSize = Enum.AutomaticSize.X, Visible = false, Parent = match }, RADIUS)
	Kit.padding(9, 16).Parent = spawn
	Kit.list(Enum.FillDirection.Horizontal, 16, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center).Parent = spawn
	local words = Kit.new("Frame", { Name = "Words", BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 62), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 1, Parent = spawn })
	Kit.list(Enum.FillDirection.Vertical, 2, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center).Parent = words
	self.spawnTitle = stencil({ Text = "PICK WHERE TO START", TextSize = 28, LayoutOrder = 1, Parent = words })
	self.spawnText = typed({ Text = `{if Kit.touch() then "Tap" else "Click"} any free land.`, TextColor3 = INK, TextSize = 19, LayoutOrder = 2, Parent = words })
	local dial = Kit.new("Frame", { Name = "Dial", BackgroundColor3 = HudStyle.BG, BorderSizePixel = 0, Size = UDim2.fromOffset(62, 62), LayoutOrder = 2, Parent = spawn })
	Kit.corner(14).Parent = dial
	Kit.stroke(HudStyle.EDGE, 3, 0).Parent = dial
	self.spawnRing = {}
	for i = 1, SPAWN_SEGMENTS do
		local a = (i - 1) / SPAWN_SEGMENTS * 2 * math.pi
		local seg = Kit.new("Frame", { BackgroundColor3 = RED, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 23 * math.sin(a), 0.5, -23 * math.cos(a)), Size = UDim2.fromOffset(4, 8), Rotation = math.deg(a), Parent = dial })
		Kit.corner(2).Parent = seg
		self.spawnRing[i] = seg
	end
	self.spawnCount = stencil({ Text = "", TextSize = 26, TextColor3 = GOOD_LIGHT, AutomaticSize = Enum.AutomaticSize.None, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(50, 40), TextXAlignment = Enum.TextXAlignment.Center, Parent = dial })
	self.spawnDial = dial
	self.spawn = spawn

	-- Paused with the pause window closed: the map stays live to look around
	-- (OpenFront's HeadsUpMessage while paused). fit() puts it under the top bar.
	local pausedNote = HudStyle.panel("Frame", { Name = "PausedNote", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 160), Size = UDim2.fromOffset(0, 70), AutomaticSize = Enum.AutomaticSize.X, Visible = false, Parent = match }, 14)
	HudStyle.wash(pausedNote, W.blue, 0, 0.75, { { 0.35, 0 } })
	Kit.padding(11, 26).Parent = pausedNote
	Kit.list(Enum.FillDirection.Vertical, 2, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center).Parent = pausedNote
	stencil({ Text = "PAUSED", TextSize = 22, LayoutOrder = 1, Parent = pausedNote })
	typed({ Text = `{if Kit.touch() then "Tap" else "Click"} the play button to resume.`, TextColor3 = INK, TextSize = 19, LayoutOrder = 2, Parent = pausedNote })
	self.pausedNote = pausedNote

	-- EXPAND NOW (Bruno, 2026-11-25: keep OpenFront's rule, teach it). Land
	-- ringed by one neighbour goes to that neighbour as soon as it changes
	-- (PlayerExecution's clusters), and tribes ring a start that waits within
	-- seconds; its first attack then loses it all. So the first seconds after
	-- deploying ask for an expansion. It goes once your land grows, after
	-- EXPAND_NOTE_TICKS, or while the tutorial's card has the spot.
	local expandNote = HudStyle.panel("Frame", { Name = "ExpandNote", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 160), Size = UDim2.fromOffset(0, 60), AutomaticSize = Enum.AutomaticSize.X, Visible = false, Parent = match }, 14)
	Kit.padding(7, 16).Parent = expandNote
	Kit.list(Enum.FillDirection.Vertical, 2, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center).Parent = expandNote
	stencil({ Text = "EXPAND NOW", TextSize = 22, LayoutOrder = 1, Parent = expandNote })
	typed({ Text = `{if Kit.touch() then "Tap" else "Click"} the empty land next to you.`, TextColor3 = INK, TextSize = 19, LayoutOrder = 2, Parent = expandNote })
	self.expandNote = expandNote
	self.expandFrom = nil :: number? -- your land when the match started
	self.expandDone = false
	-- Set by OpenFrontClient: true while the tutorial or a coach tip shows its card there.
	self.expandBlocked = nil :: (() -> boolean)?

	-- Top right: rank tag / leaderboard, then attacks ------------------------------
	local right = Kit.new("Frame", { Name = "Right", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 10), Size = UDim2.fromOffset(410, 900), Parent = match })
	Kit.list(Enum.FillDirection.Vertical, 10, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Top).Parent = right
	local pill = HudStyle.panel("ImageButton", { Name = "Rank", Image = "", Size = UDim2.fromOffset(0, 46), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 1, Parent = right }, 14)
	HudStyle.wash(pill, W.gold, 0, 0.45)
	Kit.padding(0, 17).Parent = pill
	Kit.list(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center).Parent = pill
	Kit.glyph("leaderboard", { ImageColor3 = HudStyle.GOLD, Size = UDim2.fromOffset(21, 21), LayoutOrder = 1, Parent = pill })
	self.rankText = stencil({ Text = "#-", TextSize = 23, LayoutOrder = 2, Parent = pill })
	pill.Activated:Connect(function()
		Dossier.thud()
		self:_setBoardOpen(true)
	end)
	self.pill = pill
	self:_buildBoard(right)
	local attacks = HudStyle.panel("Frame", { Name = "Attacks", Size = UDim2.fromOffset(360, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3, Visible = false, Parent = right }, 14)
	Kit.list(Enum.FillDirection.Vertical, 0).Parent = attacks
	local attacksHead = HudStyle.header(attacks, HEAD, W.red, 14, "ATTACKS", "sword", 17)
	attacksHead.LayoutOrder = 0
	self.attacksTitle = attacksHead:FindFirstChild("Caption") :: TextLabel
	local attacksBody = Kit.new("Frame", { Name = "Rows", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, Parent = attacks })
	Kit.padding(9, 10).Parent = attacksBody
	Kit.list(Enum.FillDirection.Vertical, 6).Parent = attacksBody
	self.attacks = attacks
	self.attacksBody = attacksBody

	-- Left: notifications --------------------------------------------------------------
	local notes = Kit.new("Frame", { Name = "Notes", BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 74), Size = UDim2.fromOffset(420, 600), Parent = match })
	Kit.list(Enum.FillDirection.Vertical, 8).Parent = notes
	self.notesHost = notes
	self.noteCount = 0

	-- Hover card (bottom right, above the command bar) --------------------------------
	local hover = paper({ Name = "Hover", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -20, 1, -196), Size = UDim2.fromOffset(320, 0), AutomaticSize = Enum.AutomaticSize.Y, Visible = false, Parent = match })
	Kit.padding(12, 16).Parent = hover
	Kit.list(Enum.FillDirection.Vertical, 6).Parent = hover
	self.hoverTitle = stencil({ Text = "", RichText = true, TextSize = 22, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 1, Parent = hover })
	local actRow = Kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 2, Parent = hover })
	self.hoverIcon = Kit.glyph("sword", { ImageColor3 = GOOD, Size = UDim2.fromOffset(18, 18), Position = UDim2.fromOffset(0, 2), Parent = actRow })
	self.hoverAction = stencil({ Text = "", TextSize = 21, TextColor3 = GOOD, Position = UDim2.fromOffset(26, 0), Parent = actRow })
	self.hoverActionRow = actRow
	self.hover = hover

	-- The command line: your army, your gold, how much a tap sends, what to
	-- build, and SHOP ------------------------------------------------------------------
	local bar = Kit.new("Frame", { Name = "CommandBar", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.fromOffset(BAR_W, BAR_H), Parent = match })
	self.bar = bar
	local function section(name: string, x: number, w: number, pic: string): Frame
		local p = HudStyle.panel("Frame", { Name = name, Position = UDim2.fromOffset(x, 0), Size = UDim2.fromOffset(w, BAR_H), Parent = bar }, RADIUS)
		Comic.pic(pic, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), Size = UDim2.fromOffset(60, 60), Parent = p })
		return p
	end
	-- (your name and colour are on the map and in the leaderboard)
	self.nameText = stencil({ Parent = nil })
	self.worldText = stencil({ Parent = nil })
	self.swatch = Kit.new("Frame")
	local troops = section("Troops", 0, 262, "helmet")
	self.troopsText = stencil({ Text = "", RichText = true, TextSize = 34, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(76, 27), Parent = troops })
	local troopTrack = Kit.new("Frame", { BackgroundColor3 = INSET, BorderSizePixel = 0, Position = UDim2.fromOffset(78, 46), Size = UDim2.fromOffset(170, 14), Parent = troops })
	Kit.stroke(HudStyle.EDGE, 2, 0).Parent = troopTrack
	self.troopFill = Kit.new("Frame", { BackgroundColor3 = W.green, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = troopTrack })
	self.rateText = Kit.label({ Text = "+0/s", FontFace = F.bodyBold, TextSize = 16, TextColor3 = GOOD, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(78, 75), Parent = troops })
	local gold = section("Gold", 274, 196, "coin")
	self.goldText = stencil({ Text = "0", TextSize = 34, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(76, 35), Parent = gold })
	self.goldRate = Kit.label({ Text = "", FontFace = F.bodyBold, TextSize = 16, TextColor3 = GOOD, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(78, 65), Parent = gold })
	-- How much of your army a tap sends.
	local attack = section("Attack", 482, 352, "swords")
	self.sendsText = Kit.label({ Name = "Sends", Text = "", FontFace = F.bodyBold, TextSize = 16, TextColor3 = INK_SOFT, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(78, 76), Parent = attack })
	self.ratioText = stencil({ Text = "20%", TextSize = 19, Visible = false, Parent = attack })
	self.ratioChips = {} :: { [number]: any }
	self.ratioSet = {} :: { [number]: (boolean) -> () }
	local CHIP_W, CHIP_GAP = 49, 5
	for i, r in CHIPS do
		local chip, set = HudStyle.chip(attack, `{math.floor(r * 100 + 0.5)}%`, 18, false, { Name = `Share{i}`, Position = UDim2.fromOffset(76 + CHIP_W / 2 + (i - 1) * (CHIP_W + CHIP_GAP), 35), Size = UDim2.fromOffset(CHIP_W, 46), Parent = attack }, W.red)
		local function pick()
			cue(self, "ui.slider")
			self:setRatio(r)
		end
		chip.Activated:Connect(pick)
		-- A taller tap area; side by side they touch (audit F12).
		Dossier.hitPad(chip, pick, CHIP_W + CHIP_GAP, nil)
		self.ratioChips[r] = chip
		self.ratioSet[r] = set
	end
	-- Build slots (OfActions fills them, SlotH and SlotsW tall and wide).
	local build = HudStyle.panel("Frame", { Name = "Build", Position = UDim2.fromOffset(846, 0), Size = UDim2.fromOffset(694, BAR_H), Parent = bar }, RADIUS)
	self.slotsHost = Kit.new("Frame", { Name = "Slots", BackgroundTransparency = 1, Position = UDim2.fromOffset(8, 7), Size = UDim2.new(1, -16, 1, -14), Parent = build })
	self.slotsHost:SetAttribute("SlotH", BAR_H - 14)
	self.slotsHost:SetAttribute("SlotsW", 694 - 16)
	-- SHOP: the yellow button at the end.
	local shop = HudStyle.goldPlate({ Name = "Shop", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(1552 + 98 / 2, BAR_H / 2), Size = UDim2.fromOffset(98, BAR_H), Parent = bar }, RADIUS)
	Comic.pic("crate_open", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 5), Size = UDim2.fromOffset(56, 56), Parent = shop })
	Kit.label({ Text = "SHOP", FontFace = F.stencil, TextSize = 25, TextColor3 = HudStyle.BROWN, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -5), Parent = shop })
	Dossier.clicky(shop, 1.05)
	self.shopBadge = stencil({ Text = "", TextSize = 14, TextColor3 = C.sheet, BackgroundColor3 = W.red, BackgroundTransparency = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -4, 0, 4), Visible = false, Parent = shop })
	Kit.new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = self.shopBadge })
	Kit.padding(2, 6).Parent = self.shopBadge
	shop.Activated:Connect(function()
		if actions.openShop then
			actions.openShop()
		end
	end)

	-- Reinforcements (Conquest's Arsenal): a green-washed button standing on
	-- the bar's right end (a child of the bar, so it scales with it).
	local reinforce = HudStyle.panel("ImageButton", { Name = "Reinforce", Image = "", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -110, 0, -14), Size = UDim2.fromOffset(300, 50), Visible = false, Parent = bar }, 14)
	HudStyle.wash(reinforce, W.green, 0, 0.75)
	local rRow = Kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = reinforce })
	Kit.list(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center).Parent = rRow
	Comic.pic("reinforce", { Size = UDim2.fromOffset(42, 42), LayoutOrder = 1, Parent = rRow })
	self.reinforceText = stencil({ Text = "", RichText = true, TextSize = 21, LayoutOrder = 2, Parent = rRow })
	Dossier.clicky(reinforce, 1.04)
	reinforce.Activated:Connect(function()
		if actions.reinforce and reinforce:GetAttribute("Ready") == true then
			Dossier.thud()
			actions.reinforce()
		end
	end)
	Kit.tip(reinforce, function(card)
		Kit.text({ Text = "Reinforcements", FontFace = F.uiHeavy, TextSize = 19, LayoutOrder = 1, Parent = card })
		Kit.text({ Text = `{math.floor(Config.REINFORCE_SHARE * 100)}% of your troop limit at once, for {Format.renderNumber(Config.REINFORCE_GOLD)} gold. Then {Config.REINFORCE_COOLDOWN // 10} seconds to reload.`, TextSize = 16, TextColor3 = C.fgSoft, TextWrapped = true, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = card })
		Kit.text({ Text = "Key R", TextSize = 14, TextColor3 = C.fgMuted, LayoutOrder = 3, Parent = card })
	end)
	self.reinforceButton = reinforce
	if root.compact then
		self:_phone(match)
	end

	-- On screens wider than the canvas (Bruno's 2.3:1 Studio window), the
	-- bars, the leaderboard and the hover card grow into the spare room, up
	-- to HUD_MAX; on narrower ones they shrink to fit.
	local scales = {}
	local topScale = Kit.new("UIScale", { Parent = top }) :: UIScale
	for _, target in { bar, right } do
		table.insert(scales, Kit.new("UIScale", { Parent = target }))
	end
	if not root.compact then
		-- (a phone sizes these itself)
		for _, target in { icons, hover, spawn, pausedNote, expandNote } do
			table.insert(scales, Kit.new("UIScale", { Parent = target }))
		end
	end
	local topList = top:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	local iconList = icons:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	local function fit()
		local s = root.scale.Scale
		local cam = workspace.CurrentCamera
		local avail = if cam and s > 0 then cam.ViewportSize.X / s else 1920
		-- A phone lays its HUD out at full size (OfHud._phone).
		local k = if root.compact then PHONE_TOP else math.clamp((avail - 24) / BAR_W, 0.7, HUD_MAX)
		for _, u in scales do
			u.Scale = k
		end
		-- The top line, centred, stays clear of the icons on its left.
		local kTop = k
		if not root.compact and s > 0 then
			local wide = topList.AbsoluteContentSize.X / (s * math.max(topScale.Scale, 0.01))
			local used = root.topLeft + iconList.AbsoluteContentSize.X / s
			if wide > 0 then
				kTop = math.clamp((avail / 2 - used - 14) * 2 / wide, 0.7, k)
			end
		end
		if math.abs(topScale.Scale - kTop) > 0.004 then
			topScale.Scale = kTop
		end
		self.hudScale = k
		if not root.compact then
			-- (over the bar and the troops offer standing on it)
			hover.Position = UDim2.new(1, -20, 1, -math.round((BAR_H + 14 + 50 + 14) * k + 8))
			pausedNote.Position = UDim2.new(0.5, 0, 0, math.round(10 + TOP_H * kTop + 12))
			expandNote.Position = pausedNote.Position
			-- OfActions keeps its cards above the bar and its build banner under
			-- the top rail from these (2026-11-10 review).
			match:SetAttribute("BarTop", math.round(8 + BAR_H * k))
			match:SetAttribute("RailBottom", math.round(10 + TOP_H * kTop))
		end
	end
	hold(root.Changed.Event:Connect(fit))
	-- (the night and wonders join the line later: ExtrasOverlay)
	hold(topList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit))
	hold(iconList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit))
	fit()

	-- The end of the match (ResultPage): PLAY AGAIN is the same kind of match
	-- as this one. Solo: a new one on this server; public: the next public
	-- match of this kind (the server queues it from the hub).
	self.result = ResultPage.new(match, {
		again = function()
			local solo = self.state.gameConfig.gameType == "Singleplayer"
			if solo and actions.restartSolo then
				self.result:hide()
				actions.restartSolo()
			elseif actions.playAgain then
				actions.playAgain()
			else
				actions.backToMenu()
			end
		end,
		menu = actions.backToMenu,
		shop = function()
			if actions.openShop then
				actions.openShop()
			end
		end,
		locker = function()
			self.result:setOffer("crate", nil)
			if actions.openLocker then
				actions.openLocker()
			end
		end,
		takeover = function()
			if actions.takeover then
				actions.takeover()
			end
		end,
		respawn = function()
			if actions.useBoost then
				actions.useBoost("secondSpawn")
			end
		end,
		ad = function()
			if actions.watchAd then
				actions.watchAd()
			end
		end,
	})
	hold(LivePrices.Changed:Connect(function()
		self.offerSig = nil
	end))
	-- A public match, once won: when the next one of its kind starts (the
	-- server tells every few seconds; it counts down here between).
	self.nextAt = nil :: number?
	self.shownDeath, self.shownWin = false, false
	-- Your peaks and conquests this match, for the stat tags.
	self.resultTrack = ResultModel.newTracker()

	-- Input --------------------------------------------------------------------------------
	hold(UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not self.inMatch then
			return
		end
		local key = input.KeyCode
		-- T/Y (OpenFront's attackRatioDown/Up) and Q/E step the share by 10%,
		-- from 1% straight to 10% as ControlPanel does.
		local step = if key == Enum.KeyCode.E or key == Enum.KeyCode.Y then 0.1 elseif key == Enum.KeyCode.Q or key == Enum.KeyCode.T then -0.1 else 0
		if step ~= 0 then
			local nextRatio = math.clamp(math.floor((self.ratio + step) * 100 + 0.5) / 100, 0.01, 1)
			if nextRatio == 0.11 and self.ratio == 0.01 then
				nextRatio = 0.1
			end
			cue(self, "ui.slider")
			self:setRatio(nextRatio)
		elseif key == Enum.KeyCode.Tab then
			self:_setBoardOpen(not self.boardOpen)
		elseif key == Enum.KeyCode.H and actions.openHowToPlay then
			actions.openHowToPlay()
		elseif key == Enum.KeyCode.R and actions.reinforce and self.reinforceButton.Visible and self.reinforceButton:GetAttribute("Ready") == true then
			actions.reinforce()
		end
	end))

	-- State wiring ---------------------------------------------------------------------------
	hold(state.Snapshot:Connect(function()
		self.shownDeath, self.shownWin = false, false
		self.resultTrack = ResultModel.newTracker()
		self.nextAt, self.offerSig = nil, nil
		self.result:reset()
		self.incomingBoats = {}
		self:_clearNotes()
		self:showMatch(true)
		self:_refreshAll()
	end) :: any)
	hold(state.StatsChanged:Connect(function()
		ResultModel.track(self.resultTrack, state:me(), self:_landTotal())
		self:_refreshPanel()
		self:_refreshTop()
		if os.clock() - (self.boardAt or 0) >= BOARD_INTERVAL then
			self:_refreshBoard()
		end
	end))
	hold(state.AttacksChanged:Connect(function()
		self:_refreshAttacks()
	end))
	hold(state.UnitsChanged:Connect(function()
		self:_refreshAttacks() -- boats
	end))
	hold(state.PhaseChanged:Connect(function()
		self:_refreshPhase()
	end))
	hold(state.TickApplied:Connect(function()
		self:_refreshClock()
		self:_checkDeath()
		self:_refreshReinforce()
		self:_refreshExpandNote()
	end))
	hold(state.Messages:Connect(function(messages)
		for _, m in messages do
			-- AttacksDisplay tracks incoming boats from these warnings.
			if m.kind == "NAVAL_INVASION_INBOUND" and m.params and m.params.unitId then
				self.incomingBoats[m.params.unitId] = true
			end
			local line = HudModel.messageLine(state, m)
			if line then
				self:notify(line.text, line.tone)
			end
		end
	end))
	hold(state.DiplomacyEvents:Connect(function(events)
		ResultModel.trackEvents(self.resultTrack, state:me(), events)
		for _, e in events do
			local line = HudModel.feedLine(state, e)
			if line then
				self:notify(line.text, "diplomacy")
			end
		end
	end))
	-- The hover card follows the mouse at 10 Hz.
	local hoverAt = 0
	hold(RunService.Heartbeat:Connect(function()
		if not self.inMatch or os.clock() - hoverAt < 0.1 then
			return
		end
		hoverAt = os.clock()
		self:_refreshHover()
		self:_expireNotes()
		self:_refreshNext()
	end))
	self:setRatio(DEFAULT_RATIO)
	return self
end

-- Phones (Bruno, 2026-10-27, after RoFront's phone HUD): a slim stats bar
-- along the bottom (troops, gold, the attack-share chips, what a tap sends,
-- BUILD) and the build drawer above it, closed until BUILD opens it
-- (picking a slot closes it again), with Reinforce and SHOP in it. The
-- clock joins the rank pill at the top right; the race to the goal sits
-- under the icons. The desktop top bar and command bar stay hidden; the
-- refresh code writes to the phone's widgets instead.
function OfHud._phone(self: any, match: Frame)
	local root, actions = self.root, self.actions
	local screenW = root.width
	self.isPhone = true

	-- Hidden for good: the desktop bars, and the music and leaderboard icons
	-- (Settings and the pill have them). The icons grow to touch size.
	self.top.Visible = false
	self.bar.Visible = false
	self.musicIcon.Visible = false
	self.boardIcon.Visible = false
	local iconScale = 1.3 * PHONE_TOP
	Kit.new("UIScale", { Scale = iconScale, Parent = self.icons })

	-- The clock, first in the rank pill.
	local pill = self.pill
	pill.Size = UDim2.fromOffset(0, 58)
	-- (Style B: the clock's panel goes bare inside the pill, its icon with it.)
	local clock = self.clockInset
	clock.Parent = pill
	clock.LayoutOrder = 0
	clock.BackgroundTransparency = 1
	clock.Size = UDim2.fromOffset(0, 44)
	clock.AutomaticSize = Enum.AutomaticSize.X
	local clockEdge = clock:FindFirstChildOfClass("UIStroke")
	if clockEdge then
		clockEdge.Enabled = false
	end
	-- (its hard shadow too: behind a clear panel it is a black box)
	local clockShadow = clock:FindFirstChildOfClass("UIShadow")
	if clockShadow then
		clockShadow:Destroy()
	end
	self.clockIcon.Parent = clock
	self.clockIcon.ImageColor3 = GOOD_LIGHT
	self.clockIcon.AnchorPoint = Vector2.new(0, 0.5)
	self.clockIcon.Position = UDim2.new(0, 0, 0.5, 0)
	self.clockIcon.Size = UDim2.fromOffset(22, 22)
	self.clockText.TextSize = 34
	self.clockText.AnchorPoint = Vector2.new(0, 0.5)
	self.clockText.Position = UDim2.new(0, 28, 0.5, 0)
	self.rankText.TextSize = 32

	-- The race to the goal (Bruno, 2026-10-27), slim, under the icons: you,
	-- your fill and the rival's behind it with a tick at its end, the bold
	-- goal line, the rival and the goal. Smaller and without names (Bruno,
	-- 2026-10-28): the rival is a swatch and a share, the crown sits before
	-- whoever leads, and the goal is gold text without a panel.
	-- Every part has a fixed width, so the shares changing every tick never
	-- resize the plaque (a varying width made placeRace rescale it each tick).
	local RACE_W, RACE_H = 544, 42
	local race = HudStyle.panel("Frame", { Name = "Race", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 68), Size = UDim2.fromOffset(RACE_W, RACE_H), Parent = match }, 12)
	local raceScale = Kit.new("UIScale", { Scale = PHONE_HUD, Parent = race })
	Kit.padding(0, 12).Parent = race
	Kit.list(Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center).Parent = race
	self.top = race -- _refreshPhase hides it while you pick a spawn
	local function share(text: string, width: number, color: Color3, order: number): TextLabel
		return stencil({ Text = text, TextSize = 26, TextColor3 = color, AutomaticSize = Enum.AutomaticSize.None, Size = UDim2.fromOffset(width, RACE_H - 8), TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = order, Parent = race })
	end
	self.mySwatch = Kit.new("Frame", { BackgroundColor3 = C.red, BorderSizePixel = 0, Size = UDim2.fromOffset(12, 12), LayoutOrder = 1, Parent = race })
	Kit.stroke(HudStyle.EDGE, 2, 0).Parent = self.mySwatch
	Kit.corner(2).Parent = self.mySwatch
	self.myShare = share("You 0%", 112, INK, 2)
	local raceTrack = Kit.new("Frame", { Name = "Track", BackgroundColor3 = INSET, BorderSizePixel = 0, Size = UDim2.fromOffset(130, 14), LayoutOrder = 3, Parent = race })
	Kit.corner(4).Parent = raceTrack
	Kit.stroke(HudStyle.EDGE, 1.5, 0).Parent = raceTrack
	self.leaderFill = Kit.new("Frame", { BackgroundColor3 = C.sheetLine, BackgroundTransparency = 0.45, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = raceTrack })
	Kit.corner(4).Parent = self.leaderFill
	self.myFill = Kit.new("Frame", { BackgroundColor3 = C.red, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 2, Parent = raceTrack })
	Kit.corner(4).Parent = self.myFill
	self.leaderTick = Kit.new("Frame", { BackgroundColor3 = C.sheet, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(0, 3, 1, 6), ZIndex = 3, Parent = raceTrack })
	self.goalMark = Kit.new("Frame", { BackgroundColor3 = C.hazard, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.8, 0.5), Size = UDim2.new(0, 4, 1, 10), ZIndex = 4, Parent = raceTrack })
	Kit.stroke(HudStyle.EDGE, 1.5, 0).Parent = self.goalMark
	-- _refreshTop moves the crown: order 0 (before you) or 4 (before the leader).
	self.leaderCrown = Comic.pic("crown", { Size = UDim2.fromOffset(28, 28), LayoutOrder = 4, Parent = race })
	self.leaderSwatch = Kit.new("Frame", { BackgroundColor3 = C.fgMuted, BorderSizePixel = 0, Size = UDim2.fromOffset(12, 12), LayoutOrder = 5, Parent = race })
	Kit.stroke(HudStyle.EDGE, 2, 0).Parent = self.leaderSwatch
	Kit.corner(2).Parent = self.leaderSwatch
	self.leaderShare = share("", 82, INK, 6)
	self.goalText = share("GOAL 80%", 88, GOLD_INK, 7)
	race.Visible = false
	-- On the icons' row between them and the rank pill when it fits there at
	-- a readable size (at least RACE_MIN), else under the icons.
	local RACE_MIN = 0.7
	local COLUMN_W = 400 -- the leaderboard, the widest panel under the pill
	local iconsList = self.icons:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	local function placeRace()
		local s = root.scale.Scale
		if s <= 0 then
			return
		end
		local leftPx = self.icons.AbsolutePosition.X + iconsList.AbsoluteContentSize.X
		local rightPx = pill.AbsolutePosition.X
		local gap = (rightPx - leftPx) / s - 24
		local ox = root.gui.AbsolutePosition.X
		local scale = math.min(PHONE_HUD, gap / RACE_W)
		local raceBottom
		if scale >= RACE_MIN then
			raceScale.Scale = scale
			local y = 12 + (44 * iconScale - RACE_H * scale) / 2
			race.Position = UDim2.fromOffset(((leftPx + rightPx) / 2 - ox) / s, y)
			raceBottom = y + RACE_H * scale
		else
			-- A gap under the icons, between Roblox's own buttons and the whole
			-- column under the rank pill: the night panel, ATTACKS and the open
			-- leaderboard (Bruno, 2026-12-25). It keeps clear of the widest of
			-- them all the time, so it never jumps when an attack starts.
			local robloxRight = GuiService.TopbarInset.Min.X
			local fromPx = if robloxRight > 0 then robloxRight else self.icons.AbsolutePosition.X
			local columnPx = pill.AbsolutePosition.X + pill.AbsoluteSize.X - COLUMN_W * PHONE_TOP * s
			local toPx = math.min(rightPx, columnPx) - 8 * s
			scale = math.clamp((toPx - fromPx) / s / RACE_W, 0.55, PHONE_HUD)
			raceScale.Scale = scale
			local y = 32 + 44 * iconScale
			-- (too little room even so: over Roblox's side, never the column)
			local middle = math.min((fromPx + toPx) / 2, toPx - RACE_W * scale * s / 2)
			race.Position = UDim2.fromOffset((middle - ox) / s, y)
			raceBottom = y + RACE_H * scale
		end
		-- EXPAND NOW sits under the race bar.
		self.expandNote.Position = UDim2.new(0.5, 0, 0, math.round(raceBottom + 12))
	end
	for _, signal in { pill:GetPropertyChangedSignal("AbsolutePosition"), iconsList:GetPropertyChangedSignal("AbsoluteContentSize"), root.Changed.Event } do
		table.insert(self.connections, (signal :: any):Connect(placeRace))
	end
	task.defer(placeRace)

	-- The stats bar: every plaque two lines, all inside the rail's ends (its
	-- riveted caps are 24 wide), shrunk only when the screen is too narrow.
	local PAD, GAP, H = 26, 8, 78
	-- The share chips are 68 wide, 78 tall (Bruno, 2026-11-25: as big as the rest).
	local CHIP_W, CHIP_H = 68, 78
	local widths = { troops = 236, gold = 172, chips = 5 * CHIP_W + 4 * 4, build = 168 }
	local need = 2 * PAD + 3 * GAP + widths.troops + widths.gold + widths.chips + widths.build
	local fit = math.min(1, (screenW - 24) / need) * PHONE_HUD
	local bar = Kit.new("Frame", { Name = "PhoneBar", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -6), Size = UDim2.fromOffset(need, H + 16), Parent = match })
	Kit.new("UIScale", { Scale = fit, Parent = bar })
	Kit.padding(0, PAD).Parent = bar
	Kit.list(Enum.FillDirection.Horizontal, GAP, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center).Parent = bar
	self.bar = bar
	local function plaque(name: string, width: number, order: number): Frame
		return HudStyle.panel("Frame", { Name = name, Size = UDim2.fromOffset(width, H), LayoutOrder = order, Parent = bar }, 14)
	end
	-- Troops: the count, then "/ limit" and the rate, then the fill.
	local troops = plaque("Troops", widths.troops, 1)
	-- Each plaque's lines are placed by their centres so the block sits in
	-- the middle of the plaque's paper (y 9..69).
	Comic.pic("helmet", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(6, 28), Size = UDim2.fromOffset(40, 40), Parent = troops })
	self.troopsText = stencil({ Text = "", TextSize = 32, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(52, 25), Parent = troops })
	self.troopLimit = stencil({ Text = "", TextSize = 19, TextColor3 = INK_SOFT, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(52, 46), Parent = troops })
	self.rateText = stencil({ Text = "+0/s", TextSize = 19, TextColor3 = GOOD, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0, 46), Parent = troops })
	local track = Kit.new("Frame", { BackgroundColor3 = INSET, BorderSizePixel = 0, Position = UDim2.fromOffset(14, 56), Size = UDim2.new(1, -28, 0, 6), Parent = troops })
	Kit.corner(3).Parent = track
	self.troopFill = Kit.new("Frame", { BackgroundColor3 = W.green, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = track })
	Kit.corner(3).Parent = self.troopFill
	-- Gold, then its rate.
	local gold = plaque("Gold", widths.gold, 2)
	Comic.pic("coin", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(6, 39), Size = UDim2.fromOffset(44, 44), Parent = gold })
	self.goldText = stencil({ Text = "0", TextSize = 32, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(56, 30), Parent = gold })
	self.goldRate = stencil({ Text = "", TextSize = 19, TextColor3 = GOOD, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromOffset(56, 51), Parent = gold })
	-- The attack-share chips.
	local chips = Kit.new("Frame", { Name = "Attack", BackgroundTransparency = 1, Size = UDim2.fromOffset(widths.chips, H), LayoutOrder = 3, Parent = bar })
	self.ratioChips, self.ratioSet = {}, {}
	for i, r in CHIPS do
		local chip, set = HudStyle.chip(chips, `{math.floor(r * 100 + 0.5)}%`, 26, false, { Name = `Share{i}`, Position = UDim2.fromOffset(CHIP_W / 2 + (i - 1) * (CHIP_W + 4), H / 2), Size = UDim2.fromOffset(CHIP_W, CHIP_H), Parent = chips }, W.red)
		local function pick()
			cue(self, "ui.slider")
			self:setRatio(r)
		end
		chip.Activated:Connect(pick)
		-- A taller tap area; side by side they touch, CHIP_W + 4 apart (audit F12).
		Dossier.hitPad(chip, pick, CHIP_W + 4, nil)
		self.ratioChips[r] = chip
		self.ratioSet[r] = set
	end
	-- (what a tap sends isn't shown on a phone: less to read)
	self.sendsText = stencil({ Parent = nil })
	-- BUILD opens and closes the drawer.
	local buildHolder = Kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(widths.build, H), LayoutOrder = 5, Parent = bar })
	local build, setBuild = HudStyle.chip(buildHolder, "BUILD", 32, false, { Name = "Build", Position = UDim2.fromOffset(widths.build / 2, H / 2), Size = UDim2.fromOffset(widths.build, 78), Parent = buildHolder })
	Comic.pic("city", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 6, 0.5, 0), Size = UDim2.fromOffset(60, 60), Parent = build })
	local buildWord = build:FindFirstChild("Label") :: TextLabel
	buildWord.Position, buildWord.Size = UDim2.fromOffset(62, 0), UDim2.new(1, -68, 1, 0)
	-- (blue: the bar's one button that opens something)
	build.BackgroundColor3, buildWord.TextColor3 = W.blue, C.sheet
	self.buildButton = build -- (the tutorial's mark points at it)
	-- The desktop bar's name, share and percentage aren't shown.
	self.nameText = stencil({ Parent = nil })
	self.worldText = stencil({ Parent = nil })
	self.ratioText = stencil({ Parent = nil })
	self.swatch = Kit.new("Frame")

	-- The drawer above the bar: the build slots (OfActions fills them),
	-- Reinforce when unlocked, and SHOP.
	local drawer = HudStyle.panel("Frame", { Name = "BuildDrawer", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -6 - math.round((H + 16) * fit) - 8), Size = UDim2.fromOffset(0, 124), AutomaticSize = Enum.AutomaticSize.X, Visible = false, Parent = match }, 16)
	Kit.new("UIScale", { Scale = math.min(1, (root.width - 24) / 1110) * PHONE_HUD, Parent = drawer })
	Kit.padding(0, 10).Parent = drawer
	Kit.list(Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center).Parent = drawer
	local slotsBack = Kit.new("Frame", { Name = "SlotsBack", BackgroundColor3 = INSET, BorderSizePixel = 0, Size = UDim2.fromOffset(0, 112), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 1, Parent = drawer })
	Kit.corner(4).Parent = slotsBack
	Kit.stroke(HudStyle.EDGE, 2, 0).Parent = slotsBack
	Kit.padding(4, 4).Parent = slotsBack
	local slots = Kit.new("Frame", { Name = "Slots", BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 104), AutomaticSize = Enum.AutomaticSize.X, Parent = slotsBack })
	self.slotsHost = slots
	-- Reinforce: a plaque tile (Bruno, 2026-10-27: not a plate over the map).
	local reinforce = HudStyle.panel("ImageButton", { Name = "Reinforce", Image = "", Size = UDim2.fromOffset(112, 104), Visible = false, LayoutOrder = 2, Parent = drawer }, 12)
	HudStyle.wash(reinforce, W.green, 0.15, 0.7)
	Comic.pic("reinforce", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 4), Size = UDim2.fromOffset(44, 44), Parent = reinforce })
	stencil({ Text = "REINFORCE", TextSize = 18, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 42), Parent = reinforce })
	self.reinforceText = stencil({ Text = "", TextSize = 26, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 62), Parent = reinforce })
	Dossier.clicky(reinforce, 1.05)
	reinforce.Activated:Connect(function()
		if actions.reinforce and reinforce:GetAttribute("Ready") == true then
			actions.reinforce()
		end
	end)
	self.reinforceButton = reinforce
	local shop = HudStyle.goldPlate({ Name = "Shop", Size = UDim2.fromOffset(96, 104), LayoutOrder = 3, Parent = drawer }, 12)
	Comic.pic("crate_open", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.fromOffset(62, 62), Parent = shop })
	stencil({ Text = "SHOP", TextSize = 26, TextColor3 = HudStyle.BROWN, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Parent = shop })
	self.shopBadge = stencil({ Text = "", TextSize = 16, TextColor3 = C.sheet, BackgroundColor3 = W.red, BackgroundTransparency = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -4, 0, 4), Visible = false, Parent = shop })
	Kit.new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = self.shopBadge })
	Kit.padding(2, 6).Parent = self.shopBadge
	shop.Activated:Connect(function()
		if actions.openShop then
			actions.openShop()
		end
	end)
	local function setDrawer(open: boolean)
		drawer.Visible = open and bar.Visible
		setBuild(open)
		build.BackgroundColor3 = if open then HudStyle.GOLD_TOP else W.blue
		buildWord.TextColor3 = if open then INK else C.sheet
		if not drawer.Visible then
			slots:SetAttribute("drawerClosed", os.clock()) -- ARSENAL's fly-out goes too
		end
	end
	local function toggleDrawer()
		setDrawer(not drawer.Visible)
	end
	build.Activated:Connect(toggleDrawer)
	Dossier.hitPad(build, toggleDrawer, widths.build + GAP, nil)
	-- The drawer goes with the bar (hidden until you spawn, and when you die).
	bar:GetPropertyChangedSignal("Visible"):Connect(function()
		if not bar.Visible then
			setDrawer(false)
		end
	end)
	-- Picking a slot closes the drawer, so the map is clear to place it
	-- (ARSENAL keeps it open for its fly-out; a pick there closes it).
	slots.ChildAdded:Connect(function(child)
		if child:IsA("GuiButton") and child:GetAttribute("keepDrawer") ~= true then
			child.Activated:Connect(function()
				setDrawer(false)
			end)
		end
	end)
	slots:GetAttributeChangedSignal("arsenalPicked"):Connect(function()
		setDrawer(false)
	end)
	self.drawer = drawer

	-- The spawn prompt and the notes under the icons; the attacks list narrower.
	self.spawn.Position = UDim2.new(0.5, 0, 0, 84)
	self.pausedNote.Position = UDim2.new(0.5, 0, 0, 84)
	self.expandNote.Position = UDim2.new(0.5, 0, 0, 84)
	self.notesHost.Position = UDim2.fromOffset(12, 114)
	self.notesHost.Size = UDim2.fromOffset(340, 120)
	local noteList = self.notesHost:FindFirstChildOfClass("UIListLayout") :: UIListLayout
	noteList.VerticalAlignment = Enum.VerticalAlignment.Top
	noteList.Padding = UDim.new(0, 3)
	self.attacks.Size = UDim2.fromOffset(300, 0)
	for r, set in self.ratioSet do
		set(math.abs(r - self.ratio) < 0.001)
	end
end

function OfHud.showMatch(self: any, inMatch: boolean)
	self.inMatch = inMatch
	self.match.Visible = inMatch
	self.result:hide()
	if not inMatch then
		self:_closePause()
		self.hover.Visible = false
	end
end

-- Campaign Pass XP the match paid: "+340 XP · TIER 4" under the stars.
function OfHud.showPassXp(self: any, gained: number, pass: any)
	local tier = if type(pass) == "table" and type(pass.xp) == "number" then math.min(30, pass.xp // 1000) else nil
	self.result:setXp(if tier then `+{gained} XP, tier {tier}` else `+{gained} XP`)
end

-- Stars the match paid (from the saved profile), counting up, with the next
-- unlock and 2x Stars under them (`profile` is the profile view).
function OfHud.showStars(self: any, gained: number, profile: any?)
	local result = self.result
	local goal = ResultModel.nextGoal(Catalog.ARSENAL, profile)
	result:setOffer("goal", if goal then (if goal.ready then `UNLOCK {string.upper(goal.name)}!` else `{string.upper(goal.name)}: {Kit.commas(goal.have)} / {Kit.commas(goal.need)}`) else nil)
	result:setOffer("crate", if profile ~= nil and profile.freeCrate == true then "OPEN YOUR FREE CRATE" else nil)
	local doubled = ResultModel.doubled(gained, profile)
	result:setOffer("double", if doubled then `2X STARS: +{Kit.commas(doubled)}` else nil)
	-- The count-up (about a second), on a NumberValue the tween owns.
	local count = Instance.new("NumberValue")
	count.Value = 0
	result:setStars("+0")
	count.Changed:Connect(function(v: number)
		result:setStars(`+{Kit.commas(math.floor(v + 0.5))}`)
	end)
	local tween = TweenService:Create(count, TweenInfo.new(math.clamp(gained / 800, 0.4, 1.2), Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = gained })
	tween.Completed:Connect(function()
		result:setStars(`+{Kit.commas(gained)}`)
		count:Destroy()
	end)
	tween:Play()
end

-- When the next public match of this one's kind starts (nil: none known).
function OfHud.showNextMatch(self: any, seconds: number?)
	self.nextAt = if type(seconds) == "number" then os.clock() + seconds else nil
	self:_refreshNext()
end

function OfHud._refreshNext(self: any)
	local at = self.nextAt
	self.result:step(if at then math.max(0, at - os.clock()) else nil)
end

-- Whether Roblox has a rewarded ad for this player now (OpenFrontClient asks
-- AdService when the Stars arrive).
function OfHud.setAdOffer(self: any, available: boolean)
	if available and self.result:visible() and self.actions.adShown then
		self.actions.adShown()
	end
	self.result:setAd(if available and self.result:visible() then `WATCH AD: +{Kit.commas(Catalog.AD_STARS)}` else nil)
end

-- The highest attack share allowed (the tutorial's rookie cap, after
-- RoWorld's; 1 = every stop): the share comes down to it, and the chips above
-- it are dimmed and do nothing.
function OfHud.setRatioCap(self: any, cap: number)
	self.ratioCap = cap
	for r, chip in self.ratioChips do
		local over = r > cap + 1e-6
		local veil = chip:FindFirstChild("CapVeil") :: Frame?
		if over and veil == nil then
			veil = Kit.new("Frame", { Name = "CapVeil", BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 20, Parent = chip })
			Kit.corner(4).Parent = veil
		elseif not over and veil then
			veil:Destroy()
		end
	end
	if self.ratio > cap + 1e-6 then
		self:setRatio(self.ratio)
	end
end

function OfHud.setRatio(self: any, ratio: number)
	local cap = self.ratioCap or 1
	if ratio > cap + 1e-6 then
		-- the highest stop under the cap
		local best = 0
		for r in self.ratioChips do
			if r <= cap + 1e-6 and r > best then
				best = r
			end
		end
		ratio = if best > 0 then best else ratio
	end
	self.ratio = ratio
	for r, set in self.ratioSet do
		set(math.abs(r - ratio) < 0.001)
	end
	self:_refreshPanel()
end

function OfHud._refreshAll(self: any)
	self:_refreshPanel()
	self:_refreshTop()
	self:_refreshBoard()
	self:_refreshAttacks()
	self:_refreshPhase()
	self:_refreshClock()
end

function OfHud._color(self: any, smallID: number?): Color3
	if smallID and self.actions.playerColor then
		local c = self.actions.playerColor(smallID)
		if c then
			return c
		end
	end
	return C.fgMuted
end

function OfHud._landTotal(self: any): number
	local state = self.state
	if state.landTotal > 0 then
		return state.landTotal
	end
	local total = 0
	for _, p in state.players do
		total += p.tiles
	end
	return math.max(1, total)
end

local function pct(x: number): string
	return string.format("%.2f%%", 100 * x)
end

-- Game feel (Bruno, 2026-11-08: "all six"; docs/design/NINTENDO_FEEL_RESEARCH.md
-- part 5) -----------------------------------------------------------------------------
-- Gold and troops count up after a big gain (a payout, a donation, a
-- conquest, troops coming home) with a flash of colour, like Mario's coin
-- counter; steady income and spending show at once.
local COUNT_SECONDS = 0.5
local FLASH_SECONDS = 0.6
local GOLD_FLASH = Color3.fromHex("#E07A00")
local TROOP_FLASH = Color3.fromHex("#0C8238")
-- A retreat shows "recalling" until the server confirms it, or this long.
local RECALL_SECONDS = 3

-- Flashes a label's text in `color`, fading back to its own.
function OfHud._flash(self: any, label: TextLabel, color: Color3)
	local base = self.flashBase[label]
	if base == nil then
		base = label.TextColor3
		self.flashBase[label] = base
	end
	label.TextColor3 = color
	TweenService:Create(label, TweenInfo.new(FLASH_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextColor3 = base }):Play()
end

-- Counts every counting number toward its goal, once a frame, until none is.
function OfHud._runCounters(self: any)
	if self.countConn then
		return
	end
	self.countConn = RunService.RenderStepped:Connect(function()
		local busy = false
		for _, c in self.counters do
			if c.at then
				local p = (os.clock() - c.at) / COUNT_SECONDS
				if p >= 1 then
					c.shown, c.at = c.target, nil
				else
					c.shown = c.from + (c.target - c.from) * (1 - (1 - p) * (1 - p))
					busy = true
				end
				c.render(c.shown)
			end
		end
		if not busy and self.countConn then
			self.countConn:Disconnect()
			self.countConn = nil
		end
	end)
end

-- Shows `value` on counter `key`: a gain of at least `big` counts up and
-- flashes; anything else is written at once. `render(v)` writes the text.
function OfHud._count(self: any, key: string, value: number, big: number, label: TextLabel, flash: Color3, render: (number) -> ())
	local c = self.counters[key]
	if c == nil then
		c = { shown = value, target = value, from = value, at = nil :: number? }
		self.counters[key] = c
	end
	c.render = render
	if c.at then
		-- Counting: later changes move the goal; a drop shows at once.
		if value < c.shown then
			c.shown, c.target, c.at = value, value, nil
		else
			c.target = value
		end
	elseif value - c.shown >= big then
		c.from, c.target, c.at = c.shown, value, os.clock()
		self:_flash(label, flash)
		self:_runCounters()
	else
		c.shown, c.target = value, value
	end
	render(c.shown)
end

-- An incoming attack's row: its edge blinks red twice (a new attack, or your
-- land falling fast), so the alarm points at something.
function OfHud._alarmRow(self: any, r: any)
	local stroke = r.frame:FindFirstChildOfClass("UIStroke")
	if stroke == nil then
		return
	end
	stroke.Color, stroke.Thickness = HudStyle.EDGE, 1.5
	TweenService:Create(stroke, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 1, true), { Color = RED, Thickness = 4 }):Play()
	TweenService:Create(r.icon, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 1, true), { Size = UDim2.fromOffset(26, 26) }):Play()
end

-- The land-falling-fast alarm sounded: every incoming row blinks.
function OfHud.pulseIncoming(self: any)
	for _, r in self.attackRows do
		if r.incoming then
			self:_alarmRow(r)
		end
	end
end

function OfHud._refreshPanel(self: any)
	local state = self.state
	local me = state:me()
	if me == nil or not me.alive or state:inSpawnPhase() then
		self.bar.Visible = false -- ControlPanel hides until you spawn, and when you die
		return
	end
	self.bar.Visible = true
	self.swatch.BackgroundColor3 = self:_color(me.smallID)
	self.nameText.Text = me.displayName
	self.worldText.Text = `{pct(me.tiles / self:_landTotal())} of the world`
	local perSecond = troopRate(me.troops, me.maxTroops) * 10
	self.rateText.Text = `+{Format.renderTroops(perSecond)}/s`
	local maxTroops = me.maxTroops
	if self.isPhone then
		self.troopLimit.Text = `/ {Format.renderTroops(maxTroops)}`
	end
	self:_count("troops", me.troops, math.max(10, 0.05 * maxTroops), self.troopsText, TROOP_FLASH, function(v: number)
		if self.isPhone then
			self.troopsText.Text = Format.renderTroops(v)
		else
			self.troopsText.Text = `{Format.renderTroops(v)} <font color="#6B675A" size="21">/ {Format.renderTroops(maxTroops)}</font>`
		end
	end)
	self.troopFill.Size = UDim2.fromScale(if me.maxTroops > 0 then math.clamp(me.troops / me.maxTroops, 0, 1) else 0, 1)
	self.ratioText.Text = `{math.floor(self.ratio * 100 + 0.5)}%`
	self.sendsText.Text = if self.isPhone then Format.renderTroops(me.troops * self.ratio) else `Sends {Format.renderTroops(me.troops * self.ratio)} troops`
	self:_count("gold", state.gold, math.max(2000, 0.05 * state.gold), self.goldText, GOLD_FLASH, function(v: number)
		self.goldText.Text = Format.renderNumber(math.floor(v))
	end)
	local ok, rate = pcall(function()
		return state:config():goldAdditionRate({
			type = function()
				return "HUMAN"
			end,
			info = function()
				return { playerType = "HUMAN" }
			end,
		})
	end)
	self.goldRate.Text = if ok and type(rate) == "number" then `+{Format.renderNumber(rate * 10)}/s` else ""
end

-- The Reinforcements button: what it gives now, or how long until it's ready.
function OfHud._refreshReinforce(self: any)
	local state = self.state
	local button = self.reinforceButton
	local me = state:me()
	local arsenal = state.arsenal
	local unlocked = arsenal ~= nil and arsenal.weapons ~= nil and arsenal.weapons.reinforcements == true
	if not unlocked or me == nil or not me.alive or state:inSpawnPhase() then
		button.Visible = false
		return
	end
	button.Visible = true
	local wait = math.ceil(((arsenal :: any).reinforceReadyAt - state.tick) / 10)
	local add = math.floor(math.min(me.maxTroops * Config.REINFORCE_SHARE, me.maxTroops - me.troops))
	local ready = wait <= 0 and state.gold >= Config.REINFORCE_GOLD and add > 0
	button:SetAttribute("Ready", ready)
	local label = self.reinforceText
	if self.isPhone then
		-- The drawer's tile: just what it would do now.
		label.Text = if wait > 0 then `{wait}s` elseif add <= 0 then "FULL" else `+{Format.renderTroops(add)}`
	elseif wait > 0 then
		label.Text = `READY IN {wait}s`
	elseif add <= 0 then
		label.Text = "TROOPS FULL"
	else
		label.Text = `+{Format.renderTroops(add)} TROOPS  <font size="17">{Format.renderNumber(Config.REINFORCE_GOLD)} gold</font>`
	end
	-- (blue when it can be pressed, plain when it can't)
	button.BackgroundColor3 = if ready then W.blue else HudStyle.INSET
	label.TextColor3 = if ready then C.sheet else INK_SOFT
	button.ImageColor3 = if ready then Color3.new(1, 1, 1) else Color3.fromRGB(200, 195, 185)
end

-- The music icon shows a slash while music is off (Bruno, 2026-10-28).
function OfHud.setMusicOn(self: any, on: boolean)
	self.musicSlash.Visible = not on
end

function OfHud._refreshTop(self: any)
	local state = self.state
	local total = self:_landTotal()
	local me = state:me()
	local leader, second = nil, nil
	for _, p in state.players do
		if p.alive then
			if leader == nil or p.tiles > leader.tiles or (p.tiles == leader.tiles and p.smallID < leader.smallID) then
				leader, second = p, leader
			elseif second == nil or p.tiles > second.tiles or (p.tiles == second.tiles and p.smallID < second.smallID) then
				second = p
			end
		end
	end
	-- Phones (Bruno, 2026-10-28): when you lead, the crown moves before you and
	-- the right side shows the runner-up instead.
	local iLead = me ~= nil and leader ~= nil and leader.smallID == me.smallID
	if self.isPhone then
		self.leaderCrown.LayoutOrder = if iLead then 0 else 4
		if iLead then
			leader = second
		end
		self.leaderSwatch.Visible = leader ~= nil
		self.leaderShare.Visible = leader ~= nil
		self.leaderTick.Visible = leader ~= nil
		self.leaderFill.Visible = leader ~= nil
	end
	local mine = if me then me.tiles / total else 0
	-- Never invisible once you hold land: at least a sliver.
	self.myFill.Size = UDim2.new(math.clamp(mine, 0, 1), if mine > 0 then 4 else 0, 1, 0)
	self.myFill.BackgroundColor3 = self:_color(if me then me.smallID else nil)
	self.mySwatch.BackgroundColor3 = self.myFill.BackgroundColor3
	self.myShare.Text = `You {pct(mine)}`
	-- The plaque's share follows every tick, like the race bar; its rank keeps the board's 1 s cadence.
	if self.myRank and me then
		self.rankText.Text = `#{self.myRank}  ·  {pct(mine)}`
	end
	if leader then
		local share = leader.tiles / total
		self.leaderFill.Size = UDim2.fromScale(math.clamp(share, 0, 1), 1)
		self.leaderTick.Position = UDim2.new(math.clamp(share, 0, 1), 2, 0.5, 0)
		self.leaderSwatch.BackgroundColor3 = self:_color(leader.smallID)
		self.leaderTick.BackgroundColor3 = self.leaderSwatch.BackgroundColor3
		self.leaderShare.Text = pct(share)
	end
	local elapsed = if state.startTick then math.max(0, (state.tick - state.startTick) / 10) else 0
	local goal = state:config():percentageTilesOwnedToWin(elapsed)
	self.goalText.Text = `GOAL {goal}%`
	self.goalMark.Position = UDim2.fromScale(goal / 100, 0.5)
end

-- The rank pill and the leaderboard ---------------------------------------------------------

function OfHud._buildBoard(self: any, right: Frame)
	-- A dark panel under a gold header (style B), the rows below it.
	local board = HudStyle.panel("Frame", { Name = "Leaderboard", Size = UDim2.fromOffset(400, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Visible = false, Parent = right }, 14)
	Kit.list(Enum.FillDirection.Vertical, 0).Parent = board
	local head = HudStyle.header(board, 44, W.gold, 14, "LEADERBOARD", "leaderboard", 20)
	head.LayoutOrder = 0
	local alive = Kit.new("Frame", { BackgroundColor3 = HudStyle.BG, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -46, 0.5, 0), Size = UDim2.fromOffset(96, 28), ZIndex = 2, Parent = head })
	Kit.corner(8).Parent = alive
	self.aliveText = stencil({ Text = "", TextSize = 17, AutomaticSize = Enum.AutomaticSize.None, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 2, Parent = alive })
	local x = Kit.new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = W.red, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(30, 30), ZIndex = 2, Parent = head })
	Kit.corner(8).Parent = x
	Kit.glyph("close", { ImageColor3 = C.sheet, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(16, 16), ZIndex = 2, Parent = x })
	local rows = Kit.new("Frame", { Name = "Rows", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, Parent = board })
	Kit.padding(10, 14).Parent = rows
	Kit.list(Enum.FillDirection.Vertical, 1).Parent = rows
	x.Activated:Connect(function()
		Dossier.thud()
		self:_setBoardOpen(false)
	end)
	local cols = {
		{ key = "rank", x = 0, w = 30, align = Enum.TextXAlignment.Right },
		{ key = "name", x = 58, w = 132, align = Enum.TextXAlignment.Left },
		{ key = "land", x = 192, w = 58, align = Enum.TextXAlignment.Right },
		{ key = "gold", x = 254, w = 52, align = Enum.TextXAlignment.Right },
		{ key = "troops", x = 310, w = 56, align = Enum.TextXAlignment.Right },
	}
	local function row(order: number, header: boolean): any
		local r = Kit.new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = INSET, BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, if header then 24 else 28), LayoutOrder = order, Parent = rows })
		Kit.corner(6).Parent = r
		local stroke = Kit.stroke(HudStyle.GOLD, 2, 0.2)
		stroke.Enabled = false
		stroke.Parent = r
		local cells = { frame = r, stroke = stroke }
		for _, c in cols do
			cells[c.key] = stencil({
				Text = "",
				TextSize = if header then 15 else 20,
				TextColor3 = if header then INK_SOFT else INK,
				Position = UDim2.fromOffset(c.x, 0),
				Size = UDim2.new(0, c.w, 1, 0),
				AutomaticSize = Enum.AutomaticSize.None,
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextXAlignment = c.align,
				Parent = r,
			})
		end
		if header then
			-- (no rule under the column names: Bruno, no decorative lines)
			cells.dot = nil
		else
			cells.dot = Kit.new("Frame", { BackgroundColor3 = C.fgMuted, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 38, 0.5, 0), Size = UDim2.fromOffset(13, 13), Parent = r })
			Kit.corner(2).Parent = cells.dot
			Kit.stroke(HudStyle.EDGE, 1, 0).Parent = cells.dot
			r.Activated:Connect(function()
				local id = r:GetAttribute("SmallID")
				if type(id) == "number" and self.actions.goToPlayer then
					Dossier.thud()
					self.actions.goToPlayer(id)
				end
			end)
			r.MouseEnter:Connect(function()
				if Kit.covered(r) then
					return
				end
				if r:GetAttribute("Mine") ~= true then
					r.BackgroundTransparency = 0.2
				end
			end)
			r.MouseLeave:Connect(function()
				if r:GetAttribute("Mine") ~= true then
					r.BackgroundTransparency = 1
				end
			end)
		end
		return cells
	end
	local header = row(1, true)
	header.rank.Text, header.name.Text, header.land.Text, header.gold.Text, header.troops.Text = "#", "NATION", "LAND", "GOLD", "TROOPS"
	self.boardRows = {}
	for i = 1, BOARD_ROWS do
		self.boardRows[i] = row(1 + i, false)
	end
	self.boardGap = stencil({ Text = "•••", TextColor3 = INK_SOFT, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 16), AutomaticSize = Enum.AutomaticSize.None, LayoutOrder = 50, Parent = rows })
	self.boardMine = row(51, false)
	self.board = board
end

function OfHud._setBoardOpen(self: any, open: boolean)
	if open and not self.boardOpen then
		cue(self, "ui.sheet")
	end
	self.boardOpen = open
	self.board.Visible = open
	self.pill.Visible = not open
	if open then
		self:_refreshBoard()
	end
end

function OfHud._refreshBoard(self: any)
	local state = self.state
	self.boardAt = os.clock()
	local list = {}
	for _, id in state.rosterOrder do
		local p = state.players[id]
		if p.alive then
			table.insert(list, p)
		end
	end
	table.sort(list, function(a, b)
		if a.tiles ~= b.tiles then
			return a.tiles > b.tiles
		end
		return a.smallID < b.smallID
	end)
	-- StatsColumns: share of the land without fallout (replicated).
	local total = self:_landTotal()
	local myRank = nil
	for i, p in list do
		if p.smallID == state.you then
			myRank = i
		end
	end
	local me = state:me()
	self.myRank = myRank
	self.rankText.Text = if myRank and me then `#{myRank}  ·  {pct(me.tiles / total)}` else `{#list} alive`
	self.aliveText.Text = `{#list} alive`
	if not self.boardOpen then
		return
	end
	local function fill(cells: any, rank: number?, p: any?)
		cells.frame.Visible = p ~= nil
		if p == nil then
			return
		end
		cells.frame:SetAttribute("SmallID", p.smallID)
		cells.rank.Text = tostring(rank)
		cells.name.Text = p.displayName
		cells.land.Text = pct(p.tiles / total)
		cells.gold.Text = Format.renderNumber(p.gold)
		cells.troops.Text = Format.renderTroops(p.troops)
		cells.dot.BackgroundColor3 = self:_color(p.smallID)
		-- Your row: dark gold, edged in gold.
		local mine = p.smallID == state.you
		cells.stroke.Enabled = mine
		cells.frame:SetAttribute("Mine", mine)
		cells.frame.BackgroundColor3 = if mine then HudStyle.GOLD_TOP else INSET
		cells.frame.BackgroundTransparency = if mine then 0 else 1
		cells.rank.TextColor3 = if rank == 1 then GOLD_INK else INK
	end
	for i, cells in self.boardRows do
		fill(cells, i, list[i])
	end
	local outside = myRank ~= nil and myRank > BOARD_ROWS
	self.boardGap.Visible = outside
	fill(self.boardMine, myRank, if outside then list[myRank :: number] else nil)
end

-- A retreat pressed answers at once (Bruno, 2026-11-08): the row says
-- "recalling…" and drops its button until the server confirms, or for
-- RECALL_SECONDS if it never does (a rejected retreat gets its button back).
function OfHud._recall(self: any, key: string)
	self.recalling[key] = os.clock()
	self:_refreshAttacks()
end

function OfHud._recalling(self: any, key: string, confirmed: boolean): boolean
	local at = self.recalling[key]
	if at == nil then
		return false
	elseif confirmed or os.clock() - at > RECALL_SECONDS then
		self.recalling[key] = nil
		return false
	end
	return true
end

-- Attacks (AttacksDisplay): one row per attack or boat, updated in place. As
-- the source: incoming attacks from tribes are left out; your attacks and
-- boats can retreat; boats heading for you show.
function OfHud._refreshAttacks(self: any)
	local state = self.state
	local rows = self.attackRows
	local seen = {}
	local order = 0
	local out = 0
	local function row(key: string, label: string, troops: number, incoming: boolean, cancel: (() -> ())?)
		order += 1
		local r = rows[key]
		local cancellable = cancel ~= nil
		if r and r.cancellable ~= cancellable then
			r.frame:Destroy()
			r = nil
		end
		if r == nil then
			local frame = Kit.new("Frame", { BackgroundColor3 = INSET, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 42), Parent = self.attacksBody })
			Kit.corner(10).Parent = frame
			Kit.stroke(HudStyle.EDGE, 1.5, 0).Parent = frame
			local icon = Kit.glyph(if incoming then "siren" else "sword", { ImageColor3 = if incoming then RED else INK, Size = UDim2.fromOffset(20, 20), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), Parent = frame })
			local name = stencil({ Text = "", TextSize = 18, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 38, 0.5, 0), Size = UDim2.fromOffset(180, 22), AutomaticSize = Enum.AutomaticSize.None, TextTruncate = Enum.TextTruncate.AtEnd, Parent = frame })
			local count = stencil({ Text = "", TextSize = 19, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, if cancellable then -50 else -12, 0.5, 0), Parent = frame })
			if cancel then
				local x = Kit.new("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = W.red, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(36, 32), Parent = frame })
				Kit.corner(8).Parent = x
				Comic.pic("back", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(28, 28), Parent = x })
				x.Activated:Connect(function()
					Dossier.thud()
					cancel()
				end)
				Kit.tip(x, function(card)
					Kit.text({ Text = "Retreat", FontFace = F.uiBold, Parent = card })
				end)
			end
			r = { frame = frame, icon = icon, name = name, count = count, cancellable = cancellable, incoming = incoming }
			rows[key] = r
			if incoming then
				self:_alarmRow(r)
			end
		end
		r.frame.LayoutOrder = order
		r.name.Text = label
		r.count.Text = Format.renderTroops(troops)
		r.count.TextColor3 = if incoming then RED else INK
		seen[key] = true
		if not incoming then
			out += 1
		end
	end
	for _, a in state.attacks do
		local otherId = if a.outgoing then a.target else a.attacker
		local other = state.players[otherId]
		if not a.outgoing and other and other.type == "BOT" then
			continue
		end
		local name = if other then other.displayName else "Wilderness"
		local id = a.id
		local key = "a" .. tostring(id)
		local recalling = self:_recalling(key, a.retreating)
		local cancel = if a.outgoing and not a.retreating and not recalling then function()
			self:_recall(key)
			self.actions.cancelAttack(id)
		end else nil
		row(key, name .. (if a.retreating then " (retreating)" elseif recalling then " (recalling…)" else ""), a.troops, not a.outgoing, cancel)
	end
	for id, u in state.units do
		if u.type ~= "Transport" or u.active == false then
			continue
		end
		if u.owner == state.you then
			local key = "b" .. tostring(id)
			local recalling = self:_recalling(key, u.retreating == true)
			local cancel = if not u.retreating and not recalling and self.actions.cancelBoat then function()
				self:_recall(key)
				self.actions.cancelBoat(id)
			end else nil
			row(key, "Boat" .. (if u.retreating then " (retreating)" elseif recalling then " (recalling…)" else ""), u.troops or 0, false, cancel)
		elseif self.incomingBoats[id] then
			local owner = state.players[u.owner]
			row("b" .. tostring(id), `Boat from {if owner then owner.displayName else "?"}`, u.troops or 0, true, nil)
		end
	end
	for id in self.incomingBoats do
		local u = state.units[id]
		if u == nil or u.active == false then
			self.incomingBoats[id] = nil
		end
	end
	for key, r in rows do
		if not seen[key] then
			r.frame:Destroy()
			rows[key] = nil
			self.recalling[key] = nil
		end
	end
	self.attacks.Visible = order > 0
	self.attacksTitle.Text = if out > 0 then `ATTACKS  ·  {out} out` else "ATTACKS"
end

-- The spawn prompt, pause and the win card -------------------------------------------------

function OfHud._refreshPhase(self: any)
	local state = self.state
	local spawning = state:inSpawnPhase()
	self.spawn.Visible = spawning
	self.top.Visible = not spawning
	local solo = state.gameConfig.gameType == "Singleplayer"
	-- GameRightSidebar: singleplayer keeps its pause button after a win too
	-- (the match runs on with "Keep playing").
	self.pauseButton.Visible = solo
	local paused = state.paused and solo
	if not paused then
		self.pauseDismissed = false
		self:_closePause()
	elseif not self.pauseDismissed then
		self:_openPause()
	end
	self.pausedNote.Visible = paused and self.pauseDismissed == true
	local icon = self.pauseButton:FindFirstChild("Icon") :: ImageLabel?
	if icon then
		Kit.setGlyph(icon, if paused then "play" else "pause")
	end
	if state.winner ~= nil and not self.shownWin then
		-- The winner is a player id, or a team's name in team games: everyone
		-- on the winning team sees VICTORY (ResultModel.card).
		self.shownWin = true
		self:_setResult(false)
		self:_showWin()
	end
	self:_refreshPanel()
end

-- EXPAND NOW: from the match's start until your land first grows, for at most
-- EXPAND_NOTE_TICKS.
function OfHud._refreshExpandNote(self: any)
	local state = self.state
	local me = state:me()
	local ticks = if state.startTick ~= nil then (state.tick or 0) - state.startTick else nil
	if ticks ~= nil and me ~= nil and me.alive and not state:inSpawnPhase() then
		if self.expandFrom == nil then
			self.expandFrom = me.tiles
		elseif me.tiles > self.expandFrom then
			self.expandDone = true
		end
	end
	local blocked = self.expandBlocked ~= nil and self.expandBlocked()
	self.expandNote.Visible = ticks ~= nil
		and ticks < EXPAND_NOTE_TICKS
		and not self.expandDone
		and me ~= nil
		and me.alive
		and not state:inSpawnPhase()
		and not state.paused
		and state.winner == nil
		and not blocked
end

-- WinModal.tick: "You died", once, after you had spawned.
function OfHud._checkDeath(self: any)
	local state = self.state
	local me = state:me()
	-- The Takeover offer while you're out and the nation that beat you lives;
	-- after a takeover you're alive again, and the page goes. Second Spawn
	-- while it's early enough (Runner.SECOND_SPAWN_WINDOW, 10 ticks a second)
	-- and not used this match.
	local out = me ~= nil and not me.alive and state.winner == nil
	local offer = if out and state.arsenal then state.arsenal.takeover else nil
	local early = state.startTick ~= nil and (state.tick or 0) - state.startTick <= 3000
	local respawn = out and early and me.spawnTile ~= nil and not self.respawnUsed
	local credits = 0
	if respawn then
		local view = if self.profileOf then self.profileOf() else nil
		credits = if view and view.boosts then view.boosts.secondSpawn or 0 else 0
	end
	local sig = `{if offer then offer.name else ""}|{respawn}|{credits}`
	if sig ~= self.offerSig then
		self.offerSig = sig
		if (offer or respawn) and self.actions.offered then
			self.actions.offered()
		end
		self.result:setOffer("takeover", if offer then `TAKE OVER {string.upper(offer.name)}` else nil, { robux = LivePrices.of("takeover") }, "Play as them now")
		self.result:setOffer("respawn", if respawn then "REVIVE" else nil, if credits > 0 then { text = "FREE" } else { robux = LivePrices.of("secondSpawn") }, "Same match, new land")
	end
	if self.shownDeath and me ~= nil and me.alive and state.winner == nil then
		self.shownDeath = false
		self.result:hide()
	end
	if self.shownDeath or me == nil or me.alive or state:inSpawnPhase() or me.spawnTile == nil then
		return
	end
	self.shownDeath = true
	self:_setResult(true)
	self:_showWin()
	self:_refreshPanel()
end

-- The verdict (ResultModel.card: won, lost or died, team-aware), the line
-- under it and the four numbers.
function OfHud._setResult(self: any, died: boolean)
	local state = self.state
	local seconds = if state.startTick then math.max(0, state.tick - state.startTick) // 10 else 0
	local card = ResultModel.card(state, died, seconds, self:_landTotal())
	ResultModel.track(self.resultTrack, state:me(), self:_landTotal())
	local t = self.resultTrack
	self.result:set(card.kind, card.sub, { ResultModel.share(t.peakShare), Format.renderTroops(t.maxTroops), tostring(t.eliminated), ResultModel.clock(seconds) })
end

function OfHud._showWin(self: any)
	-- (the pause and leave cards belong to a match still being played)
	self:_closePause()
	if self.leaveModal then
		self.leaveModal.close()
		self.leaveModal = nil
	end
	local me = self.state:me()
	local alive = me ~= nil and me.alive
	-- (a public win: the server starts the next match, and says when)
	local solo = self.state.gameConfig.gameType == "Singleplayer"
	self.result:show(if alive then Lang.t("win_modal.keep") else Lang.t("win_modal.spectate"), solo or self.state.winner == nil)
	cue(self, "ui.sheet")
end

-- A small card over the match (pause, leave): a title, a line under it, then
-- a column of buttons. Returns it and a function adding a button ("yellow"
-- for the main action, "red" to leave, else blue).
local function smallWindow(host: Instance, title: string, subtitle: string?, rows: number, onClose: (() -> ())?): (any, (string, string, () -> ()) -> ())
	local h = 100 + rows * 60
	local card, close = Comic.sheet(host, "Modal", string.upper(title), nil, 350, h, onClose)
	if subtitle then
		Comic.small({ Text = subtitle, Position = Comic.at(20, 58), ZIndex = 4, Parent = card }, 15)
	end
	local n = 0
	local function add(kind: string, text: string, fn: () -> ())
		n += 1
		Comic.button(text, if kind == "yellow" then "leaf" elseif kind == "red" then "tom" else "sky", 25, 50, { Name = text, Position = Comic.at(20, 86 + (n - 1) * 60), Size = Comic.at(310, 50), ZIndex = 5, Parent = card }, fn)
	end
	return { root = card, close = close }, add
end

function OfHud._openPause(self: any)
	if self.pauseModal then
		return
	end
	local state = self.state
	local rows = if self.actions.restartSolo then 5 else 4
	-- Closing with the X keeps the game paused so the map can be looked at;
	-- RESUME, restart and leave unpause as before.
	local unpause = false
	local modal, add = smallWindow(self.root.modal, "Paused", `Solo match  ·  {MenuModel.difficultyName(state.gameConfig.difficulty or "Medium")}`, rows, function()
		self.pauseModal = nil
		if not self.state.paused then
			return
		end
		if unpause then
			self.actions.togglePause(false)
		else
			self.pauseDismissed = true
			self.pausedNote.Visible = true
		end
	end)
	add("yellow", "RESUME", function()
		unpause = true
		modal.close()
	end)
	add("pale", "HOW TO PLAY", function()
		if self.actions.openHowToPlay then
			self.actions.openHowToPlay()
		end
	end)
	add("pale", "SETTINGS", function()
		if self.actions.openSettings then
			self.actions.openSettings()
		end
	end)
	if self.actions.restartSolo then
		add("pale", "RESTART MATCH", function()
			self.pauseModal = nil
			unpause = true
			modal.close()
			self.actions.restartSolo()
		end)
	end
	add("red", "LEAVE MATCH", function()
		self.pauseModal = nil
		unpause = true
		modal.close()
		self.actions.backToMenu()
	end)
	self.pauseModal = modal
end

function OfHud._closePause(self: any)
	local modal = self.pauseModal
	if modal then
		self.pauseModal = nil
		modal.close()
	end
end

function OfHud._confirmLeave(self: any)
	local solo = self.state.gameConfig.gameType == "Singleplayer"
	local modal, add = smallWindow(self.root.modal, "Leave the match?", if solo then "This solo match ends." else "Your nation stays on the map without you.", 2)
	add("red", "LEAVE", function()
		modal.close()
		self.actions.backToMenu()
	end)
	add("pale", "STAY", function()
		modal.close()
	end)
	self.leaveModal = modal
end

function OfHud._refreshClock(self: any)
	local state = self.state
	if state.startTick == nil then
		-- Multiplayer spawn phase: the seconds left to choose (singleplayer
		-- waits for your spawn instead).
		-- The deploying card (Bruno, feature 2): the dial shows the seconds
		-- left and its ring drains; once your capital is down it reads
		-- "DEPLOYING IN n", in solo and multiplayer.
		local verb = if Kit.touch() then "Tap" else "Click"
		local me = state:me()
		local placed = me ~= nil and me.tiles > 0
		local ticksLeft, total = nil, nil
		if state.gameConfig.gameType ~= "Singleplayer" and state.ready then
			total = state:config():numSpawnPhaseTurns()
			ticksLeft = math.max(0, total - state.tick)
		elseif state.deployDeadline ~= nil and state.ready then
			-- Conquest's solo deploy countdown: placed, and still movable.
			placed = true
			total = 10 * (state.gameConfig.soloDeployCountdown or 5)
			ticksLeft = math.max(0, state.deployDeadline - state.tick)
		end
		local left = if ticksLeft then math.max(if placed then 1 else 0, math.ceil(ticksLeft / 10)) else nil
		self.spawnTitle.Text = if placed and left then `DEPLOYING IN {left}` else "PICK WHERE TO START"
		self.clockText.Text, self.clockText.TextColor3 = "0:00", INK -- (not the last match's time)
		-- A clock tick each second of DEPLOYING IN n.
		local ticking = if placed and left then left else nil
		if ticking and ticking ~= self.deployLeft then
			cue(self, "ui.tick")
		end
		self.deployLeft = ticking
		self.spawnText.Text = if placed then `{verb} somewhere else to move.` else `{verb} any free land.`
		self.spawnDial.Visible = left ~= nil
		if left and ticksLeft and total then
			self.spawnCount.Text = tostring(left)
			local lit = math.ceil(SPAWN_SEGMENTS * math.clamp(ticksLeft / math.max(1, total), 0, 1))
			for i, seg in self.spawnRing do
				seg.BackgroundColor3 = if i <= lit then RED else INSET
			end
		end
		return
	end
	local ticks = state.tick - state.startTick
	-- Game.isSpawnImmunityActive: the first spawnImmunityDuration ticks.
	local immune = ticks < state:config():spawnImmunityDuration()
	if immune then
		self.clockCaption.Text = "PROTECTED"
		self:_clockWash(W.green)
		self.clockText.TextColor3 = GOOD_LIGHT
		self.clockText.Text = Kit.clock(math.ceil((state:config():spawnImmunityDuration() - ticks) / 10))
		Kit.setGlyph(self.clockIcon, "shield")
	else
		-- A timed match (OpenFront's maxTimerValue: Blitz) counts down what's
		-- left, red in the last minute; others count up.
		local limit = state.gameConfig and state.gameConfig.maxTimerValue
		local left = if type(limit) == "number" then math.max(0, limit * 60 - ticks // 10) else nil
		local urgent = left ~= nil and left <= 60
		self.clockCaption.Text = if left then "TIME LEFT" else "TIME"
		self:_clockWash(if urgent then W.red else W.slate)
		self.clockText.TextColor3 = if urgent then RED else INK
		self.clockText.Text = Kit.clock(left or ticks // 10)
		Kit.setGlyph(self.clockIcon, "clock")
	end
end

-- The clock's header colour: green while protected, slate after, red in a
-- timed match's last minute. (A phone's clock has no header.)
function OfHud._clockWash(self: any, wash: Color3)
	if self.clockHead and self.clockWashColor ~= wash then
		self.clockWashColor = wash
		HudStyle.setHeaderWash(self.clockHead, wash)
	end
end

-- The hover card ------------------------------------------------------------------------

function OfHud._refreshHover(self: any)
	local state = self.state
	local hoverTile = self.actions.hoverTile
	local tile, terrain = nil, nil
	if hoverTile then
		tile, terrain = hoverTile()
	end
	-- Hidden over the HUD's panels, in dialogs and off the map.
	local mouse = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
	local overUi = false
	for _, o in self.root.gui.Parent:GetGuiObjectsAtPosition(mouse.X, mouse.Y) do
		if o.BackgroundTransparency < 0.95 and o:IsDescendantOf(self.root.gui) and o ~= self.hover and not o:IsDescendantOf(self.hover) then
			overUi = true
			break
		end
	end
	-- No hover on a touch screen or a phone layout (Bruno, 2026-10-27).
	if tile == nil or overUi or not state.ready or Kit.touch() or self.isPhone then
		self.hover.Visible = false
		return
	end
	local owner = state:ownerAt(tile)
	local p = if owner ~= 0 then state.players[owner] else nil
	local ground = terrainName(terrain) or ""
	local land = ground ~= "Ocean" and ground ~= "Lake"
	-- Bruno, 2026-11-10 (review U5): none over water, and none while the
	-- wheel, a build / launch confirmation or build mode has the player's
	-- attention (OfActions draws those in this match frame). The Arsenal
	-- fly-out too: it opens over the hover card's corner (2026-11-11).
	local chosen = if self.actions.chosenBuild then self.actions.chosenBuild() else nil
	local function shown(name: string): boolean
		local o = self.match:FindFirstChild(name)
		return o ~= nil and (o :: GuiObject).Visible
	end
	if not land or chosen ~= nil or shown("Wheel") or shown("ConfirmCard") or shown("ArsenalFly") then
		self.hover.Visible = false
		return
	end
	local who = if p then p.displayName else "Unclaimed"
	local tag = if p and p.type == "BOT" then "Tribe" elseif p and p.type == "NATION" then "Nation" else nil
	self.hoverTitle.Text = `{who}{if tag then `  <font color="#6B675A" size="16">{string.upper(tag)}</font>` else ""}  <font color="#6B675A">•</font>  {ground}`
	local me = state:me()
	local send = if me then Format.renderTroops(me.troops * self.ratio) else "0"
	local action: string?, icon, color = nil, "sword", GOOD
	if state:inSpawnPhase() then
		if owner == 0 then
			action, icon = "Click: start here", "target"
		end
	elseif me == nil or not me.alive then
		action = nil
	elseif owner == state.you then
		action, icon, color = "Your land", "flag", INK_SOFT
	elseif p and HudModel.isAlly(state, owner) then
		action, icon, color = "Your ally: you can't attack", "alliance", INK_SOFT
	elseif p then
		action, icon, color = `Click: attack with {send}`, "sword", RED
	else
		action = `Click: expand with {send}`
	end
	self.hoverActionRow.Visible = action ~= nil
	if action then
		self.hoverAction.Text = action
		self.hoverAction.TextColor3 = color
		Kit.setGlyph(self.hoverIcon, icon)
		self.hoverIcon.ImageColor3 = color
	end
	self.hover.Visible = true
end

-- Notifications -----------------------------------------------------------------------------

local TONE: { [string]: { color: Color3, icon: string } } = {
	danger = { color = W.red, icon = "siren" },
	good = { color = W.green, icon = "check" },
	diplomacy = { color = W.purple, icon = "alliance" },
	info = { color = W.blue, icon = "info" },
}

-- A notification's card in its tone (Bruno, 2026-11-02: the whole border
-- in the colour, with a faint wash of it over the card, not a line down the
-- left edge; dark since style B).
local NOTE_TINT = 0.28
local function tonedPaper(color: Color3, thickness: number, props: { [string]: any }): ImageLabel
	local p = paper(props)
	p.BackgroundColor3 = HudStyle.BG:Lerp(color, NOTE_TINT)
	local stroke = p:FindFirstChildOfClass("UIStroke") :: UIStroke
	-- (the colour is in the fill; the edge stays ink)
	stroke.Thickness = math.max(2, thickness)
	return p
end

-- A boost offered at the moment it helps (2026-11-23, like Takeover): a
-- paper slip above the build bar with what it does and one plate, USE
-- (a saved credit) or its Robux price. Gone after OFFER_SECONDS, or when
-- another offer replaces it. `actions.useBoost` does the rest.
local OFFER_SECONDS = 7
local BOOST_TITLE = { warChest = "WAR CHEST", rearm = "INSTANT REARM", secondSpawn = "REVIVE" }
function OfHud.offerBoost(self: any, which: string, line: string)
	if self.offerSlip then
		self.offerSlip:Destroy()
		self.offerSlip = nil
	end
	local product = Catalog.product(which)
	if product == nil or not self.match.Visible then
		return
	end
	local view = if self.profileOf then self.profileOf() else nil
	local credits = if view and view.boosts then view.boosts[which] or 0 else 0
	local phone = self.isPhone == true
	local w, h = if phone then 360 else 460, if phone then 64 else 78
	local slip = Kit.new("ImageLabel", { Name = "BoostOffer", Image = "", BackgroundColor3 = HudStyle.BG, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, if phone then -150 else -190), Size = UDim2.fromOffset(w, h), ZIndex = 30, Parent = self.match })
	Kit.corner(12).Parent = slip
	Kit.stroke(HudStyle.EDGE, 4, 0).Parent = slip
	HudStyle.shadow(slip, 6)
	HudStyle.wash(slip, W.green, 0.08, 0.45)
	self.offerSlip = slip
	if self.actions.offered then
		self.actions.offered()
	end
	stencil({ Text = BOOST_TITLE[which] or string.upper(product.name), TextSize = if phone then 20 else 24, TextColor3 = INK, Position = UDim2.fromOffset(12, 6), ZIndex = 31, Parent = slip })
	typed({ Text = line, TextSize = if phone then 13 else 15, TextColor3 = INK, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.None, Position = UDim2.fromOffset(12, if phone then 30 else 36), Size = UDim2.fromOffset(w - 150, h - (if phone then 32 else 40)), ZIndex = 31, Parent = slip })
	local buy = Kit.new("ImageButton", { Name = "Buy", AutoButtonColor = false, BackgroundColor3 = W.green, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(120, h - 18), ZIndex = 31, Parent = slip })
	Kit.corner(5).Parent = buy
	local row = Kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 32, Parent = buy })
	Kit.list(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center).Parent = row
	if credits > 0 then
		stencil({ Text = `USE ({credits})`, TextSize = if phone then 20 else 24, TextColor3 = C.sheet, LayoutOrder = 1, ZIndex = 32, Parent = row })
	else
		Kit.new("ImageLabel", { BackgroundTransparency = 1, Image = UiAssets.robux, Size = UDim2.fromOffset(22, 22), LayoutOrder = 1, ZIndex = 32, Parent = row })
		stencil({ Text = tostring(LivePrices.of(product.key)), TextSize = if phone then 22 else 26, TextColor3 = C.sheet, LayoutOrder = 2, ZIndex = 32, Parent = row })
	end
	-- A red X on the corner (Bruno, 2026-12-25), its touch area bigger than it is.
	-- It only closes this one: the next time it would help, it is offered again.
	local close = Kit.new("TextButton", { Name = "Close", Text = "", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, 4, 0, -4), Size = UDim2.fromOffset(44, 44), ZIndex = 33, Parent = slip })
	local knob = Kit.new("Frame", { BackgroundColor3 = Color3.fromRGB(245, 38, 31), BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(30, 30), ZIndex = 33, Parent = close })
	Kit.corner(15).Parent = knob
	Kit.stroke(HudStyle.EDGE, 3, 0).Parent = knob
	stencil({ Text = "X", TextSize = 20, TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 34, Parent = knob })
	Dossier.clicky(close, 1.12)
	close.Activated:Connect(function()
		Dossier.click()
		slip:Destroy()
		if self.offerSlip == slip then
			self.offerSlip = nil
		end
	end)
	Dossier.clicky(buy, 1.04)
	buy.Activated:Connect(function()
		Dossier.click()
		slip:Destroy()
		if self.offerSlip == slip then
			self.offerSlip = nil
		end
		if self.actions and self.actions.useBoost then
			self.actions.useBoost(which)
		end
	end)
	task.delay(OFFER_SECONDS, function()
		if self.offerSlip == slip then
			slip:Destroy()
			self.offerSlip = nil
		end
	end)
end

function OfHud.notify(self: any, text: string, tone: string?)
	local style = TONE[tone or "info"] or TONE.info
	if self.isPhone then
		-- One short line (Bruno, 2026-10-27: small, out of the way).
		text = string.gsub(text, "^Conquered (.-), received (.-) gold$", "Conquered %1 · +%2")
	end
	local danger = tone == "danger"
	local seconds = (if danger then DANGER_SECONDS else NOTE_SECONDS) * (if self.isPhone then 0.6 else 1)
	-- A repeat of any line still showing counts up and moves to the top
	-- instead of stacking ("trade ship captured by Mongolia / Iceland" took
	-- turns and never merged), but never stays past NOTE_LIFE.
	for i, n in self.notes do
		if n.text == text and n.frame.Parent then
			n.count += 1
			n.counter.Text = `x{n.count}`
			n.counter.Visible = true
			n.expires = math.min(os.clock() + seconds, n.born + NOTE_LIFE)
			self.noteCount += 1
			n.frame.LayoutOrder = -self.noteCount
			table.remove(self.notes, i)
			table.insert(self.notes, n)
			return
		end
	end
	self.noteCount += 1
	if self.isPhone then
		-- A one-line slip, gone sooner.
		local slip = tonedPaper(style.color, 1.5, { Size = UDim2.new(1, 0, 0, 22), LayoutOrder = -self.noteCount, Parent = self.notesHost })
		Kit.glyph(style.icon, { ImageColor3 = style.color, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), Size = UDim2.fromOffset(13, 13), Parent = slip })
		-- Shrinks to fit before truncating, so the nation at the end of
		-- "Naval invasion incoming from …" stays readable (2026-10-28 video).
		local line = typed({ Text = text, TextColor3 = INK, TextSize = 13, TextScaled = true, TextTruncate = Enum.TextTruncate.AtEnd, AutomaticSize = Enum.AutomaticSize.None, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 26, 0.5, 0), Size = UDim2.new(1, -60, 1, 0), Parent = slip })
		Kit.new("UITextSizeConstraint", { MaxTextSize = 13, MinTextSize = 9, Parent = line })
		local slipCounter = stencil({ Text = "", TextSize = 14, TextColor3 = style.color, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Visible = false, Parent = slip })
		table.insert(self.notes, { frame = slip, text = text, count = 1, counter = slipCounter, danger = danger, born = os.clock(), expires = os.clock() + seconds })
		self:_trimNotes()
		return
	end
	-- A paper slip framed and washed in the tone's colour.
	local card = tonedPaper(style.color, 2, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = -self.noteCount, Parent = self.notesHost })
	Kit.new("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 50), PaddingRight = UDim.new(0, 44), Parent = card })
	Kit.glyph(style.icon, { ImageColor3 = style.color, Position = UDim2.fromOffset(-36, 0), Size = UDim2.fromOffset(22, 22), Parent = card })
	typed({ Text = text, TextColor3 = INK, TextSize = 18, TextWrapped = true, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = card })
	local counter = stencil({ Text = "", TextSize = 17, TextColor3 = style.color, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 36, 0, 0), Visible = false, Parent = card })
	table.insert(self.notes, {
		frame = card,
		text = text,
		count = 1,
		counter = counter,
		danger = danger,
		born = os.clock(),
		expires = os.clock() + seconds,
	})
	self:_trimNotes()
end

-- Over MAX_NOTES, the oldest routine line goes first, so a pile of trade-ship
-- news can't push out an atom-bomb alert (2026-11-10 review).
function OfHud._trimNotes(self: any)
	while #self.notes > MAX_NOTES do
		local at = 1
		for i, n in self.notes do
			if not n.danger then
				at = i
				break
			end
		end
		local old = table.remove(self.notes, at)
		old.frame:Destroy()
	end
end

function OfHud._expireNotes(self: any)
	-- Not over the result card (2026-11-10 review: they showed behind it).
	local hide = self.result:visible()
	if self.notesHost.Visible == hide then
		self.notesHost.Visible = not hide
	end
	-- Phones: while a build or launch banner (OfActions, top centre) is up,
	-- the notes move under it; it hid their text (2026-11-04 videos).
	if self.isPhone then
		local banner = self.match:FindFirstChild("BuildBanner") :: GuiObject?
		local y = if banner and banner.Visible then 158 else 104
		if self.notesHost.Position.Y.Offset ~= y then
			self.notesHost.Position = UDim2.fromOffset(12, y)
		end
	end
	local now = os.clock()
	for i = #self.notes, 1, -1 do
		local n = self.notes[i]
		if now >= n.expires then
			n.frame:Destroy()
			table.remove(self.notes, i)
		end
	end
end

function OfHud._clearNotes(self: any)
	for _, n in self.notes do
		n.frame:Destroy()
	end
	self.notes = {}
end

function OfHud.destroy(self: any)
	for _, c in self.connections do
		c:Disconnect()
	end
	if self.countConn then
		self.countConn:Disconnect()
		self.countConn = nil
	end
	self:_closePause()
	self.result:destroy()
	self.match:Destroy()
end

return OfHud
