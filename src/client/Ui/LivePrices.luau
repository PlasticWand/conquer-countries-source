--!strict
-- What this player pays for each Robux item, asked from Roblox on the client:
-- Managed Pricing (on for every item) gives regional prices, and Roblox Plus
-- a discount, so Catalog's prices are only what to show until Roblox answers.
-- Every Robux price on screen comes from here.

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage.Shared.Store.Catalog)
local Products = require(ReplicatedStorage.Shared.Store.Products) :: { [string]: number }

local LivePrices = {}

local live: { [string]: number } = {}
local changed = Instance.new("BindableEvent")
-- Fires once after a round of answers that changed any price.
LivePrices.Changed = changed.Event

-- The subscription's key here (Catalog.SUBSCRIPTION has none of its own).
LivePrices.GENERAL = "general"

local RETRIES, RETRY_S = 3, 4
local started = false

local function ask(key: string): number?
	if key == LivePrices.GENERAL then
		local ok, info = pcall(function(): any
			return (MarketplaceService :: any):GetSubscriptionProductInfoAsync(Catalog.SUBSCRIPTION.id)
		end)
		local price = if ok and type(info) == "table" then tonumber(info.PriceInRobux) else nil
		return if price and price > 0 then price else nil
	end
	local product = Catalog.product(key)
	local id = Products[key]
	if product == nil or id == nil then
		return nil
	end
	local ok, info = pcall(function(): any
		return (MarketplaceService :: any):GetProductInfoAsync(id, if product.kind == "pass" then Enum.InfoType.GamePass else Enum.InfoType.Product)
	end)
	return if ok and type(info) == "table" then tonumber(info.PriceInRobux) else nil
end

-- Asks for every price not known yet, together (Roblox batches them).
function LivePrices.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		for try = 1, RETRIES do
			local waiting, news = 0, false
			local keys = {}
			for _, product in Catalog.PRODUCTS do
				table.insert(keys, product.key)
			end
			if Catalog.SUBSCRIPTION.id ~= "" then
				table.insert(keys, LivePrices.GENERAL)
			end
			for _, key in keys do
				if live[key] == nil then
					waiting += 1
					task.spawn(function()
						local price = ask(key)
						if price then
							news = news or price ~= LivePrices.of(key)
							live[key] = price
						end
						waiting -= 1
					end)
				end
			end
			while waiting > 0 do
				task.wait(0.1)
			end
			if news then
				changed:Fire()
			end
			local missing = false
			for _, key in keys do
				missing = missing or live[key] == nil
			end
			if not missing then
				return
			end
			task.wait(RETRY_S * try)
		end
	end)
end

-- The price to show for product `key` ("general": the subscription).
function LivePrices.of(key: string): number
	local known = live[key]
	if known then
		return known
	end
	if key == LivePrices.GENERAL then
		return Catalog.SUBSCRIPTION.robux
	end
	local product = Catalog.product(key)
	return if product then product.price else 0
end

-- Whether Roblox has answered for `key`.
function LivePrices.known(key: string): boolean
	return live[key] ~= nil
end

-- The starter pack's items bought one by one (its struck-through price).
function LivePrices.starterRegular(): number
	local sum = 0
	for _, id in Catalog.STARTER.items do
		local w = Catalog.weapon(id)
		local key = if w then w.product or w.pass else nil
		if key == nil then
			return Catalog.STARTER.regular
		end
		sum += LivePrices.of(key)
	end
	return sum
end

return LivePrices
