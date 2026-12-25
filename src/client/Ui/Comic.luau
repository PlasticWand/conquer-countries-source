--!strict
-- The Comic War look (Bruno, 2026-12-24: style B, for every window; the map
-- keeps its own look): flat bright colours, fat black ink,
-- leaning plates with a hard shadow, Bangers for words and Nunito for small
-- print, and painted pictures (UiAssets.comic) instead of glyphs.
--
-- Everything is laid out in the mock-ups' own pixels, "units"
-- (art/ui-directions/board/gen.py: a phone page is 480 units tall, a PC page
-- 570): Comic.unit() is one unit in canvas pixels, so a screen is written
-- once for both.

-- Colour (Bruno, 2026-12-24: an all-white version was "very dull"; before it,
-- buttons vanished into cards of their own colour): cards are colourful with
-- soft dots, and A BUTTON NEVER HAS THE COLOUR OF WHAT IT SITS ON. Give a
-- button on a card the tone "pop" and it takes the card's opposite; any other
-- tone that would match its card is swapped for the opposite too. Pages are
-- yellow, so nothing on them is; white is for long text and choices that are
-- off. Page backgrounds stay plain.

local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

local ComicMaps = require(script.Parent.ComicMaps)
local Dossier = require(script.Parent.Dossier)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)
local UiAssets = require(script.Parent.UiAssets)

local A = UiAssets.comic
local hex = Color3.fromHex
local WHITE = Color3.new(1, 1, 1)

local Comic = {}

export type Props = { [string]: any }
export type Tone = { base: Color3, ink: Color3 }

Comic.INK = hex("#111111")
Comic.PAPER = hex("#FFFDF2")
Comic.YELLOW = hex("#FFE01B")
Comic.RED = hex("#F2261E")
Comic.TONE = {
	paper = { base = hex("#FFFDF2"), ink = hex("#111111") },
	white = { base = WHITE, ink = hex("#111111") },
	sky = { base = hex("#2E9BFF"), ink = WHITE },
	sun = { base = hex("#FFE01B"), ink = hex("#111111") },
	tom = { base = hex("#F2261E"), ink = WHITE },
	leaf = { base = hex("#17A34A"), ink = WHITE },
	plum = { base = hex("#A23BEA"), ink = WHITE },
	tang = { base = hex("#FF8A1F"), ink = hex("#111111") },
	navy = { base = hex("#2458D8"), ink = WHITE }, -- a button on the menu's sea
	-- Something you can't press now.
	off = { base = hex("#C9C6BA"), ink = hex("#5A584F") },
} :: { [string]: Tone }

-- What stands out most on each colour.
Comic.OPPOSITE = { paper = "tom", white = "tom", off = "sun", sky = "sun", navy = "sun", leaf = "sun", plum = "sun", sun = "tom", tom = "white", tang = "navy" } :: { [string]: string }
-- A rarity's card.
Comic.RARITY = { common = "leaf", rare = "sky", epic = "plum", legendary = "tang" } :: { [string]: string }

-- The tone of the nearest card or page `inst` is on, if any.
function Comic.under(inst: Instance?): string?
	while inst do
		local tone = inst:GetAttribute("Tone")
		if type(tone) == "string" then
			return tone
		end
		inst = inst.Parent
	end
	return nil
end
-- `tone` as it may be used on `parent`.
local function onto(tone: string, parent: Instance?): string
	local below = Comic.under(parent)
	if tone == "pop" then
		return Comic.OPPOSITE[below or "paper"] or "tom"
	end
	return if tone == below then Comic.OPPOSITE[tone] or tone else tone
end

local TITLE = Font.new("rbxasset://fonts/families/Bangers.json", Enum.FontWeight.Regular)
local SMALL = Font.new("rbxasset://fonts/families/Nunito.json", Enum.FontWeight.Heavy)
Comic.font = { title = TITLE, small = SMALL }
-- The browser sizes a face by its em, Roblox by its whole line.
local TITLE_K, SMALL_K = 1.07, 1.36

