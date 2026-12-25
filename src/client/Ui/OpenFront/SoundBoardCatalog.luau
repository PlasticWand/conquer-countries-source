--!strict
-- The game's sounds, by mechanic. All effects are the comic set made with
-- ElevenLabs (Bruno, 2026-12-24: "a full revamp on almost all the sounds";
-- punchy, short, satisfying): prompts and every take's id are in
-- art/sound/manifest.json, the files in art/sound/effects, made ready by
-- art/sound/master.py. Kept from before: the ambience loops and the fallout
-- fire (Pro Sound Effects). SoundPicks is the game's cue table.
--
-- `kind`: "sfx" plays once, "loop" loops until stopped, "pop" repeats a
-- short clip every POP_INTERVAL at a slightly varied pitch (Bruno: Troops
-- sent pops while your land grows, after RoWorld), "music" is a long track. `pick` is how many Bruno chooses (default 1). A candidate's `cut`
-- stops it at that many seconds with a short fade (Bruno, 2026-10-30: the
-- reworked effects are 0-3 s; a longer clip may be cut). A `start` skips that
-- many seconds of lead-in silence (the cut then counts from there).

export type Candidate = { id: number, title: string, by: string, seconds: number, cut: number?, start: number? }
export type Entry = {
	key: string,
	group: string,
	label: string,
	when: string,
	kind: "sfx" | "loop" | "pop" | "music",
	pick: number?,
	candidates: { Candidate },
}

local PSE, APM, EL = "PSE", "APM", "ElevenLabs"

local function c(id: number, title: string, by: string, seconds: number, cut: number?, start: number?): Candidate
	return { id = id, title = title, by = by, seconds = seconds, cut = cut, start = start }
end

local GROUPS = { "HUD", "Actions", "Builds", "Naval", "Weapons", "Diplomacy", "Alerts", "End", "Menus", "Ambience", "Music" }

