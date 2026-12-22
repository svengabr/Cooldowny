-- Cooldowny: raid cooldown tracker for WoW: Forever.
--
-- Core: namespace, helpers, saved variables, the spell list, the group roster, events and the slash command.
--
-- Everyone in the raid runs the addon. Each client reads only its own cooldowns and sends them to the group
-- (Comm.lua); the raid leader's client collects them and draws one of three layouts (Board.lua). Nobody's
-- cooldowns are guessed: who does not run the addon is listed as missing instead.
local ADDON, ns = ...
Cooldowny = ns

local L = ns.L

ns.MAX_CUSTOM = 12

local DEFAULTS = {
	enabled = true,
	layout = "ready", -- "ready", "tray", "columns" or "bars" (ns.LAYOUTS)
	showLead = true, -- show the window when the player is raid leader or assist (party: leader)
	showOther = false, -- show it otherwise too
	raidOnly = true, -- only in a raid group, not in a 5-player party
	hideOoc = false,
	locked = false,
	showHeader = true, -- title line of the window
	showMissing = true,
	allowRequests = true,
	sound = true,
	whisper = true, -- send a request as a chat whisper too
	scale = 100,
	bgAlpha = 55, -- window background opacity in percent
	spellNames = false, -- Ready board and Spell columns: spell names next to the icons
	soonRows = 6, -- Ready board: rows of the Coming up list
	iconSize = 36, -- Icon tray
	perRow = 8, -- Icon tray
	hoverOpen = false, -- Icon tray: open the owner list on mouseover
	quickRequest = false, -- Icon tray: a click on an icon requests from the first ready player
	hideWaiting = false, -- Spell columns and Bars: only ready players
	colPerRow = 6, -- Spell columns
	colWidth = 100, -- Spell columns
	barWidth = 150, -- Bars
	barHeight = 16, -- Bars
	barTwoCols = false, -- Bars: split the list into two columns
	x = 220, y = 260, -- top-left corner of the window, from the screen centre
	anchor = 2, -- 2: x/y are the top-left corner (1 was the centre)
	spells = {}, -- [key] = true/false, overrides the default
	spellDefaults = 2, -- which set of default spells this install started with (see OLD_DEFAULTS)
	custom = {}, -- list of { id = number }
	learned = {}, -- [key] = seconds: durations the game reported for the player's own spells
}

ns.LAYOUTS = { "ready", "tray", "columns", "bars" }

-- Up to 0.2.1 these spells were ticked by default. Installs from then keep them ticked; fresh installs
-- start with the short list in Data.lua.
local OLD_DEFAULTS = { "rebirth", "soul", "innerv", "tranq", "tide", "bop", "loh", "di", "fward", "pi", "swall",
	"lstand", "cshout", "croar", "frenzy", "reck", "dwish", "apower", "arush", "rfire" }

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------

local issecretvalue = issecretvalue or function() return false end

-- The value, or nil when the client hands it out as a secret (an addon may show those but not look at them)
function ns.Plain(value)
	if issecretvalue(value) then return nil end
	return value
end

local function Pass(ok, ...)
	if ok then return ... end
	return nil
end

-- Calls an API function and passes all its returns on; nil when it is missing or errors
function ns.Try(func, ...)
	if type(func) ~= "function" then return nil end
	return Pass(pcall(func, ...))
end

-- True for a value the client keeps secret: it must not be compared or tested, not even against nil
function ns.IsSecret(value)
	return issecretvalue(value) == true
end
local Try, Plain = ns.Try, ns.Plain

function ns.Print(...)
	print("|cffffd100CooldownY|r:", ...)
end

-- 1:05, 9:59, then whole minutes (41m), then hours
function ns.FormatTime(seconds)
	if seconds >= 5940 then return ("%dh"):format(math.floor(seconds / 3600 + 0.5)) end
	if seconds >= 600 then return ("%dm"):format(math.ceil(seconds / 60)) end
	seconds = math.ceil(seconds)
	return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

local FALLBACK_COLORS = {
	DRUID = { 1, 0.49, 0.04 }, PALADIN = { 0.96, 0.55, 0.73 }, PRIEST = { 1, 1, 1 }, SHAMAN = { 0, 0.44, 0.87 },
	WARLOCK = { 0.53, 0.53, 0.93 }, WARRIOR = { 0.78, 0.61, 0.43 }, ROGUE = { 1, 0.96, 0.41 },
	MAGE = { 0.25, 0.78, 0.92 }, HUNTER = { 0.67, 0.83, 0.45 },
}