-- One mock-up unit in canvas pixels, and the screen's size in units.
function Comic.unit(): number
	return if Dossier.phone() then Theme.COMPACT_H / 480 else Theme.CANVAS_H / 570
end
function Comic.screen(): (number, number)
	local r, u = Kit.root, Comic.unit()
	return r.width / u, r.height / u
end

local function px(units: number): number
	return math.round(units * Comic.unit())
end
Comic.px = px

function Comic.at(x: number, y: number): UDim2
	return UDim2.fromOffset(px(x), px(y))
end

-- Words. `size` is the mock-up's; past Roblox's TextSize 100 a UIScale makes
-- up the rest. `outline`: a fat ink edge that many units thick, for words
-- straight on a picture.
local function words(props: Props, size: number, font: Font, k: number, outline: number?): TextLabel
	local want = size * Comic.unit() * k
	local grow = math.max(1, want / 100)
	local label = Kit.label(Dossier.merge({ FontFace = font, TextColor3 = Comic.INK, TextSize = math.round(math.min(want, 100)) }, props))
	if grow > 1 then
		Kit.new("UIScale", { Name = "Grow", Scale = grow, Parent = label })
	end
	if outline then
		Kit.new("UIStroke", { Name = "Ink", Color = Comic.INK, Thickness = math.max(1, outline * Comic.unit() / grow), LineJoinMode = Enum.LineJoinMode.Round, Parent = label })
	end
	return label
end
function Comic.title(props: Props, size: number, outline: number?): TextLabel
	return words(props, size, TITLE, TITLE_K, outline)
end
function Comic.small(props: Props, size: number, outline: number?): TextLabel
	return words(props, size, SMALL, SMALL_K, outline)
end

-- The leaning shape, filling `host`: three pictures, its two ends as wide as a
-- quarter of its height and a middle that alone stretches, so the lean and
-- the ink stay straight at any size (a nine-slice bent them halfway down;
-- Bruno, 2026-12-24). `dots`: the halftone on top (scripts/art/comic_textures.py
-- slant_dots), its ends cut along the lean and the ink so the dots run into
-- every corner, and whole dots between them so no seam shows. Returns how to
-- colour it.
local DOT_ROWS = { 4, 8, 12, 16 }
local function leaning(host: GuiObject, z: number, dots: boolean): (Color3) -> ()
	local function piece(image: string, props: Props): ImageLabel
		return Kit.new("ImageLabel", Dossier.merge({ Name = "Lean", BackgroundTransparency = 1, BorderSizePixel = 0, Image = image, ZIndex = z, Parent = host }, props)) :: ImageLabel
	end
	local slant, sheet = A.slant or "", A.slant_dots or ""
	-- (the middle first, a pixel under each end, so no hairline shows)
	local middle = piece(slant, { ImageRectOffset = Vector2.new(64, 0), ImageRectSize = Vector2.new(384, 256) })
	local ends, dotEnds = {}, {}
	local dotMiddle: ImageLabel? = nil
	for i, x in { 0, 1 } do
		ends[i] = piece(slant, { ImageRectOffset = Vector2.new(448 * x, 0), ImageRectSize = Vector2.new(64, 256), AnchorPoint = Vector2.new(x, 0), Position = UDim2.fromScale(x, 0) })
	end
	if dots and sheet ~= "" then
		local look = { ImageColor3 = Comic.INK, ImageTransparency = 0.84 }
		dotMiddle = piece("", Dossier.merge({ ScaleType = Enum.ScaleType.Tile }, look))
		for i, x in { 0, 1 } do
			dotEnds[i] = piece(sheet, Dossier.merge({ ImageRectSize = Vector2.new(64, 256), AnchorPoint = Vector2.new(x, 0), Position = UDim2.fromScale(x, 0) }, look))
		end
	end
	local function fit()
		-- Its own pixels (AbsoluteSize has every UIScale above it in it).
		local w, h = host.AbsoluteSize.X, host.AbsoluteSize.Y
		if w < 1 or h < 1 then
			return
		end
		local cap = math.min(0.25 * h / w, 0.5)
		local tuck = math.min(1 / w, cap)
		middle.Position, middle.Size = UDim2.fromScale(cap - tuck, 0), UDim2.fromScale(1 - 2 * (cap - tuck), 1)
		for _, part in ends do
			part.Size = UDim2.fromScale(cap, 1)
		end
		if dotMiddle then
			-- The size of dots nearest to one every 6.4 units.
			local units = h / math.max(Kit.root.scale.Scale, 1e-3) / Comic.unit()
			local row = 1
			for i, n in DOT_ROWS do
				if math.abs(units / n - 6.4) < math.abs(units / DOT_ROWS[row] - 6.4) then
					row = i
				end
			end
			local rows = DOT_ROWS[row]
			for i, part in dotEnds do
				part.ImageRectOffset, part.Size = Vector2.new((i - 1) * 64, (row - 1) * 256), UDim2.fromScale(cap, 1)
			end
			local wide = 1 - 2 * cap
			local count = math.max(1, math.round(wide * w * rows / h))
			dotMiddle.Image = A[`slant_mid_{rows}`] or ""
			dotMiddle.Position, dotMiddle.Size = UDim2.fromScale(cap, 0), UDim2.fromScale(wide, 1)
			dotMiddle.TileSize = UDim2.fromScale(rows / count, 1)
		end
	end
	host:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	return function(color: Color3)
		middle.ImageColor3 = color
		for _, part in ends do
			part.ImageColor3 = color
		end
	end
