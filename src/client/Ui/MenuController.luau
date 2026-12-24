--!strict
-- Wires the main menu and its dialogs to the server (docs/design/
-- rofront-ui-pass.md): the Menu remote (public rows, your queue, your
-- party), Start (solo, queue, watch), Party (invite, accept, leave) and the
-- player's settings. The screens only draw; this owns their lifetimes.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Store.Catalog)
local FlagShop = require(Shared.Store.FlagShop)
local PlayerSettings = require(Shared.PlayerSettings)
local Products = require(Shared.Store.Products) :: { [string]: number }
local Tutorial = require(Shared.Tutorial)
local WaitingRoomModel = require(Shared.WaitingRoom)

local CrateOpening = require(script.Parent.Crate.CrateOpening)
local Dossier = require(script.Parent.Dossier)
local Kit = require(script.Parent.Kit)
local LivePrices = require(script.Parent.LivePrices)
local Theme = require(script.Parent.Theme)
local Credits = require(script.Parent.Screens.Credits)
local HowToPlay = require(script.Parent.Screens.HowToPlay)
local MainMenu = require(script.Parent.Screens.MainMenu)
local MapPicker = require(script.Parent.Screens.MapPicker)
local Party = require(script.Parent.Screens.Party)
local Settings = require(script.Parent.Screens.Settings)
local Shops = require(script.Parent.Screens.Shops)
local Shop = require(script.Parent.Screens.Shop)
local CampaignPass = require(script.Parent.Screens.CampaignPass)
local StarterOffer = require(script.Parent.Screens.StarterOffer)
local GiftOffer = require(script.Parent.Screens.GiftOffer)
local GeneralOffer = require(script.Parent.Screens.GeneralOffer)
local WaitingRoom = require(script.Parent.Screens.WaitingRoom)
local Loading = require(script.Parent.Screens.Loading)

local C = Theme.color

local MenuController = {}

-- Robux products that are crates (Store/Catalog): they play the crate opening.
-- (general: Conquest General's crate of the day.)
local CRATE_PRODUCTS: { [string]: boolean } = { crate1 = true, crate3 = true, crate5 = true, crateFirst = true, general = true, gift = true, giftCrate3 = true, giftCrate5 = true, giftPass = true }
MenuController.__index = MenuController

export type Hooks = {
	-- The match's EngineConfig while one is open (How to Play's numbers).
	config: () -> any?,
	-- Settings changed (applied at once; saved with the profile).
	settingsChanged: ((PlayerSettings.Settings) -> ())?,
}

