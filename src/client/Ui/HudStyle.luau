--!strict
-- The match HUD in the Comic War look (Bruno, 2026-12-24: style B): white
-- plates with fat black ink and a hard shadow, a bright dotted strip along
-- the top of each, Bangers for words. The map under it keeps its own look.
-- The names are the ones the HUD was built on (dark panels, washed headers,
-- 2026-11-24), so OfHud, OfActions and ExtrasOverlay need no new calls.

local Comic = require(script.Parent.Comic)
local Dossier = require(script.Parent.Dossier)
local Kit = require(script.Parent.Kit)
local Theme = require(script.Parent.Theme)

local F = Theme.font
local WHITE = Color3.new(1, 1, 1)

local HudStyle = {}

HudStyle.BG = Comic.PAPER -- a panel
HudStyle.EDGE = Comic.INK -- its edge
HudStyle.INSET = Color3.fromHex("#E4DFCB") -- tracks, idle rows
HudStyle.TILE = WHITE -- build slots
HudStyle.TEXT = Comic.INK
HudStyle.MUTED = Color3.fromHex("#6B675A")
HudStyle.SOFT = Color3.fromHex("#3A382F")
HudStyle.CHIP_TEXT = Comic.INK
HudStyle.GOOD = Color3.fromHex("#0C8238")
HudStyle.BAD = Color3.fromHex("#D81A12")
HudStyle.GOLD = Color3.fromHex("#B06A00") -- gold words on paper
HudStyle.BROWN = Comic.INK -- words on a yellow plate
HudStyle.GOLD_TOP = Color3.fromHex("#FFE01B")
HudStyle.GOLD_BOTTOM = Color3.fromHex("#FFC400")

-- The panels' colours.
HudStyle.WASH = {
	green = Color3.fromHex("#17A34A"),
	red = Color3.fromHex("#F2261E"),
	gold = Color3.fromHex("#FFC81A"),
	yellow = Color3.fromHex("#FFE01B"),
	blue = Color3.fromHex("#2E9BFF"),
	purple = Color3.fromHex("#A23BEA"),
	teal = Color3.fromHex("#0FB5AE"),
	pink = Color3.fromHex("#FF4F9A"),
	orange = Color3.fromHex("#FF8A1F"),
	ember = Color3.fromHex("#FF5A12"),
	slate = Color3.fromHex("#5C7CFA"),
}

-- The ink for words on `color`: black on the light ones, else white.
function HudStyle.on(color: Color3): Color3
	return if color.R * 0.299 + color.G * 0.587 + color.B * 0.114 > 0.6 then Comic.INK else WHITE
end

-- `wash` at strength `s` over the paper.
function HudStyle.mix(wash: Color3, s: number, base: Color3?): Color3
	return (base or HudStyle.BG):Lerp(wash, s)
end

-- Words on a strip of `wash`.
function HudStyle.tintText(wash: Color3, _amount: number?): Color3
	return HudStyle.on(wash)
end

-- The hard comic shadow.
function HudStyle.shadow(parent: Instance, drop: number?)
	local by = drop or 4
	Kit.new("UIShadow", { Color = Comic.INK, Transparency = 0, Offset = UDim2.fromOffset(by, by), Parent = parent })
end

-- Fills `surface` flat with `wash`, as strong as its strongest end was
-- (`from`, `to`: 0 to 1).
function HudStyle.wash(surface: GuiObject, wash: Color3, from: number, to: number, _stops: { { number } }?, base: Color3?)
	local s = math.max(from, to)
	surface.BackgroundColor3 = HudStyle.mix(wash, if s >= 0.6 then 1 else 0.35 + s * 0.5, base)
	surface.BackgroundTransparency = 0
end

-- A panel: `className` Frame, ImageButton or TextButton.
function HudStyle.panel(className: string, props: { [string]: any }, radius: number?): any
	local inst = Kit.new(className, Dossier.merge({ BackgroundColor3 = HudStyle.BG, BorderSizePixel = 0 }, props))
	if className == "ImageButton" or className == "TextButton" then
		inst.AutoButtonColor = false
		if className == "TextButton" then
			inst.Text = ""
		end
	end
	Kit.corner(math.min(radius or 8, 8)).Parent = inst
	Kit.stroke(HudStyle.EDGE, 4, 0).Parent = inst
	HudStyle.shadow(inst, 6)
	return inst
end

-- The bright strip along a panel's top, its caption on the left (after an
-- optional icon). It rounds its own top corners; two squares square off the
-- bottom ones.
local function paintHeader(strip: Frame, wash: Color3)
	strip.BackgroundColor3 = wash
	local ink = HudStyle.on(wash)
	for _, child in strip:GetChildren() do
		if child:IsA("Frame") and child.Name == "Corner" then
			child.BackgroundColor3 = wash
		elseif child:IsA("TextLabel") then
			child.TextColor3 = ink
		elseif child:IsA("ImageLabel") and child.Name == "Icon" then
			child.ImageColor3 = ink
		end
	end