end

-- A painted picture, whole, in the middle of its box.
function Comic.pic(name: string, props: Props): ImageLabel
	return Kit.new("ImageLabel", Dossier.merge({ Name = "Pic", BackgroundTransparency = 1, Image = A[name] or "", ScaleType = Enum.ScaleType.Fit }, props)) :: ImageLabel
end

-- A map's comic card picture (ComicMaps), filling its box.
function Comic.map(folder: string, props: Props): ImageLabel
	local cell = ComicMaps.cells[folder]
	local image = Kit.new("ImageLabel", Dossier.merge({ Name = "Map", BackgroundColor3 = hex("#3FC4FF"), BorderSizePixel = 0, ScaleType = Enum.ScaleType.Crop }, props)) :: ImageLabel
	if cell then
		image.Image = ComicMaps.PAGES[cell[1]] or ""
		image.ImageRectOffset = Vector2.new(cell[2] * ComicMaps.cellW, cell[3] * ComicMaps.cellH)
		image.ImageRectSize = Vector2.new(ComicMaps.cellW, ComicMaps.cellH)
	end
	return image
end

-- What every coloured surface here can do afterwards.
export type Surface = { setTone: (string) -> (), tone: () -> string }

-- A card: a square-cornered panel with a fat ink edge and a hard shadow.
-- `className` Frame or TextButton. Its contents go straight in it (ZIndex 4
-- and up); returns it and how to recolour it.
function Comic.card(className: string, tone: string, props: Props, shadow: number?): (any, Surface)
	local root = Kit.new(className, Dossier.merge({ BackgroundTransparency = 1, BorderSizePixel = 0 }, props))
	if className == "TextButton" then
		root.Text, root.AutoButtonColor = "", false
	end
	local drop = px(shadow or 5)
	Kit.new("Frame", { Name = "Shadow", BackgroundColor3 = Comic.INK, BorderSizePixel = 0, Position = UDim2.fromOffset(drop, drop), Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = root })
	local edge = Kit.new("Frame", { Name = "Edge", BackgroundColor3 = Comic.INK, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = root })
	local ink = math.max(2, px(4))
	local face = Kit.new("Frame", { Name = "Face", BorderSizePixel = 0, ClipsDescendants = true, Position = UDim2.fromOffset(ink, ink), Size = UDim2.new(1, -2 * ink, 1, -2 * ink), ZIndex = 2, Parent = edge })
	-- (whole dots of the tile, cut off by the edge: they reach every corner)
	local dots = Kit.new("ImageLabel", { Name = "Dots", BackgroundTransparency = 1, Image = A.dots or "", ImageColor3 = Comic.INK, ImageTransparency = 0.9, ScaleType = Enum.ScaleType.Tile, TileSize = UDim2.fromOffset(px(56), px(56)), Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = face })
	local current = tone
	local function setTone(name: string)
		current = name
		root:SetAttribute("Tone", name)
		face.BackgroundColor3 = Comic.TONE[name].base
		dots.Visible = name ~= "paper" and name ~= "white" and name ~= "off"
	end
	setTone(tone)
	return root, { setTone = setTone, tone = function()
		return current
	end }
