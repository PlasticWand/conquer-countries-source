--!strict
-- The pieces the windows are built from. They were the classified-dossier
-- look (2026-10-26); since 2026-12-24 they draw Comic War (Bruno, style B):
-- blue pages with halftone dots, white cards and yellow plates in fat black
-- ink with a hard shadow. The names stay ("stencil", "manila", "paper") so
-- every window changed at once. New screens use Ui/Comic; the click squash,
-- its thud and the hit pads here serve both.

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)
local UiAssets = require(script.Parent.UiAssets)

local C = Theme.color
local F = Theme.font
local A = UiAssets.dossier

local Dossier = {}
-- The art ids, for screens that pick a piece by name.
Dossier.A = A

-- Hover motion: a springy pop out, a plain settle back.
Dossier.SPRING = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
Dossier.SETTLE = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- The menus' button press: a chunky comic pop (art/sound, "ui.press").
local THUD_ID = "rbxassetid://139711645790029"

-- MenuController sets this from the player's Sounds setting.
Dossier.soundsOn = true
-- In a match OpenFrontClient sets this to play Bruno's HUD click instead of
-- the menus' thud (2026-10-30).
Dossier.clickOverride = nil :: (() -> ())?

local SOUNDS: { [string]: { id: string, volume: number } } = {
	Thud = { id = THUD_ID, volume = 0.35 },
}
local sounds: { [string]: Sound? } = {}
local lastPlayed: { [string]: number } = {}

local function sound(name: string): Sound
	local s = sounds[name]
	if s and s.Parent then
		return s
	end
	local def = SOUNDS[name]
	local made = Kit.new("Sound", { Name = "Dossier" .. name, SoundId = def.id, Volume = def.volume, Parent = SoundService }) :: Sound
	sounds[name] = made
	return made
end

local function play(name: string, gap: number)
	local now = os.clock()
	if not Dossier.soundsOn or now - (lastPlayed[name] or 0) < gap then
		return
	end
	lastPlayed[name] = now
	SoundService:PlayLocalSound(sound(name))
end

function Dossier.thud()
	local override = Dossier.clickOverride
	if override then
		override()
		return
	end
	play("Thud", 0.05)
end

-- Loads the sound now, so the first click isn't silent.
function Dossier.preload()
	for name in SOUNDS do
		sound(name)
	end
end

function Dossier.click()
	if Kit.onActivated then
		Kit.onActivated()
	end
end

function Dossier.merge(defaults: { [string]: any }, props: { [string]: any }): { [string]: any }
	for k, v in props do
		defaults[k] = v
	end
	return defaults
end
local merge = Dossier.merge

-- Whether `parent` is a window's own header or body: words straight on it
-- are light (outlined in the header), cards inside keep their ink.
local function onDarkSurface(parent: any): boolean
	if typeof(parent) ~= "Instance" or not parent:IsA("GuiObject") then
		return false
	end
	local up = parent.Parent
	return up ~= nil and up:GetAttribute("DarkStyle") == true and (parent.Name == "Header" or parent.Name == "Body" or parent.Name == "Board")
end
Dossier.onDarkSurface = onDarkSurface

-- The fat ink edge of big words on a picture or a coloured page.
local function ink(label: TextLabel, thickness: number)
	if label:FindFirstChildOfClass("UIStroke") == nil then
		Kit.new("UIStroke", { Name = "Ink", Color = C.inkBlack, Thickness = thickness, LineJoinMode = Enum.LineJoinMode.Round, Parent = label })
	end
end

local function onPage(label: TextLabel, props: { [string]: any })
	if not onDarkSurface(props.Parent) then
		return
	end
	local color = props.TextColor3
	if color == nil or color == C.inkBlack or color == C.inkFaded then
		label.TextColor3 = Color3.new(1, 1, 1)
		if props.Parent.Name == "Header" then
			ink(label, 3)
		end
	elseif color == C.stamp then
		label.TextColor3 = C.hazard
	end
end

-- Big words.
function Dossier.stencil(props: { [string]: any }): TextLabel
	local label = Kit.label(merge({ FontFace = F.stencil, TextColor3 = C.inkBlack, TextSize = 40 }, props))
	onPage(label, props)
	return label
