-- Smoke test outside the game: loads the addon's files with stubbed WoW API, runs login, the demo, every
-- layout, the options window and the addon messages. Catches nil errors and typos; it does not prove the
-- addon works in the client. Run from the repo root: luajit tests/smoke.lua
local now = 1000
local timers = {}
local sent = {}

local function Obj(kind)
	local o = { kind = kind, shown = kind ~= "Frame" or true, scripts = {}, w = 100, h = 20, text = "" }
	return setmetatable(o, { __index = function(t, k)
		if k:find("^Get") or k:find("^Is") then return function() return nil end end
		return function() return t end
	end })
end

local function Frame(kind)
	local f = Obj(kind)
	f.shown = true
	f.SetScript = function(self, name, fn) self.scripts[name] = fn end
	f.HookScript = f.SetScript
	f.GetScript = function(self, name) return self.scripts[name] end
	f.Show = function(self) self.shown = true end
	f.Hide = function(self) self.shown = false end
	f.SetShown = function(self, v) self.shown = v and true or false end
	f.IsShown = function(self) return self.shown end
	f.IsVisible = f.IsShown
	f.SetText = function(self, t) self.text = t end
	f.GetText = function(self) return self.text end
	f.SetWidth = function(self, w) self.w = w end
	f.SetHeight = function(self, h) self.h = h end
	f.SetSize = function(self, w, h) self.w, self.h = w, h end
	f.GetWidth = function(self) return self.w end
	f.GetHeight = function(self) return self.h end
	f.GetStringWidth = function(self) return #(tostring(self.text or "")) * 6 end
	f.GetStringHeight = function() return 12 end
	f.GetCenter = function() return 500, 400 end
	f.GetEffectiveScale = function() return 1 end
	f.GetChecked = function(self) return self.checked end
	f.SetChecked = function(self, v) self.checked = v end
	f.CreateTexture = function() return Frame("Texture") end
	f.CreateFontString = function() return Frame("FontString") end
	f.GetThumbTexture = function() return Frame("Texture") end
	f.RegisterEvent = function(self, e) local ev = rawget(self, "events") or {} ev[e] = true rawset(self, "events", ev) end
	f.IsMouseOver = function() return false end
	f.Click = function(self) if self.scripts.OnClick then self.scripts.OnClick(self, "LeftButton") end end
	f.SetParent = function(self, p) self.parent = p end
	f.GetParent = function(self) return self.parent end
	f.GetScale = function() return 1 end
	return f
end

