-- Demo mode: the window with made-up raid members and running timers, without a group. For trying the
-- layouts and for the previews in the options. Requests in the demo show the owner's alert on your own screen.
local _, ns = ...
local L = ns.L

local Demo = { on = false }
ns.Demo = Demo

-- name, class, { key, seconds left at the start (0 = ready, negative = cast that many seconds ago, so its
-- effect still runs) }, dead
local PEOPLE = {
	{ "Gromash", "WARRIOR", { { "swall", -3 }, { "lstand", 0 }, { "cshout", 380 }, { "reck", 0 } } },
	{ "Brannoc", "WARRIOR", { { "swall", 725 }, { "cshout", 0 }, { "reck", 1210 }, { "dwish", -12 }, { "sbash", 7 } } },
	{ "Lunaria", "DRUID", { { "rebirth", 0 }, { "innerv", 134 }, { "tranq", 0 } } },
	{ "Thornbark", "DRUID", { { "rebirth", 432 }, { "innerv", 0 }, { "tranq", 242 }, { "croar", 0 }, { "frenzy", 0 } } },
	{ "Fennwick", "DRUID", { { "rebirth", 0 }, { "innerv", 0 } }, true },
	{ "Rainsong", "SHAMAN", { { "tide", 0 }, { "eshock", 0 } } },
	{ "Torvak", "SHAMAN", { { "tide", 108 } } },
	{ "Aelric", "PALADIN", { { "bop", 0 }, { "loh", 2460 }, { "dshield", 0 } } },
	{ "Seraphine", "PALADIN", { { "bop", 0 }, { "loh", 0 }, { "di", 1490 } } },
	{ "Brightmane", "PALADIN", { { "bop", 210 }, { "loh", 0 }, { "dshield", 95 } } },
	{ "Dunmora", "PRIEST", { { "fward", 12 } } },
	{ "Celestine", "PRIEST", { { "pi", 42 } } },
	{ "Vaelith", "PRIEST", { { "pi", 0 } } },
	{ "Grimvex", "WARLOCK", { { "soul", 0 } } },
	{ "Malakor", "WARLOCK", { { "soul", 1120 } } },
	{ "Ysolde", "MAGE", { { "iblock", 0 }, { "apower", 0 }, { "combust", 95 }, { "cspell", 18 } } },
	{ "Vexa", "ROGUE", { { "evasion", 64 }, { "arush", -5 }, { "kick", 0 } } },
	{ "Kestrel", "HUNTER", { { "rfire", 0 } } },
}
-- members without the addon, as the raid leader would see them
Demo.MISSING = { { name = "Durgan", class = "HUNTER" }, { name = "Kelra", class = "MAGE" }, { name = "Pipwick", class = "ROGUE" } }

local players = {}

local function Duration(key)
	local entry = ns.byKey[key]
	return (ns.db and ns.db.learned[key]) or (entry and entry.base) or 300
end

-- Builds the made-up players with timers as they stand at `now`
local function Build(now)
	local list = {}
	for _, person in ipairs(PEOPLE) do
		local p = { class = person[2], dead = person[4] == true, spells = {}, seen = now }
		for _, spell in ipairs(person[3]) do
			local dur, at = Duration(spell[1]), spell[2]
			local readyAt = at > 0 and now + at or 0
			if at < 0 then readyAt = now + dur + at end -- cast -at seconds ago
			p.spells[spell[1]] = { readyAt = readyAt, dur = dur }
		end
		list[person[1]] = p
	end
	return list
end

-- Players for a still picture (the previews in the options)
function Demo.Still()
	return Build(GetTime())
end

function Demo.Players() return players end

function Demo.ClassOf(name)
	local p = players[name]
	return p and p.class
end

-- Every few seconds someone casts a ready cooldown, so the demo moves
local ticker
local function Cast()
	local now = GetTime()
	local ready = {}
	for name, p in pairs(players) do
		if not p.dead then
			for key, s in pairs(p.spells) do
				if s.readyAt <= now then ready[#ready + 1] = { name = name, key = key, s = s } end
			end
		end
	end
	if #ready == 0 then return end
	-- most casts are of spells with an effect (Shield Wall, Recklessness ...), so there is usually one running
	local withEffect = {}
	for _, item in ipairs(ready) do
		local entry = ns.byKey[item.key]
		if entry and entry.active then withEffect[#withEffect + 1] = item end
	end
	local pool = (#withEffect > 0 and math.random() < 0.6) and withEffect or ready
	local pick = pool[math.random(#pool)]
	-- shorter than the real cooldown, so it comes back while you watch; the duration shrinks with it, so the
	-- effect and the bars stay right
	local full = Duration(pick.key)
	local dur = math.min(full, 40 + math.random(90))
	pick.s.readyAt, pick.s.dur = now + dur, dur
	ns.Fire("CDY_DATA")
end

Demo.Cast = Cast -- /cd gif casts more often, so the short clip shows bars draining and filling

function ns.SetDemo(on)
	if on == Demo.on then return end
	Demo.on = on
	if on then
		players = Build(GetTime())
		ticker = C_Timer.NewTicker(6, Cast)
		ns.Print(L["Demo mode on: made-up raid members. Click a ready name to see the request alert. /cd demo stops it."])
	else
		if ticker then ticker:Cancel() end
		ticker = nil
		players = {}
		ns.Print(L["Demo mode off."])
	end
	ns.Fire("CDY_DEMO")
	ns.Fire("CDY_CHANGED")
end