end
local stencil = Dossier.stencil

-- Small print.
function Dossier.typed(props: { [string]: any }): TextLabel
	local label = Kit.label(merge({ FontFace = F.typewriter, TextColor3 = C.inkFaded, TextSize = 18 }, props))
	onPage(label, props)
	return label
end

-- The hard shadow.
local function shade(parent: Instance, drop: number)
	Kit.new("UIShadow", { Color = C.inkBlack, Transparency = 0, Offset = UDim2.fromOffset(drop, drop), Parent = parent })
end
Dossier.shade = shade

-- The paper look's props, gone with it: torn strips, tape, clips, stamps,
-- textures and folders. Whoever asks for one gets nothing, and draws its
-- plain fallback.
local GONE = { stamp_secret = true, star_stamp = true, paperclip = true, pin = true, header_paper = true, folder_card = true, folder_portrait = true, folder_report = true, folder_tall = true, tile_card = true, tile_folder = true, title_band = true, hud_plaque = true, hud_rail = true, plate_play = true, plate_rivet_yellow = true, plate_rivet_pale = true, close_red = true, photo_grunge = true, compass_big = true, red_square = true, red_tape = true }
local function gone(name: string): boolean
	return GONE[name] == true or string.sub(name, 1, 4) == "tape" or string.sub(name, 1, 4) == "tex_" or string.sub(name, 1, 6) == "stamp_"
end

-- The painted comic picture that took an old piece's place.
local COMIC: { [string]: string } = {
	slot_city = "city", slot_port = "port", slot_factory = "factory", slot_silo = "silo", slot_sam = "sam", slot_defense = "shield", slot_warship = "ship",
	slot_atom = "atom", slot_hydrogen = "hydrogen", slot_mirv = "mirv", slot_mega = "mega", slot_scatter = "scatter", slot_airfield = "airstrike", slot_airstrike = "airstrike",
	slot_artillery = "artillery", slot_coastal = "coastal", slot_fieldworks = "fieldworks", slot_paratroopers = "paratroopers", slot_railgun = "railgun", slot_railgunshot = "railgun", slot_sabotage = "sabotage",
	arsenal_reinforcements = "reinforce", arsenal_mega = "mega", arsenal_scatter = "scatter", arsenal_artillery = "artillery", arsenal_airstrike = "airstrike", arsenal_railgun = "railgun",
	arsenal_paratroopers = "paratroopers", arsenal_coastal = "coastal", arsenal_sabotage = "sabotage", arsenal_fieldworks = "fieldworks", arsenal_rapidreload = "rapidreload", arsenal_general = "general", arsenal_2xstars = "star",
	crate_wood = "crate_closed", crate_pile3 = "crate_closed", crate_pile5 = "crate_open", crate_ad = "gift", crate_stars = "star",
	icon_armory = "crate_open", icon_boost = "lightning", icon_crates = "crate_closed", icon_flag = "flag", icon_party = "friends", icon_settings = "gear", icon_shield = "shield", icon_star = "star", icon_team = "friends", icon_compass = "globe",
	idea_buildings = "city", idea_crown = "crown", idea_handshake = "friends", idea_radiation = "atom", idea_ship = "ship", idea_sword = "swords", idea_target = "flag",
	result_crown = "crown", result_skull = "zombie", badge_soldier = "helmet", bld_warship = "ship", bld_city = "city", bld_port = "port", bld_factory = "factory", bld_silo = "silo", bld_sam = "sam", bld_defense = "shield",
}
-- Its asset id, or nil.
function Dossier.comic(name: string): string?
	return if COMIC[name] then UiAssets.comic[COMIC[name]] else nil
end