local ENTRIES: { Entry } = {
	-- HUD.
	{ key = "ui.click", group = "HUD", label = "Button press", when = "Any HUD button", kind = "sfx", candidates = {
		c(99359930704785, "Comic: ui.click", EL, 0.12),
	} },
	{ key = "ui.wheelOpen", group = "HUD", label = "Wheel opens", when = "Right-click or long-press on the map", kind = "sfx", candidates = {
		c(122050789412700, "Comic: ui.wheelOpen", EL, 0.17),
	} },
	{ key = "ui.wheelClose", group = "HUD", label = "Wheel closes", when = "The wheel's red close, or a tap away", kind = "sfx", candidates = {
		c(131345344547997, "Comic: ui.wheelClose", EL, 0.3),
	} },
	{ key = "ui.ring", group = "HUD", label = "Second ring opens", when = "Build, Weapons, Emoji or amounts on the wheel", kind = "sfx", candidates = {
		c(73965752991317, "Comic: ui.ring", EL, 0.1),
	} },
	{ key = "ui.confirm", group = "HUD", label = "Confirm card: tick", when = "✓ on the build, bomb or warship card", kind = "sfx", candidates = {
		c(105442738978855, "Comic: ui.confirm", EL, 0.52),
	} },
	{ key = "ui.cancel", group = "HUD", label = "Confirm card: cross", when = "✕ on any card", kind = "sfx", candidates = {
		c(72845857735421, "Comic: ui.cancel", EL, 0.48),
	} },
	{ key = "ui.card", group = "HUD", label = "Card appears", when = "The attack card or warship card pins up", kind = "sfx", candidates = {
		c(129609794841516, "Comic: ui.card", EL, 0.09),
	} },
	{ key = "ui.slider", group = "HUD", label = "Slider step", when = "Troop share chips, the settings sliders", kind = "sfx", candidates = {
		c(95965701866825, "Comic: ui.slider", EL, 0.09),
	} },
	{ key = "ui.toast", group = "HUD", label = "Toast", when = "\"Expanding with N\", \"Attacking X with N\"", kind = "sfx", candidates = {
		c(116959199824941, "Comic: ui.toast", EL, 0.09),
	} },
	{ key = "ui.error", group = "HUD", label = "Not allowed", when = "Can't afford, can't build there, rejected order", kind = "sfx", candidates = {
		c(72969354682935, "Comic: ui.error", EL, 0.48),
	} },
	{ key = "ui.tick", group = "HUD", label = "Countdown tick", when = "Each second of DEPLOYING IN 5", kind = "sfx", candidates = {
		c(106485993310297, "Comic: ui.tick", EL, 0.15),
	} },
	{ key = "ui.sheet", group = "HUD", label = "Panel opens", when = "Leaderboard, player panel, pause window", kind = "sfx", candidates = {
		c(126776916303020, "Comic: ui.sheet", EL, 0.19),
	} },
	{ key = "ui.pause", group = "HUD", label = "Pause and resume", when = "The solo pause button", kind = "sfx", candidates = {
		c(99336457673863, "Comic: ui.pause", EL, 0.12),
	} },

	-- Your actions.
	{ key = "act.spawn", group = "Actions", label = "Capital placed", when = "You place or move your capital", kind = "sfx", candidates = {
		c(85585816277732, "Comic: act.spawn", EL, 0.19),
	} },
	{ key = "act.start", group = "Actions", label = "Match starts", when = "The spawn phase ends", kind = "sfx", candidates = {
		c(105174699648229, "Comic: act.start", EL, 1.82),
	} },
	{ key = "act.send", group = "Actions", label = "Troops sent", when = "Pops 10 times a second while your land grows; Settings picks the pop or the tap", kind = "pop", pick = 2, candidates = {
		c(71834876549209, "Comic: soft bubble pop", EL, 0.08), c(92191201575793, "Comic: soft wooden tap", EL, 0.12),
	} },
	-- Game feel (Bruno, 2026-11-08: docs/design/NINTENDO_FEEL_RESEARCH.md).
	{ key = "act.tap", group = "Actions", label = "Order given", when = "The moment you tap land to expand or attack (before the server answers)", kind = "sfx", candidates = {
		c(74369564666075, "Comic: act.tap", EL, 0.15),
	} },
	{ key = "act.impact", group = "Actions", label = "Attack hits their land", when = "Once per attack: your troops first take the nation's land", kind = "sfx", candidates = {
		c(134987323582697, "Comic: act.impact", EL, 0.27),
	} },
	{ key = "act.conquerHuman", group = "Actions", label = "Human eliminated", when = "You take a human player's last land", kind = "sfx", candidates = {
		c(108904144536424, "Comic: act.conquerHuman", EL, 1.47),
	} },
	{ key = "act.conquerBot", group = "Actions", label = "Nation or tribe eliminated", when = "You take a nation's or tribe's last land (their gold is yours)", kind = "sfx", candidates = {
		c(123770371954456, "Comic: act.conquerBot", EL, 0.64),
	} },
	{ key = "act.gold", group = "Actions", label = "Gold arrives", when = "A trade ship or train pays you", kind = "sfx", candidates = {
		c(93289356045183, "Comic: act.gold", EL, 0.4),
	} },
	{ key = "act.retreat", group = "Actions", label = "Retreat", when = "You call back an attack or a boat", kind = "sfx", candidates = {
		c(101429075187156, "Comic: act.retreat", EL, 0.59),
	} },

	-- Your builds.
	{ key = "build.city", group = "Builds", label = "City built", when = "You place your city", kind = "sfx", candidates = {
		c(138565652750885, "Comic: build.city", EL, 0.51),
	} },
	{ key = "build.port", group = "Builds", label = "Port built", when = "You place your port", kind = "sfx", candidates = {
		c(97902624361474, "Comic: build.port", EL, 0.81),
	} },
	{ key = "build.defensePost", group = "Builds", label = "Defense post built", when = "You place your defense post", kind = "sfx", candidates = {
		c(90453062898096, "Comic: build.defensePost", EL, 0.56),
	} },
	{ key = "build.factory", group = "Builds", label = "Factory built", when = "You place your factory", kind = "sfx", candidates = {
		c(118285496480660, "Comic: build.factory", EL, 0.78),
	} },
	{ key = "build.sam", group = "Builds", label = "SAM launcher built", when = "You place your SAM", kind = "sfx", candidates = {
		c(126891133476161, "Comic: build.sam", EL, 0.69),
	} },
	{ key = "build.silo", group = "Builds", label = "Missile silo built", when = "You place your silo", kind = "sfx", candidates = {
		c(97470245237388, "Comic: build.silo", EL, 0.79),
	} },
	{ key = "build.warship", group = "Builds", label = "Warship launched", when = "Your warship leaves port", kind = "sfx", candidates = {
		c(139758722357395, "Comic: build.warship", EL, 1.14),
	} },
	{ key = "build.done", group = "Builds", label = "Construction finished", when = "Your structure finishes building", kind = "sfx", candidates = {
		c(117600113949623, "Comic: build.done", EL, 0.64),
	} },
	{ key = "build.airfield", group = "Builds", label = "Airfield built", when = "Your Airfield is placed", kind = "sfx", candidates = {
		c(97315027303090, "Comic: build.airfield", EL, 1.2),
	} },
	{ key = "build.railgun", group = "Builds", label = "Railgun built", when = "Your Railgun is placed", kind = "sfx", candidates = {
		c(107909302344916, "Comic: build.railgun", EL, 0.84),
	} },
	{ key = "build.coastal", group = "Builds", label = "Coastal Battery built", when = "Your Coastal Battery is placed", kind = "sfx", candidates = {
		c(126959525000750, "Comic: build.coastal", EL, 0.57),
	} },
	{ key = "build.fieldWorks", group = "Builds", label = "Field Works dug", when = "Your Field Works are placed", kind = "sfx", candidates = {
		c(137756760036136, "Comic: build.fieldWorks", EL, 0.75),
	} },
	{ key = "build.artillery", group = "Builds", label = "Artillery built", when = "Your Artillery battery is placed", kind = "sfx", candidates = {
		c(99956926578181, "Comic: build.artillery", EL, 0.37),
	} },
	{ key = "build.upgrade", group = "Builds", label = "Structure upgraded", when = "You upgrade a structure", kind = "sfx", candidates = {
		c(81785713054872, "Comic: build.upgrade", EL, 0.67),
	} },
	{ key = "build.delete", group = "Builds", label = "Structure deleted", when = "You delete a structure", kind = "sfx", candidates = {
		c(83953302547951, "Comic: build.delete", EL, 0.62),
	} },

	-- Naval.
	{ key = "naval.boat", group = "Naval", label = "Boat launches", when = "Your transport boat sets off", kind = "sfx", candidates = {
		c(136855395911283, "Comic: naval.boat", EL, 0.79),
	} },
	{ key = "naval.landed", group = "Naval", label = "Troops land", when = "Your boat reaches the beach", kind = "sfx", candidates = {
		c(112373493080797, "Comic: naval.landed", EL, 0.61),
	} },
	{ key = "naval.select", group = "Naval", label = "Warship selected", when = "You tap your warship", kind = "sfx", candidates = {
		c(108991482607064, "Comic: naval.select", EL, 1.0),
	} },
	{ key = "naval.move", group = "Naval", label = "Warship ordered", when = "You tap the sea to move it", kind = "sfx", candidates = {
		c(86576827568182, "Comic: naval.move", EL, 0.35),
	} },
	{ key = "naval.shell", group = "Naval", label = "Warship fires", when = "A warship shoots near your view (rate-limited)", kind = "sfx", candidates = {
		c(80639862113782, "Comic: naval.shell", EL, 0.61),
	} },
	{ key = "naval.sunk", group = "Naval", label = "Your warship sinks", when = "Your warship is destroyed", kind = "sfx", candidates = {
		c(132949456698119, "Comic: naval.sunk", EL, 1.27),
	} },

	-- Weapons.
	{ key = "wpn.atomLaunch", group = "Weapons", label = "Atom bomb launch", when = "Any atom bomb launches", kind = "sfx", candidates = {
		c(119010325640009, "Comic: wpn.atomLaunch", EL, 1.03),
	} },
	{ key = "wpn.hydrogenLaunch", group = "Weapons", label = "Hydrogen bomb launch", when = "Any hydrogen bomb launches", kind = "sfx", candidates = {
		c(139677305300671, "Comic: wpn.hydrogenLaunch", EL, 1.69),
	} },
	{ key = "wpn.mirvLaunch", group = "Weapons", label = "MIRV launch", when = "Any MIRV launches", kind = "sfx", candidates = {
		c(136944582585537, "Comic: wpn.mirvLaunch", EL, 1.51),
	} },
	{ key = "wpn.megaLaunch", group = "Weapons", label = "Mega Nuke launch", when = "A Mega Nuke launches", kind = "sfx", candidates = {
		c(81267593279674, "Comic: wpn.megaLaunch", EL, 1.65),
	} },
	{ key = "wpn.scatterLaunch", group = "Weapons", label = "Scattershot launch", when = "A Scattershot launches (the Arsenal)", kind = "sfx", candidates = {
		c(122468228478880, "Comic: wpn.scatterLaunch", EL, 0.96),
	} },
	{ key = "wpn.atomHit", group = "Weapons", label = "Atom bomb detonates", when = "An atom bomb lands", kind = "sfx", candidates = {
		c(120209278213995, "Comic: wpn.atomHit", EL, 1.67),
	} },
	{ key = "wpn.hydrogenHit", group = "Weapons", label = "Hydrogen bomb detonates", when = "A hydrogen bomb or Mega Nuke lands", kind = "sfx", candidates = {
		c(86401878463336, "Comic: wpn.hydrogenHit", EL, 2.54),
	} },
	{ key = "wpn.mirvHit", group = "Weapons", label = "MIRV warhead lands", when = "MIRV warheads land (at most one a half second)", kind = "sfx", candidates = {
		c(133817492068177, "Comic: wpn.mirvHit", EL, 0.84),
	} },
	{ key = "wpn.airStrike", group = "Weapons", label = "Air Strike inbound", when = "An Air Strike leaves your Airfield, or heads for your land", kind = "sfx", candidates = {
		c(85498139610964, "Comic: wpn.airStrike", EL, 1.79),
	} },
	{ key = "wpn.railgunFire", group = "Weapons", label = "Railgun fires", when = "Your Railgun fires, or one fires at your land", kind = "sfx", candidates = {
		c(125384080678468, "Comic: wpn.railgunFire", EL, 0.7),
	} },
	{ key = "wpn.strikeHit", group = "Weapons", label = "Strike lands", when = "An Air Strike or Railgun shot lands (yours, or on your land)", kind = "sfx", candidates = {
		c(104524371898542, "Comic: wpn.strikeHit", EL, 0.88),
	} },
	{ key = "wpn.paraLaunch", group = "Weapons", label = "Paratroopers take off", when = "Your plane takes off, or one heads for your land", kind = "sfx", candidates = {
		c(77262506994898, "Comic: wpn.paraLaunch", EL, 1.84),
	} },
	{ key = "wpn.paraLand", group = "Weapons", label = "Paratroopers land", when = "Your paratroopers land, or land on you", kind = "sfx", candidates = {
		c(107970191499659, "Comic: wpn.paraLand", EL, 0.5),
	} },
	{ key = "wpn.sabotageFuse", group = "Weapons", label = "Sabotage fuse lit", when = "You light a sabotage fuse", kind = "sfx", candidates = {
		c(77980008148343, "Comic: wpn.sabotageFuse", EL, 1.48),
	} },
	{ key = "wpn.sabotageDark", group = "Weapons", label = "Building goes dark", when = "A sabotaged building switches off (yours, or one you hit)", kind = "sfx", candidates = {
		c(131604631359009, "Comic: wpn.sabotageDark", EL, 0.89),
	} },
	{ key = "wpn.artilleryFire", group = "Weapons", label = "Your Artillery fires", when = "Each shell your batteries fire (at most every half second)", kind = "sfx", candidates = {
		c(86900935654366, "Comic: wpn.artilleryFire", EL, 0.54),
	} },
	{ key = "wpn.shellImpact", group = "Weapons", label = "Shell lands on you", when = "An enemy Artillery shell lands on your land", kind = "sfx", candidates = {
		c(138269059975115, "Comic: wpn.shellImpact", EL, 0.8),
	} },
	{ key = "wpn.samShot", group = "Weapons", label = "SAM fires", when = "A SAM fires near your view", kind = "sfx", candidates = {
		c(82084702437068, "Comic: wpn.samShot", EL, 0.75),
	} },
	{ key = "wpn.intercept", group = "Weapons", label = "SAM intercepts", when = "A bomb is shot down", kind = "sfx", candidates = {
		c(85932737499716, "Comic: wpn.intercept", EL, 0.53),
	} },
	{ key = "wpn.fallout", group = "Weapons", label = "Fallout fire", when = "Crackling for 12 s after an atom or hydrogen bomb lands (fades out)", kind = "loop", candidates = {
		c(9112780193, "Fireplace, Constant Burning Flame 1", PSE, 36), c(9118029844, "Rain Of Fire 2", PSE, 56), c(9112780462, "Fireplace, Constant Burning Flame 4", PSE, 43),
	} },
	{ key = "wpn.postDestroyed", group = "Weapons", label = "Defense post destroyed", when = "A defense post blows up in view", kind = "sfx", candidates = {
		c(104930098268516, "Comic: wpn.postDestroyed", EL, 0.97),
	} },
	{ key = "wpn.reinforce", group = "Weapons", label = "Reinforcements arrive", when = "You call Reinforcements", kind = "sfx", candidates = {
		c(128547144621126, "Comic: wpn.reinforce", EL, 1.17),
	} },

	-- Diplomacy.
	{ key = "dip.request", group = "Diplomacy", label = "Alliance request", when = "Someone asks you for an alliance", kind = "sfx", candidates = {
		c(94519837098452, "Comic: dip.request", EL, 0.55),
	} },
	{ key = "dip.accepted", group = "Diplomacy", label = "Alliance accepted", when = "An alliance forms", kind = "sfx", candidates = {
		c(94656227478893, "Comic: dip.accepted", EL, 1.0),
	} },
	{ key = "dip.declined", group = "Diplomacy", label = "Alliance declined", when = "Your request is refused", kind = "sfx", candidates = {
		c(98529793825706, "Comic: dip.declined", EL, 0.8),
	} },
	{ key = "dip.broken", group = "Diplomacy", label = "Alliance broken", when = "An alliance of yours is broken (betrayal)", kind = "sfx", candidates = {
		c(101195948931429, "Comic: dip.broken", EL, 0.95),
	} },
	{ key = "dip.expiring", group = "Diplomacy", label = "Alliance expiring", when = "An alliance is about to run out (renew)", kind = "sfx", candidates = {
		c(104076745903299, "Comic: dip.expiring", EL, 0.69),
	} },
	{ key = "dip.emoji", group = "Diplomacy", label = "Emoji received", when = "Someone sends you an emoji", kind = "sfx", candidates = {
		c(130099259661349, "Comic: dip.emoji", EL, 0.25),
	} },
	{ key = "dip.donation", group = "Diplomacy", label = "Donation received", when = "An ally sends you troops or gold", kind = "sfx", candidates = {
		c(135887382624716, "Comic: dip.donation", EL, 0.76),
	} },

	-- Danger alerts.
	{ key = "alert.attacked", group = "Alerts", label = "You are under attack", when = "A new attack on you starts (rate-limited)", kind = "sfx", candidates = {
		c(123714494182548, "Comic: alert.attacked", EL, 0.53),
	} },
	{ key = "alert.losing", group = "Alerts", label = "You are losing land", when = "You lose land fast (at most every few seconds)", kind = "sfx", candidates = {
		c(127172753379429, "Comic: alert.losing", EL, 0.89),
	} },
	{ key = "alert.boat", group = "Alerts", label = "Enemy boat landing", when = "An enemy boat lands on your coast", kind = "sfx", candidates = {
		c(83911389482919, "Comic: alert.boat", EL, 1.14),
	} },
	{ key = "alert.para", group = "Alerts", label = "Paratroopers inbound", when = "An enemy plane with paratroopers heads for your land", kind = "sfx", candidates = {
		c(98103228830728, "Comic: alert.para", EL, 1.36),
	} },
	{ key = "alert.sabotage", group = "Alerts", label = "Sabotage on you", when = "A fuse is lit on one of your buildings", kind = "sfx", candidates = {
		c(98869710422941, "Comic: alert.sabotage", EL, 0.9),
	} },
	{ key = "alert.nuke", group = "Alerts", label = "Nuke inbound", when = "A bomb is launched at you", kind = "sfx", candidates = {
		c(80211592254704, "Comic: alert.nuke", EL, 2.39),
	} },
	{ key = "alert.night", group = "Alerts", label = "Night falls", when = "The sun sets: zombies, meteors or krakens come", kind = "sfx", candidates = {
		c(92983602936403, "Comic: alert.night", EL, 2.08),
	} },

	-- The end.
	{ key = "end.victory", group = "End", label = "Victory", when = "You win", kind = "sfx", candidates = {
		c(122732199945594, "Comic: end.victory", EL, 2.03),
	} },
	{ key = "end.defeat", group = "End", label = "Defeat", when = "You die or someone else wins", kind = "sfx", candidates = {
		c(83999029400075, "Comic: end.defeat", EL, 2.13),
	} },
	{ key = "end.flag", group = "End", label = "Conquest flag", when = "Crossed swords over a captured nation", kind = "sfx", candidates = {
		c(120160127346327, "Comic: end.flag", EL, 0.56),
	} },

	-- Menus and store.
	{ key = "menu.reveal", group = "Menus", label = "Item revealed", when = "\"You got\" card shows the item", kind = "sfx", candidates = {
		c(79779906103482, "Comic: menu.reveal", EL, 0.81),
	} },
	-- The comic crate opening (Bruno, 2026-12-24; Ui/Crate/CrateOpening.luau): made
	-- with ElevenLabs on the animation's own beats (art/crate/comic/sfx.py).
	{ key = "menu.crateFall", group = "Menus", label = "Crate falls", when = "The supply crate whistles down", kind = "sfx", candidates = {
		c(87316811011988, "Comic crate: crateFall", EL, 0.3),
	} },
	{ key = "menu.crateLand", group = "Menus", label = "Crate lands", when = "It slams down and hops", kind = "sfx", candidates = {
		c(77889570961337, "Comic crate: crateLand", EL, 1.1),
	} },
	{ key = "menu.crateRattle", group = "Menus", label = "Crate rattles", when = "It hops twice while it waits for a tap", kind = "sfx", candidates = {
		c(127724022715488, "Comic crate: crateRattle", EL, 1.1),
	} },
	{ key = "menu.crateLock", group = "Menus", label = "Lock flies off (tap 1)", when = "The first tap punches the padlock off", kind = "sfx", candidates = {
		c(71278529629980, "Comic crate: crateLock", EL, 1),
	} },
	{ key = "menu.cratePlanks", group = "Menus", label = "Planks fly off (tap 2)", when = "The second tap knocks the cross boards off", kind = "sfx", candidates = {
		c(78606687947316, "Comic crate: cratePlanks", EL, 1.1),
	} },
	{ key = "menu.crateSwell", group = "Menus", label = "About to blow (tap 3)", when = "The crate sinks and swells for 0.4 s", kind = "sfx", candidates = {
		c(98592803487979, "Comic crate: crateSwell", EL, 0.5),
	} },
	{ key = "menu.crateBoom", group = "Menus", label = "KABOOM", when = "The crate blows open", kind = "sfx", candidates = {
		c(83625999910498, "Comic crate: crateBoom", EL, 1.5),
	} },
	{ key = "menu.crateGold", group = "Menus", label = "Crate turns gold", when = "A Legendary crate shows itself", kind = "sfx", candidates = {
		c(135040930183284, "Comic crate: crateGold", EL, 1),
	} },
	{ key = "menu.cardSpin", group = "Menus", label = "Card spins out", when = "A card flies out of the crate", kind = "sfx", candidates = {
		c(139280181888915, "Comic crate: cardSpin", EL, 0.5),
	} },
	{ key = "menu.cardLand", group = "Menus", label = "Card slams down", when = "The card stops in the middle", kind = "sfx", candidates = {
		c(122725678132354, "Comic crate: cardLand", EL, 0.6),
	} },
	{ key = "menu.gotCommon", group = "Menus", label = "Got a Common", when = "With the card", kind = "sfx", candidates = {
		c(99055509210345, "Comic crate: gotCommon", EL, 0.9),
	} },
	{ key = "menu.gotRare", group = "Menus", label = "Got a Rare", when = "With the card", kind = "sfx", candidates = {
		c(100268820963609, "Comic crate: gotRare", EL, 1.5),
	} },
	{ key = "menu.gotEpic", group = "Menus", label = "Got an Epic", when = "With the card", kind = "sfx", candidates = {
		c(125914807368305, "Comic crate: gotEpic", EL, 1.7),
	} },
	{ key = "menu.gotLegendary", group = "Menus", label = "Got a Legendary", when = "With the card", kind = "sfx", candidates = {
		c(78327614584764, "Comic crate: gotLegendary", EL, 3),
	} },
	{ key = "menu.cardSlide", group = "Menus", label = "Card slides aside (3-pack)", when = "A tapped pack card slides to its place", kind = "sfx", candidates = {
		c(93251056804322, "Comic: menu.cardSlide", EL, 0.48),
	} },
	{ key = "menu.purchase", group = "Menus", label = "Purchase complete", when = "A Robux or stars purchase goes through", kind = "sfx", candidates = {
		c(82835307162368, "Comic: menu.purchase", EL, 0.9),
	} },
	{ key = "menu.levelUp", group = "Menus", label = "Level up", when = "Your level rises", kind = "sfx", candidates = {
		c(104639453285776, "Comic: menu.levelUp", EL, 1.6),
	} },
	{ key = "menu.stars", group = "Menus", label = "Stars earned", when = "The results card counts your stars", kind = "sfx", candidates = {
		c(113304521393226, "Comic: menu.stars", EL, 0.59),
	} },
	{ key = "menu.mapPick", group = "Menus", label = "Map picked", when = "You choose a map in the picker", kind = "sfx", candidates = {
		c(111688623275581, "Comic: menu.mapPick", EL, 0.13),
	} },
	{ key = "menu.invite", group = "Menus", label = "Party invite", when = "A friend invites you", kind = "sfx", candidates = {
		c(98608234940275, "Comic: menu.invite", EL, 0.59),
	} },
	{ key = "menu.lobby", group = "Menus", label = "Match found", when = "A public lobby's countdown ends", kind = "sfx", candidates = {
		c(83541154590740, "Comic: menu.lobby", EL, 1.51),
	} },

	-- Ambience, on zoom.
	{ key = "amb.city", group = "Ambience", label = "City", when = "Zoomed in on a city", kind = "loop", candidates = {
		c(9112758856, "City Day Ambience 1", PSE, 36), c(9112770701, "Distant City Traffic 1", PSE, 46), c(9112874053, "Small Town Ambience 1", PSE, 36),
	} },
	{ key = "amb.factory", group = "Ambience", label = "Factory", when = "Zoomed in on a factory", kind = "loop", candidates = {
		c(9112796599, "Industrial Ambience 1", PSE, 36), c(9112838943, "Oil Refinery Ambience 1", PSE, 41), c(9112890497, "UPS Sorting Facility 1", PSE, 36),
	} },
	{ key = "amb.silo", group = "Ambience", label = "Missile silo", when = "Zoomed in on a silo", kind = "loop", candidates = {
		c(9125446564, "Command Room Tone, Deep Hum", PSE, 35), c(1843732610, "Heavy Drone 45", APM, 127), c(9117728939, "Pod Idle Or Cruising 1", PSE, 36),
	} },
	{ key = "amb.sam", group = "Ambience", label = "SAM launcher", when = "Zoomed in on a SAM", kind = "loop", candidates = {
		c(9118008947, "Radar Buzz 5", PSE, 6), c(9119997818, "Electrical Hum Buzz 2", PSE, 33), c(9114776167, "Harbor Machine Idle 1", PSE, 42),
	} },
	{ key = "amb.ocean", group = "Ambience", label = "Ocean and coast", when = "Zoomed in over sea or shore", kind = "loop", candidates = {
		c(9126201834, "Waves Rolling In, Heavy Surf", PSE, 54), c(9117143192, "Ocean Surf 1", PSE, 32), c(9119677305, "Surf, Wave Impact On Zuma Beach 4", PSE, 40),
	} },

	-- Music (ElevenLabs; Bruno picked these five, 2026-12-24).
	{ key = "music.menu", group = "Music", label = "Menu theme", when = "Main menu and screens", kind = "music", candidates = {
		c(100947165298337, "Comic: superhero funk", EL, 57.9),
	} },
	{ key = "music.match", group = "Music", label = "Match playlist", when = "Shuffled during matches", kind = "music", pick = 4, candidates = {
		c(104462088813959, "Comic: sneaky march", EL, 98.1), c(139586040086069, "Comic: spy funk", EL, 96.1), c(133919529765091, "Comic: big band", EL, 88.4), c(128438909099629, "Comic: heist jazz", EL, 98.2),
	} },
}

-- The pop's rate and pitch range, for the board and the game alike.
-- task.wait rounds up to whole frames: 0.09 s is about 10 pops a second at
-- 60 FPS.
local POP_INTERVAL = 0.09
local POP_PITCH = { 0.92, 1.12 }

return { GROUPS = GROUPS, ENTRIES = ENTRIES, POP_INTERVAL = POP_INTERVAL, POP_PITCH = POP_PITCH }
