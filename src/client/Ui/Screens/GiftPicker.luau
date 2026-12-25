--!strict
-- Who a gift is for (Bruno, 2026-11-23: gift 3 crates, 5 crates or the
-- Campaign Pass to a friend). A card over the window `parent` lists the
-- players the server allows (Store.giftTargets: your party, and Roblox
-- friends on this server); a pick tells the server, then opens the gift's
-- Robux prompt. Nothing is granted here.

local Comic = require(script.Parent.Parent.Comic)
local Kit = require(script.Parent.Parent.Kit)

local at, px = Comic.at, Comic.px

local GiftPicker = {}

local WHAT: { [string]: string } = { giftCrate3 = "3 CRATES", giftCrate5 = "5 CRATES", giftPass = "THE PASS" }

-- `request` and `prompt` are the shop ctx's.
function GiftPicker.open(parent: GuiObject, product: string, request: (req: { [string]: any }) -> { [string]: any }?, prompt: (key: string) -> (), _scale: number?)
	local cw, ch = 460, 360
	local card, close = Comic.sheet(parent, "GiftPicker", `GIFT {WHAT[product] or ""}`, "gift", cw, ch)
	local line = Comic.small({ Name = "Line", Text = "Who is it for?", TextWrapped = true, AutomaticSize = Enum.AutomaticSize.None, TextYAlignment = Enum.TextYAlignment.Top, Position = at(20, 68), Size = at(cw - 40, 48), ZIndex = 4, Parent = card }, 17)
	local list = Kit.scroll({ Name = "List", Position = at(14, 100), Size = at(cw - 24, ch - 114), ScrollBarThickness = px(7), ScrollBarImageColor3 = Comic.INK, ZIndex = 4, Parent = card })
	Kit.new("UIPadding", { PaddingLeft = UDim.new(0, px(6)), PaddingTop = UDim.new(0, px(4)), PaddingBottom = UDim.new(0, px(12)), Parent = list })
	Kit.new("UIListLayout", { Padding = UDim.new(0, px(10)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
	task.spawn(function()
		local r = request({ op = "giftTargets" })
		if card.Parent == nil then
			return
		end
		local targets = if r and type(r.targets) == "table" then r.targets else {}
		if #targets == 0 then
			line.Text = "No friends here yet. Invite one with WITH FRIENDS on the menu."
			Comic.pic("friends", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -px(16)), Size = at(200, 200), ZIndex = 4, Parent = card })
			return
		end
		for i, t in targets do
			local row = Comic.card("Frame", "sky", { Name = tostring(t.userId), Size = at(cw - 50, 52), LayoutOrder = i, Parent = list }, 3)
			local ok, thumb = pcall(function()
				return game:GetService("Players"):GetUserThumbnailAsync(t.userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
			end)
			Kit.new("ImageLabel", { BackgroundTransparency = 1, Image = if ok then thumb else "", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, px(10), 0.5, 0), Size = at(38, 38), ZIndex = 4, Parent = row })
			Comic.title({ Text = t.name, TextColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, px(58), 0.5, 0), ZIndex = 4, Parent = row }, 23)
			Comic.button("GIVE", "pop", 20, 38, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -px(9), 0.5, 0), Size = at(96, 38), ZIndex = 5, Parent = row }, function()
				local picked = request({ op = "giftPick", product = product, to = t.userId })
				if picked and picked.ok then
					close()
					prompt(product)
				else
					line.Text = "That friend can't get gifts right now."
				end
			end)
		end
	end)
	return close
end

return GiftPicker