-- A piece of art, or nil when it isn't uploaded or left with the paper look.
function Dossier.art(name: string, props: { [string]: any }): ImageLabel?
	local painted = Dossier.comic(name)
	if painted then
		local pic = Kit.new("ImageLabel", merge({ BackgroundTransparency = 1, Image = painted }, props))
		-- (its own colours, whole: callers tinted and cropped the old ones)
		pic.ImageColor3, pic.ScaleType = Color3.new(1, 1, 1), Enum.ScaleType.Fit
		return pic
	end
	if (A[name] or "") == "" or gone(name) then
		return nil
	end
	return Kit.new("ImageLabel", merge({ BackgroundTransparency = 1, Image = A[name], ScaleType = Enum.ScaleType.Fit }, props))
end
local art = Dossier.art

-- An icon: the dossier art, else the atlas glyph in ink.
function Dossier.icon(name: string, glyph: string, props: { [string]: any }): ImageLabel
	return art(name, props) or Kit.glyph(glyph, merge({ ImageColor3 = C.inkBlack }, props))
end

-- A flat surface (a Frame-like ImageLabel or a clickable ImageButton).
function Dossier.surface(className: string, _tex: string, color: Color3, props: { [string]: any }): any
	local inst = Kit.new(className, { BackgroundColor3 = color, BorderSizePixel = 0, Image = "" })
	if className == "ImageButton" then
		inst.AutoButtonColor = false
	end
	for k, v in props do
		if k ~= "Parent" then
			inst[k] = v
		end
	end
	inst.Parent = props.Parent
	return inst
end
local surface = Dossier.surface

-- The same (it was a torn picture spread over a box).
function Dossier.sheet(className: string, _stretch: string, tex: string, color: Color3, props: { [string]: any }): any
	return surface(className, tex, color, props)
end

-- A soft shadow under a surface (same place, size and turn, nudged down).
function Dossier.shadow(parent: Instance, props: { [string]: any }, z: number): Frame
	local s = Kit.new("Frame", {
		Name = "Shadow",
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		Position = (props.Position :: UDim2) + UDim2.fromOffset(5, 8),
		Size = props.Size,
		Rotation = props.Rotation or 0,
		ZIndex = z,
		Parent = parent,
	})
	Kit.corner(5).Parent = s
	return s
end

-- A second-choice button (CANCEL, HOW TO PLAY): blue, white words.
local SKY = Color3.fromHex("#2E9BFF")
function Dossier.inkButton(parent: Instance, text: string, props: { [string]: any }): TextButton
	local button = Kit.new("TextButton", merge({ Text = "", AutoButtonColor = false, BackgroundColor3 = SKY, BorderSizePixel = 0 }, props))
	Kit.stroke(C.inkBlack, 4, 0).Parent = button
	shade(button, 5)
	stencil({ Name = "Label", Text = text, TextSize = 26, TextColor3 = C.sheet, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = button })
	button.MouseEnter:Connect(function()
		if not Kit.covered(button) then
			button.BackgroundColor3 = SKY:Lerp(Color3.new(1, 1, 1), 0.2)
		end
	end)
	button.MouseLeave:Connect(function()
		button.BackgroundColor3 = SKY
	end)
	button.Activated:Connect(Dossier.click)
	button.Parent = props.Parent
	return button
end

-- The main button (START, prices): yellow with dots. Place it by its centre
-- (AnchorPoint 0.5, 0.5) so it squashes evenly. `text` may be "" when the
-- caller lays out its own label.
function Dossier.plate(parent: Instance, text: string, props: { [string]: any }, textSize: number): ImageButton
	local button = Kit.new("ImageButton", merge({ AutoButtonColor = false, BackgroundColor3 = C.hazard, BorderSizePixel = 0, Image = "" }, props))
	Kit.stroke(C.inkBlack, 4, 0).Parent = button
	shade(button, 6)
	if text ~= "" then
		stencil({ Name = "Label", Text = text, TextSize = textSize, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Parent = button })
	end
	button.Activated:Connect(Dossier.click)
	button.Parent = props.Parent
	return button
end