function ns.ClassColor(classFile)
	local colors = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile or ""]
	if colors then return colors.r, colors.g, colors.b end
	local c = FALLBACK_COLORS[classFile or ""]
	if c then return c[1], c[2], c[3] end
	return 0.8, 0.8, 0.8
end

-- The key of a player: the name without the realm. The roster (GetUnitName) has no realm, while addon messages
-- name the sender with a "-suffix", so both must drop it to meet. Whispers go to this key too, like Blizzard's
-- whisper menu ("First Surname"). nil for secret, empty or not yet loaded names.
function ns.ShortName(name)
	name = Plain(name)
	if type(name) ~= "string" or name == "" or name == UNKNOWNOBJECT then return nil end
	if Ambiguate then
		local short = Plain(Try(Ambiguate, name, "none"))
		if type(short) == "string" and short ~= "" then name = short end
	end
	return (name:gsub("%-.*$", ""))
end

-- The full name of a unit. Forever characters have a surname: UnitName returns it as the second value (not the
-- realm), so "Ran Fred" would become "Ran". Blizzard's GetUnitName(unit, true) joins both like the unit frames.
local function SurnameSeparator()
	local consts = Constants and Constants.CharacterNameSeparatorConsts
	return consts and Plain(consts.CHARACTERNAME_SURNAME_SEPARATOR) or " "
end

function ns.UnitFullName(unit)
	if GetUnitName then
		local full = Plain(Try(GetUnitName, unit, true))
		if type(full) == "string" and full ~= "" then return ns.ShortName(full) end
	end
	local name, surname = Try(UnitName, unit)
	name, surname = Plain(name), Plain(surname)
	if type(name) == "string" and type(surname) == "string" and surname ~= "" then
		name = name .. SurnameSeparator() .. surname
	end
	return ns.ShortName(name)
end

-- The name to draw: realm cut off, marked with * like Blizzard's own frames
function ns.DisplayName(name)
	if type(name) ~= "string" then return "" end
	local short = name:match("^([^%-]+)%-")
	return short and (short .. "*") or name
end

function ns.SpellName(id)
	if not (C_Spell and C_Spell.GetSpellName) then return nil end
	local name = Plain(Try(C_Spell.GetSpellName, id))
	if type(name) == "string" and name ~= "" then return name end
	return nil
end

function ns.SpellTexture(id)
	if not (C_Spell and C_Spell.GetSpellTexture) then return nil end
	return Plain(Try(C_Spell.GetSpellTexture, id))
end

function ns.SpellLink(id)
	if C_Spell and C_Spell.GetSpellLink then
		local link = Plain(Try(C_Spell.GetSpellLink, id))
		if type(link) == "string" and link ~= "" then return link end
	end
	return ns.SpellName(id)
end

local function MergeDefaults(dst, src)
	for key, value in pairs(src) do
		if type(value) == "table" then
			if type(dst[key]) ~= "table" then dst[key] = {} end
		elseif dst[key] == nil then
			dst[key] = value
		end
	end
end

-------------------------------------------------------------------------------
-- Events: a small bus, so every file can listen without a frame of its own
-------------------------------------------------------------------------------

local eventFrame = CreateFrame("Frame")
local handlers = {}

function ns.On(event, fn)
	if not handlers[event] then
		handlers[event] = {}
		if not event:find("^CDY_") then pcall(eventFrame.RegisterEvent, eventFrame, event) end
	end
	table.insert(handlers[event], fn)
end

function ns.Fire(event, ...)
	for _, fn in ipairs(handlers[event] or {}) do
		local ok, err = pcall(fn, event, ...)
		if not ok and geterrorhandler then geterrorhandler()(err) end
	end
end

eventFrame:SetScript("OnEvent", function(_, event, ...) ns.Fire(event, ...) end)

-------------------------------------------------------------------------------
-- Spell list
-------------------------------------------------------------------------------

ns.entries = {} -- every spell, built-in first, then the player's own
ns.byKey = {}
ns.keyOfSpell = {} -- [spell id] = key, for every rank and cast id

-- Key of a custom spell; its id is part of the key, so other clients understand it
function ns.CustomKey(id) return "i" .. id end

function ns.IsEnabled(key)
	local saved = ns.db.spells[key]
	if saved ~= nil then return saved end
	local entry = ns.byKey[key]
	if not entry or entry.foreign then return false end
	return entry.custom == true or entry.default == true
end

function ns.SetEnabled(key, enabled)
	ns.db.spells[key] = enabled and true or false
	ns.Fire("CDY_CHANGED")
end

