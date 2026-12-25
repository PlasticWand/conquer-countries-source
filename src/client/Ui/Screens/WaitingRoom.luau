--!strict
-- Ported from RoWorld 2be8efb (src/client/UI/TitleScreen.luau, the queue card), © lukechatton and contributors, AGPL-3.0. Modified for Conquest.
--
-- The waiting room on a public match's own server (Bruno, 2026-11-04; a comic
-- page since 2026-12-24, the mock-up "Public match: waiting room"): the map
-- big at the left, the countdown, who is here, and LEAVE. After the match it
-- says it is taking you back to the lobby (with BACK TO LOBBY if the teleport
-- hasn't happened after a while). The words come from Shared/WaitingRoom;
-- this only lays them out.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MapCatalog = require(Shared.MapCatalog)
local Model = require(Shared.WaitingRoom)

local Comic = require(script.Parent.Parent.Comic)
local Kit = require(script.Parent.Parent.Kit)

local at, px = Comic.at, Comic.px

local WaitingRoom = {}
WaitingRoom.__index = WaitingRoom

export type Actions = {
	leave: () -> (),
	retry: () -> (),
}

local function folderOf(mapType: string?): string?
	if mapType == nil then
		return nil
	end
	for _, e in MapCatalog.all() do
		if e.type == mapType then
			return e.folder
		end
	end
	return nil
end

-- What the layout depends on.
local function shape(): string
	local w, h = Comic.screen()
	return `{math.round(w)}x{math.round(h)}`
end

-- Lays it out for the screen it is on (again when that changes: it can be
-- built before the window has its size).
function WaitingRoom._build(self: any)
	local actions = self.actions
	local was = self.frame ~= nil and self.frame.Visible
	if self.frame then
		self.frame:Destroy()
	end
	self.builtFor = shape()
	local frame = Kit.new("Frame", { Name = "WaitingRoom", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 30, Visible = was, Parent = self.host })
	-- Swallow clicks so the menu under it never reacts.
	Kit.new("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), AutoButtonColor = false, Parent = frame })
	Comic.page(frame, 1)
	local W, H = Comic.screen()
	local bw, bh = math.min(W - 40, 900), math.min(H - 90, 380)
	local box = Kit.new("Frame", { Name = "Box", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, px(18)), Size = at(bw, bh), ZIndex = 2, Parent = frame })

	-- The map, its name along the foot.
	local leftW = bw * 0.5
	local mapCard = Comic.card("Frame", "sky", { Name = "MapCard", Size = at(leftW, bh), Parent = box }, 7)
	local ink = math.max(2, px(4))
	local mapHolder = Kit.new("Frame", { Name = "Map", BackgroundTransparency = 1, Position = UDim2.fromOffset(ink, ink), Size = UDim2.new(1, -2 * ink, 1, -px(74)), ZIndex = 4, Parent = mapCard })
	local title = Comic.title({ Name = "Title", Text = "", TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1, -px(44)), ZIndex = 5, Parent = mapCard }, 32)
	local kicker = Comic.small({ Name = "Kicker", Text = "", TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1, -px(17)), ZIndex = 5, Parent = mapCard }, 14)

	-- The countdown.
	local x, w = leftW + 18, bw - leftW - 18
	local clockCard = Comic.card("Frame", "tang", { Name = "Clock", Position = at(x, 0), Size = at(w, 124), Parent = box }, 6)
	local status = Comic.small({ Name = "Status", Text = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, px(24)), ZIndex = 4, Parent = clockCard }, 18)
	local clock = Comic.title({ Name = "Time", Text = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, px(76)), ZIndex = 4, Parent = clockCard }, 66)

	-- Who is here.
	local note = Comic.card("Frame", "paper", { Name = "Players", Position = at(x, 140), Size = at(w, bh - 140 - 78), Parent = box }, 6)
	local count = Comic.title({ Name = "Count", Text = "", Position = at(18, 12), ZIndex = 4, Parent = note }, 26)
	local names = Comic.small({ Name = "Names", Text = "", TextWrapped = true, AutomaticSize = Enum.AutomaticSize.None, TextTruncate = Enum.TextTruncate.AtEnd, TextYAlignment = Enum.TextYAlignment.Top, Position = at(18, 46), Size = UDim2.new(1, -px(36), 1, -px(56)), ZIndex = 4, Parent = note }, 16)

	-- LEAVE (before the match) or BACK TO LOBBY (a return teleport that hasn't
	-- happened).
	local plate, buttonLabel = Comic.button("LEAVE", "tom", 28, 60, { Name = "Leave", Position = at(x, bh - 62), Size = at(w, 60), Parent = box }, function()
		if self.returningAt then
			self.returningAt = os.clock() -- the retry restarts the wait
			actions.retry()
		elseif self.room ~= nil or self.frame.Visible then
			actions.leave()
		end
	end)
	local button = plate.root
	local small = Comic.small({ Name = "Note", Text = "", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -px(10)), ZIndex = 3, Parent = frame }, 13)

	self.frame, self.mapHolder, self.mapFor = frame, mapHolder, nil
	self.kicker, self.title, self.status, self.clock = kicker, title, status, clock
	self.note, self.count, self.names, self.small = note, count, names, small
	self.button, self.buttonLabel = button, buttonLabel