-- Every button's click (Bruno, 2026-10-26: the SOLO stamp's thump): the
-- `target` (the button, or a picture under a hit area) squashes on press
-- and springs back, with the stamp thud. Hovered, it sits at `hover` (1 =
-- unchanged). The target must be anchored at its centre: UIScale scales about
-- the anchor point. `thud` false leaves the sound to the caller.
-- A UIScale grows about its object's AnchorPoint, so a hovered thing is
-- re-anchored at its centre first, staying where it is (Bruno, 2026-10-29:
-- every hover grows from the middle, never the top-left corner). Layouts
-- place children ignoring AnchorPoint, so there only the anchor changes; an
-- automatically sized object outside a layout is left as it is.
local CENTRE = Vector2.new(0.5, 0.5)
function Dossier.centreAnchor(target: GuiObject)
	local a = target.AnchorPoint
	if a == CENTRE then
		return
	end
	local parent = target.Parent
	if parent and parent:FindFirstChildWhichIsA("UIGridStyleLayout") then
		target.AnchorPoint = CENTRE
		return
	end
	if target.AutomaticSize ~= Enum.AutomaticSize.None then
		return
	end
	local s = target.Size
	target.Position += UDim2.new(s.X.Scale * (0.5 - a.X), s.X.Offset * (0.5 - a.X), s.Y.Scale * (0.5 - a.Y), s.Y.Offset * (0.5 - a.Y))
	target.AnchorPoint = CENTRE
end

function Dossier.clicky(button: GuiButton, hover: number, target: GuiObject?, thud: boolean?): UIScale
	local scaled: GuiObject = target or button
	local s = Kit.new("UIScale", { Parent = scaled })
	local over = false
	-- A separate target (a menu folder, a tile's face) is placed and
	-- animated by its owner, which anchors it itself.
	local function centre()
		if target == nil then
			Dossier.centreAnchor(button)
		end
	end
	button.MouseEnter:Connect(function()
		if Kit.covered(button) then
			return
		end
		centre()
		over = true
		TweenService:Create(s, Dossier.SPRING, { Scale = hover }):Play()
	end)
	button.MouseLeave:Connect(function()
		over = false
		TweenService:Create(s, Dossier.SETTLE, { Scale = 1 }):Play()
	end)
	button.MouseButton1Down:Connect(function()
		-- A tap on touch has no hover first.
		centre()
		TweenService:Create(s, TweenInfo.new(0.06), { Scale = hover * 0.9 }):Play()
	end)
	button.MouseButton1Up:Connect(function()
		TweenService:Create(s, Dossier.SPRING, { Scale = if over then hover else 1 }):Play()
	end)
	if thud ~= false then
		button.Activated:Connect(Dossier.thud)
	end
	return s
end

-- A tile in a grid (its cell is a layout slot, so the picture moves inside
-- it): hovering lifts `face` by `rise` px with a darker shadow under it,
-- clicking squashes it. `face` must be anchored at its centre, at the cell's
-- centre; `shade` is its shadow, placed the same way and nudged down.
function Dossier.liftTile(cell: GuiButton, face: GuiObject, shade: GuiObject?, rise: number)
	local home = face.Position
	local shadeHome = if shade then shade.Position else nil
	Dossier.clicky(cell, 1, face)
	cell.MouseEnter:Connect(function()
		if Kit.covered(cell) then
			return
		end
		TweenService:Create(face, Dossier.SPRING, { Position = home - UDim2.fromOffset(0, rise) }):Play()
		if shade and shadeHome then
			TweenService:Create(shade, Dossier.SPRING, { Position = shadeHome - UDim2.fromOffset(-2, rise - 6), BackgroundTransparency = 0.5 }):Play()
		end
	end)
	cell.MouseLeave:Connect(function()
		TweenService:Create(face, Dossier.SETTLE, { Position = home }):Play()
		if shade and shadeHome then
			TweenService:Create(shade, Dossier.SETTLE, { Position = shadeHome, BackgroundTransparency = 0.68 }):Play()
		end
	end)
end

export type Window = {
	root: Frame,
	window: Frame,
	header: Frame,
	body: GuiObject,
	close: () -> (),
	-- Reference pixels to canvas units.
	at: (x: number, y: number) -> UDim2,
	sz: (w: number, h: number) -> UDim2,
	k: number,
	-- The layout's size in its own units (the reference picture; on a phone,
	-- the body in canvas units).
	width: number,
	height: number,
}

