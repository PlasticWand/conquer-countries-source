--!strict
-- The supply crate opening, as a comic (Bruno, 2026-12-24: the old warehouse
-- didn't fit the new look). A painted wooden crate whistles down and squashes
-- on landing: THUD! It takes three taps, each with a held frame, a shake and
-- its word on a burst: the padlock flies off (CLANG!), the cross boards fly
-- off (KRAK!) and the page turns the rarity's colour; then it sinks, swells
-- and blows open (KABOOM!), its four walls falling flat. A comic card spins
-- out of it and slams down in the middle with its rarity. A 3-pack's cards
-- come one at a time, rarest last. A Legendary turns the crate gold before
-- the first tap. SKIP shows the result at once.
--
-- The crate is 3D in one ViewportFrame, lit flat: its ink is in its paint and
-- its outline an inside-out shell in the mesh (art/crate/comic/build.py), so
-- it needs no light. Its poses are CrateTrack's, the timing CrateTimeline's;
-- the rest is 2D. Everything is cleaned up on close.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Store.Catalog)

local Art = require(script.Parent.Parent.Art)
local Comic = require(script.Parent.Parent.Comic)
local Kit = require(script.Parent.Parent.Kit)
local UiAssets = require(script.Parent.Parent.UiAssets)
local CrateTimeline = require(script.Parent.CrateTimeline)
local CrateTrack = require(script.Parent.CrateTrack)

local A = UiAssets.comic
local hex = Color3.fromHex
local WHITE = Color3.new(1, 1, 1)
local CENTRE = Vector2.new(0.5, 0.5)
local SKY = hex("#4FB8FF")
local WOOD = { hex("#F9A51E"), hex("#FFC64D"), hex("#C9680F") }
local GOLD_WOOD = { hex("#FFD21F"), hex("#8B35F0"), hex("#FFF07A") }
-- A card's colour, and its rarity's word.
local CARD: { [string]: Color3 } = { common = hex("#8FA9BD"), rare = hex("#2E9BFF"), epic = hex("#A23BEA"), legendary = hex("#FFC21A") }
local CARD_SHAPE = 0.76 -- its width for its height

local CrateOpening = {}

export type Options = {
	items: { string },
	sound: ((string) -> ())?,
	-- "WEAR IT" on a single item.
	wear: ((string) -> ())?,
	onDone: () -> (),
}

local function model(): Instance?
	local models = ReplicatedStorage:FindFirstChild("CrateModels")
	return models and models:FindFirstChild("Comic")
end

-- True once the server has loaded the crate, whole.
function CrateOpening.ready(): boolean
	local crate = model()
	if crate == nil then
		return false
	end
	for name in CrateTrack.offset do
		if crate:FindFirstChild(name) == nil then
			return false
		end
	end
	return true
end

-- The crate and its pictures, fetched once ahead of the first opening (an
-- unfetched paint shows as grey).
local fetched = false
function CrateOpening.preload()
	task.spawn(function()
		local tries = 0
		while not CrateOpening.ready() do
			tries += 1
			if tries > 60 then
				return
			end
			task.wait(1)
		end
		local want: { any } = { A.crate_paint, A.crate_paint_gold, A.rays, A.dots, A.burst, A.burst_wide, A.star }
		for _, part in (model() :: Instance):GetChildren() do
			table.insert(want, part)
		end
		pcall(function()
			ContentProvider:PreloadAsync(want)
		end)
		fetched = true
	end)
end