function MenuController.new(root: any, remotes: Instance, hooks: Hooks)
	local Start = remotes:WaitForChild("Start") :: RemoteEvent
	local Menu = remotes:WaitForChild("Menu") :: RemoteEvent
	local PartyRemote = remotes:WaitForChild("Party") :: RemoteEvent
	local ProfileRemote = remotes:WaitForChild("Profile") :: RemoteEvent
	local Granted = remotes:WaitForChild("Granted") :: RemoteEvent
	local Shop = remotes:WaitForChild("Shop") :: RemoteFunction
	local self = setmetatable({
		root = root,
		hooks = hooks,
		settings = PlayerSettings.defaults(),
		party = nil :: Party.View?,
		modal = nil :: Kit.Modal?,
		view = nil :: any, -- Store/Profile.View
		starterOffer = nil :: any, -- the starter pack's window while open
		giftOffer = nil :: any, -- the launch gift's window while open
		giftShown = false, -- the launch gift opened by itself this session
		giftPending = false, -- its opening is waiting out the short delay
		giftClaiming = false, -- its claim is with the server
		giftDone = false, -- claimed this session (its window says so, then closes)
		shop = nil :: string?, -- the shop screen open now
		shopTab = nil :: string?,
		shopRemote = Shop,
		-- Set by the client: the stars a match just paid.
		starsGained = nil :: ((number) -> ())?,
		-- Campaign Pass XP a match paid, and the pass view (result card).
		passGained = nil :: ((number, any) -> ())?,
		-- A menu sound by sound board key; OpenFrontClient sets it.
		sound = nil :: ((string) -> ())?,
		-- the waiting room (Screens/WaitingRoom), on a match server only
		room = nil :: any,
		makeRoom = nil :: any,
		soloCover = nil :: any, -- on a solo match's own server, until it starts
		visible = true,
		connections = {} :: { RBXScriptConnection },
	}, MenuController)

	local function openModal(make: () -> Kit.Modal)
		if self.modal then
			self.modal.close()
		end
		self.modal = make()
	end
	self.openModal = openModal

	local menu = MainMenu.new(root.menu, root, {
		startPrivate = function(mapFolder: string, kind: string)
			Start:FireServer({ mode = "private", map = mapFolder, kind = kind })
		end,
		startSolo = function(mapFolder: string, difficulty: string)
			Start:FireServer({ mode = "solo", map = mapFolder, difficulty = difficulty })
		end,
		joinQueue = function(id: string)
			Start:FireServer({ mode = "queue", id = id })
		end,
		leaveQueue = function()
			Start:FireServer({ mode = "unqueue" })
		end,
		watchQueue = function(id: string)
			Start:FireServer({ mode = "watch", id = id })
		end,
		pickMap = function(current: string, done: (string) -> ())
			openModal(function()
				return MapPicker.open(root.modal, current, function(folder: string)
					if self.sound then
						self.sound("menu.mapPick")
					end
					done(folder)
				end, function()
					-- How to Play over the picker; closing it returns there.
					local help = HowToPlay.open(root.modal, self.hooks.config())
					help.root.ZIndex = 60
				end)
			end)
		end,
		openHowToPlay = function()
			self:openHowToPlay()
		end,
		openCredits = function()
			self.openModal(function()
				return Credits.open(self.root.modal)
			end)
		end,
		openSettings = function()
			self:openSettings()
		end,
		toggleMusic = function()
			local s = table.clone(self.settings)
			s.music = not s.music
			self:_applySettings(s)
		end,
		-- The Shop (2026-11-23) opens on a shelf: the menu's SHOP folder on
		-- Featured; the Flag Shop folder on Flags.
		openShop = function(tab: string?)
			self:openShop(tab)
		end,
		openArsenal = function()
			self:openShop("weapons")
		end,
		openLocker = function()
			self:_shop("locker")
			self:_funnel({ op = "shopOpened", where = "locker" })
		end,
		openFlagShop = function()
			self:openShop("flags")
		end,
		-- The Campaign Pass window (2026-11-23).
		openPass = function()
			self:_shop("pass")
			self:_funnel({ op = "shopOpened", where = "pass" })
		end,
		openStarter = function()
			self:openStarter()
		end,
		openGift = function()
			self:openGift()
		end,
		openGeneral = function()
			self:openGeneral()
		end,
		openParty = function()
			openModal(function()
				return Party.open(root.modal, self.party, function(request)
					PartyRemote:FireServer(request)
				end)
			end)
		end,
	})
	self.menu = menu
	-- A public match's own server shows the waiting room instead of the menu
	-- (Bruno, 2026-11-04), from the first frame. The server says which kind
	-- it is (WaitingRoom.ROLE_ATTRIBUTE): a client can't read
	-- game.PrivateServerId, so asking Roblox here never built the room.
	self.makeRoom = function()
		if self.room == nil then
			self.room = WaitingRoom.new(root.menu, root, {
				leave = function()
					Start:FireServer({ mode = "unqueue" })
				end,
				retry = function()
					Start:FireServer({ mode = "unqueue" })
				end,
			})
			self.room:setVisible(self.visible)
		end
	end
	local soloAsked = false
	local function roleChanged()
		local role = ReplicatedStorage:GetAttribute(WaitingRoomModel.ROLE_ATTRIBUTE)
		if role == WaitingRoomModel.ROLE_MATCH then
			self.makeRoom()
		elseif role == WaitingRoomModel.ROLE_SOLO and not soloAsked then
			-- A solo match's own server (audit F3): a cover until the match's
			-- snapshot arrives (setVisible(false) takes it down), and the
			-- server is told this client is ready, which starts the match.
			soloAsked = true
			self.soloCover = Loading.new(root.modal)
			self.soloCover:show("Deploying")
			Start:FireServer({ mode = "ready" })
		end
	end
	roleChanged()
	table.insert(self.connections, ReplicatedStorage:GetAttributeChangedSignal(WaitingRoomModel.ROLE_ATTRIBUTE):Connect(roleChanged))

	table.insert(self.connections, Menu.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		-- (a room the server sends is shown even if the attribute was missed)
		if type(payload.room) == "table" then
			self.makeRoom()
		end
		if self.room and not self.room:isReturning() then
			self.room:setRoom(if type(payload.room) == "table" then payload.room else nil)
		end
		menu:setLobbies(payload.lobbies or {}, payload.queued, payload.queueState)
		self.party = payload.party
		if payload.party and #payload.party.members > 1 then
			local names = {}
			for _, m in payload.party.members do
				table.insert(names, m.name)
			end
			menu.partyText.Text = `Squad: {table.concat(names, ", ")}`
		else
			menu.partyText.Text = ""
		end
	end))
	-- A private server's owner: PLAY sets up a match for everyone here.
	local function privateCheck()
		local owner = ReplicatedStorage:GetAttribute("PrivateOwner")
		menu:setPrivateMode(type(owner) == "number" and owner == Players.LocalPlayer.UserId)
	end
	privateCheck()
	table.insert(self.connections, ReplicatedStorage:GetAttributeChangedSignal("PrivateOwner"):Connect(privateCheck))
	local function onView(view: any)
		if type(view) ~= "table" then
			return
		end
		local first = self.view == nil
		local before = if self.view then self.view.stars else nil
		local xpBefore = if self.view and self.view.pass then self.view.pass.xp else nil
		self.view = view
		-- A profile that couldn't load plays unsaved (Store.luau): say so once
		-- (audit F13; the old menu's "PROGRESS NOT SAVED" line went with it).
		if first and view.saved == false then
			self:notice("Your progress couldn't load. You can play, but nothing is saved this session. Rejoin to try again.")
		end
		-- Stars a match just paid (the result card shows them).
		if before and view.stars > before and self.starsGained then
			self.starsGained(view.stars - before)
		end
		-- Campaign Pass XP a match paid (the result card shows it).
		if xpBefore and view.pass and view.pass.xp > xpBefore and self.passGained then
			self.passGained(view.pass.xp - xpBefore, view.pass)
		end
		menu:setProfile(view)
		if first then
			self:setSettings(view.settings)
			-- A new player's first match starts by itself, as the tutorial
			-- (RoWorld: 14% of new players never started one). Only on a hub:
			-- a solo or match server already has its match.
			local role = ReplicatedStorage:GetAttribute(WaitingRoomModel.ROLE_ATTRIBUTE)
			if Tutorial.isNew(view) and (role == nil or role == WaitingRoomModel.ROLE_HUB) then
				task.delay(0.9, function()
					if self.visible and self.modal == nil and self.soloCover == nil then
						self.soloCover = Loading.new(root.modal)
						self.soloCover:show("Basic training")
						Start:FireServer({ mode = "solo", tutorial = true })
					end
				end)
			end
			-- The starter pack never opens by itself (Bruno, 2026-11-12: it
			-- annoyed players). Its red menu tag says NEW until the player
			-- opens it, and that first opening starts its 48-hour clock.
		end
		if self.starterOffer and view.starter == nil then
			self.starterOffer.close() -- bought (or over)
		end
		self:_tryGift()
		if self.giftOffer and view.gift == nil and not self.giftClaiming and not self.giftDone then
			self.giftOffer.close() -- the event ended
		end
		-- A shop on screen redraws with what changed.
		if self.shop and self.modal then
			self:_shop(self.shop)
		end
	end
	table.insert(self.connections, ProfileRemote.OnClientEvent:Connect(onView))
	-- This player's own prices (Managed Pricing): a shop on screen redraws
	-- when they arrive.
	LivePrices.start()
	table.insert(self.connections, LivePrices.Changed:Connect(function()
		if self.shop and self.modal and self.view then
			self:_shop(self.shop)
		end
	end))
	-- The first push may come before this listener: ask for it, until the
	-- profile has loaded.
	task.spawn(function()
		for _ = 1, 20 do
			if self.view then
				return
			end
			local ok, result = pcall(function()
				return Shop:InvokeServer({ op = "view" })
			end)
			if ok and type(result) == "table" and result.view then
				onView(result.view)
				return
			end
			task.wait(1)
		end
	end)
	table.insert(self.connections, Granted.OnClientEvent:Connect(function(grant: any)
		-- Invite rewards (Catalog.REFERRAL): friends they invited played.
		if type(grant) == "table" and grant.product == "referral" and type(grant.stars) == "number" then
			self:notice(`+{grant.stars} stars: friends you invited played their first match!`, "menu.stars")
			return
		end
		-- Gifts (2026-11-23): one sent, or one arriving from a friend.
		if type(grant) == "table" and grant.sent then
			self:notice("Gift sent! Your friend gets it next time they play.", "menu.purchase")
			return
		end
		if type(grant) == "table" and grant.product == "gift" then
			local from = if type(grant.from) == "string" then grant.from else "A friend"
			self:notice(if grant.gift == "giftPass" and #(grant.items or {}) == 0 then `{from} gave you the Campaign Pass!` else `{from} sent you a gift!`, "menu.purchase")
		end
		-- Stars alone: a star pack, an ad, or a crate paid out in stars.
		if type(grant) == "table" and (tonumber(grant.stars) or 0) > 0 and #(grant.items or {}) == 0 and grant.product ~= "gift" then
			self:notice(`+{Kit.commas(grant.stars)} stars!`, "menu.stars")
		end
		if type(grant) == "table" and type(grant.items) == "table" and grant.items[1] then
			if self.sound then
				self.sound("menu.purchase")
			end
			task.defer(function()
				if CRATE_PRODUCTS[grant.product] then
					self:_openCrate(grant.items)
				else
					self:_reveal(grant.items[1])
				end
			end)
		end
	end))
	local offers = FlagShop.offers(os.time())
	local cardFlag = if offers.event then offers.event.flags[1] else offers.daily[1]
	-- During an event the folder counts to the event's end (Bruno, 2026-11-11).
	menu:setFlagShop(if offers.event then offers.event.endsAt else offers.nextDailyAt, if offers.event then `{offers.event.name} flags` else nil)
	menu:setFlagCard(cardFlag)
	table.insert(self.connections, PartyRemote.OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" and payload.op == "invited" then
			self:_inviteNotice(payload.name, payload.userId, function()
				PartyRemote:FireServer({ op = "accept", userId = payload.userId })
			end)
		end
	end))
	return self
end

function MenuController.openHowToPlay(self: any)
	self.openModal(function()
		return HowToPlay.open(self.root.modal, self.hooks.config())
	end)
end

function MenuController.openSettings(self: any)
	self.openModal(function()
		return Settings.open(self.root.modal, self.settings, function(s)
			self:_applySettings(s)
		end, function()
			self:openHowToPlay()
		end)
	end)
end

function MenuController._applySettings(self: any, s: PlayerSettings.Settings)
	self.settings = PlayerSettings.sanitize(s)
	self.root:setUserScale(self.settings.uiScale)
	Dossier.soundsOn = self.settings.sounds
	self.menu:setMusicOn(self.settings.music)
	if self.hooks.settingsChanged then
		self.hooks.settingsChanged(self.settings)
	end
	-- Saved with the profile, a moment after the last change.
	self.settingsAt = os.clock()
	local at = self.settingsAt
	task.delay(1, function()
		if self.settingsAt == at then
			pcall(function()
				self.shopRemote:InvokeServer({ op = "settings", settings = self.settings })
			end)
		end
	end)
end

-- Settings loaded from the profile.
function MenuController.setSettings(self: any, raw: any)
	self.settings = PlayerSettings.sanitize(raw)
	self.root:setUserScale(self.settings.uiScale)
	Dossier.soundsOn = self.settings.sounds
	self.menu:setMusicOn(self.settings.music)
	if self.hooks.settingsChanged then
		self.hooks.settingsChanged(self.settings)
	end
end

-- Conquest General's window: perks, price and SUBSCRIBE (or "your perks
-- are on" for a General).
function MenuController.openGeneral(self: any)
	local view = self.view
	self:_funnel({ op = "shopOpened", where = "general" })
	self.openModal(function()
		return GeneralOffer.open(self.root.modal, view ~= nil and view.general == true, function()
			self:_funnel({ op = "shopPrompted", product = "general" })
		end, view) :: any
	end)
end

-- The starter pack's offer window. Its first showing starts the clock.
function MenuController.openStarter(self: any)
	local view = self.view
	if view == nil or view.starter == nil then
		return
	end
	if view.starter == "ready" then
		pcall(function()
			self.shopRemote:InvokeServer({ op = "starterSeen" })
		end)
	end
	self:_funnel({ op = "shopOpened", where = "starter" })
	self.openModal(function()
		local offer = StarterOffer.open(self.root.modal, if view.starter == "active" then view.starterLeft else nil, function()
			local id = Products[Catalog.STARTER.product]
			if id then
				self:_funnel({ op = "shopPrompted", product = Catalog.STARTER.product })
				MarketplaceService:PromptProductPurchase(Players.LocalPlayer, id)
			end
		end)
		self.starterOffer = offer
		offer.root.Destroying:Connect(function()
			if self.starterOffer == offer then
				self.starterOffer = nil
			end
		end)
		return offer :: any
	end)
end

-- The launch gift (Bruno, 2026-11-13) opens by itself once a session on a
-- hub's menu, never over a new player's first match (the tutorial starts by
-- itself): they see it when they come back. Only an actual opening uses up
-- the session's turn; a profile push during a match doesn't.
function MenuController._tryGift(self: any)
	local view = self.view
	if self.giftShown or self.giftPending or view == nil or view.gift ~= "claimable" or Tutorial.isNew(view) then
		return
	end
	local role = ReplicatedStorage:GetAttribute(WaitingRoomModel.ROLE_ATTRIBUTE)
	if role ~= nil and role ~= WaitingRoomModel.ROLE_HUB then
		return
	end
	self.giftPending = true
	task.delay(1.2, function()
		self.giftPending = false
		-- (The tutorial's "Basic training" cover stays as a hidden object
		-- after it starts: only a cover on screen blocks.)
		local covered = self.soloCover ~= nil and self.soloCover:isShown()
		if not self.giftShown and self.visible and self.modal == nil and not covered and self.view and self.view.gift == "claimable" then
			self.giftShown = true
			self:openGift()
		end
	end)
end

-- The launch gift's window: CLAIM FREE asks the server, which unlocks the
-- starter pack's items and pushes the new profile.
function MenuController.openGift(self: any)
	local view = self.view
	if view == nil or view.gift ~= "claimable" then
		return
	end
	self.openModal(function()
		local offer: any
		offer = GiftOffer.open(self.root.modal, view.giftLeft or 0, function()
			self.giftClaiming = true
			task.spawn(function()
				local ok, result = pcall(function()
					return self.shopRemote:InvokeServer({ op = "claimGift" })
				end)
				self.giftClaiming = false
				if self.giftOffer ~= offer then
					return
				end
				if ok and type(result) == "table" and result.ok then
					self.giftDone = true
					offer.setClaimed()
				else
					offer.setFailed()
				end
			end)
		end)
		self.giftOffer = offer
		offer.root.Destroying:Connect(function()
			if self.giftOffer == offer then
				self.giftOffer = nil
			end
		end)
		return offer :: any
	end)
end

-- Tells the server's Store funnel (Analytics) what happened in a shop;
-- never waits for the answer.
function MenuController._funnel(self: any, req: { [string]: any })
	task.spawn(function()
		pcall(function()
			self.shopRemote:InvokeServer(req)
		end)
	end)
end

-- Opens (or redraws) a shop: "arsenal", "locker" or "flags".
-- The unlock card for a locked weapon tapped in the match's ARSENAL fly-out
-- (Bruno, 2026-11-16: "Offers in the match").
function MenuController.openUnlock(self: any, weaponId: string)
	local known = false
	for _, w in Catalog.ARSENAL do
		known = known or w.id == weaponId
	end
	if not known then
		return
	end
	self:_shop("unlock:" .. weaponId)
	self:_funnel({ op = "shopOpened", where = "unlock" })
end

-- The Shop on shelf `tab` (Screens/Shop). Asks Roblox whether a rewarded ad
-- is ready for the Crates shelf's stars, and redraws when it is.
function MenuController.openShop(self: any, tab: string?)
	self:_shop("shop:" .. (tab or "featured"))
	self:_funnel({ op = "shopOpened", where = "shop" })
	task.spawn(function()
		local ok, res = pcall(function(): any
			return game:GetService("AdService"):GetAdAvailabilityNowAsync(Enum.AdFormat.RewardedVideo)
		end)
		local ready = ok and type(res) == "table" and res.AdAvailabilityResult == Enum.AdAvailabilityResult.IsAvailable
		if ready ~= (self.adReady == true) then
			self.adReady = ready
			if self.shop and string.sub(self.shop, 1, 5) == "shop:" and self.modal then
				self:_shop(self.shop)
			end
		end
	end)
end

function MenuController._shop(self: any, which: string)
	if self.view == nil then
		return -- the profile hasn't arrived yet
	end
	local root = self.root
	local ctx = {
		view = self.view,
		request = function(req: { [string]: any }): { [string]: any }?
			local ok, result = pcall(function()
				return self.shopRemote:InvokeServer(req)
			end)
			return if ok then result else nil
		end,
		prompt = function(key: string)
			self:_funnel({ op = "shopPrompted", product = key })
			if key == "general" and Catalog.SUBSCRIPTION.id ~= "" then
				MarketplaceService:PromptSubscriptionPurchase(Players.LocalPlayer, Catalog.SUBSCRIPTION.id)
				return
			end
			local product = Catalog.product(key)
			local id = Products[key]
			if product == nil or id == nil then
				return
			end
			if product.kind == "pass" then
				MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, id)
			else
				MarketplaceService:PromptProductPurchase(Players.LocalPlayer, id)
			end
		end,
		reveal = function(itemId: string)
			-- A stars purchase went through.
			if self.sound then
				self.sound("menu.purchase")
			end
			task.defer(function()
				self:_reveal(itemId)
			end)
		end,
		crate = function(itemId: string)
			if self.sound then
				self.sound("menu.purchase")
			end
			task.defer(function()
				self:_openCrate({ itemId })
			end)
		end,
	}
	-- A redraw (the profile changed) keeps the shop's tab, scroll and played
	-- intro; a fresh open starts from the last revealed kind.
	if not (self.shop == which and self.modal and self.shopMemo) then
		self.shopMemo = { tab = self.shopTab }
	end
	ctx.memo = self.shopMemo
	-- What the Shop adds (Screens/Shop).
	ctx.adReady = self.adReady == true
	ctx.openShop = function(tab: string)
		task.defer(function()
			self:openShop(tab)
		end)
	end
	ctx.openStarter = function()
		task.defer(function()
			self:openStarter()
		end)
	end
	ctx.openGeneral = function()
		task.defer(function()
			self:openGeneral()
		end)
	end
	ctx.openLocker = function()
		task.defer(function()
			self:_shop("locker")
			self:_funnel({ op = "shopOpened", where = "locker" })
		end)
	end
	ctx.shelf = function(tab: string)
		local sub = "shop:" .. tab
		self.shop = sub
		self:_funnel({ op = "shopShelf", shelf = tab })
	end
	-- "shop:<tab>": the Shop on that shelf (a redraw keeps the shelf shown).
	local shopTab = if string.sub(which, 1, 5) == "shop:" then string.sub(which, 6) else nil
	if shopTab then
		ctx.tab = shopTab
	end
	-- "unlock:<weapon id>": the in-match unlock card (Shops.unlock).
	local unlockId = if string.sub(which, 1, 7) == "unlock:" then string.sub(which, 8) else nil
	self.openModal(function()
		local modal
		if unlockId then
			modal = Shops.unlock(root.modal, ctx, unlockId) :: Kit.Modal
		elseif shopTab then
			modal = Shop.open(root.modal, ctx :: any)
		elseif which == "pass" then
			local passCtx = ctx :: any
			passCtx.got = function(items: { string }, fromCrate: boolean)
				if self.sound then
					self.sound("menu.purchase")
				end
				task.defer(function()
					if fromCrate then
						self:_openCrate(items)
					else
						self:_reveal(items[1])
					end
				end)
			end
			modal = CampaignPass.open(root.modal, passCtx)
		elseif which == "arsenal" then
			modal = Shops.arsenal(root.modal, ctx)
		elseif which == "locker" then
			modal = Shops.locker(root.modal, ctx)
		else
			modal = Shops.flagShop(root.modal, ctx)
		end
		modal.root.Destroying:Connect(function()
			if self.modal == modal then
				self.shop = nil
			end
		end)
		return modal
	end)
	self.shop = which