-- A dossier window over the menu, laid out in the pixels of Bruno's
-- reference picture (`refW` x `refH`), scaled to `height` canvas units: a
-- dimmed desk behind, a manila folder with its tab at the top left, and the
-- stained board inside from `boardTop` (reference pixels) down. The desk takes
-- every click and hover meant for what is under it, and doesn't close the
-- window (Bruno, 2026-10-27: a stray click loses nothing). The close button
-- is the caller's (its style differs per window); `close` closes.
function Dossier.window(host: Instance, refW: number, refH: number, height: number, boardTop: number, onClose: (() -> ())?): Window
	local k = height / refH
	-- A tooltip shown for something under the window would stay stuck on top.
	Kit.hideTip()
	local function at(x: number, y: number): UDim2
		return UDim2.fromOffset(math.round(x * k), math.round(y * k))
	end
	local function sz(w: number, h: number): UDim2
		return UDim2.fromOffset(math.round(w * k), math.round(h * k))
	end
	local root = Kit.new("Frame", { Name = "Modal", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = host }) :: Frame
	Kit.new("TextButton", { Name = "Scrim", Text = "", AutoButtonColor = false, BackgroundColor3 = C.desk, BackgroundTransparency = 0.35, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = root })
	-- The dark style (Bruno, 2026-11-23: every window like the Campaign
	-- Pass): a dark body, a banner washed in the window's colour over its
	-- header (Dossier.style, set by the caller before opening), a soft rim.
	local style: { [string]: any } = Dossier.style or {}
	Dossier.style = nil
	local window = Kit.new("Frame", { Name = "Window", BackgroundColor3 = Dossier.DARK, BorderSizePixel = 0, ClipsDescendants = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = sz(refW, refH), Parent = root }) :: Frame
	window:SetAttribute("DarkStyle", true)
	Kit.stroke(C.inkBlack, math.max(4, math.round(7 * k)), 0).Parent = window
	shade(window, math.max(6, math.round(10 * k)))
	Dossier.banner(window, sz(refW, style.bannerH or math.max(boardTop, 200)), style, 0)
	local header = Kit.new("Frame", { Name = "Header", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = window }) :: Frame
	local body = Kit.new("Frame", { Name = "Body", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = window }) :: Frame
	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		Kit.hideTip()
		root:Destroy()
		if onClose then
			onClose()
		end
	end
	return { root = root, window = window, header = header, body = body, close = close, at = at, sz = sz, k = k, width = refW, height = refH }
end

-- The dark style (2026-11-23) ---------------------------------------------------------------
Dossier.DARK = Color3.fromHex("#0F66C4") -- a window's page: blue, with dots
-- Set just before opening a window: { wash: Color3?, art: string?, bannerH: number? }
-- (bannerH in the window's reference pixels).
Dossier.style = nil :: { [string]: any }?

-- A window's top strip: flat in its colour with dots and a sun's rays, and
-- a fat ink edge under it.
function Dossier.banner(parent: Instance, size: UDim2, style: { [string]: any }, _radius: number): Frame
	local wash: Color3 = style.wash or Color3.fromHex("#C9902A")
	local h, s, v = wash:ToHSV()
	wash = Color3.fromHSV(h, math.max(s, 0.75), math.max(v, 0.85))
	local band = Kit.new("Frame", { Name = "Banner", BackgroundColor3 = wash, BorderSizePixel = 0, ClipsDescendants = true, Size = size, ZIndex = 1, Parent = parent }) :: Frame
	Kit.new("ImageLabel", { Name = "Rays", BackgroundTransparency = 1, Image = UiAssets.comic.rays, ImageColor3 = wash:Lerp(Color3.new(1, 1, 1), 0.22), ScaleType = Enum.ScaleType.Crop, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.75, 0.6), Size = UDim2.fromScale(1.7, 1.7), SizeConstraint = Enum.SizeConstraint.RelativeXX, ZIndex = 1, Parent = band })
	Kit.new("Frame", { Name = "Edge", BackgroundColor3 = C.inkBlack, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 5), ZIndex = 2, Parent = band })
	return band
end

