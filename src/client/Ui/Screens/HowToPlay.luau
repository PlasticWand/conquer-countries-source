--!strict
-- How to Play as a comic page (the mock-up "How to play", Bruno 2026-12-24):
-- START, four pictures with a few words; and on further tabs the whole
-- rules, every building and the controls, for who wants them. The rules'
-- words and numbers come from HelpModel and the match's config.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local HelpModel = require(Shared.HelpModel)
local EngineConfig = require(Shared.OpenFront.EngineConfig)

local Comic = require(script.Parent.Parent.Comic)
local Kit = require(script.Parent.Parent.Kit)

local at, px = Comic.at, Comic.px
local CENTRE = Vector2.new(0.5, 0.5)

local HowToPlay = {}

local TONES = { "sky", "tom", "leaf", "plum" }
local IDEA_PIC = { "flag", "swords", "boat", "friends", "city", "atom", "trophy" }

-- `config` is the match's EngineConfig when in a match (nil: OpenFront's public defaults).
function HowToPlay.open(host: Instance, config: any?): Kit.Modal
	config = config or EngineConfig.new({ difficulty = "Medium", gameType = "Public" } :: any, false)
	local tap = if Kit.touch() then "Tap" else "Click"
	local show: (string) -> ()
	local w = Comic.window(host, "HOW TO PLAY", "book", { list = { { id = "start", label = "Start" }, { id = "rules", label = "Rules" }, { id = "buildings", label = "Buildings" }, { id = "controls", label = "Controls" } }, on = "start", pick = function(id: string)
		show(id)
	end })
	local W, H = w.width, w.height
	local gap = 12

	local function start(): GuiObject
		local page = Kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = w.body })
		local STEPS = {
			{ "flag", "1. PICK A SPOT", `{tap} the map to start` },
			{ "swords", "2. TAKE LAND", `{tap} next to you to grow` },
			{ "city", "3. BUILD", "Cities make a bigger army" },
			{ "truck_eiffel", "4. STEAL WONDERS", "Hold enough of them and you win" },
		}
		local cols = if W > 700 then 4 else 2
		local cw, ch = (W - (cols - 1) * gap) / cols, (H - (4 / cols - 1) * gap) / (4 / cols)
		for i, step in STEPS do
			local tone = TONES[(i - 1) % #TONES + 1]
			local ink = Comic.TONE[tone].ink
			local card = Comic.card("Frame", tone, { Name = step[1], Position = at(((i - 1) % cols) * (cw + gap), ((i - 1) // cols) * (ch + gap)), Size = at(cw, ch), Parent = page }, 5)
			Comic.pic(step[1], { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, px(10)), Size = at(cw - 24, ch - 110), ZIndex = 4, Parent = card })
			local name = Comic.title({ Text = step[2], TextColor3 = ink, AutomaticSize = Enum.AutomaticSize.None, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -px(56)), Size = UDim2.new(1, -px(16), 0, px(32)), ZIndex = 4, Parent = card }, 26)
			Kit.new("UITextSizeConstraint", { MaxTextSize = name.TextSize, MinTextSize = 10, Parent = name })
			name.TextScaled = true
			Comic.small({ Text = step[3], TextColor3 = ink, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.None, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -px(6)), Size = UDim2.new(1, -px(20), 0, px(48)), ZIndex = 4, Parent = card }, 16)
		end
		return page
	end

	-- A scrolling column of cards: a picture (or a key), a title, its words.
	local function column(items: { { pic: string?, title: string, text: string, tone: string? } }): GuiObject
		local page = Kit.scroll({ Position = at(-6, -4), Size = at(W + 18, H + 14), ScrollBarThickness = px(7), ScrollBarImageColor3 = Comic.INK, Parent = w.body })
		Kit.new("UIPadding", { PaddingLeft = UDim.new(0, px(6)), PaddingTop = UDim.new(0, px(4)), PaddingBottom = UDim.new(0, px(14)), Parent = page })
		Kit.new("UIListLayout", { Padding = UDim.new(0, px(12)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = page })
		for i, item in items do
			-- (long words stay on paper, by a coloured picture; short ones get
			-- a coloured card)
			local tone = Comic.TONE[TONES[(i - 1) % #TONES + 1]]
			local card = Kit.new("Frame", { Name = item.title, BackgroundColor3 = if item.pic then Comic.PAPER else tone.base, BorderSizePixel = 0, Size = at(W - 6, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = i, Parent = page })
			Kit.new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = Comic.INK, Thickness = px(4), LineJoinMode = Enum.LineJoinMode.Miter, Parent = card })
			Kit.new("UIShadow", { Color = Comic.INK, Transparency = 0, Offset = at(5, 5), Parent = card })
			local left = if item.pic then 92 else 16
			if item.pic then
				local tile = Kit.new("Frame", { Name = "Tile", BackgroundColor3 = tone.base, BorderSizePixel = 0, Position = at(12, 11), Size = at(66, 66), Parent = card })
				Kit.new("UIStroke", { Color = Comic.INK, Thickness = px(3), LineJoinMode = Enum.LineJoinMode.Miter, Parent = tile })
				Comic.pic(item.pic, { AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.92, 0.92), Parent = tile })
			end
			local words = Kit.new("Frame", { BackgroundTransparency = 1, Position = at(left, 10), Size = UDim2.new(1, -px(left + 14), 0, if item.pic then px(68) else 0), AutomaticSize = Enum.AutomaticSize.Y, Parent = card })
			Kit.new("UIListLayout", { Padding = UDim.new(0, px(2)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = words })
			Comic.title({ Text = string.upper(item.title), TextColor3 = if item.pic then Comic.RED else tone.ink, LayoutOrder = 1, Parent = words }, 23)
			Comic.small({ Text = item.text, TextColor3 = if item.pic then Comic.INK else tone.ink, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.fromScale(1, 0), LayoutOrder = 2, Parent = words }, 15)
			Kit.new("Frame", { BackgroundTransparency = 1, Size = at(1, 10), LayoutOrder = 3, Parent = words })
		end
		return page
	end

	local BUILDING_PIC: { [string]: string } = { city = "city", port = "port", factory = "factory", defense = "shield", silo = "silo", sam = "sam", warship = "ship" }
	local builders: { [string]: () -> GuiObject } = {
		start = start,
		rules = function()
			local items = {}
			for i, card in HelpModel.cards(config) do
				table.insert(items, { pic = IDEA_PIC[i], title = card.title, text = card.text })
			end
			return column(items)
		end,
		buildings = function()
			local items = {}
			for _, b in HelpModel.buildings(config) do
				table.insert(items, { pic = BUILDING_PIC[b.icon] or "city", title = b.name, text = b.text })
			end
			return column(items)
		end,
		controls = function()
			local all = HelpModel.controls()
			local items = {}
			local sets: { { HelpModel.Control } } = if Kit.touch() then { all.touch } else { all.mouse, all.keys }
			for _, set in sets do
				for _, c in set do
					table.insert(items, { title = c.keys, text = c.action })
				end
			end
			return column(items)
		end,
	}
	local pages: { [string]: GuiObject } = {}
	show = function(id: string)
		for _, page in pages do
			page.Visible = false
		end
		pages[id] = pages[id] or builders[id]()
		pages[id].Visible = true
	end
	show("start")
	return (w :: any) :: Kit.Modal
end

return HowToPlay