local function tween(obj: Instance, seconds: number, props: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local t = TweenService:Create(obj, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
	t:Play()
	return t
end

-- A screen point for a world point, through a viewport's camera.
local function project(cam: Camera, size: Vector2, p: Vector3): Vector2
	local rel = cam.CFrame:PointToObjectSpace(p)
	local tanY = math.tan(math.rad(cam.FieldOfView) / 2)
	local depth = math.max(-rel.Z, 1e-3)
	local nx = rel.X / (depth * tanY * size.X / size.Y)
	local ny = rel.Y / (depth * tanY)
	return Vector2.new((nx + 1) / 2 * size.X, (1 - ny) / 2 * size.Y)
end

-- Plays the opening for `items` (one, or three for a 3-pack) in its own
-- ScreenGui. Returns nil when the crate isn't loaded (show the card instead).
-- The result closes like a Kit.Modal.
function CrateOpening.play(opts: Options): Kit.Modal?
	local source = model()
	if source == nil or not CrateOpening.ready() or #opts.items == 0 then
		return nil
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local sound = opts.sound or function(_: string) end
	local items = opts.items
	local n = #items
	local rarities = {}
	for i, id in items do
		local c = Catalog.get(id)
		rarities[i] = if c and c.rarity then c.rarity else "common"
	end
	local order = CrateTimeline.order(rarities)
	local look = CrateTimeline.LOOK[CrateTimeline.best(rarities)]
	local first, segments, breaks = CrateTrack.firstFrame, CrateTrack.segments, CrateTrack.breaks
	local connections: { RBXScriptConnection } = {}
	local closed = false
	-- Studio only: Workspace's CrateTimeScale attribute (0.02-1, read every
	-- frame so it can change mid-opening) plays it in slow motion.
	local studio = RunService:IsStudio()
	local function slow(): number
		return if studio then math.clamp(tonumber(workspace:GetAttribute("CrateTimeScale")) or 1, 0.02, 1) else 1
	end

	local gui = Kit.new("ScreenGui", {
		Name = "CrateOpening",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ScreenInsets = Enum.ScreenInsets.None,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 20,
	}) :: ScreenGui
	gui.Parent = playerGui -- so sizes below read the real screen
	-- `root` is in screen pixels; `ui` on top is on the kit's canvas, so the
	-- comic pieces come out at their usual size.
	local root = Kit.new("Frame", { Name = "Root", BackgroundColor3 = SKY, BorderSizePixel = 0, ClipsDescendants = true, Active = true, Size = UDim2.fromScale(1, 1), Parent = gui }) :: Frame
	local screen = root.AbsoluteSize
	local canvas = math.max(Kit.root.scale.Scale, 1e-3)
	local unit = Comic.unit()
	local W, H = screen.X / canvas / unit, screen.Y / canvas / unit -- in units
	local at, px = Comic.at, Comic.px
	local perUnit = canvas * unit -- screen pixels in a unit

	-- The page: a flat colour, slow rays, dots rising from the foot. It is
	-- wider than the screen, so a shake never shows its edge.
	local world = Kit.new("Frame", { Name = "World", BackgroundTransparency = 1, AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), Parent = root }) :: Frame
	local page = Kit.new("Frame", { Name = "Page", BackgroundColor3 = SKY, BorderSizePixel = 0, AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 120, 1, 120), ZIndex = 1, Parent = world }) :: Frame
	local rays = Kit.new("ImageLabel", { Name = "Rays", BackgroundTransparency = 1, Image = A.rays or "", ImageTransparency = 0.8, AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.55), Size = UDim2.fromOffset(screen.X * 1.7, screen.X * 1.7), ZIndex = 1, Parent = page }) :: ImageLabel
	local dots = Kit.new("ImageLabel", { Name = "Dots", BackgroundTransparency = 1, Image = A.dots or "", ImageColor3 = Comic.INK, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(perUnit * 110, perUnit * 110), Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = page })
	Kit.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 1), NumberSequenceKeypoint.new(1, 0.82) }), Parent = dots })
	-- Behind the crate: a burst that grows as it is about to blow.
	local back = Kit.new("ImageLabel", { Name = "Burst", BackgroundTransparency = 1, Image = A.burst or "", ImageColor3 = hex("#FFE01B"), AnchorPoint = CENTRE, Size = UDim2.fromOffset(0, 0), ZIndex = 3, Visible = false, Parent = world }) :: ImageLabel
	local view = Kit.new("ViewportFrame", { Name = "Crate", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 4, Ambient = WHITE, LightColor = Color3.new(0, 0, 0), Parent = world }) :: ViewportFrame
	local cam = Instance.new("Camera")
	cam.Parent = view
	view.CurrentCamera = cam
	-- Its shadow, a flat disc on the ground.
	local shadow = Instance.new("Part")
	shadow.Name, shadow.Shape, shadow.Anchored = "Shadow", Enum.PartType.Cylinder, true
	shadow.Material, shadow.Color, shadow.Transparency = Enum.Material.SmoothPlastic, Color3.new(0, 0, 0), 0.68
	shadow.Parent = view
	local fx = Kit.new("Frame", { Name = "Pieces", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 6, Parent = world }) :: Frame
	local ui = Kit.new("Frame", { Name = "Ui", BackgroundTransparency = 1, Size = UDim2.fromOffset(screen.X / canvas, screen.Y / canvas), ZIndex = 6, Parent = root }) :: Frame
	Kit.new("UIScale", { Scale = canvas, Parent = ui })

	-- The crate ----------------------------------------------------------------------------
	local parts: { [string]: MeshPart } = {}
	local base: { [string]: Vector3 } = {}
	for name in CrateTrack.offset do
		local part = (source:FindFirstChild(name) :: MeshPart):Clone()
		part.Material = Enum.Material.SmoothPlastic
		part.Color = WHITE
		part.TextureID = if name == "Glow" then "" else A.crate_paint or ""
		part.Parent = view
		-- (the import comes in centimetres; the track knows its size in studs)
		local size = CrateTrack.size[name]
		parts[name], base[name] = part, Vector3.new(size[1], size[2], size[3])
	end
	parts.Glow.Color = hex(look.light)
	local wood = WOOD
	local function pose(name: string, frame: number): (CFrame, Vector3)
		local s = CrateTimeline.sample(CrateTrack.parts[name], first, frame)
		return CFrame.new(s[1], s[2], s[3], s[4], s[5], s[6], s[7]), Vector3.new(s[8], s[9], s[10])
	end
	-- Where a point of the crate's floor plan is on the screen.
	local function spot(x: number, y: number, z: number): Vector2
		return project(cam, screen, Vector3.new(x, y, z))
	end
	local function poseAll(frame: number)
		for name, part in parts do
			local gone = CrateTimeline.hidden(CrateTrack.hidden[name], frame)
			part.Transparency = if gone then 1 else 0
			if not gone then
				local cf, sc = pose(name, frame)
				local o = CrateTrack.offset[name]
				part.CFrame = cf * CFrame.new(o[1] * sc.X, o[2] * sc.Y, o[3] * sc.Z)
				part.Size = base[name] * sc
			end
		end
		local c = CrateTimeline.camera(CrateTrack.camera, first, frame)
		cam.CFrame = CFrame.lookAt(Vector3.new(c[1], c[2], c[3]), Vector3.new(c[4], c[5], c[6]))
		cam.FieldOfView = CrateTimeline.verticalFov(CrateTrack.horizontalFov, screen.X / math.max(screen.Y, 1), CrateTrack.renderAspect)
		-- Its shadow: under it, smaller and fainter the higher it is.
		local foot = pose("Base", frame).Position.Y
		local wide = 2.35 * math.clamp(1 - foot / 3, 0.15, 1)
		shadow.Size = Vector3.new(0.01, wide, wide)
		shadow.CFrame = CFrame.new(0, -0.05, 0) * CFrame.Angles(0, 0, math.pi / 2)
		shadow.Transparency = if frame < breaks[3] then 0.68 else 1
	end

	-- Hits ----------------------------------------------------------------------------------
	local freeze, shake, shakeFor = 0, 0, 1
	local function rock(amount: number, seconds: number)
		shake, shakeFor = math.max(shake, amount), seconds
	end
	-- Flying bits: boards, stars and puffs, moved together each frame.
	type Bit = { part: GuiObject, x: number, y: number, vx: number, vy: number, spin: number, age: number, life: number, fall: number, grow: number }
	local bits: { Bit } = {}
	local k = screen.Y / 720
	local function throw(part: GuiObject, from: Vector2, speed: number, up: number, life: number, fall: number, grow: number)
		local a = math.random() * 2 * math.pi
		local v = speed * (0.45 + 0.55 * math.random()) * k
		part.AnchorPoint, part.Position = CENTRE, UDim2.fromOffset(from.X, from.Y)
		part.Rotation = math.random(0, 180)
		part.Parent = fx
		table.insert(bits, { part = part, x = from.X, y = from.Y, vx = math.cos(a) * v, vy = math.sin(a) * v * 0.8 - up * k, spin = math.random(-500, 500), age = 0, life = life * (0.8 + 0.4 * math.random()), fall = fall * k, grow = grow })
	end
	local function boards(from: Vector2, count: number, speed: number)
		for _ = 1, count do
			local b = Kit.new("Frame", { BackgroundColor3 = wood[math.random(#wood)], BorderSizePixel = 0, Size = UDim2.fromOffset(math.random(16, 44) * k, math.random(8, 13) * k) })
			Kit.new("UIStroke", { Color = Comic.INK, Thickness = math.max(1.5, 3 * k), LineJoinMode = Enum.LineJoinMode.Miter, Parent = b })
			throw(b, from, speed, 380, 0.95, 1900, 0)
		end
	end
	local function stars(from: Vector2, count: number, speed: number)
		for _ = 1, count do
			local d = math.random(26, 52) * k
			throw(Comic.pic("star", { Size = UDim2.fromOffset(d, d) }), from, speed, 260, 1.1, 1300, 0)
		end
	end
	local function puffs(from: Vector2, count: number)
		for i = 1, count do
			local d = math.random(26, 46) * k
			local p = Kit.new("Frame", { BackgroundColor3 = WHITE, BorderSizePixel = 0, Size = UDim2.fromOffset(d, d) })
			Kit.new("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = p })
			Kit.new("UIStroke", { Color = Comic.INK, Thickness = math.max(1.5, 3 * k), Parent = p })
			throw(p, from, 60, 0, 0.42, 0, 1)
			-- Out along the ground, to both sides.
			local b = bits[#bits]
			local way = if i % 2 == 0 then 1 else -1
			b.x += way * math.random(120, 230) * k
			b.vx, b.vy, b.spin = way * math.random(260, 620) * k, -math.random(10, 90) * k, 0
		end
	end
	local function moveBits(dt: number)
		for i = #bits, 1, -1 do
			local b = bits[i]
			b.age += dt
			if b.age >= b.life then
				b.part:Destroy()
				table.remove(bits, i)
				continue
			end
			b.vy += b.fall * dt
			if b.fall == 0 then
				b.vx *= math.exp(-5 * dt)
			end
			b.x += b.vx * dt
			b.y += b.vy * dt
			b.part.Position = UDim2.fromOffset(b.x, b.y)
			b.part.Rotation += b.spin * dt
			-- They shrink away at the end: ink doesn't fade.
			local left = b.life - b.age
			local scale = b.part:FindFirstChildOfClass("UIScale") or Kit.new("UIScale", { Parent = b.part })
			scale.Scale = math.min(1, left / 0.18) * (1 + b.grow * b.age / b.life)
		end
	end
	-- A shouted word on its burst, at `x`, `y` units, for a moment.
	local function shout(text: string, x: number, y: number, size: number, tilt: number, color: Color3, seconds: number)
		local holder = Kit.new("Frame", { Name = "Shout", BackgroundTransparency = 1, AnchorPoint = CENTRE, Position = at(x, y), Rotation = tilt, Size = at(size * 4.4, size * 2.3), ZIndex = 9, Parent = ui }) :: Frame
		Kit.new("ImageLabel", { BackgroundTransparency = 1, Image = A.burst_wide or "", ImageColor3 = color, Size = UDim2.fromScale(1, 1), ZIndex = 9, Parent = holder })
		Comic.title({ Text = text, TextColor3 = WHITE, AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), ZIndex = 10, Parent = holder }, size, 5)
		local scale = Kit.new("UIScale", { Scale = 0.3, Parent = holder })
		tween(scale, 0.16, { Scale = 1 }, Enum.EasingStyle.Back)
		task.delay(seconds, function()
			if holder.Parent then
				tween(scale, 0.12, { Scale = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			end
			task.delay(0.13, function()
				holder:Destroy()
			end)
		end)
	end
	local function turnPage(color: Color3, seconds: number)
		tween(page, seconds, { BackgroundColor3 = color })
	end
	-- The burst behind the crate, `size` crates wide.
	local function swell(size: number, color: Color3, seconds: number)
		local d = (spot(-0.9, 0.6, 0) - spot(0.9, 0.6, 0)).Magnitude * size
		local middle = spot(0, 0.6, 0)
		back.Visible, back.ImageColor3, back.ZIndex = true, color, 3
		back.Position = UDim2.fromOffset(middle.X, middle.Y)
		tween(back, seconds, { Size = UDim2.fromOffset(d, d) }, Enum.EasingStyle.Back)
	end

	-- Controls -----------------------------------------------------------------------------
	local catcher = Kit.new("TextButton", { Name = "Tap", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 6, Parent = ui }) :: TextButton
	local prompt = Comic.title({ Name = "TapPrompt", Text = "TAP TO OPEN!", TextColor3 = WHITE, AnchorPoint = CENTRE, Position = at(W / 2, H - 44), Visible = false, ZIndex = 12, Parent = ui }, 44, 6)
	local promptScale = Instance.new("UIScale")
	promptScale.Name = "Pulse"
	local grown = prompt:FindFirstChild("Grow") :: UIScale?
	local promptBase = if grown then grown.Scale else 1
	if grown then
		grown:Destroy()
	end
	promptScale.Scale = promptBase
	promptScale.Parent = prompt
	local function showPrompt(text: string?)
		prompt.Visible = text ~= nil
		if text then
			prompt.Text = text
		end
	end
	local skip = Comic.button("SKIP", "white", 22, 40, { Name = "Skip", AnchorPoint = Vector2.new(1, 0), Position = at(W - 16, 14), Size = at(92, 40), ZIndex = 13, Parent = ui })

	local function close()
		if closed then
			return
		end
		closed = true
		for _, c in connections do
			c:Disconnect()
		end
		gui:Destroy()
		opts.onDone()
	end

	-- Cards --------------------------------------------------------------------------------
	local single = math.min(H * 0.6, 330)
	local rowH = math.min(H * 0.56, (W - 150) / 3 / CARD_SHAPE)
	local MIDDLE = H * 0.53
	local function rowPlace(place: number): UDim2
		return at(W / 2 + CrateTimeline.slot(place, n) * (rowH * CARD_SHAPE + 26), MIDDLE)
	end
	type Card = { root: TextButton, scale: UIScale, turn: Frame, face: Frame, back: Frame, home: UDim2 }
	local cards: { [number]: Card } = {}
	local onCard: (Card) -> () = function(_: Card) end
	-- The item's comic card: ink edge and hard shadow, its rarity's colour,
	-- the picture on white, the name on a strip. `turn` narrows as it spins,
	-- so everything in it is laid out in shares of it.
	local function makeCard(i: number): Card
		local id, rarity = items[i], rarities[i]
		local item = Catalog.get(id)
		local color = CARD[rarity] or CARD.common
		local h = if n == 1 then single else rowH
		local card = Kit.new("TextButton", { Name = `Card{i}`, Text = "", AutoButtonColor = false, BackgroundTransparency = 1, AnchorPoint = CENTRE, Size = at(h * CARD_SHAPE, h), ZIndex = 8, Parent = ui }) :: TextButton
		local scale = Kit.new("UIScale", { Parent = card }) :: UIScale
		local turn = Kit.new("Frame", { Name = "Turn", BackgroundTransparency = 1, AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), ZIndex = 8, Parent = card }) :: Frame
		Kit.new("Frame", { Name = "Shadow", BackgroundColor3 = Comic.INK, BorderSizePixel = 0, Position = at(7, 7), Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = turn })
		local function side(name: string): Frame
			local edge = Kit.new("Frame", { Name = name, BackgroundColor3 = color, BorderSizePixel = 0, ClipsDescendants = true, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = turn }) :: Frame
			Kit.new("UIStroke", { Color = Comic.INK, Thickness = px(5), LineJoinMode = Enum.LineJoinMode.Miter, Parent = edge })
			Kit.new("ImageLabel", { BackgroundTransparency = 1, Image = A.dots or "", ImageColor3 = Comic.INK, ImageTransparency = 0.86, ScaleType = Enum.ScaleType.Tile, TileSize = at(70, 70), Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = edge })
			return edge
		end
		local face, rear = side("Face"), side("Back")
		Comic.pic("star", { AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.7, 0.6), ZIndex = 3, Parent = rear })
		local window = Kit.new("Frame", { Name = "Window", BackgroundColor3 = WHITE, BorderSizePixel = 0, ClipsDescendants = true, Position = UDim2.fromScale(0.07, 0.055), Size = UDim2.fromScale(0.86, 0.66), ZIndex = 3, Parent = face })
		Kit.new("ImageLabel", { BackgroundTransparency = 1, Image = A.rays or "", ImageColor3 = color, ImageTransparency = 0.72, AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), SizeConstraint = Enum.SizeConstraint.RelativeYY, Size = UDim2.fromScale(1.7, 1.7), ZIndex = 3, Parent = window })
		Kit.new("UIStroke", { Color = Comic.INK, Thickness = px(3.5), LineJoinMode = Enum.LineJoinMode.Miter, Parent = window })
		local pic = { AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.86, 0.86), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, ZIndex = 4, Parent = window }
		if item and item.kind == "skin" then
			Art.skin(id, pic)
		else
			Art.flagCard(id, pic)
		end
		local strip = Kit.new("Frame", { Name = "Strip", BackgroundColor3 = WHITE, BorderSizePixel = 0, Position = UDim2.fromScale(0.07, 0.765), Size = UDim2.fromScale(0.86, 0.18), ZIndex = 3, Parent = face })
		Kit.new("UIStroke", { Color = Comic.INK, Thickness = px(3.5), LineJoinMode = Enum.LineJoinMode.Miter, Parent = strip })
		Kit.new("TextLabel", { Name = "Name", BackgroundTransparency = 1, Text = string.upper(if item then item.name else id), FontFace = Comic.font.title, TextScaled = true, TextWrapped = true, TextColor3 = Comic.INK, AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.92, 0.84), ZIndex = 4, Parent = strip })
		local made: Card = { root = card, scale = scale, turn = turn, face = face, back = rear, home = at(W / 2, MIDDLE) }
		card.Activated:Connect(function()
			onCard(made)
		end)
		cards[i] = made
		return made
	end
	-- `width`: 1 face on, 0 edge on, below 0 its back.
	local function turnCard(card: Card, width: number)
		card.turn.Size = UDim2.fromScale(math.max(math.abs(width), 0.03), 1)
		card.face.Visible, card.back.Visible = width >= 0, width < 0
	end

	-- What the top of the page says: the card's rarity, or the whole haul.
	local heading: Frame? = nil
	local function head(text: string, color: Color3)
		if heading then
			heading:Destroy()
		end
		local h = Kit.new("Frame", { Name = "Heading", BackgroundTransparency = 1, AnchorPoint = CENTRE, Position = at(W / 2, H * 0.115), Rotation = -3, Size = at(400, 80), ZIndex = 9, Parent = ui }) :: Frame
		Comic.title({ Text = text, TextColor3 = color, AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), ZIndex = 9, Parent = h }, 66, 7)
		local scale = Kit.new("UIScale", { Scale = 1.7, Parent = h })
		tween(scale, 0.18, { Scale = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		heading = h
	end
	local HEAD: { [string]: Color3 } = { common = WHITE, rare = hex("#9BE4FF"), epic = hex("#F0B8FF"), legendary = hex("#FFF04A") }

	local finished = false
	local function finish()
		if finished then
			return
		end
		finished = true
		showPrompt(nil)
		skip.root.Visible = false
		catcher.Visible = false
		if n > 1 then
			head("NICE HAUL!", hex("#FFF04A"))
			for place, i in order do
				cards[i].home = rowPlace(place)
			end
		end
		local item = Catalog.get(items[1])
		local wear = opts.wear
		if n == 1 and wear and item then
			Comic.button("WEAR IT", "leaf", 30, 54, { Name = "Wear", AnchorPoint = Vector2.new(1, 0.5), Position = at(W / 2 - 8, H - 42), Size = at(170, 54), ZIndex = 12, Parent = ui }, function()
				wear(items[1])
				close()
			end)
			Comic.button("NICE!", "tom", 30, 54, { Name = "Nice", AnchorPoint = Vector2.new(0, 0.5), Position = at(W / 2 + 8, H - 42), Size = at(170, 54), ZIndex = 12, Parent = ui }, close)
		else
			Comic.button("NICE!", "tom", 32, 56, { Name = "Nice", AnchorPoint = CENTRE, Position = at(W / 2, H - 40), Size = at(200, 56), ZIndex = 12, Parent = ui }, close)
		end
	end

	-- Timeline ------------------------------------------------------------------------------
	-- Stages: drop, wait (before tap `taps + 1`), tap, rise (card `turn`),
	-- landed (waiting for a tap on a pack's card), moving, done.
	local stage = "drop"
	local t, taps, turn = 0, 0, 0
	local queued, landed, sounded, broke = false, false, false, false
	local loops = -1
	local boomT: number? = nil -- seconds into the third tap: the walls fall on under the card
	local golden = not look.legendary -- its crate has turned (or never will)
	local goldFrom = false
	local flyFrom = Vector2.zero
	local function goGold()
		golden = true
		wood = GOLD_WOOD
		for name, part in parts do
			if name ~= "Glow" then
				part.TextureID = A.crate_paint_gold or ""
			end
		end
	end
	local function startRise()
		turn += 1
		stage, t = "rise", 0
		local from = spot(0, 0.5, 0)
		flyFrom = Vector2.new(from.X, from.Y) / canvas
		local card = makeCard(order[turn])
		card.root.ZIndex = 8
		showPrompt(nil)
		sound("menu.cardSpin")
	end
	local function land()
		stage = "landed"
		local i = order[turn]
		local card, rarity = cards[i], rarities[i]
		turnCard(card, 1)
		card.root.Position = card.home
		card.scale.Scale = 1.16
		tween(card.scale, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
		rock(if rarity == "legendary" then 20 else 11, 0.3)
		local own = CrateTimeline.LOOK[rarity]
		turnPage(hex(own.page), 0.15)
		-- The burst comes forward behind the card, over the wreck.
		back.ZIndex = 5
		local centre = Vector2.new(screen.X / 2, MIDDLE * perUnit)
		back.Visible, back.ImageColor3 = true, if rarity == "legendary" then WHITE else hex("#FFE01B")
		back.Position, back.Size = UDim2.fromOffset(centre.X, centre.Y), UDim2.fromOffset(0, 0)
		local d = single * perUnit * (if rarity == "legendary" then 2.1 else 1.8)
		tween(back, 0.28, { Size = UDim2.fromOffset(d, d) }, Enum.EasingStyle.Back)
		stars(centre, own.stars, 900)
		sound("menu.cardLand")
		sound(own.sound)
		head(`{string.upper(Catalog.RARITY_NAME[rarity] or rarity)}!`, HEAD[rarity] or WHITE)
		if n == 1 then
			finish()
		elseif turn == n then
			finish()
		else
			showPrompt("TAP FOR THE NEXT!")
		end
	end
	-- A pack's card slides to its place, and the next one comes.
	local function moveAside()
		stage = "moving"
		showPrompt(nil)
		local card = cards[order[turn]]
		sound("menu.cardSlide")
		tween(card.root, 0.35, { Position = rowPlace(turn) }, Enum.EasingStyle.Back)
		card.root.ZIndex = 7
		tween(back, 0.2, { Size = UDim2.fromOffset(0, 0) })
		task.delay(0.2, function()
			if not closed and not finished then
				startRise()
			end
		end)
	end
	local function startTap()
		taps += 1
		stage, t = "tap", 0
		sounded, broke = false, false
		showPrompt(nil)
		if taps == 3 then
			sound("menu.crateSwell")
			boomT = 0
		end
	end
	local function tap()
		if stage == "wait" and golden then
			startTap()
		elseif stage == "landed" and not finished then
			moveAside()
		elseif stage == "drop" or stage == "wait" or stage == "tap" then
			queued = true
		end
	end
	local function bang()
		local middle = spot(0, 0.6, 0)
		sound("menu.crateBoom")
		freeze = CrateTimeline.HOLD.bang
		-- One panel in black on white, then the colours are back.
		view.ImageColor3, page.BackgroundColor3, rays.Visible, back.Visible = Color3.new(0, 0, 0), WHITE, false, false
		rock(if look.legendary then 34 else 26, 0.55)
		task.delay(CrateTimeline.HOLD.bang / slow(), function()
			if closed then
				return
			end
			view.ImageColor3, page.BackgroundColor3, rays.Visible = WHITE, hex(look.page), true
			back.Size = UDim2.fromOffset(0, 0)
			swell(3.4, hex("#FFE01B"), 0.22)
			boards(middle, look.pieces, 1150)
			stars(middle, look.stars, 1000)
			puffs(spot(0, 0, 0), 10)
			shout("KABOOM!", W / 2, H * 0.24, 74, -5, Comic.RED, 0.5)
		end)
	end
	local function skipToEnd()
		if finished then
			return
		end
		if look.legendary then
			goGold()
		end
		stage, boomT = "done", nil
		view.ImageColor3, rays.Visible = WHITE, true
		poseAll(segments.tap3[2])
		for _, i in order do
			local card = cards[i] or makeCard(i)
			turnCard(card, 1)
			card.scale.Scale = 1
			card.root.Position = card.home
		end
		if n > 1 then
			for place, i in order do
				cards[i].root.Position = rowPlace(place)
			end
		end
		local best = CrateTimeline.best(rarities)
		page.BackgroundColor3 = hex(look.page)
		local d = single * perUnit * 2
		back.ZIndex = 5
		back.Visible, back.ImageColor3 = true, if best == "legendary" then WHITE else hex("#FFE01B")
		back.Position, back.Size = UDim2.fromOffset(screen.X / 2, MIDDLE * perUnit), UDim2.fromOffset(d, d)
		sound(look.sound)
		if n == 1 then
			head(`{string.upper(Catalog.RARITY_NAME[best] or best)}!`, HEAD[best] or WHITE)
		end
		finish()
	end
	-- A pack's waiting card goes aside; once all are in, a card comes forward
	-- (and goes back on a second tap).
	local focused: Card? = nil
	onCard = function(card: Card)
		if stage == "landed" and not finished then
			moveAside()
			return
		end
		if not finished or n == 1 then
			return
		end
		local was = focused
		if was then
			was.root.ZIndex = 7
			tween(was.root, 0.22, { Position = was.home })
			tween(was.scale, 0.22, { Scale = 1 })
		end
		focused = nil
		if was ~= card then
			focused = card
			card.root.ZIndex = 8
			tween(card.root, 0.28, { Position = at(W / 2, H * 0.5) }, Enum.EasingStyle.Back)
			tween(card.scale, 0.28, { Scale = 1.35 }, Enum.EasingStyle.Back)
		end
	end
	table.insert(connections, catcher.Activated:Connect(tap))
	table.insert(connections, skip.root.Activated:Connect(skipToEnd))
	table.insert(connections, UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.Space or key == Enum.KeyCode.Return or key == Enum.KeyCode.ButtonA then
			if finished then
				close()
			else
				tap()
			end
		elseif key == Enum.KeyCode.ButtonB or key == Enum.KeyCode.Escape then
			skipToEnd()
		end
	end))

	local WAITS = { segments.wait0, segments.wait1, segments.wait2 }
	local TAPS = { segments.tap1, segments.tap2, segments.tap3 }
	local PROMPT = { "TAP TO OPEN!", "AGAIN!", "ONE MORE!" }
	local clock, waited = 0, 0
	table.insert(connections, RunService.RenderStepped:Connect(function(real: number)
		if closed then
			return
		end
		-- (its paint first, for a moment at most)
		waited += real
		if not fetched and waited < 2.5 then
			return
		end
		local dt = math.min(real, 0.1) * slow()
		clock += dt
		-- The shake plays on through a held frame.
		if shake > 0.3 then
			shake *= math.exp(-dt * 5 / shakeFor)
			world.Position = UDim2.new(0.5, (math.random() - 0.5) * 2 * shake * k, 0.5, (math.random() - 0.5) * 2 * shake * k)
		elseif shake > 0 then
			shake = 0
			world.Position = UDim2.fromScale(0.5, 0.5)
		end
		if freeze > 0 then
			freeze -= dt
			return
		end
		moveBits(dt)
		rays.Rotation = clock * 5
		back.Rotation = clock * -14
		if prompt.Visible then
			promptScale.Scale = promptBase * (1 + 0.06 * math.sin(clock * 7))
		end
		if boomT then
			boomT += dt
			if stage ~= "tap" then
				poseAll(CrateTimeline.at(segments.tap3, boomT))
				if boomT > 3 then
					boomT = nil
				end
			end
		end
		if stage == "done" then
			return
		end
		t += dt
		if stage == "drop" then
			local frame = CrateTimeline.at(segments.drop, t)
			poseAll(frame)
			if not sounded then
				sounded = true
				sound("menu.crateFall")
			end
			if not landed and frame >= CrateTrack.land then
				landed = true
				freeze = CrateTimeline.HOLD.land
				sound("menu.crateLand")
				rock(14, 0.35)
				puffs(spot(0, 0, 0), 12)
				shout("THUD!", W / 2 + 215, H * 0.68, 46, 8, hex("#2E7FE0"), 0.55)
			end
			if frame >= segments.drop[2] then
				stage, t, loops = "wait", 0, -1
				showPrompt(PROMPT[1])
			end
		elseif stage == "wait" then
			local seg = WAITS[taps + 1]
			local frame = CrateTimeline.at(seg, t, true)
			poseAll(frame)
			-- Its knocks: on the first hop of the first wait, at the shake's
			-- start in the second, every other shake in the last.
			local loop = math.floor(t / ((seg[2] - seg[1]) / CrateTimeline.FPS))
			local knock = if taps == 0 then 17 else 1
			if loop ~= loops and frame >= seg[1] + knock then
				loops = loop
				if taps < 2 or loop % 2 == 0 then
					sound("menu.crateRattle")
				end
			end
			if not golden and t >= CrateTimeline.GOLD_DELAY then
				if not goldFrom then
					goldFrom = true
					showPrompt(nil)
					sound("menu.crateGold")
					swell(2.1, WHITE, CrateTimeline.GOLD_SWAP)
				elseif t >= CrateTimeline.GOLD_DELAY + CrateTimeline.GOLD_SWAP then
					goGold()
					rock(12, 0.3)
					stars(spot(0, 0.7, 0), 14, 800)
					shout("WHOA!", W / 2 - 215, H * 0.3, 48, -8, hex("#A23BEA"), 0.7)
					showPrompt(PROMPT[1])
				end
			end
			if queued and golden then
				queued = false
				startTap()
			end
		elseif stage == "tap" then
			local seg = TAPS[taps]
			local frame = CrateTimeline.at(seg, t)
			poseAll(frame)
			if not sounded and taps < 3 and frame >= breaks[taps] - CrateTimeline.HIT_LEAD then
				sounded = true
				sound(if taps == 1 then "menu.crateLock" else "menu.cratePlanks")
			end
			if not broke and frame >= breaks[taps] then
				broke = true
				if taps < 3 then
					freeze = CrateTimeline.HOLD.tap
					rock(if taps == 1 then 13 else 18, 0.35)
					puffs(spot(0, 0, 0), 6)
				end
				if taps == 1 then
					stars(spot(0, 0.9, -0.6), 5, 700)
					swell(2, hex("#FFE01B"), 0.2)
					shout("CLANG!", W / 2 + 205, H * 0.3, 54, 7, hex("#FF8A00"), 0.55)
				elseif taps == 2 then
					turnPage(hex(look.page), 0.12)
					boards(spot(0, 0.5, -0.6), 10, 900)
					swell(2.15, hex("#FFE01B"), 0.2)
					shout("KRAK!", W / 2 - 205, H * 0.3, 60, -8, hex("#17A34A"), 0.55)
				else
					bang()
				end
			end
			if taps < 3 then
				if frame >= seg[2] then
					stage, t, loops = "wait", 0, -1
					showPrompt(PROMPT[taps + 1])
					if queued then
						queued = false
						startTap()
					end
				end
			elseif frame >= breaks[3] + CrateTimeline.CARD_AFTER then
				queued = false
				startRise()
			end
		elseif stage == "rise" then
			local along, size, lift, width = CrateTimeline.fly(t / CrateTimeline.FLY)
			local card = cards[order[turn]]
			local home = Vector2.new(card.home.X.Offset, card.home.Y.Offset)
			local p = flyFrom:Lerp(home, along) - Vector2.new(0, lift * px(70))
			card.root.Position = UDim2.fromOffset(p.X, p.Y)
			card.scale.Scale = size
			turnCard(card, width)
			if t >= CrateTimeline.FLY then
				land()
			end
		end
	end))

	poseAll(first)
	if not fetched then
		CrateOpening.preload()
	end
	return ({ root = root, window = root, header = root, body = ui, close = close } :: any) :: Kit.Modal
end

return CrateOpening