end

-- A crate (stars or Robux; three items for the 3-pack): the crate opening in
-- its own layer, its last frame the "You got" moment. Without the crate
-- models (still loading, or failed) it is the plain card, one per item.
function MenuController._openCrate(self: any, items: { string })
	local item = Catalog.get(items[1])
	if item then
		self.shopTab = item.kind
	end
	if self.modal then
		self.modal.close()
		self.modal = nil
	end
	self.shop = nil
	local opening = CrateOpening.play({
		items = items,
		sound = self.sound,
		onDone = function()
			self.crate = nil
		end,
	})
	if opening == nil then
		self:_reveal(items[1])
		return
	end
	self.crate = opening
end

function MenuController._reveal(self: any, itemId: string)
	if self.sound then
		self.sound("menu.reveal")
	end
	local item = Catalog.get(itemId)
	if item then
		self.shopTab = item.kind
	end
	self.shop = nil
	self.openModal(function()
		return Shops.reveal(self.root.modal, itemId)
	end)
end

-- "Ada invited you to their party" with Accept, for 20 seconds.
-- A short pinned note on the menu (why a public match join didn't work);
-- one at a time, gone after 6 s.
-- (`sound`: the cue instead of the error's, for good news)
function MenuController.notice(self: any, text: string, sound: string?)
	if self.noticeCard and self.noticeCard.Parent then
		self.noticeCard:Destroy()
	end
	if self.sound then
		self.sound(sound or "ui.error")
	end
	local card = Dossier.surface("ImageLabel", "tex_paper", C.sheet, { Name = "MenuNotice", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 20), Size = UDim2.fromOffset(600, 70), Rotation = 0.5, ZIndex = 60, Parent = self.root.modal })
	Kit.stroke(C.sheetLine, 1.5, 0).Parent = card
	Dossier.art("pin", { AnchorPoint = Vector2.new(0.5, 0.75), Position = UDim2.new(0.5, 0, 0, 4), Size = UDim2.fromOffset(22, 30), ZIndex = 62, Parent = card })
	Kit.glyph("info", { ImageColor3 = C.stamp, Size = UDim2.fromOffset(30, 30), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 18, 0.5, 0), ZIndex = 61, Parent = card })
	Dossier.typed({ Text = text, TextColor3 = C.inkBlack, TextSize = 19, TextWrapped = true, AutomaticSize = Enum.AutomaticSize.None, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 60, 0.5, 0), Size = UDim2.new(1, -76, 1, -12), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 61, Parent = card })
	self.noticeCard = card
	task.delay(6, function()
		if card.Parent then
			card:Destroy()
		end
	end)
