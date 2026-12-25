--!strict
-- Your party as a comic page (the mock-up "Party", Bruno 2026-12-24): four
-- places, filled by who is in it; a big button to Roblox's own invite
-- prompt; and under them who invited you and who else is on this server.

local Players = game:GetService("Players")
local SocialService = game:GetService("SocialService")

local Comic = require(script.Parent.Parent.Comic)
local Kit = require(script.Parent.Parent.Kit)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Catalog = require(Shared.Store.Catalog)

local at, px = Comic.at, Comic.px
local CENTRE = Vector2.new(0.5, 0.5)

local Party = {}

export type View = { members: { { userId: number, name: string } }, invites: { { userId: number, name: string } } }

-- `send` fires the Party remote ({ op, userId }).
function Party.open(host: Instance, view: View?, send: (request: { [string]: any }) -> ()): Kit.Modal
	local me = Players.LocalPlayer
	local w = Comic.window(host, "YOUR PARTY", "friends", nil)
	local W, H = w.width, w.height

	-- Roblox's own invite prompt.
	local function inviteFriends()
		task.spawn(function()
			local ok, can = pcall(function()
				return SocialService:CanSendGameInviteAsync(me)
			end)
			if ok and can then
				pcall(function()
					-- (the launch data names the inviter for the reward, beside
					-- Roblox's own ReferredByPlayerId)
					local options = Instance.new("ExperienceInviteOptions")
					options.PromptMessage = `Invite friends: +{Kit.commas(Catalog.REFERRAL.stars)} stars for each new friend who plays!`
					options.LaunchData = `ref:{me.UserId}`
					SocialService:PromptGameInvite(me, options)
				end)
			end
		end)
	end

	local members: { { userId: number, name: string } } = if view then view.members else {}
	local inParty: { [number]: boolean } = {}
	for _, m in members do
		inParty[m.userId] = true
	end

	-- The four places.
	local gap, bigH = 12, math.min(190, H * 0.46)
	local cw = (W - 3 * gap) / 4
	for i = 1, 4 do
		local m = if i == 1 and #members == 0 then { userId = me.UserId, name = me.DisplayName } else members[i]
		local tone = if m then ({ "tang", "sky", "leaf", "plum" })[i] else "white"
		local free = m == nil
		local card = Comic.card(if free then "TextButton" else "Frame", tone, { Name = "Place" .. i, Position = at((i - 1) * (cw + gap), 0), Size = at(cw, bigH), Parent = w.body }, 5)
		Comic.pic(if i == 1 then "general" elseif m then "helmet" else "friends", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, px(8)), Size = at(bigH - 74, bigH - 74), ImageTransparency = if free then 0.55 else 0, ZIndex = 4, Parent = card })
		local label = Comic.title({ Text = if m then (if m.userId == me.UserId then "YOU" else m.name) else "FREE SPOT", TextColor3 = Comic.TONE[tone].ink, AutomaticSize = Enum.AutomaticSize.None, TextTruncate = Enum.TextTruncate.AtEnd, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = CENTRE, Position = UDim2.new(0.5, 0, 1, -px(if free then 55 else 48)), Size = UDim2.new(1, -px(14), 0, px(28)), ZIndex = 4, Parent = card }, 22)
		local _ = label
		if free then
			Comic.button("INVITE", "sky", 17, 30, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -px(8)), Size = UDim2.new(1, -px(28), 0, px(30)), ZIndex = 5, Parent = card }, inviteFriends)
			card.Activated:Connect(inviteFriends)
		else
			Comic.small({ Text = if i == 1 then "Leader" else "Ready", TextColor3 = Comic.TONE[tone].ink, AnchorPoint = CENTRE, Position = UDim2.new(0.5, 0, 1, -px(20)), ZIndex = 4, Parent = card }, 14)
		end
	end

	-- Roblox's own invite prompt, and what it pays.
	local y = bigH + 14
	local inviteW = if #members > 1 then W - 200 else W
	local b = Comic.plate("tom", 62, { Name = "InviteFriends", Position = at(0, y), Size = at(inviteW, 62), Parent = w.body }, inviteFriends)
	Comic.title({ Text = "INVITE FRIENDS", TextColor3 = Color3.new(1, 1, 1), AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.36), Parent = b.body }, 30)
	Comic.small({ Text = `+{Kit.commas(Catalog.REFERRAL.stars)} stars for each new friend who plays`, TextColor3 = Color3.new(1, 1, 1), AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.77), Parent = b.body }, 14)
	if #members > 1 then
		Comic.button("LEAVE", "sky", 26, 62, { Name = "Leave", Position = at(W - 188, y), Size = at(188, 62), Parent = w.body }, function()
			send({ op = "leave" })
			w.close()
		end)
	end

	-- Who invited you, then who is here.
	y += 76
	local list = Kit.scroll({ Name = "List", Position = at(-6, y), Size = at(W + 18, H - y + 8), ScrollBarThickness = px(7), ScrollBarImageColor3 = Comic.INK, Parent = w.body })
	Kit.new("UIPadding", { PaddingLeft = UDim.new(0, px(6)), PaddingTop = UDim.new(0, px(4)), PaddingBottom = UDim.new(0, px(10)), Parent = list })
	Kit.new("UIGridLayout", { CellSize = at((W - 14) / 2, 50), CellPadding = at(12, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
	local n = 0
	local function row(name: string, note: string?, action: string, tone: string, done: string, press: () -> ())
		n += 1
		local card = Comic.card("Frame", "paper", { Name = name, LayoutOrder = n, Parent = list }, 3)
		Comic.pic("helmet", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, px(10), 0.5, 0), Size = at(36, 36), ZIndex = 4, Parent = card })
		Comic.title({ Text = name, AutomaticSize = Enum.AutomaticSize.None, TextTruncate = Enum.TextTruncate.AtEnd, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, px(54), 0.5, if note then -px(8) else 0), Size = UDim2.new(1, -px(170), 0, px(26)), ZIndex = 4, Parent = card }, 20)
		if note then
			Comic.small({ Text = note, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, px(54), 0.5, px(12)), ZIndex = 4, Parent = card }, 12)
		end
		local button: Comic.Button, label: TextLabel
		button, label = Comic.button(action, tone, 18, 36, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -px(10), 0.5, 0), Size = at(100, 36), ZIndex = 5, Parent = card }, function()
			if label.Text ~= action then
				return
			end
			press()
			label.Text = done
			button.setTone("off")
		end)
	end
	if view then
		for _, inv in view.invites do
			row(inv.name, "wants you in their party", "JOIN", "leaf", "JOINED", function()
				send({ op = "accept", userId = inv.userId })
			end)
		end
	end
	for _, p in Players:GetPlayers() do
		if p ~= me and not inParty[p.UserId] then
			row(p.DisplayName, nil, "INVITE", "sky", "SENT", function()
				send({ op = "invite", userId = p.UserId })
			end)
		end
	end
	return (w :: any) :: Kit.Modal
end

return Party
