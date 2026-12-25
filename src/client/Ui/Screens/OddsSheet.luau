--!strict
-- Every item a crate can give this player and its exact chance
-- (Store/Profile.crateOdds), over whatever window sells the crate. Roblox's
-- paid random items policy: all outcomes with numeric odds, reachable before
-- the purchase from a button with words on it, and up to date for what the
-- player already owns.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.Store.Catalog)
local Profile = require(ReplicatedStorage.Shared.Store.Profile)
local Comic = require(script.Parent.Parent.Comic)
local Kit = require(script.Parent.Parent.Kit)

local at, px = Comic.at, Comic.px

local OddsSheet = {}

OddsSheet.BUTTON = "SEE ALL ODDS"

local TONE = Comic.RARITY

-- "0.4627%": four digits past the first that isn't zero is Roblox's floor for
-- rounding; every chance here is above 0.01%, so six places cover it.
function OddsSheet.percent(p: number): string
	local text = string.format("%.6f", p)
	text = string.gsub(text, "0+$", "")
	text = string.gsub(text, "%.$", "")
	return text .. "%"
end

function OddsSheet.open(parent: GuiObject, owned: { string }, _scale: number?)
	local mine: { [string]: boolean } = {}
	for _, id in owned do
		mine[id] = true
	end
	local odds = Profile.crateOdds(mine)
	local W, H = Comic.screen()
	local cw, ch = math.min(780, W - 60), H - 50
	local card, close = Comic.sheet(parent, "OddsSheet", "CRATE ODDS", "crate_closed", cw, ch)
	local list = Kit.scroll({ Name = "List", Position = at(14, 66), Size = at(cw - 24, ch - 78), ScrollBarThickness = px(7), ScrollBarImageColor3 = Comic.INK, ZIndex = 4, Parent = card })
	Kit.new("UIPadding", { PaddingLeft = UDim.new(0, px(6)), PaddingTop = UDim.new(0, px(4)), PaddingBottom = UDim.new(0, px(14)), Parent = list })
	Kit.new("UIListLayout", { Padding = UDim.new(0, px(12)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
	local order = 0
	local function line(parentTo: Instance, text: string, size: number, color: Color3): TextLabel
		order += 1
		return Comic.small({ Text = text, TextColor3 = color, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, if parentTo == list then -px(18) else 0, 0, 0), LayoutOrder = order, Parent = parentTo }, size)
	end
	if odds.total == 0 then
		line(list, `You own everything a crate can hold. A crate gives {Kit.commas(Profile.DUPLICATE_STARS)} stars instead (100%).`, 18, Comic.INK)
		return close
	end
	line(list, `A crate gives one of the {odds.total} items below that you don't own yet. In a pack, each crate takes its item off the list, and the odds move with it.`, 16, Comic.INK)
	for _, g in odds.groups do
		local tone = Comic.TONE[TONE[g.rarity]]
		order += 1
		local box = Kit.new("Frame", { Name = g.rarity, BackgroundColor3 = tone.base, BorderSizePixel = 0, Size = UDim2.new(1, -px(18), 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = order, Parent = list })
		Kit.new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = Comic.INK, Thickness = px(3.5), LineJoinMode = Enum.LineJoinMode.Miter, Parent = box })
		Kit.new("UIShadow", { Color = Comic.INK, Transparency = 0, Offset = at(4, 4), Parent = box })
		local pad = UDim.new(0, px(12))
		Kit.new("UIPadding", { PaddingLeft = pad, PaddingRight = pad, PaddingTop = pad, PaddingBottom = pad, Parent = box })
		Kit.new("UIListLayout", { Padding = UDim.new(0, px(4)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = box })
		order += 1
		Comic.title({ Text = `{string.upper(Catalog.RARITY_NAME[g.rarity])}: {OddsSheet.percent(g.percent)}`, TextColor3 = tone.ink, LayoutOrder = order, Parent = box }, 26)
		line(box, `Each item here: {OddsSheet.percent(g.each)}`, 16, tone.ink)
		line(box, table.concat(g.names, "  ·  "), 14, tone.ink)
	end
	line(list, "Probabilities are rounded; the individual odds shown may not add up to exactly 100%.", 13, Comic.INK)
	return close
end

return OddsSheet