-- Whether `inst` is inside a dark-style window.
function Dossier.inDark(inst: Instance?): boolean
	local node = inst
	while node do
		if node:GetAttribute("DarkStyle") then
			return true
		end
		node = node.Parent
	end
	return false
end

-- A soft dark outline that keeps white text readable on any colour.
function Dossier.outline(label: TextLabel): TextLabel
	ink(label, 3)
	return label
end

-- A phone's windows fill the screen (Bruno, 2026-10-27).
Dossier.PHONE_HEADER = 78

-- A phone window whose content is laid out in a reference picture's pixels
-- at scale `k`, inside `body` (say, a scrolling page in the window's body).
function Dossier.rescaled(w: Window, k: number, body: GuiObject): Window
	local function at(x: number, y: number): UDim2
		return UDim2.fromOffset(math.round(x * k), math.round(y * k))
	end
	local function sz(x: number, y: number): UDim2
		return UDim2.fromOffset(math.round(x * k), math.round(y * k))
	end
	return { root = w.root, window = w.window, header = w.header, body = body, close = w.close, at = at, sz = sz, k = k, width = w.width / k, height = w.height / k }
end

-- True when the screen root is laid out for a phone (Root.compact).
function Dossier.phone(): boolean
	return Kit.root ~= nil and Kit.root.compact == true
end

-- A window on a phone: the stained board fills the safe area, with a band
-- along the top for the header (the title right of Roblox's buttons, the
-- red close button at the right; callers add tabs and notes in the gap
-- between, lined up leftwards from x = width - 84) and the body under it.
-- Everything is in canvas units (`at`, `sz`, k = 1); `width` x `height` is
-- the body.
function Dossier.phoneWindow(host: Instance, title: string, onClose: (() -> ())?): Window
	local r = Kit.root
	local W, H = r.width, r.height
	Kit.hideTip()
	local function at(x: number, y: number): UDim2
		return UDim2.fromOffset(math.round(x), math.round(y))
	end
	local function sz(w: number, h: number): UDim2
		return UDim2.fromOffset(math.round(w), math.round(h))
	end
	local root = Kit.new("Frame", { Name = "Modal", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = host }) :: Frame
	Kit.new("TextButton", { Name = "Scrim", Text = "", AutoButtonColor = false, BackgroundColor3 = C.desk, BackgroundTransparency = 0, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Parent = root })
	local style: { [string]: any } = Dossier.style or {}
	Dossier.style = nil
	local window = Kit.new("Frame", { Name = "Window", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = root }) :: Frame
	window:SetAttribute("DarkStyle", true)
	local board = Kit.new("Frame", { Name = "Board", BackgroundColor3 = Dossier.DARK, BorderSizePixel = 0, Position = at(4, 4), Size = sz(W - 8, H - 8), ZIndex = 1, Parent = window })
	Kit.stroke(C.inkBlack, 4, 0).Parent = board
	Dossier.banner(board, sz(W - 8, Dossier.PHONE_HEADER - 4), style, 0)
	local header = Kit.new("Frame", { Name = "Header", BackgroundTransparency = 1, Size = sz(W, Dossier.PHONE_HEADER), ZIndex = 3, Parent = window }) :: Frame
	local body = Kit.new("Frame", { Name = "Body", BackgroundTransparency = 1, Position = at(0, Dossier.PHONE_HEADER), Size = sz(W, H - Dossier.PHONE_HEADER), ZIndex = 2, Parent = window }) :: Frame
	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		Kit.hideTip()
		root:Destroy()
		if onClose then
			onClose()
		end
	end
	-- The title on a torn paper strip, clear of Roblox's buttons.
	local left = math.max(12, r.topLeft - 4)
	local strip = Kit.new("Frame", { Name = "Title", BackgroundTransparency = 1, Position = at(left, 8), Size = sz(0, 62), AutomaticSize = Enum.AutomaticSize.X, Parent = header })
	Kit.padding(0, 6).Parent = strip
	local t = stencil({ Text = title, TextSize = 54, TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Parent = strip })
	ink(t, 4)
	Kit.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Parent = strip })
	Dossier.closeRed(header, at(W - 42, 39), sz(62, 62), close)
	return { root = root, window = window, header = header, body = body, close = close, at = at, sz = sz, k = 1, width = W, height = H - Dossier.PHONE_HEADER }