local frames = {}
_G.CreateFrame = function(kind, name, parent)
	local f = Frame(kind)
	f.parent = parent
	frames[#frames + 1] = f
	if name then _G[name] = f end
	return f
end
_G.UIParent = Frame("Frame")
_G.WorldFrame = Frame("Frame")
_G.GameTooltip = Frame("GameTooltip")
_G.GameTooltip_Hide = function() end
_G.UISpecialFrames = {}
_G.GetTime = function() return now end
_G.GetLocale = function() return os.getenv("LOCALE") or "deDE" end
_G.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
_G.strlower = string.lower
_G.geterrorhandler = function() return function(e) error(e, 0) end end
_G.issecretvalue = function() return false end
_G.C_Timer = {
	After = function(_, fn) timers[#timers + 1] = fn end,
	NewTicker = function(_, fn) local t = { fn = fn, Cancel = function(self) self.dead = true end } timers.tickers = timers.tickers or {} table.insert(timers.tickers, t) return t end,
}
local function RunTimers()
	local list = timers
	timers = { tickers = list.tickers }
	for _, fn in ipairs(list) do fn() end
	for _, t in ipairs(list.tickers or {}) do if not t.dead then t.fn() end end
end
_G.C_Spell = {
	GetSpellName = function(id) return "Spell" .. id end,
	GetSpellTexture = function(id) return 100000 + id end,
	GetSpellLink = function(id) return "[Spell" .. id .. "]" end,
	GetSpellCooldown = function(id)
		if id == 29166 then return { startTime = now - 10, duration = 360 } end
		return { startTime = 0, duration = 0 }
	end,
}
_G.C_Container = { GetItemCooldown = function() return 0, 0, 1 end }
_G.C_ChatInfo = {
	RegisterAddonMessagePrefix = function() return true end,
	SendAddonMessage = function(prefix, msg, channel, target) sent[#sent + 1] = { msg, channel, target } return 0 end,
	SendChatMessage = function(text, kind, _, target) sent[#sent + 1] = { text, kind, target } end,
}
_G.Enum = { SendAddonMessageResult = { Success = 0, NotInGroup = 5, InvalidPrefix = 1, InvalidMessage = 2, TargetOffline = 12, InvalidChatType = 4 } }
_G.C_SpellBook = { IsSpellKnown = function(id) return id == 29166 or id == 9863 or id == 20748 end }
local inGroup, inRaid = false, false
_G.IsInGroup = function() return inGroup end
_G.IsInRaid = function() return inRaid end
_G.GetNumGroupMembers = function() return inRaid and 4 or 0 end
local roster = { { "Tester", "DRUID" }, { "Gromash", "WARRIOR" }, { "Rainsong", "SHAMAN" }, { "Durgan", "HUNTER" } }
_G.GetRaidRosterInfo = function(i) local r = roster[i] return r[1], 0, 1, 60, r[2], r[2], "", true end
_G.UnitName = function(unit) if unit == "player" then return "Tester" end return nil end
_G.UnitClass = function() return "Druid", "DRUID" end
_G.UnitExists = function(unit) return unit == "player" end
_G.UnitIsConnected = function() return true end
_G.UnitIsDeadOrGhost = function() return false end
_G.UnitIsGroupLeader = function() return true end
_G.UnitIsGroupAssistant = function() return false end
_G.UnitIsPlayer = function() return false end
_G.UnitIsFriend = function() return false end
_G.InCombatLockdown = function() return false end
_G.IsShiftKeyDown = function() return false end
_G.PlaySound = function() end
_G.Ambiguate = function(n) return n end
_G.SlashCmdList = {}
_G.RAID_CLASS_COLORS = { DRUID = { r = 1, g = 0.5, b = 0 } }

local ns = {}
local files = {}
for line in io.lines("Cooldowny.toc") do
	if line:match("%.lua$") then files[#files + 1] = line end
end
for _, file in ipairs(files) do
	local chunk = assert(loadfile(file))
	chunk("Cooldowny", ns)
end

local eventFrame
for _, f in ipairs(frames) do if rawget(f, "events") and f.events.ADDON_LOADED then eventFrame = f end end
local function Fire(event, ...) eventFrame.scripts.OnEvent(eventFrame, event, ...) end

Fire("ADDON_LOADED", "Cooldowny")
Fire("PLAYER_LOGIN")
RunTimers()
assert(ns.db and ns.self == "Tester", "login")
print("known entries", #ns.entries)

-- a fresh install starts with a short list and only in raids
local ticked = 0
for _, entry in ipairs(ns.entries) do if ns.IsEnabled(entry.key) then ticked = ticked + 1 end end
assert(ticked == 8, "fresh install ticks 8 spells, not " .. ticked)
for _, key in ipairs({ "soul", "tide", "reck", "kick" }) do assert(not ns.IsEnabled(key), key .. " off on a fresh install") end
assert(ns.db.raidOnly == true and ns.db.spellDefaults == 2, "fresh install defaults")
inGroup = true
assert(not ns.Board.ShouldShow(), "hidden in a party when raid only")
ns.db.raidOnly = false
assert(ns.Board.ShouldShow(), "shown in a party without raid only")
ns.db.raidOnly, inGroup = true, false
ns.db.spells.reck = true -- the demo below checks the offensives block

-- the demo shows a tank with Shield Wall up, and offensive cooldowns
local preview = ns.Model.Preview()
local wall, reck
for _, spell in ipairs(preview.spells) do
	for _, owner in ipairs(spell.owners) do
		if spell.key == "swall" and owner.name == "Gromash" then wall = owner end
	end
	if spell.key == "reck" then reck = spell end
end
assert(wall and wall.activeLeft and wall.activeLeft > 0 and wall.activeLeft <= 10, "Shield Wall active in the demo")
assert(reck, "Recklessness tracked")
assert(ns.byKey.kick and not ns.IsEnabled("kick"), "interrupts are off by default")

-- options and previews with every layout
SlashCmdList.COOLDOWNY("")
for _, id in ipairs(ns.LAYOUTS) do
	ns.db.layout = id
	ns.Fire("CDY_CHANGED")
end
SlashCmdList.COOLDOWNY("") -- close

-- demo with every layout
SlashCmdList.COOLDOWNY("demo")
assert(ns.Demo.on and CooldownyFrame:IsShown(), "demo shows the window")
for _, id in ipairs(ns.LAYOUTS) do
	ns.db.layout = id
	ns.Fire("CDY_CHANGED")
	ns.Board.Render()
	now = now + 7
	RunTimers()
	ns.Board.Render()
end
ns.db.spells.kick, ns.db.spells.cspell = true, true -- interrupts, as their own block, in every layout
for _, id in ipairs(ns.LAYOUTS) do
	ns.db.layout = id
	ns.Board.Render()
end
local m = ns.Model.Live()
assert(m.spells[#m.spells].interrupt, "interrupts come last")
do -- main cooldowns, then the offensives, then the interrupts, each block in one piece
	local rank = { main = 1, offensive = 2, interrupt = 3 }
	local last, seen = 0, {}
	for _, spell in ipairs(m.spells) do
		local r = rank[spell.section or "main"]
		assert(r >= last, "blocks out of order at " .. spell.key)
		last, seen[spell.section or "main"] = r, true
	end
	assert(seen.offensive and seen.interrupt and seen.main, "the demo shows all three blocks")
end
ns.db.spells.kick, ns.db.spells.cspell = nil, nil
ns.db.spellNames = true -- the optional spell names, in every layout
for _, id in ipairs(ns.LAYOUTS) do
	ns.db.layout = id
	ns.Board.Render()
end
ns.db.spellNames = false
ns.Comm.Request("innerv", "Thornbark")
SlashCmdList.COOLDOWNY("demo")
assert(not ns.Demo.on, "demo off")

-- screenshots for the gallery: every step runs, the state comes back
local layoutBefore = ns.db.layout
local shots = 0
_G.Screenshot = function() shots = shots + 1 end
SlashCmdList.COOLDOWNY("shots")
assert(not UIParent:IsShown() and CooldownyFrame:GetParent() ~= UIParent, "shots run on the neutral stage")
for _ = 1, 30 do now = now + 3 RunTimers() end
assert(UIParent:IsShown() and CooldownyFrame:GetParent() == UIParent, "interface back after shots")
assert(shots == #ns.LAYOUTS + 4, "screenshots taken: " .. shots)
assert(not ns.Demo.on and ns.db.layout == layoutBefore, "state restored after shots")
shots = 0
SlashCmdList.COOLDOWNY("gif")
for _ = 1, 100 do now = now + 1 RunTimers() end
assert(shots == 0, "gif mode takes no screenshots: " .. shots)
assert(UIParent:IsShown() and not ns.Demo.on and ns.db.layout == layoutBefore, "state restored after gif")

-- a raid: messages from others
inGroup, inRaid = true, true
Fire("GROUP_ROSTER_UPDATE")
RunTimers()
Fire("CHAT_MSG_ADDON", "Cooldowny", "S1|0|swall:0:1800,lstand:120:600", "RAID", "Gromash")
Fire("CHAT_MSG_ADDON", "Cooldowny", "S1|0|tide:0:300", "RAID", "Rainsong")
Fire("CHAT_MSG_ADDON", "Cooldowny", "H1|642", "RAID", "Gromash")
Fire("CHAT_MSG_ADDON", "Cooldowny", "R1|innerv|Rainsong", "WHISPER", "Gromash")
now = now + 30
RunTimers()
for _, id in ipairs(ns.LAYOUTS) do
	ns.db.layout = id
	ns.Fire("CDY_CHANGED")
	ns.Board.Render()
end
local model = ns.Model.Live()
print("spells shown", #model.spells, "have", model.have, "of", model.total, "missing", #model.missing)
assert(#model.missing == 1 and model.missing[1].name == "Durgan", "Durgan is missing")
assert(ns.Comm.players.Gromash and ns.Comm.players.Gromash.spells.swall, "group member's state stored")
-- strangers and wrong channels are ignored
Fire("CHAT_MSG_ADDON", "Cooldowny", "S1|0|rebirth:0:1800", "WHISPER", "Stranger")
Fire("CHAT_MSG_ADDON", "Cooldowny", "S1|0|rebirth:0:1800", "WHISPER", "Rainsong")
assert(not ns.Comm.players.Stranger, "stranger ignored")
assert(not ns.Comm.players.Rainsong.spells.rebirth, "snapshot by whisper ignored")
-- all returns of GetRaidRosterInfo arrive (class is the 6th)
local roster = ns.Roster()
assert(roster[1] and roster[1].class, "raid roster has classes")
-- keys drop the realm, so a sender "Name-Realm" meets the roster's "Name"
assert(ns.ShortName("Ran Fred-Some Realm") == "Ran Fred", "realm dropped from keys")
Fire("CHAT_MSG_ADDON", "Cooldowny", "S1|0|tide:0:300,eshock:0:6", "RAID", "Rainsong-Otherrealm")
assert(ns.Comm.players.Rainsong and ns.Comm.players.Rainsong.spells.eshock, "sender with realm matches the roster")
-- Forever surnames: UnitName returns the surname as second value
local oldUnitName = _G.UnitName
_G.UnitName = function() return "Ran", "Fred" end
assert(ns.UnitFullName("party1") == "Ran Fred", "surname kept")
_G.UnitName = oldUnitName
ns.Comm.Request("swall", "Gromash")
-- a request goes to the roster name, like Blizzard's whisper menu: the sender's "-suffix" is no target on Forever
Fire("CHAT_MSG_ADDON", "Cooldowny", "S1|0|tide:0:300", "RAID", "Rainsong-Hidden")
do
	local first = #sent + 1
	ns.Comm.Request("tide", "Rainsong")
	local addon, chat
	for i = first, #sent do
		if tostring(sent[i][1]):find("^R1|tide") then addon = sent[i] else chat = sent[i] end
	end
	assert(addon and addon[2] == "WHISPER" and addon[3] == "Rainsong", "R1 to the roster name: " .. tostring(addon and addon[3]))
	assert(chat and chat[2] == "WHISPER" and chat[3] == "Rainsong", "chat whisper to the roster name: " .. tostring(chat and chat[3]))
end
local nudged = ns.Comm.Nudge()
assert(nudged == 1, "nudge Durgan")
local states = 0
for _, s in ipairs(sent) do
	if tostring(s[1]):find("^S1") then states = states + 1 end
	print("sent", s[1], s[2], s[3] or "")
end
assert(states >= 1, "own state sent")

-- the window counts down without rebuilding the model; it rebuilds when data arrives, and once a second
do
	local live, builds = ns.Model.Live, 0
	ns.Model.Live = function(...) builds = builds + 1 return live(...) end
	local tick = CooldownyFrame:GetScript("OnUpdate")
	ns.db.layout = "bars"
	ns.Board.Render()
	builds = 0
	tick(CooldownyFrame, 0.3) -- the first step may rebuild (the data above made the model dirty)
	builds = 0
	now = now + 0.3 tick(CooldownyFrame, 0.3)
	now = now + 0.3 tick(CooldownyFrame, 0.3)
	assert(builds == 0, "countdown steps do not rebuild: " .. builds)
	now = now + 0.5 tick(CooldownyFrame, 0.3)
	assert(builds == 1, "a rebuild once a second: " .. builds)
	builds = 0
	ns.Fire("CDY_DATA")
	now = now + 0.3 tick(CooldownyFrame, 0.3)
	assert(builds == 1, "new data rebuilds at the next step")
	ns.Model.Live = live
	-- Advance moves the times on and re-sorts the owners
	local m = ns.Model.Live()
	local before = {}
	for _, spell in ipairs(m.spells) do for _, o in ipairs(spell.owners) do before[o] = o.left end end
	ns.Model.Advance(m, now + 5)
	for o, left in pairs(before) do
		local want = math.max(0, left - 5)
		assert(math.abs(o.left - want) < 0.001, "Advance moves the time on")
		assert(o.ready == (o.left == 0 and not o.dead), "Advance keeps ready in step")
	end
end

-- the roster is read once and kept until the group changes
do
	local reads, old = 0, _G.GetRaidRosterInfo
	_G.GetRaidRosterInfo = function(...) reads = reads + 1 return old(...) end
	Fire("GROUP_ROSTER_UPDATE")
	reads = 0
	ns.Roster() ns.Roster()
	assert(ns.InRoster("Gromash") and not ns.InRoster("Stranger"), "name set of the roster")
	assert(reads <= 4, "the roster is read once: " .. reads)
	reads = 0
	Fire("GROUP_ROSTER_UPDATE")
	ns.Roster()
	assert(reads == 4, "a roster change reads it again: " .. reads)
	reads = 0
	now = now + 3
	ns.Roster()
	assert(reads == 4, "an old roster is read again: " .. reads)
	_G.GetRaidRosterInfo = old
end

-- a spell on charges (Rebirth in some clients): the recharge counts as its cooldown
do
	_G.C_Spell.GetSpellCharges = function(id)
		if id == 20748 then return { currentCharges = 0, maxCharges = 1, cooldownStartTime = now - 100, cooldownDuration = 1200 } end
		return nil
	end
	Fire("SPELL_UPDATE_COOLDOWN")
	RunTimers()
	local me = ns.Comm.players[ns.self]
	assert(me and me.spells.rebirth and me.spells.rebirth.readyAt > now + 1000, "charge recharge read as cooldown")
	_G.C_Spell.GetSpellCharges = nil
end
-- /cd log records sends, receipts, fights and restrictions; tools/comm_report.lua reads the saved file
do
	local lockdown = false
	local start = 1800000000
	_G.GetServerTime = function() return start + math.floor(now) end
	_G.GetInstanceInfo = function() return "Onyxia's Lair", "raid", 9, "40 Player", 40, 0, false, 249 end
	_G.C_ChatInfo.InChatMessagingLockdown = function() return lockdown end
	_G.Enum.AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 }
	_G.C_RestrictedActions = { IsAddOnRestrictionActive = function(kind) return kind == 1 and lockdown end }
	local t0 = now
	SlashCmdList.COOLDOWNY("log")
	assert(ns.Probe.On() and #ns.db.probe.sessions == 1, "recording started")
	Fire("ENCOUNTER_START", 1084, "Onyxia", 9, 40)
	Fire("PLAYER_REGEN_DISABLED")
	now = now + 5
	Fire("CHAT_MSG_ADDON", "Cooldowny", "S1|0|tide:0:300", "RAID", "Rainsong")
	lockdown = true
	now = now + 1
	RunTimers() -- the poll sees the lockdown
	local send = _G.C_ChatInfo.SendAddonMessage
	_G.C_ChatInfo.SendAddonMessage = function() return 11 end -- AddOnMessageLockdown
	ns.Comm.SendState()
	_G.C_ChatInfo.SendAddonMessage = send
	now = now + 20
	lockdown = false
	RunTimers()
	Fire("ENCOUNTER_END", 1084, "Onyxia", 9, 40, 1)
	Fire("PLAYER_REGEN_ENABLED")
	now = now + 40
	SlashCmdList.COOLDOWNY("log")
	assert(not ns.Probe.On(), "recording stopped")
	local kinds = {}
	for _, e in ipairs(ns.db.probe.sessions[1].entries) do kinds[e[2]] = (kinds[e[2]] or 0) + 1 end
	for _, k in ipairs({ "zone", "enc+", "enc-", "recv", "send", "state", "combat", "stop" }) do
		assert(kinds[k], "recorded " .. k)
	end
	-- the saved variables as the game writes them, and a second raider's file
	local function Lua(v)
		if type(v) == "string" then return ("%q"):format(v) end
		if type(v) ~= "table" then return tostring(v) end
		local parts = {}
		for k, x in pairs(v) do parts[#parts + 1] = "[" .. Lua(k) .. "] = " .. Lua(x) end
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	local function Save(path, db)
		local f = assert(io.open(path, "w"))
		f:write("CooldownyDB = ", Lua(db), "\n")
		f:close()
	end
	local mine, theirs = "tests/probe_mine.tmp.lua", "tests/probe_theirs.tmp.lua"
	Save(mine, ns.db)
	Save(theirs, { probe = { on = false, sessions = { { player = "Rainsong", server = start + math.floor(t0),
		t0 = 0, entries = { { 5, "send", "S1", "RAID", 0 }, { 30, "send", "S1", "RAID", 0 }, { 66, "stop" } } } } } })
	local pipe = assert(io.popen("luajit tools/comm_report.lua " .. mine .. " " .. theirs))
	local report = pipe:read("*a")
	pipe:close()
	os.remove(mine)
	os.remove(theirs)
	print(report)
	assert(report:find("Onyxia %(encounter 1084%)"), "report names the fight")
	assert(report:find("HELD BACK: 1 sends refused"), "report sees the refused send")
	assert(report:find("Encounter 0:20"), "report measures the restriction")
	assert(report:find("Rainsong %-> Tester: 1 of 2 messages arrived %(in boss fights 0 of 0%)"), "report matches the two files")
end

-- an install from 0.2.1 or older keeps the spells that were ticked by default then
_G.CooldownyDB = { layout = "tray", spells = { tranq = false } }
Fire("ADDON_LOADED", "Cooldowny")
assert(ns.IsEnabled("reck") and ns.IsEnabled("bop") and not ns.IsEnabled("tranq"), "old defaults kept")
assert(not ns.IsEnabled("kick") and ns.db.spellDefaults == 2, "old install migrated once")
print("OK")
