--!strict
-- The starter pack's page (RoWorld's offer, docs/design/ARSENAL_V2.md; the
-- mock-up "Starter pack", Bruno 2026-12-24): its three things as big
-- pictures, the time left, the regular price struck through and the price.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Catalog = require(Shared.Store.Catalog)

local Art = require(script.Parent.Parent.Art)
local Comic = require(script.Parent.Parent.Comic)
local Kit = require(script.Parent.Parent.Kit)
local LivePrices = require(script.Parent.Parent.LivePrices)
local UiAssets = require(script.Parent.Parent.UiAssets)

local at, px = Comic.at, Comic.px

local StarterOffer = {}

export type Handle = { root: Frame, close: () -> (), setLeft: (number?) -> () }

local LINE: { [string]: string } = { w_mega = "The biggest blast", w_scatter = "One bomb, many booms", b_double = "Every match, forever" }

-- `left`: seconds until the offer ends (nil: it hasn't started; it starts
-- now). `buy` opens Roblox's prompt.
function StarterOffer.open(host: Instance, left: number?, buy: () -> ()): Handle
	local w = Comic.window(host, "STARTER PACK", "gift", nil)
	local W, H = w.width, w.height
	local footH, gap = 74, 14
	local cw, ch = (W - 2 * gap) / 3, H - footH - gap
	for i, id in Catalog.STARTER.items do
		local item = Catalog.weapon(id)
		local tone = ({ "tom", "sky", "plum" })[i] or "leaf"
		local ink = Comic.TONE[tone].ink
		local card = Comic.card("Frame", tone, { Name = id, Position = at((i - 1) * (cw + gap), 0), Size = at(cw, ch), Parent = w.body }, 6)
		Art.card(id, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, px(12)), Size = at(cw - 30, ch - 92), ScaleType = Enum.ScaleType.Fit, ZIndex = 4, Parent = card })
		local name = Comic.title({ Text = string.upper(if item then item.name else id), TextColor3 = ink, AutomaticSize = Enum.AutomaticSize.None, TextXAlignment = Enum.TextXAlignment.Center, Position = at(8, ch - 74), Size = at(cw - 16, 38), ZIndex = 4, Parent = card }, 31)
		Kit.new("UITextSizeConstraint", { MaxTextSize = name.TextSize, MinTextSize = 10, Parent = name })
		name.TextScaled = true
		Comic.small({ Text = LINE[id] or "", TextColor3 = ink, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, px(ch - 34)), ZIndex = 4, Parent = card }, 16)
	end
	local y = H - footH
	Comic.title({ Text = "ALL THREE, FOR GOOD!", Position = at(4, y + 6), Parent = w.body }, 28)
	local timer = Comic.small({ Name = "Timer", Text = "", Position = at(4, y + 42), Parent = w.body }, 17)
	-- The price, and what the three cost apart.
	local regular, price = LivePrices.starterRegular(), LivePrices.of(Catalog.STARTER.product)
	local pw = math.min(330, W * 0.42)
	local b = Comic.plate("tom", footH, { Name = "Buy", Position = at(W - pw, y), Size = at(pw, footH), Parent = w.body }, buy)
	local row = Kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = b.body })
	Kit.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, px(12)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = row })
	local old = Comic.title({ Text = tostring(regular), TextColor3 = Color3.fromHex("#FFC9C4"), LayoutOrder = 1, Parent = row }, 30)
	Kit.new("Frame", { BackgroundColor3 = Comic.YELLOW, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.new(1.2, 0, 0, px(5)), Rotation = -8, Parent = old })
	Kit.new("ImageLabel", { BackgroundTransparency = 1, Image = UiAssets.robux, Size = at(40, 40), LayoutOrder = 2, Parent = row })
	Comic.title({ Text = tostring(price), TextColor3 = Color3.new(1, 1, 1), LayoutOrder = 3, Parent = row }, 48)
	Comic.sticker(`-{math.floor((1 - price / regular) * 100 + 0.5)}%`, "sun", { Position = UDim2.new(1, -px(30), 0, px(2)), Parent = b.body })

	local endsAt = if left then os.clock() + left else nil
	local function paint()
		local s = if endsAt then math.max(0, endsAt - os.clock()) else Catalog.STARTER.durationS
		timer.Text = `Once per player. Ends in {Kit.clock(s)}`
	end
	paint()
	local conn = game:GetService("RunService").Heartbeat:Connect(paint)
	w.root.Destroying:Connect(function()
		conn:Disconnect()
	end)
	return {
		root = w.root,
		close = w.close,
		setLeft = function(s: number?)
			endsAt = if s then os.clock() + s else nil
		end,
	}
end

return StarterOffer