end

function WaitingRoom.new(host: Frame, root: any, actions: Actions)
	local self: any = setmetatable({
		host = host,
		root = root,
		actions = actions,
		room = nil :: Model.Room?,
		roomAt = os.clock(),
		returningAt = nil :: number?,
		connections = {} :: { RBXScriptConnection },
		paintAt = 0,
	}, WaitingRoom)
	self:_build()
	if root.Changed then
		table.insert(self.connections, root.Changed.Event:Connect(function()
			if shape() ~= self.builtFor then
				self:_build()
				self:_setMap(if self.room then (self.room :: any).mapType else nil)
				self:_paint()
			end
		end))
	end
	table.insert(self.connections, RunService.Heartbeat:Connect(function()
		if self.frame.Visible and os.clock() - self.paintAt >= 0.2 then
			self:_paint()
		end
	end))
	return self
end

function WaitingRoom._setMap(self: any, mapType: string?)
	local folder = folderOf(mapType)
	if folder == self.mapFor then
		return
	end
	self.mapFor = folder
	for _, c in self.mapHolder:GetChildren() do
		c:Destroy()
	end
	if folder then
		Comic.map(folder, { Size = UDim2.fromScale(1, 1), Parent = self.mapHolder })
	end
end

function WaitingRoom._paint(self: any)
	self.paintAt = os.clock()
	local v = if self.returningAt
		then Model.returning(os.clock() - self.returningAt)
		else Model.view(self.room, os.clock() - self.roomAt)
	self.kicker.Text = v.kicker
	self.title.Text = string.upper(v.title)
	self.status.Text = v.status
	self.clock.Text = v.clock or ""
	self.clock.Visible = v.clock ~= nil
	self.count.Text = v.count
	self.names.Text = v.names
	self.note.Visible = v.count ~= ""
	self.small.Text = v.note
	self.button.Visible = v.leave or v.retry
	if self.buttonLabel then
		self.buttonLabel.Text = if v.retry then "BACK TO LOBBY" else "LEAVE"
	end
end

-- The server's room (nil fields: the lobby isn't found yet).
function WaitingRoom.setRoom(self: any, room: Model.Room?)
	local old = self.room
	if room and room.mapName and old and old.seconds and room.seconds then
		-- (never back up a second for jitter: Model.smooth)
		local predicted = math.max(0, old.seconds - (os.clock() - self.roomAt))
		local smoothed = Model.smooth(predicted, room.seconds)
		if smoothed ~= room.seconds then
			room = table.clone(room :: any)
			room.seconds = smoothed
		end
	end
	self.room = if room and room.mapName then room else nil
	self.roomAt = os.clock()
	self:_setMap(if room then (room :: any).mapType else nil)
	self:_paint()
end

-- The return teleport has begun.
function WaitingRoom.setReturning(self: any)
	if self.returningAt == nil then
		self.returningAt = os.clock()
	end
	self:_paint()
end

function WaitingRoom.isReturning(self: any): boolean
	return self.returningAt ~= nil
end

function WaitingRoom.setVisible(self: any, visible: boolean)
	self.frame.Visible = visible
	if visible then
		self:_paint()
	end
end

function WaitingRoom.destroy(self: any)
	for _, c in self.connections do
		c:Disconnect()
	end
	self.frame:Destroy()
end

return WaitingRoom
