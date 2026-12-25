--!strict
-- Credits and licences as a comic page (docs/LICENSING_PLAN.md). Opened from
-- the main menu's credits line. The words are Shared/CreditsText; this lays
-- them out on cards, with the source address in a box players can select and
-- copy (AGPL-3.0 section 13: offer the source prominently).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CreditsText = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CreditsText"))

local Comic = require(script.Parent.Parent.Comic)
local Kit = require(script.Parent.Parent.Kit)

local px = Comic.px

local Credits = {}

function Credits.open(host: Instance): Kit.Modal
	local w = Comic.window(host, "CREDITS", "book", nil)
	local page = Kit.scroll({ Name = "Page", Position = Comic.at(-6, -4), Size = Comic.at(w.width + 18, w.height + 14), ScrollBarThickness = px(7), ScrollBarImageColor3 = Comic.INK, Parent = w.body })
	Kit.new("UIPadding", { PaddingLeft = UDim.new(0, px(6)), PaddingTop = UDim.new(0, px(4)), PaddingBottom = UDim.new(0, px(14)), Parent = page })
	Kit.new("UIListLayout", { Padding = UDim.new(0, px(14)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = page })
	for i, section in CreditsText.sections(game.PlaceVersion) do
		-- (a card as tall as its words)
		local card = Kit.new("Frame", { Name = section.title, BackgroundColor3 = Comic.PAPER, BorderSizePixel = 0, Size = Comic.at(w.width - 6, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = i, Parent = page })
		Kit.new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = Comic.INK, Thickness = px(4), LineJoinMode = Enum.LineJoinMode.Miter, Parent = card })
		Kit.new("UIShadow", { Color = Comic.INK, Transparency = 0, Offset = Comic.at(6, 6), Parent = card })
		local pad = UDim.new(0, px(14))
		Kit.new("UIPadding", { PaddingLeft = pad, PaddingRight = pad, PaddingTop = pad, PaddingBottom = pad, Parent = card })
		Kit.new("UIListLayout", { Padding = UDim.new(0, px(6)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = card })
		Comic.title({ Name = "Title", Text = section.title, TextColor3 = Comic.RED, LayoutOrder = 1, Parent = card }, 26)
		for j, line in section.lines do
			Comic.small({ Name = "Line", Text = line, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.fromScale(1, 0), LayoutOrder = 2 * j, Parent = card }, 15)
			-- The source address right after "free to download at:".
			if j == 2 and section.copy then
				local box = Kit.new("TextBox", { Name = "Source", Text = section.copy, TextEditable = false, ClearTextOnFocus = false, FontFace = Comic.font.small, TextSize = px(24), TextColor3 = Comic.INK, TextXAlignment = Enum.TextXAlignment.Left, BackgroundColor3 = Comic.YELLOW, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, px(36)), LayoutOrder = 2 * j + 1, Parent = card }) :: TextBox
				Kit.new("UIPadding", { PaddingLeft = UDim.new(0, px(10)), Parent = box })
				Kit.new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = Comic.INK, Thickness = px(3), Parent = box })
				-- Clicking selects the whole address, ready to copy.
				box.Focused:Connect(function()
					box.CursorPosition = #box.Text + 1
					box.SelectionStart = 1
				end)
			end
		end
	end
	return (w :: any) :: Kit.Modal
end

return Credits
