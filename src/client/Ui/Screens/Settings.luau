--!strict
-- Settings as a comic page (the mock-up "Settings", Bruno 2026-12-24): one
-- card a setting, two across, its picture, its name and its control. Changes
-- apply at once and are saved with the profile. How to Play opens from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local PlayerSettings = require(ReplicatedStorage:WaitForChild("Shared").PlayerSettings)

local Comic = require(script.Parent.Parent.Comic)
local Kit = require(script.Parent.Parent.Kit)

local at, px = Comic.at, Comic.px

local Settings = {}

-- `onChange` receives a fresh copy each time something changes;
-- `onHowToPlay`, when given, opens How to Play.
function Settings.open(host: Instance, current: PlayerSettings.Settings, onChange: (PlayerSettings.Settings) -> (), onHowToPlay: (() -> ())?): Kit.Modal
	local s = table.clone(current)
	local w = Comic.window(host, "SETTINGS", "gear", nil)
	local W, H = w.width, w.height
	local gap = 12
	local cw = (W - gap) / 2
	local ch = math.min(86, (H - 3 * gap) / 4)

	local n = 0
	local function card(title: string): GuiObject
		local c = Comic.card("Frame", "sky", { Name = title, Position = at((n % 2) * (cw + gap), (n // 2) * (ch + gap)), Size = at(cw, ch), Parent = w.body }, 5)
		n += 1
		Comic.title({ Text = title, TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, px(16), 0.5, 0), ZIndex = 4, Parent = c }, 25)
		return c
	end
	-- Buttons at a card's right, one of them on.
	local function choice(title: string, names: { string }, bw: number, on: number, pick: (number) -> ())
		local c = card(title)
		local made: { Comic.Button } = {}
		local function paint(i: number)
			for j, b in made do
				b.setTone(if j == i then "sun" else "white")
			end
		end
		for i, name in names do
			made[i] = Comic.button(name, "white", 19, 42, { Name = name, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -px(12 + (#names - i) * (bw + 7)), 0.5, 0), Size = at(bw, 42), ZIndex = 5, Parent = c }, function()
				paint(i)
				pick(i)
				onChange(table.clone(s))
			end)
		end
		paint(on)
	end
	local function toggle(title: string, key: string)
		choice(title, { "ON", "OFF" }, 74, if (s :: any)[key] == true then 1 else 2, function(i: number)
			(s :: any)[key] = i == 1
		end)
	end

	-- Music: a volume bar (0 mutes). It follows a press or drag anywhere on it.
	do
		local c = card("MUSIC")
		local track = Kit.new("TextButton", { Name = "Track", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -px(74), 0.5, 0), Size = UDim2.new(1, -px(190), 0, px(44)), ZIndex = 5, Parent = c })
		local _, set = Comic.bar({ AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(1, 0, 0, px(22)), ZIndex = 1, Parent = track }, Comic.RED)
		local knob = Kit.new("Frame", { Name = "Knob", BackgroundColor3 = Comic.YELLOW, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5), Size = at(26, 34), ZIndex = 3, Parent = track })
		Kit.new("UIStroke", { Color = Comic.INK, Thickness = math.max(2, px(3)), LineJoinMode = Enum.LineJoinMode.Miter, Parent = knob })
		local level = Comic.title({ Name = "Level", Text = "", TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -px(12), 0.5, 0), ZIndex = 5, Parent = c }, 21)
		local function paint()
			local v = if s.music then s.musicVolume else 0
			set(v)
			knob.Position = UDim2.fromScale(v, 0.5)
			level.Text = if v > 0 then `{math.round(v * 100)}%` else "OFF"
		end
		local function setFrom(x: number)
			local v = math.round(math.clamp((x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1) * 20) / 20
			if v == (if s.music then s.musicVolume else 0) then
				return
			end
			s.music = v > 0
			if v > 0 then
				s.musicVolume = v
			end
			paint()
			onChange(table.clone(s))
		end
		local dragging = false
		local held: { RBXScriptConnection } = {}
		local function isPress(input: InputObject): boolean
			return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
		end
		track.InputBegan:Connect(function(input)
			if isPress(input) then
				dragging = true
				setFrom(input.Position.X)
			end
		end)
		table.insert(held, UserInputService.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				setFrom(input.Position.X)
			end
		end))
		table.insert(held, UserInputService.InputEnded:Connect(function(input)
			if isPress(input) then
				dragging = false
			end
		end))
		w.root.Destroying:Connect(function()
			for _, conn in held do
				conn:Disconnect()
			end
		end)
		paint()
	end

	toggle("SOUNDS", "sounds")
	-- The pops while your land grows.
	local pops = {}
	for i, value in PlayerSettings.EXPAND_SOUNDS do
		pops[i] = if value == "pop" then "POP" elseif value == "suction" then "TAP" else "OFF"
	end
	choice("LAND POPS", pops, 68, table.find(PlayerSettings.EXPAND_SOUNDS, s.expandSound) or 1, function(i: number)
		s.expandSound = PlayerSettings.EXPAND_SOUNDS[i]
	end)
	toggle("EMOJIS", "emojis")
	toggle("COUNTRY NAMES", "territoryLabels")
	toggle("TAP TWICE TO ATTACK", "selectBeforeAttack")
	local sizes = {}
	for i, value in PlayerSettings.UI_SCALES do
		sizes[i] = `{math.floor(value * 100 + 0.5)}`
	end
	choice("SIZE %", sizes, 54, table.find(PlayerSettings.UI_SCALES, s.uiScale) or 1, function(i: number)
		s.uiScale = PlayerSettings.UI_SCALES[i]
	end)
	local c = card("HOW TO PLAY")
	Comic.button("SHOW ME", "tom", 21, 44, { Name = "Open", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -px(12), 0.5, 0), Size = at(150, 44), ZIndex = 5, Parent = c }, function()
		if onHowToPlay then
			-- Opening it closes this window (MenuController.openModal).
			onHowToPlay()
		else
			w.close()
		end
	end)
	return (w :: any) :: Kit.Modal
end

return Settings