end
function HudStyle.header(panel: GuiObject, height: number, wash: Color3, radius: number, caption: string?, icon: string?, textSize: number?): Frame
	local r = math.min(radius, 8)
	local strip = Kit.new("Frame", { Name = "Header", BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, height), Parent = panel }) :: Frame
	Kit.corner(r).Parent = strip
	for _, side in { 0, 1 } do
		Kit.new("Frame", { Name = "Corner", BorderSizePixel = 0, AnchorPoint = Vector2.new(side, 1), Position = UDim2.fromScale(side, 1), Size = UDim2.fromOffset(r, r), ZIndex = 0, Parent = strip })
	end
	local size = math.round((textSize or math.round(height * 0.46)) * 1.25)
	local x = math.round(height * 0.36)
	if icon then
		Kit.glyph(icon, { Name = "Icon", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, x, 0.5, 0), Size = UDim2.fromOffset(size, size), ZIndex = 2, Parent = strip })
		x += size + 6
	end
	if caption then
		Kit.label({ Name = "Caption", Text = caption, FontFace = F.labelBold, TextSize = size, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, x, 0.5, 0), ZIndex = 2, Parent = strip })
	end
	paintHeader(strip, wash)
	return strip
end

-- Recolours a header strip (the clock's, when protection ends).
function HudStyle.setHeaderWash(strip: Frame, wash: Color3)
	paintHeader(strip, wash)
end

-- A label on the right of a header strip, in the strip's own ink.
function HudStyle.headerRight(strip: Frame, text: string, _color: Color3?, textSize: number?, font: Font?): TextLabel
	local h = strip.Size.Y.Offset
	return Kit.label({ Name = "Right", Text = text, FontFace = font or F.labelBold, TextSize = math.round((textSize or math.round(h * 0.46)) * 1.1), TextColor3 = HudStyle.on(strip.BackgroundColor3), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -math.round(h * 0.36), 0.5, 0), ZIndex = 2, Parent = strip })
end

-- The yellow plate (SHOP, JOIN).
function HudStyle.goldPlate(props: { [string]: any }, radius: number?): ImageButton
	local b = Kit.new("ImageButton", Dossier.merge({ AutoButtonColor = false, BackgroundColor3 = WHITE, BorderSizePixel = 0, Image = "" }, props)) :: ImageButton
	Kit.corner(math.min(radius or 8, 8)).Parent = b
	Kit.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(HudStyle.GOLD_TOP, HudStyle.GOLD_BOTTOM), Parent = b })
	Kit.stroke(HudStyle.EDGE, 4, 0).Parent = b
	HudStyle.shadow(b, 6)
	b.Activated:Connect(Dossier.click)
	return b
end

-- A square icon button: white with an ink icon, or in `hot` with the icon in
-- whichever ink reads (resume, leave).
function HudStyle.iconButton(name: string, _tint: Color3, props: { [string]: any }, hot: Color3?): TextButton
	local base = if hot then hot else WHITE
	local b = Kit.new("TextButton", Dossier.merge({ Name = name, Text = "", AutoButtonColor = false, BackgroundColor3 = base, BorderSizePixel = 0, Size = UDim2.fromOffset(46, 46) }, props)) :: TextButton
	Kit.corner(8).Parent = b
	Kit.stroke(HudStyle.EDGE, 4, 0).Parent = b
	HudStyle.shadow(b, 4)
	Kit.glyph(name, { Name = "Icon", ImageColor3 = HudStyle.on(base), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(28, 28), Parent = b })
	b.MouseEnter:Connect(function()
		if Kit.covered(b) then
			return
		end
		b.BackgroundColor3 = if hot then hot:Lerp(WHITE, 0.2) else HudStyle.GOLD_TOP
	end)
	b.MouseLeave:Connect(function()
		b.BackgroundColor3 = base
	end)
	b.Activated:Connect(function()
		if Kit.onActivated then
			Kit.onActivated()
		end
	end)
	return b
end

-- An attack-share button: round, yellow when chosen, else white or `idle`. Placed by
-- its centre, like Dossier.rivetPlate, and returns the same pair.
function HudStyle.chip(parent: Instance, text: string, textSize: number, on: boolean, props: { [string]: any }, idle: Color3?): (ImageButton, (boolean) -> ())
	local b = Kit.new("ImageButton", Dossier.merge({ AutoButtonColor = false, BorderSizePixel = 0, Image = "", AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = WHITE }, props)) :: ImageButton
	Kit.corner(16).Parent = b
	Kit.stroke(HudStyle.EDGE, 4, 0).Parent = b
	HudStyle.shadow(b, 4)
	local label = Kit.label({ Name = "Label", Text = text, FontFace = F.labelBold, TextSize = math.round(textSize * 1.15), TextColor3 = HudStyle.CHIP_TEXT, AutomaticSize = Enum.AutomaticSize.None, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, Parent = b })
	local function setOn(value: boolean)
		local base = if value then HudStyle.GOLD_TOP else idle or WHITE
		b.BackgroundColor3 = base
		label.TextColor3 = HudStyle.on(base)
	end
	setOn(on)
	b.Activated:Connect(Dossier.click)
	Dossier.clicky(b, 1.05)
	b.Parent = props.Parent
	return b, setOn
end

return HudStyle
