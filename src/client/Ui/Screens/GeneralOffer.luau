--!strict
-- Conquest General's page (the monthly subscription, docs/design/ARSENAL_V2.md;
-- the mock-up "Conquest General", Bruno 2026-12-24): what it gives, in three
-- pictures, and its price, which opens Roblox's own prompt (Roblox bills and
-- renews it; the server's Store hears of it and the profile view says
-- `general`). A subscriber sees that it is on.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Catalog = require(Shared.Store.Catalog)
local Profile = require(Shared.Store.Profile)
local Skins = require(Shared.Store.Skins)

local Comic = require(script.Parent.Parent.Comic)
local Dossier = require(script.Parent.Parent.Dossier)
local Kit = require(script.Parent.Parent.Kit)
local LivePrices = require(script.Parent.Parent.LivePrices)
local OddsSheet = require(script.Parent.OddsSheet)
local Shops = require(script.Parent.Shops)
local UiAssets = require(script.Parent.Parent.UiAssets)

local at, px = Comic.at, Comic.px

local GeneralOffer = {}

export type Handle = { root: Frame, close: () -> () }

-- `onPrompt` runs when the price shows Roblox's prompt (the Store funnel).
-- `view`: the profile view (the crate odds; no crates for players Roblox
-- bars from paid random items: stars instead).
function GeneralOffer.open(host: Instance, subscribed: boolean, onPrompt: (() -> ())?, view: any?): Handle
	local w = Comic.window(host, "BE A GENERAL", "general", nil)
	local W, H = w.width, w.height
	local barred = view ~= nil and view.noRandom == true
	local skinId = Catalog.generalSkin(os.time())
	local skin = if skinId then Skins.get(skinId) else nil
	local PERKS = {
		if barred
			then { "star", "STARS EVERY DAY", `{Kit.commas(Profile.CRATE_STARS)} each day you play`, "tom" }
			else { "crate_closed", "A CRATE A DAY", "A skin or flag you don't own yet", "tom" },
		{ "star", "+50% STARS", "In every match", "plum" },
		{ "crown", "THE MONTH'S SKIN", if skin then `{skin.name}, yours to keep` else "Yours to keep", "leaf" },
	}
	local footH, gap = 74, 14
	local cw, ch = (W - 2 * gap) / 3, H - footH - gap
	for i, perk in PERKS do
		local ink = Comic.TONE[perk[4]].ink
		local card = Comic.card("Frame", perk[4], { Name = `Perk{i}`, Position = at((i - 1) * (cw + gap), 0), Size = at(cw, ch), Parent = w.body }, 6)
		local odds = i == 1 and view ~= nil and not barred
		local foot = if odds then 122 else 80
		local box = { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, px(14)), Size = at(cw - 30, ch - foot - 24), ZIndex = 4, Parent = card } :: { [string]: any }
		local month = if i == 3 and skinId then Catalog.get(skinId) else nil
		if month then
			Shops.picture(month, box)
		else
			Comic.pic(perk[1], box)
		end
		local name = Comic.title({ Text = perk[2], TextColor3 = ink, AutomaticSize = Enum.AutomaticSize.None, TextXAlignment = Enum.TextXAlignment.Center, Position = at(8, ch - foot), Size = at(cw - 16, 36), ZIndex = 4, Parent = card }, 29)
		Kit.new("UITextSizeConstraint", { MaxTextSize = name.TextSize, MinTextSize = 10, Parent = name })
		name.TextScaled = true
		Comic.small({ Text = perk[3], TextColor3 = ink, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.None, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, Position = at(10, ch - foot + 38), Size = at(cw - 20, 40), ZIndex = 4, Parent = card }, 15)
		if odds then
			Comic.button(OddsSheet.BUTTON, "pop", 17, 34, { Name = "SeeAllOdds", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -px(8)), Size = at(math.min(cw - 30, 180), 34), ZIndex = 5, Parent = card }, function()
				OddsSheet.open(w.window, view.owned, if Dossier.phone() then 1 else 1.3)
			end)
		end
	end
	local y = H - footH
	if subscribed then
		local b = Comic.button("YOU'RE A GENERAL! YOUR PERKS ARE ON", "leaf", 30, footH, { Name = "On", Position = at(0, y), Size = at(W, footH), Parent = w.body })
		b.root.Interactable = false
	else
		Comic.small({ Text = "Billed monthly by Roblox.\nCancel any time in Roblox's settings.", Position = at(4, y + 16), Parent = w.body }, 16)
		local pw = math.min(360, W * 0.5)
		local b = Comic.plate("tom", footH, { Name = "Subscribe", Position = at(W - pw, y), Size = at(pw, footH), Parent = w.body }, function()
			if Catalog.SUBSCRIPTION.id ~= "" then
				if onPrompt then
					onPrompt()
				end
				MarketplaceService:PromptSubscriptionPurchase(Players.LocalPlayer, Catalog.SUBSCRIPTION.id)
			end
		end)
		local row = Kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = b.body })
		Kit.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, px(8)), SortOrder = Enum.SortOrder.LayoutOrder, Parent = row })
		Kit.new("ImageLabel", { BackgroundTransparency = 1, Image = UiAssets.robux, Size = at(34, 34), LayoutOrder = 1, Parent = row })
		Comic.title({ Text = `{LivePrices.of("general")} / MONTH`, TextColor3 = Color3.new(1, 1, 1), LayoutOrder = 2, Parent = row }, 36)
	end
	return { root = w.root, close = w.close }
end

return GeneralOffer