end

-- The press: the face drops onto its shadow and springs back, with the
-- menus' thud; hovering lifts it a little. It never grows from a corner.
local function pressable(root: GuiButton, face: GuiObject, body: GuiObject, drop: number)
	local down = TweenInfo.new(0.05)
	local up = TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	local over, held = false, false
	local function go(info: TweenInfo)
		local by = if held then drop * 0.8 elseif over then -drop * 0.35 else 0
		for _, part in { face, body } do
			TweenService:Create(part, info, { Position = UDim2.fromOffset(by, by) }):Play()
		end
	end
	root.MouseEnter:Connect(function()
		if not Kit.covered(root) then
			over = true
			go(up)
		end
	end)
	root.MouseLeave:Connect(function()
		over, held = false, false
		go(up)
	end)
	root.MouseButton1Down:Connect(function()
		held = true
		go(down)
	end)
	root.MouseButton1Up:Connect(function()
		held = false
		go(up)
	end)
	root.Activated:Connect(function()
		Dossier.click()
		Dossier.thud()
	end)
end

export type Button = {
	root: TextButton,
	body: Frame, -- put the words and pictures here; it moves with the press
	setTone: (string) -> (),
	tone: () -> string,
}

-- A leaning button on its hard shadow, `h` units tall (the lean and the ink
-- follow the height). Give `props` a Size of that height.
function Comic.plate(tone: string, h: number, props: Props, press: (() -> ())?): Button
	local root = Kit.new("TextButton", Dossier.merge({ Text = "", AutoButtonColor = false, BackgroundTransparency = 1, BorderSizePixel = 0 }, props)) :: TextButton
	local drop = px(if h > 80 then 5 else 4)
	local shade = Kit.new("Frame", { Name = "Shadow", BackgroundTransparency = 1, Position = UDim2.fromOffset(drop, drop), Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = root }) :: Frame
	leaning(shade, 1, false)(Comic.INK)
	local face = Kit.new("Frame", { Name = "Face", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = root }) :: Frame
	local paint = leaning(face, 2, true)
	local body = Kit.new("Frame", { Name = "Body", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = root }) :: Frame
	local current = tone
	local function setTone(name: string)
		name = onto(name, root.Parent)
		current = name
		local t = Comic.TONE[name]
		paint(t.base)
		for _, d in body:GetDescendants() do
			if d:IsA("TextLabel") and d:GetAttribute("ToneInk") then
				d.TextColor3 = t.ink
			end
		end
	end
	setTone(tone)
	pressable(root, face, body, drop)
	if press then
		root.Activated:Connect(press)
	end
	return { root = root, body = body, setTone = setTone, tone = function()
		return current
	end }
end

-- Marks a label so its plate recolours it (setTone).
function Comic.follow(label: TextLabel, plate: Button): TextLabel
	label:SetAttribute("ToneInk", true)
	label.TextColor3 = Comic.TONE[plate.tone()].ink
	return label