end

function MenuController._inviteNotice(self: any, name: string, _userId: number, accept: () -> ())
	if self.sound then
		self.sound("menu.invite")
	end
	-- A pinned paper note with a yellow ACCEPT plate (the dossier look).
	local card = Dossier.surface("ImageLabel", "tex_paper", C.sheet, { Name = "InviteNotice", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 20), Size = UDim2.fromOffset(600, 86), Rotation = -0.5, ZIndex = 60, Parent = self.root.modal })
	Kit.stroke(C.sheetLine, 1.5, 0).Parent = card
	Dossier.art("pin", { AnchorPoint = Vector2.new(0.5, 0.75), Position = UDim2.new(0.5, 0, 0, 4), Size = UDim2.fromOffset(22, 30), ZIndex = 62, Parent = card })
	Kit.glyph("party", { ImageColor3 = C.inkBlack, Size = UDim2.fromOffset(34, 34), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 18, 0.5, 0), ZIndex = 61, Parent = card })
	Dossier.typed({ Text = `{name} invited you to their party`, TextColor3 = C.inkBlack, TextSize = 21, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 64, 0.5, 0), ZIndex = 61, Parent = card })
	local ok = Dossier.rivetPlate(card, "ACCEPT", 22, true, { Position = UDim2.new(1, -78, 0.5, 0), Size = UDim2.fromOffset(130, 52), ZIndex = 61, Parent = card })
	ok.Activated:Connect(function()
		accept()
		card:Destroy()
	end)
	task.delay(20, function()
		if card.Parent then
			card:Destroy()
		end
	end)
end

function MenuController.setVisible(self: any, visible: boolean)
	self.visible = visible
	if visible then
		self:_tryGift() -- back in the lobby (after a match on this server)
	end
	if not visible and self.soloCover then
		self.soloCover:hide()
	end
	if not visible then
		-- (a lobby card's tip stayed up over the match when the menu closed
		-- under the pointer)
		Kit.hideTip()
	end
	self.menu:setVisible(visible)
	if self.room then
		self.room:setVisible(visible)
	end
	if not visible and self.modal then
		self.modal.close()
		self.modal = nil
	end
end

-- On a match server: the match is over (or LEAVE), the return teleport has
-- begun.
function MenuController.setReturning(self: any)
	self.makeRoom()
	self.room:setReturning()
end

function MenuController.destroy(self: any)
	for _, c in self.connections do
		c:Disconnect()
	end
	if self.crate then
		self.crate.close()
	end
	if self.room then
		self.room:destroy()
	end
	self.menu:destroy()
end

return MenuController