end

-- Text size for stencil caps `cap` reference pixels tall (Oswald's caps are
-- about half its size). Roblox caps TextSize at 100: see bigCaps.
function Dossier.capSize(w: Window, cap: number): number
	return math.min(100, math.round(cap / 0.5 * w.k))
end

-- A window title, whose caps need more than TextSize 100: drawn at 100 and
-- scaled up.
function Dossier.bigCaps(w: Window, cap: number, props: { [string]: any }): TextLabel
	local dark = onDarkSurface(props.Parent)
	local label = stencil(merge({ TextSize = 100 }, props))
	if dark then
		label.TextColor3 = Color3.new(1, 1, 1)
	end
	if dark then
		ink(label, 5)
	end
	Kit.new("UIScale", { Scale = cap / 0.5 * w.k / 100, Parent = label })
	return label
end

-- (It aged a picture like an old print; comic pictures stay bright.)
function Dossier.age(_pic: GuiObject) end

-- A white card in ink, with a hard shadow, filling `props`' box.
function Dossier.cardArt(className: string, _artName: string, props: { [string]: any }): any
	local card = Kit.new(className, merge({ BackgroundColor3 = C.manila, BorderSizePixel = 0, Image = "", AutoButtonColor = if className == "ImageButton" then false else nil }, props))
	Kit.stroke(C.inkBlack, 4, 0).Parent = card
	shade(card, 5)
	return card
end

-- Where a window's title goes (it sits right on the banner).
function Dossier.headerPaper(w: Window, x: number, y: number, ww: number, hh: number, _rot: number): ImageLabel
	return Kit.new("ImageLabel", { Name = "HeaderPaper", BackgroundTransparency = 1, Image = "", Position = w.at(x, y), Size = w.sz(ww, hh), Parent = w.header }) :: ImageLabel
end

function Dossier.starStamp(parent: Instance, w: Window, cx: number, cy: number, size: number, alpha: number)
	art("star_stamp", { Name = "Star", AnchorPoint = Vector2.new(0.5, 0.5), Position = w.at(cx, cy), Size = w.sz(size, size), ImageTransparency = alpha, Rotation = -10, Parent = parent })
end

function Dossier.pin(parent: Instance, w: Window, x: number, y: number)
	art("pin", { Name = "Pin", AnchorPoint = Vector2.new(0.5, 0.75), Position = w.at(x, y), Size = w.sz(30, 42), ZIndex = 4, Parent = parent })
end

function Dossier.clip(parent: Instance, w: Window, cx: number, cy: number, h: number, rot: number)
	art("paperclip", { Name = "Clip", AnchorPoint = Vector2.new(0.5, 0.5), Position = w.at(cx, cy), Size = w.sz(h * 0.28, h), Rotation = rot, ZIndex = 4, Parent = parent })
end

function Dossier.tape(parent: Instance, w: Window, name: string, cx: number, cy: number, ww: number, hh: number, rot: number)
	art(name, { Name = "Tape", AnchorPoint = Vector2.new(0.5, 0.5), Position = w.at(cx, cy), Size = w.sz(ww, hh), Rotation = rot, ScaleType = Enum.ScaleType.Stretch, ZIndex = 4, Parent = parent })
end

