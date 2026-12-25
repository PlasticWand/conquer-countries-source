--!strict
-- The cover while a map loads (the mock-up "Loading", Bruno 2026-12-24): a
-- comic page, the little country (the game's face; Bruno, 2026-12-25) running,
-- the map's name, how far it is and a tip.

local RunService = game:GetService("RunService")

local Comic = require(script.Parent.Parent.Comic)
local Kit = require(script.Parent.Parent.Kit)

local at, px = Comic.at, Comic.px

local Loading = {}
Loading.__index = Loading

local TIPS = {
	"Tip: the round buttons set how many troops you send",
	"Tip: cities make your army bigger",
	"Tip: ports and factories earn gold",
	"Tip: forts make your land hard to take",
	"Tip: allies can't attack each other",
	"Tip: beat small neighbours before big ones",
}

-- The screen a cover was built for: a phone counts as one only once its size is
-- known (a cover made before that came out double size; Bruno, 2026-12-24).
local function shape(): string
	local W, H = Comic.screen()
	return `{Comic.unit()}|{math.floor(W + 0.5)}|{math.floor(H + 0.5)}`
end

function Loading.new(host: Frame)
	local self = setmetatable({ host = host, name = "", fraction = 0, shownAt = 0 } :: any, Loading)
	self:_build()
	-- (the screen can still change under it: a phone turning, the size setting)
	local conn = (Kit.root :: any).Changed.Event:Connect(function()
		if self.frame.Visible then
			self:_fit()
		end
	end)
	host.Destroying:Connect(function()
		conn:Disconnect()
	end)
	return self
end

function Loading._build(self: any)
	local host = self.host
	self.builtFor = shape()
	local frame = Kit.new("Frame", { Name = "Loading", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 40, Visible = false, Parent = host })
	-- Swallow clicks so nothing under the cover reacts.
	Kit.new("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), AutoButtonColor = false, Parent = frame })
	Comic.page(frame, 1)
	local W = Comic.screen()
	local box = Kit.new("Frame", { Name = "Box", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = at(math.min(600, W - 40), 380), ZIndex = 2, Parent = frame })
	local runner = Comic.pic("mate_run", { Name = "Mate", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, px(206)), Size = at(196, 196), Parent = box })
	local card = Comic.card("Frame", "paper", { Name = "Card", Position = at(0, 220), Size = UDim2.new(1, 0, 0, px(142)), Parent = box }, 7)
	local title = Comic.title({ Name = "Title", Text = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, px(32)), ZIndex = 4, Parent = card }, 40)
	local _, setBar = Comic.bar({ Position = at(22, 62), Size = UDim2.new(1, -px(44), 0, px(28)), ZIndex = 4, Parent = card }, Comic.RED)
	local tip = Comic.small({ Name = "Tip", Text = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, px(114)), ZIndex = 4, Parent = card }, 17)
	Comic.small({ Text = "Fork of OpenFront  ·  © OpenFront and Contributors", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -px(10)), ZIndex = 3, Parent = frame }, 12)
	-- Fetched ahead, so that it is there the moment the cover comes up.
	task.spawn(function()
		pcall(function()
			game:GetService("ContentProvider"):PreloadAsync({ runner })
		end)
	end)
	-- It hops along while the cover is up.
	local home = runner.Position
	local conn = RunService.Heartbeat:Connect(function()
		if frame.Visible then
			local t = os.clock()
			runner.Position = home - UDim2.fromOffset(0, px(14) * math.abs(math.sin(t * 7)))
			runner.Rotation = 4 * math.sin(t * 7)
		end
	end)
	frame.Destroying:Connect(function()
		conn:Disconnect()
	end)
	self.frame, self.title, self.setBar, self.tip = frame, title, setBar, tip
end

-- Builds it again for the screen it is on now, saying what it said.
function Loading._fit(self: any)
	if self.builtFor == shape() then
		return
	end
	local shown, tip = self.frame.Visible, self.tip.Text
	self.frame:Destroy()
	self:_build()
	self.title.Text, self.tip.Text = self.name, tip
	self.setBar(self.fraction)
	self.frame.Visible = shown
end

function Loading.show(self: any, mapName: string)
	self:_fit()
	self.name, self.fraction = string.upper(mapName), 0
	self.title.Text = self.name
	self.setBar(0)
	self.tip.Text = TIPS[math.random(1, #TIPS)]
	self.frame.Visible = true
	self.shownAt = os.clock()
end

function Loading.setProgress(self: any, fraction: number)
	self.fraction = fraction
	self.setBar(fraction)
end

function Loading.hide(self: any)
	self.frame.Visible = false
end

function Loading.isShown(self: any): boolean
	return self.frame.Visible
end

return Loading