end

-- A plate with a word on it, and a picture before it if `pic`.
function Comic.button(text: string, tone: string, size: number, h: number, props: Props, press: (() -> ())?, pic: string?): (Button, TextLabel)
	local b = Comic.plate(tone, h, props, press)
	Kit.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, px(6)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = b.body })
	if pic then
		Comic.pic(pic, { Size = UDim2.fromOffset(px(h * 0.72), px(h * 0.72)), LayoutOrder = 1, Parent = b.body })
	end
	local label = Comic.follow(Comic.title({ Name = "Label", Text = text, LayoutOrder = 2, Parent = b.body }, size), b)
	return b, label
end

-- The red X.
function Comic.close(props: Props, press: () -> ()): Button
	local b = Comic.button("X", "tom", 28, 50, Dossier.merge({ Name = "Close", Size = Comic.at(54, 50) }, props), press)
	return b
end

-- A leaning plate and its shadow behind `root`, which it keeps as wide as
-- `inside` (its words, sized by themselves). `drop`: its shadow's distance in
-- units. (An AutomaticSize on root would count the plate too, and grow.)
local function backing(root: GuiObject, inside: GuiObject, color: Color3, drop: number)
	local function fit()
		local grow = root.AbsoluteSize.Y / math.max(root.Size.Y.Offset, 1)
		if grow > 0 then
			root.Size = UDim2.fromOffset(math.ceil(inside.AbsoluteSize.X / grow), root.Size.Y.Offset)
		end
	end
	inside:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	for z, look in { { Comic.INK, px(drop) }, { color, 0 } } :: { { any } } do
		local plate = Kit.new("Frame", { Name = "Plate", BackgroundTransparency = 1, Position = UDim2.fromOffset(look[2], look[2]), Size = UDim2.fromScale(1, 1), ZIndex = z, Parent = root })
		leaning(plate, z, false)(look[1])
	end
end

-- A counter: a white leaning plate with a picture and a number. `grow`
-- true: as wide as its number needs. Returns the number's label.
function Comic.counter(pic: string, text: string, props: Props): (Frame, TextLabel)
	local h = 40
	local root = Kit.new("Frame", Dossier.merge({ Name = "Counter", BackgroundTransparency = 1, Size = UDim2.fromOffset(0, px(h)) }, props)) :: Frame
	local row = Kit.new("Frame", { Name = "Row", BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromScale(0, 1), ZIndex = 3, Parent = root })
	Kit.new("UIPadding", { PaddingLeft = UDim.new(0, px(9)), PaddingRight = UDim.new(0, px(15)), Parent = row })
	Kit.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, px(6)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = row })
	Comic.pic(pic, { Size = Comic.at(30, 30), LayoutOrder = 1, Parent = row })
	local label = Comic.title({ Name = "Value", Text = text, LayoutOrder = 2, Parent = row }, 22)
	backing(root, row, WHITE, 3)
	return root, label
end

-- A tilted red tag on a corner (NEW, -40%, FREE).
function Comic.sticker(text: string, tone: string, props: Props): (Frame, TextLabel)
	local t = Comic.TONE[onto(tone, props.Parent)]
	local f = Kit.new("Frame", Dossier.merge({ Name = "Sticker", BackgroundColor3 = t.base, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, px(22)), Rotation = 6, ZIndex = 8 }, props)) :: Frame
	Kit.new("UIStroke", { Color = Comic.INK, Thickness = math.max(2, px(2.5)), LineJoinMode = Enum.LineJoinMode.Miter, Parent = f })
	Kit.new("UIPadding", { PaddingLeft = UDim.new(0, px(8)), PaddingRight = UDim.new(0, px(8)), Parent = f })
	local label = Comic.title({ Text = text, TextColor3 = t.ink, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Parent = f }, 16)
	return f, label
end