-- A bigger invisible tap area for a small control on a phone (audit F12;
-- Apple's minimum is 44 points, and GUI units here are points). Nothing
-- changes on screen. `onActivate` runs for taps that land on the pad;
-- `maxW`/`maxH` cap it in the button's own units so neighbours' pads never
-- overlap (nil: no cap). Where the button sits freely the pad goes behind
-- it, so a direct tap still hits the button (its squash and sound); in a
-- laid-out row it goes on top, centred (a sibling would be laid out too).
-- Does nothing off a phone or when the button is already big enough.
Dossier.MIN_TAP = 44
function Dossier.hitPad(button: GuiButton, onActivate: () -> (), maxW: number?, maxH: number?): GuiButton?
	if Kit.root == nil or Kit.root.compact ~= true then
		return nil
	end
	local parent = button.Parent
	if parent == nil then
		return nil
	end
	local laidOut = parent:FindFirstChildWhichIsA("UIGridStyleLayout") ~= nil
	local pad = Kit.new("TextButton", {
		Name = button.Name .. "HitPad",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Selectable = false,
		ZIndex = if laidOut then button.ZIndex + 1 else button.ZIndex - 1,
	}) :: TextButton
	local base = button.Size
	local function fit()
		local w, h = base.X.Offset, base.Y.Offset
		-- points per unit of the button's own space (UIScales included)
		local k = if w > 0 then button.AbsoluteSize.X / w else 0
		if k <= 0 then
			return
		end
		local pw = math.max(w, Dossier.MIN_TAP / k)
		local ph = math.max(h, Dossier.MIN_TAP / k)
		if maxW then
			pw = math.max(w, math.min(pw, maxW))
		end
		if maxH then
			ph = math.max(h, math.min(ph, maxH))
		end
		pad.Size = UDim2.fromOffset(pw, ph)
		if laidOut then
			pad.Position = UDim2.fromScale(0.5, 0.5)
		else
			local p, a = button.Position, button.AnchorPoint
			pad.Position = UDim2.new(p.X.Scale, p.X.Offset + (0.5 - a.X) * w, p.Y.Scale, p.Y.Offset + (0.5 - a.Y) * h)
		end
	end
	fit()
	button:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	button:GetPropertyChangedSignal("Position"):Connect(fit)
	button:GetPropertyChangedSignal("Visible"):Connect(function()
		pad.Visible = button.Visible
	end)
	pad.Visible = button.Visible
	pad.Activated:Connect(function()
		Dossier.thud()
		onActivate()
	end)
	button.Destroying:Connect(function()
		pad:Destroy()
	end)
	pad.Parent = if laidOut then button else parent
	return pad
end

-- A small plate (On/Off, CANCEL, HOW TO PLAY): yellow when `on`, else
-- white. Centre-anchored, with the click squash. `setOn` repaints.
function Dossier.rivetPlate(parent: Instance, text: string, textSize: number, on: boolean, props: { [string]: any }): (ImageButton, (boolean) -> ())
	local b = Kit.new("ImageButton", merge({ AutoButtonColor = false, BorderSizePixel = 0, Image = "", AnchorPoint = Vector2.new(0.5, 0.5) }, props))
	Kit.stroke(C.inkBlack, 4, 0).Parent = b
	shade(b, 5)
	local function setOn(value: boolean)
		b.BackgroundColor3 = if value then C.hazard else C.sheet
	end
	setOn(on)
	if text ~= "" then
		stencil({ Name = "Label", Text = text, TextSize = textSize, AutomaticSize = Enum.AutomaticSize.None, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, Parent = b })
	end
	b.Activated:Connect(Dossier.click)
	Dossier.clicky(b, 1.05)
	b.Parent = props.Parent
	return b, setOn
end

-- The red X (centre at `pos`).
function Dossier.closeRed(parent: Instance, pos: UDim2, size: UDim2, onClose: () -> ()): ImageButton
	local b = Kit.new("ImageButton", { Name = "Close", AutoButtonColor = false, BackgroundColor3 = C.stamp, BorderSizePixel = 0, Image = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = pos, Size = size, Rotation = 3, Parent = parent })
	Kit.stroke(C.inkBlack, 4, 0).Parent = b
	shade(b, 5)
	Kit.glyph("close", { ImageColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.55, 0.55), Parent = b })
	Dossier.clicky(b, 1.08)
	b.Activated:Connect(onClose)
	return b
end

-- The same X, square, wherever a manila one was asked for.
function Dossier.closeManila(parent: Instance, pos: UDim2, size: UDim2, onClose: () -> ()): ImageButton
	local side = math.max(size.X.Offset, size.Y.Offset)
	return Dossier.closeRed(parent, pos, UDim2.fromOffset(side, side), onClose)
end

return Dossier
