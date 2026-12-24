--!strict
-- Every item a crate can give this player and its exact chance
-- (Store/Profile.crateOdds), over whatever window sells the crate. Roblox's
-- paid random items policy: all outcomes with numeric odds, reachable before
-- the purchase from a button with words on it, and up to date for what the
-- player already owns.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.Store.Catalog)
local Profile = require(ReplicatedStorage.Shared.Store.Profile)
local Dossier = require(script.Parent.Parent.Dossier)
local Kit = require(script.Parent.Parent.Kit)
local Theme = require(script.Parent.Parent.Theme)

local C, F = Theme.color, Theme.font
local stencil = Dossier.stencil

local OddsSheet = {}

OddsSheet.BUTTON = "SEE ALL ODDS"

-- "0.4627%": four digits past the first that isn't zero is Roblox's floor for
-- rounding; every chance here is above 0.01%, so six places cover it.
function OddsSheet.percent(p: number): string
	local text = string.format("%.6f", p)
	text = string.gsub(text, "0+$", "")
	text = string.gsub(text, "%.$", "")
	return text .. "%"
end

function OddsSheet.open(parent: GuiObject, owned: { string }, scale: number)
	local function px(n: number): number
		return math.round(n * scale)
	end
	local mine: { [string]: boolean } = {}
	for _, id in owned do
		mine[id] = true
	end
	local odds = Profile.crateOdds(mine)

	local layer = Kit.new("TextButton", { Name = "OddsSheet", Text = "", AutoButtonColor = false, BackgroundColor3 = C.desk, BackgroundTransparency = 0.35, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 40, Parent = parent })
	local function close()
		layer:Destroy()
	end
	layer.Activated:Connect(close)
	local card = Dossier.surface("ImageButton", "tex_paper", C.sheet, { Name = "Card", AutoButtonColor = false, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.9, 0, 0.92, 0), ZIndex = 41, Parent = layer })
	Kit.corner(px(8)).Parent = card
	Kit.stroke(C.sheetLine, 2, 0).Parent = card
	Kit.new("UISizeConstraint", { MaxSize = Vector2.new(px(860), px(640)), Parent = card })
	stencil({ Text = "CRATE ODDS", TextSize = px(36), Position = UDim2.fromOffset(px(24), px(16)), ZIndex = 42, Parent = card })
	Dossier.closeManila(card, UDim2.new(1, -px(28), 0, px(28)), UDim2.fromOffset(px(44), px(44)), close).ZIndex = 43
	local list = Kit.scroll({ Name = "List", Position = UDim2.fromOffset(px(24), px(66)), Size = UDim2.new(1, -px(48), 1, -px(82)), AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ScrollBarThickness = 8, ZIndex = 42, Parent = card })
	Kit.list(Enum.FillDirection.Vertical, px(8), Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top).Parent = list
	local order = 0
	local function text(value: string, size: number, color: Color3, bold: boolean)
		order += 1
		Kit.new("TextLabel", { BackgroundTransparency = 1, Text = value, FontFace = if bold then F.stencil else F.bodyBold, TextSize = px(size), TextColor3 = color, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, -px(16), 0, 0), LayoutOrder = order, ZIndex = 42, Parent = list })
	end
	if odds.total == 0 then
		text(`You own everything a crate can hold. A crate gives {Kit.commas(Profile.DUPLICATE_STARS)} stars instead (100%).`, 20, C.inkBlack, false)
		return close
	end
	text(`A crate gives one of the {odds.total} items below that you don't own yet. In a pack, each crate takes its item off the list, and the odds move with it.`, 18, C.inkSoft, false)
	for _, g in odds.groups do
		text(`{string.upper(Catalog.RARITY_NAME[g.rarity])}  ·  {OddsSheet.percent(g.percent)}`, 28, C.inkBlack, true)
		text(`Odds for each item listed below: {OddsSheet.percent(g.each)}`, 18, C.stamp, false)
		text(table.concat(g.names, "  ·  "), 17, C.inkBlack, false)
	end
	text("Probabilities are rounded; the individual odds shown may not add up to exactly 100%.", 15, C.inkSoft, false)
	return close
end

return OddsSheet