-- A bar with an ink edge. Returns it and its setter (0 to 1).
function Comic.bar(props: Props, color: Color3?): (Frame, (number) -> ())
	local ink = math.max(2, px(3))
	local track = Kit.new("Frame", Dossier.merge({ Name = "Bar", BackgroundColor3 = Comic.INK, BorderSizePixel = 0 }, props)) :: Frame
	local inside = Kit.new("Frame", { BackgroundColor3 = WHITE, BorderSizePixel = 0, Position = UDim2.fromOffset(ink, ink), Size = UDim2.new(1, -2 * ink, 1, -2 * ink), ZIndex = track.ZIndex, Parent = track })
	local fill = Kit.new("Frame", { Name = "Fill", BackgroundColor3 = color or Comic.TONE.leaf.base, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = track.ZIndex, Parent = inside })
	return track, function(value: number)
		fill.Size = UDim2.fromScale(math.clamp(value, 0, 1), 1)
	end
end

-- A page's background: calm yellow with quiet rays. It reaches past the safe
-- area, so a phone's notch side is covered too (the gui isn't clipped to it).
function Comic.page(parent: Instance, z: number): Frame
	local page = Kit.new("Frame", { Name = "Page", Active = true, BackgroundColor3 = hex("#FFD52E"), BorderSizePixel = 0, ClipsDescendants = true, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, px(220), 1, px(80)), ZIndex = z, Parent = parent }) :: Frame
	parent:SetAttribute("Tone", "sun") -- (what is on it: siblings, so on their shared parent)
	Kit.new("ImageLabel", { Name = "Rays", BackgroundTransparency = 1, Image = A.page or "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.6), SizeConstraint = Enum.SizeConstraint.RelativeXX, Size = UDim2.fromScale(1.5, 1.5), ZIndex = 1, Parent = page })
	return page
end

-- A card over a page or the match, `cw` x `ch` units, its title (and
-- picture) at the top left and the red X on its corner; the dimmed rest
-- closes it. Returns the card (contents from ZIndex 4) and how to close it.
function Comic.sheet(parent: Instance, name: string, title: string, pic: string?, cw: number, ch: number, onClose: (() -> ())?): (any, () -> ())
	local layer = Kit.new("TextButton", { Name = name, Text = "", AutoButtonColor = false, BackgroundColor3 = hex("#0A3F86"), BackgroundTransparency = 0.35, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, px(220), 1, px(80)), ZIndex = 40, Parent = parent })
	local closed = false
	local function close()
		if closed then
			return
		end
		closed = true
		layer:Destroy()
		if onClose then
			onClose()
		end
	end
	layer.Activated:Connect(close)
	local card = Comic.card("TextButton", "paper", { Name = "Card", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = Comic.at(cw, ch), ZIndex = 2, Parent = layer }, 7)
	local x = 18
	if pic then
		Comic.pic(pic, { Position = Comic.at(14, 10), Size = Comic.at(48, 48), ZIndex = 4, Parent = card })
		x = 70
	end
	Comic.title({ Name = "Title", Text = title, AnchorPoint = Vector2.new(0, 0.5), Position = Comic.at(x, 34), ZIndex = 4, Parent = card }, 33)
	Comic.close({ AnchorPoint = Vector2.new(0.5, 0.5), Position = Comic.at(cw - 12, 12), ZIndex = 8, Parent = card }, close)
	return card, close
end

export type Window = {
	root: Frame,
	window: Frame,
	header: Frame,
	body: Frame,
	counters: Frame, -- a row at the top right, before the X (LayoutOrder under 90)
	close: () -> (),
	width: number, -- the body, in units
	height: number,
}

-- A window: a whole comic page over what was there. The picture and tilted
-- title at the top left (clear of Roblox's buttons), counters and the X at
-- the top right, `tabs` down the left side, and the body.
export type Tabs = { list: { { id: string, label: string } }, on: string, pick: (string) -> () }
function Comic.window(host: Instance, title: string, pic: string, tabs: Tabs?, onClose: (() -> ())?, quiet: boolean?): (Window, (string) -> ())
	Kit.hideTip()
	local phone = Dossier.phone()
	local W, H = Comic.screen()
	local root = Kit.new("Frame", { Name = "Modal", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = host }) :: Frame
	Kit.new("TextButton", { Name = "Scrim", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = root })
	Comic.page(root, 1)
	local window = Kit.new("Frame", { Name = "Window", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Parent = root }) :: Frame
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
	local side = if phone then 18 else 56
	local left = math.max(side, Kit.root.topLeft / Comic.unit())
	local header = Kit.new("Frame", { Name = "Header", BackgroundTransparency = 1, Position = Comic.at(left, 12), Size = Comic.at(W - left - side, 54), ZIndex = 3, Parent = window }) :: Frame
	Comic.pic(pic, { Size = Comic.at(54, 54), ZIndex = 2, Parent = header })
	local plate = Kit.new("Frame", { Name = "Title", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, px(62), 0.5, 0), Size = UDim2.fromOffset(0, px(54)), Rotation = -2, Parent = header })
	local name = Comic.title({ Text = title, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), ZIndex = 3, Parent = plate }, 40)
	Kit.new("UIPadding", { PaddingLeft = UDim.new(0, px(22)), PaddingRight = UDim.new(0, px(22)), Parent = name })
	backing(plate, name, Comic.PAPER, 5)
	local counters = Kit.new("Frame", { Name = "Counters", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 3, Parent = header }) :: Frame
	Kit.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, px(10)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = counters })
	Comic.close({ LayoutOrder = 90, Parent = counters }, close)

	local top, foot = 80, 18
	local height = H - top - foot
	local x, width = side, W - 2 * side
	local paint = function(_id: string) end
	if tabs then
		local n = #tabs.list
		local gap = 9
		local h = math.min(62, (height - (n - 1) * gap) / n)
		local tones = { "tom", "sky", "leaf", "plum" }
		local made: { [string]: { b: Button, tone: string } } = {}
		for i, tab in tabs.list do
			local b, label = Comic.button(string.upper(tab.label), "white", math.min(20, h * 0.44), h, { Name = "Tab_" .. tab.id, Position = Comic.at(side, top + (i - 1) * (h + gap)), Size = Comic.at(128, h), ZIndex = 3, Parent = window }, function()
				tabs.pick(tab.id)
				paint(tab.id)
			end)
			-- A long name shrinks rather than spilling.
			label.AutomaticSize, label.Size, label.TextXAlignment = Enum.AutomaticSize.None, UDim2.new(0.84, 0, 0.8, 0), Enum.TextXAlignment.Center
			Kit.new("UITextSizeConstraint", { MaxTextSize = label.TextSize, MinTextSize = 8, Parent = label })
			label.TextScaled = true
			made[tab.id] = { b = b, tone = tones[(i - 1) % #tones + 1] }
		end
		paint = function(id: string)
			for tabId, t in made do
				t.b.setTone(if tabId == id then t.tone else "white")
			end
		end
		paint(tabs.on)
		x += 128 + 16
		width -= 128 + 16
	end
	local body = Kit.new("Frame", { Name = "Body", BackgroundTransparency = 1, Position = Comic.at(x, top), Size = Comic.at(width, height), ZIndex = 2, Parent = window }) :: Frame
	-- The page pops open (`quiet`: it was open, and only redraws).
	if not quiet and not GuiService.ReducedMotionEnabled then
		local pop = Kit.new("UIScale", { Scale = 0.94, Parent = window })
		window.AnchorPoint, window.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
		TweenService:Create(pop, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	return { root = root, window = window, header = header, body = body, counters = counters, close = close, width = width, height = height }, function(id: string)
		paint(id)
	end
end

return Comic