-- An entry for a spell id that is not in the list: an own spell of the player, or one another client reports
local function CustomEntry(id)
	return {
		key = ns.CustomKey(id), custom = true, ids = { id }, group = "custom",
		label = ns.SpellName(id) or ("#" .. id), icon = ns.SpellTexture(id) or "Interface\\Icons\\INV_Misc_QuestionMark",
		base = 0,
	}
end

function ns.BuildIndex()
	local entries, byKey, keyOf = {}, {}, {}
	for _, def in ipairs(ns.Spells) do
		local entry = { key = def.key, group = def.group, class = def.class, default = def.default, base = def.base,
			active = def.active,
			ids = {}, items = def.items, casts = def.casts }
		for _, id in ipairs(def.ids) do
			-- ids the client does not know are left out: Forever dropped or renumbered some classic spells
			if ns.SpellName(id) then
				entry.ids[#entry.ids + 1] = id
				keyOf[id] = def.key
			end
		end
		for _, id in ipairs(def.casts or {}) do keyOf[id] = def.key end
		local labelId = def.label or entry.ids[1]
		if labelId then
			entry.label = ns.SpellName(labelId) or def.name
			local texture = ns.SpellTexture(labelId)
			entry.icon = texture or ("Interface\\Icons\\" .. def.icon)
			entry.iconFromClient = texture ~= nil
			entry.linkId = labelId
			entries[#entries + 1] = entry
			byKey[def.key] = entry
		end
	end
	for _, custom in ipairs(ns.db.custom) do
		local key = ns.CustomKey(custom.id)
		if not byKey[key] and not keyOf[custom.id] then
			local entry = CustomEntry(custom.id)
			entry.linkId = custom.id
			keyOf[custom.id] = key
			entries[#entries + 1] = entry
			byKey[key] = entry
		end
	end
	ns.entries, ns.byKey, ns.keyOfSpell = entries, byKey, keyOf
end

-- The icon of an entry. The client may not have a spell's data at login (then the fallback file name stands
-- in); asked again until it answers.
function ns.EntryIcon(entry)
	if not entry.iconFromClient and entry.linkId then
		local texture = ns.SpellTexture(entry.linkId)
		if texture then entry.icon, entry.iconFromClient = texture, true end
	end
	return entry.icon
end

-- The entry of a key another client sent; custom keys of other players get an entry on the fly
function ns.Entry(key)
	local entry = ns.byKey[key]
	if entry then return entry end
	local id = type(key) == "string" and tonumber(key:match("^i(%d+)$"))
	if not id or not ns.SpellName(id) then return nil end
	entry = CustomEntry(id)
	entry.linkId = id
	entry.foreign = true -- not in the player's own list: shown only when ticked there
	ns.byKey[key] = entry
	return entry
end

-- Adds an own spell by id. Returns its name on success, or nil and a message.
function ns.AddCustom(text)
	text = strtrim(text or "")
	if text == "" then return nil end
	local id = tonumber(text)
	if not id then return nil, L["Please enter a spell ID (a number)."] end
	id = math.floor(id)
	local name = ns.SpellName(id)
	if not name then return nil, L["There is no spell with ID %d in this client."]:format(id) end
	if ns.keyOfSpell[id] and not (ns.byKey[ns.CustomKey(id)] or {}).foreign then
		return nil, L["%s is already in the list."]:format(name)
	end
	if #ns.db.custom >= ns.MAX_CUSTOM then return nil, L["The list is full (%d own spells)."]:format(ns.MAX_CUSTOM) end
	table.insert(ns.db.custom, { id = id })
	ns.byKey[ns.CustomKey(id)] = nil
	ns.db.spells[ns.CustomKey(id)] = true
	ns.BuildIndex()
	ns.Fire("CDY_SPELLS")
	return name
end

function ns.RemoveCustom(key)
	for index, custom in ipairs(ns.db.custom) do
		if ns.CustomKey(custom.id) == key then
			table.remove(ns.db.custom, index)
			ns.db.spells[key] = nil
			ns.byKey[key] = nil
			ns.BuildIndex()
			ns.Fire("CDY_SPELLS")
			return true
		end
	end
	return false
end

function ns.CustomIds()
	local ids = {}
	for _, custom in ipairs(ns.db.custom) do ids[#ids + 1] = custom.id end
	return ids
end

-------------------------------------------------------------------------------
-- Group
-------------------------------------------------------------------------------

function ns.InGroup() return Plain(Try(IsInGroup)) == true end
function ns.InRaid() return Plain(Try(IsInRaid)) == true end

-- True when the name is in the group right now
function ns.InRoster(name, roster)
	if not roster then
		ns.Roster()
		return ns.rosterNames[name] == true
	end
	for _, member in ipairs(roster) do
		if member.name == name then return true end
	end
	return false
end

-- Raid leader or assist; in a party the leader
function ns.IsLead()
	if not ns.InGroup() then return false end
	if Plain(Try(UnitIsGroupLeader, "player")) == true then return true end
	return ns.InRaid() and Plain(Try(UnitIsGroupAssistant, "player")) == true
end

-- Same rule as Blizzard_CooldownBroadcaster: an instance group without a home group talks in INSTANCE_CHAT
function ns.GroupChannel()
	local channel = ns.InRaid() and "RAID" or (ns.InGroup() and "PARTY" or nil)
	if channel and LE_PARTY_CATEGORY_INSTANCE and Plain(Try(IsInGroup, LE_PARTY_CATEGORY_INSTANCE)) == true
		and Plain(Try(IsInGroup, LE_PARTY_CATEGORY_HOME)) ~= true then
		channel = "INSTANCE_CHAT"
	end
	return channel
end

-- The group's members: list of { name, class, online, unit }. Names the client keeps secret are skipped.
local function ReadRoster()
	local list = {}
	if ns.InRaid() then
		for i = 1, Try(GetNumGroupMembers) or 0 do
			local name, _, _, _, _, classFile, _, online = Try(GetRaidRosterInfo, i)
			-- the unit's full name (with surname) wins; the roster name may be the first name only
			name = ns.UnitFullName("raid" .. i) or ns.ShortName(name)
			if name then
				list[#list + 1] = { name = name, class = Plain(classFile), online = Plain(online) ~= false, unit = "raid" .. i }
			end
		end
	elseif ns.InGroup() then
		local units = { "player", "party1", "party2", "party3", "party4" }
		for _, unit in ipairs(units) do
			if Plain(Try(UnitExists, unit)) == true then
				local name = ns.UnitFullName(unit)
				local _, classFile = Try(UnitClass, unit)
				if name then
					list[#list + 1] = { name = name, class = Plain(classFile), online = Plain(Try(UnitIsConnected, unit)) ~= false, unit = unit }
				end
			end
		end
	end
	return list
end

-- Reading the roster costs a few protected API calls per member, and the window, the missing list and every
-- addon message ask for it: it is read once and kept until the group changes. The age limit covers a change
-- without an event of its own (a name the client hid for a moment while zoning).
local ROSTER_MAX_AGE = 2
local rosterList, rosterAt
ns.rosterNames = {} -- [name] = true, for the members in ns.Roster()

-- Callers share the list: read it, never change it
function ns.Roster()
	local now = GetTime()
	if not rosterList or now - rosterAt > ROSTER_MAX_AGE or now < rosterAt then
		rosterList, rosterAt = ReadRoster(), now
		local names = {}
		for _, m in ipairs(rosterList) do names[m.name] = true end
		ns.rosterNames = names
	end
	return rosterList
end

function ns.ForgetRoster() rosterList = nil end

local function GroupUnit(unit)
	unit = Plain(unit)
	return type(unit) == "string" and (unit == "player" or unit:find("^raid%d") or unit:find("^party%d")) ~= nil
end
-- registered here, before Comm and Board, so their handlers of the same events read the new roster
ns.On("GROUP_ROSTER_UPDATE", ns.ForgetRoster)
ns.On("PLAYER_ENTERING_WORLD", ns.ForgetRoster)
ns.On("UNIT_CONNECTION", function(_, unit) if GroupUnit(unit) then ns.ForgetRoster() end end)
ns.On("UNIT_NAME_UPDATE", function(_, unit) if GroupUnit(unit) then ns.ForgetRoster() end end)

-------------------------------------------------------------------------------
-- Slash command
-------------------------------------------------------------------------------

local function Help()
	ns.Print(L["Commands:"])
	print("  /cd - " .. L["open the options"])
	print("  /cd demo - " .. L["start or stop the demo mode"])
	print("  /cd show | hide - " .. L["show or hide the window"])
	print("  /cd lock - " .. L["lock or unlock the window"])
	print("  /cd reset - " .. L["reset the position"])
	print("  /cd missing - " .. L["list group members without CooldownY"])
	print("  /cd shots - " .. L["take screenshots of the demo for the addon page"])
	print("  /cd gif - " .. L["show the demo for a screen recording (animated GIF)"])
	print("  /cd log | log clear - " .. L["record addon messages in boss fights for a report, or delete the recordings"])
end

SLASH_COOLDOWNY1 = "/cd"
SLASH_COOLDOWNY2 = "/cdy"
SLASH_COOLDOWNY3 = "/cooldowny"
SlashCmdList.COOLDOWNY = function(msg)
	local cmd = strlower(strtrim(msg or ""))
	if cmd == "" or cmd == "options" or cmd == "config" then
		ns.ToggleOptions()
	elseif cmd == "demo" or cmd == "test" then
		ns.SetDemo(not ns.Demo.on)
	elseif cmd == "show" then
		ns.db.enabled = true
		ns.Print(L["Window shown (when it is meant to be: see the options)."])
		ns.Fire("CDY_CHANGED")
	elseif cmd == "hide" then
		ns.db.enabled = false
		ns.Print(L["Window hidden. Type /cd show to bring it back."])
		ns.Fire("CDY_CHANGED")
	elseif cmd == "lock" then
		ns.db.locked = not ns.db.locked
		ns.Print(ns.db.locked and L["Window locked."] or L["Window unlocked. Hold Shift and drag to move it."])
		ns.Fire("CDY_CHANGED")
	elseif cmd == "reset" then
		ns.ResetPosition()
		ns.Print(L["Position reset."])
	elseif cmd == "shots" or cmd == "screenshots" then
		ns.Shots.Run()
	elseif cmd == "gif" then
		ns.Shots.Run("gif")
	elseif cmd == "log" or cmd == "log clear" then
		ns.Probe.Command(cmd:match("^log (%a+)$"))
	elseif cmd == "missing" then
		local missing = ns.Comm.Missing()
		if #missing == 0 then
			ns.Print(L["Everyone in the group runs CooldownY."])
		else
			local names = {}
			for _, m in ipairs(missing) do names[#names + 1] = m.name end
			ns.Print(L["Without CooldownY: %s"]:format(table.concat(names, ", ")))
		end
	else
		Help()
	end
end

function ns.ResetPosition()
	ns.db.x, ns.db.y = DEFAULTS.x, DEFAULTS.y
	ns.Fire("CDY_POSITION")
end

-------------------------------------------------------------------------------
-- Start
-------------------------------------------------------------------------------

ns.On("ADDON_LOADED", function(_, name)
	if name ~= ADDON then return end
	if type(CooldownyDB) ~= "table" then CooldownyDB = {} end
	local savedAnchor = CooldownyDB.anchor -- read before the defaults fill it in
	if next(CooldownyDB) ~= nil and CooldownyDB.spellDefaults == nil then
		if type(CooldownyDB.spells) ~= "table" then CooldownyDB.spells = {} end
		for _, key in ipairs(OLD_DEFAULTS) do
			if CooldownyDB.spells[key] == nil then CooldownyDB.spells[key] = true end
		end
	end
	MergeDefaults(CooldownyDB, DEFAULTS)
	for index = #CooldownyDB.custom, 1, -1 do
		local custom = CooldownyDB.custom[index]
		if type(custom) ~= "table" or type(custom.id) ~= "number" then table.remove(CooldownyDB.custom, index) end
	end
	local valid = false
	for _, id in ipairs(ns.LAYOUTS) do if CooldownyDB.layout == id then valid = true end end
	if not valid then CooldownyDB.layout = DEFAULTS.layout end
	if savedAnchor ~= DEFAULTS.anchor then -- the saved centre means nothing as a corner: start over
		CooldownyDB.x, CooldownyDB.y, CooldownyDB.anchor = DEFAULTS.x, DEFAULTS.y, DEFAULTS.anchor
	end
	-- numbers the sliders set, kept in their range so a broken file cannot divide by zero
	local RANGES = { scale = { 60, 150 }, soonRows = { 0, 15 }, iconSize = { 24, 56 }, perRow = { 4, 16 },
		colPerRow = { 3, 10 }, colWidth = { 70, 150 }, bgAlpha = { 0, 100 }, barWidth = { 100, 220 },
		barHeight = { 12, 24 } }
	for key, range in pairs(RANGES) do
		local value = tonumber(CooldownyDB[key]) or DEFAULTS[key]
		CooldownyDB[key] = math.min(range[2], math.max(range[1], math.floor(value)))
	end
	ns.db = CooldownyDB
end)

ns.On("PLAYER_LOGIN", function()
	ns.self = ns.UnitFullName("player")
	local _, classFile = Try(UnitClass, "player")
	ns.selfClass = Plain(classFile)
	ns.BuildIndex()
	ns.Fire("CDY_READY")
end)
