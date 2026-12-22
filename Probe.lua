-- Probe: `/cd log` records what the client does with addon messages, to find out whether Forever holds them back
-- in boss encounters, and for bug reports. While it runs, every send (with the result the client gave), every
-- CooldownY message that arrives, the own group echo, encounter start and end, combat, zone changes and the addon
-- restrictions (ADDON_RESTRICTION_STATE_CHANGED, C_RestrictedActions, C_ChatInfo.InChatMessagingLockdown) go
-- into CooldownyDB.probe. The game writes the file at logout or /reload; `luajit tools/comm_report.lua <file>`
-- reads it. Off by default; a recording survives a reload and starts a new session there.
local ADDON, ns = ...
local L = ns.L
local Try, Plain = ns.Try, ns.Plain

local Probe = {}
ns.Probe = Probe

local MAX_ENTRIES = 30000 -- per session; a raid night with 40 players writes a few thousand
local MAX_SESSIONS = 10
local POLL = 0.5 -- seconds between looks at the restriction state
-- AddOnRestrictionType names in Forever 1.60.1 (RestrictedActionsConstantsDocumentation.lua)
local RESTRICTIONS = { "Combat", "Encounter", "ChallengeMode", "PvPMatch", "Map", "Chat" }

local session -- the running session, or nil
local ticker
local polled = {} -- [name] = last value the poll saw
local fight -- counts for the chat line at the end of an encounter
local groupSize

-- A value as it can be stored: secrets and nil become words, so an entry has no holes
local function Value(v)
	if ns.IsSecret(v) then return "secret" end
	if v == nil then return "nil" end
	local kind = type(v)
	if kind == "number" or kind == "string" or kind == "boolean" then return v end
	return kind
end

-- One entry: { seconds since the session started, kind, values... }
local function Add(kind, ...)
	if not session then return end
	local entries = session.entries
	if #entries >= MAX_ENTRIES then
		if not session.full then
			session.full = true
			ns.Print(L["The recording is full (%d entries) and has stopped."]:format(MAX_ENTRIES))
		end
		return
	end
	local entry = { math.floor((GetTime() - session.t0) * 100 + 0.5) / 100, kind }
	for i = 1, select("#", ...) do entry[#entry + 1] = Value((select(i, ...))) end
	entries[#entries + 1] = entry
end

local function Poll()
	local now = {}
	if C_ChatInfo then now.ChatLockdown = Value(Try(C_ChatInfo.InChatMessagingLockdown)) end
	local types = Enum and Enum.AddOnRestrictionType
	if C_RestrictedActions and types then
		for _, name in ipairs(RESTRICTIONS) do
			if types[name] ~= nil then
				now[name] = Value(Try(C_RestrictedActions.IsAddOnRestrictionActive, types[name]))
			end
		end
	end
	for _, name in ipairs({ "ChatLockdown", unpack(RESTRICTIONS) }) do
		local value = now[name]
		if value ~= nil and polled[name] ~= value then
			polled[name] = value
			Add("state", name, value)
		end
	end
end

local function Zone()
	local name, kind, difficulty, _, maxPlayers, _, _, instanceID = Try(GetInstanceInfo)
	Add("zone", name, kind, difficulty, maxPlayers, instanceID)
end

local function Group()
	local size = ns.InGroup() and (Plain(Try(GetNumGroupMembers)) or 0) or 0
	if size ~= groupSize then
		groupSize = size
		Add("group", ns.InRaid() and "raid" or (size > 0 and "party" or "solo"), size)
	end
end

local function Start()
	local version, build = Try(GetBuildInfo)
	local addonVersion = C_AddOns and Try(C_AddOns.GetAddOnMetadata, ADDON, "Version")
	session = {
		player = ns.self, server = Plain(Try(GetServerTime)), t0 = GetTime(), entries = {},
		client = Plain(version) and (Plain(version) .. "." .. tostring(Plain(build))) or nil,
		addon = Plain(addonVersion),
	}
	local store = ns.db.probe
	store.sessions[#store.sessions + 1] = session
	while #store.sessions > MAX_SESSIONS do table.remove(store.sessions, 1) end
	polled, groupSize, fight = {}, nil, nil
	if ticker then ticker:Cancel() end
	ticker = C_Timer.NewTicker(POLL, Poll)
	Zone()
	Group()
	Poll()
end

local function Stop()
	if ticker then ticker:Cancel() end
	ticker = nil
	Add("stop")
	session, fight = nil, nil
end

function Probe.On() return session ~= nil end

-- /cd log: on and off; /cd log clear: off, and the recordings deleted
function Probe.Command(arg)
	local store = ns.db.probe
	if arg == "clear" then
		Stop()
		store.on, store.sessions = false, {}
		ns.Print(L["Recordings deleted."])
	elseif store.on then
		local count = session and #session.entries or 0
		Stop()
		store.on = false
		ns.Print(L["Recording off: %d entries. The game saves them at logout or /reload; tools/comm_report.lua reads them."]:format(count))
	else
		store.on = true
		Start()
		ns.Print(L["Recording on. Addon messages, boss fights and restrictions are written down until you type /cd log again."])
	end
end

ns.On("CDY_READY", function()
	local store = ns.db.probe
	if type(store) ~= "table" or type(store.sessions) ~= "table" then
		store = { on = false, sessions = {} }
		ns.db.probe = store
	end
	if store.on then Start() end
end)

-- Comm fires this after every SendAddonMessage with the result the client gave
ns.On("CDY_SENT", function(_, msg, channel, result)
	if not session then return end
	Add("send", type(msg) == "string" and msg:sub(1, 2) or msg, channel, result)
	result = Plain(result)
	if fight and result ~= 0 and result ~= true then fight.held = fight.held + 1 end
end)

ns.On("CHAT_MSG_ADDON", function(_, prefix, text, channel, sender)
	if not session or Plain(prefix) ~= ns.Comm.PREFIX then return end
	text = Plain(text)
	local name = ns.ShortName(sender)
	local own = name ~= nil and name == ns.self
	Add(own and "echo" or "recv", own and "" or name, type(text) == "string" and text:sub(1, 2) or text, channel)
	if fight and not own then fight.received = fight.received + 1 end
end)

ns.On("ENCOUNTER_START", function(_, id, name, difficulty, size)
	if not session then return end
	Add("enc+", id, name, difficulty, size)
	fight = { name = Plain(name), received = 0, held = 0 }
end)

ns.On("ENCOUNTER_END", function(_, id, name, difficulty, size, success)
	if not session then return end
	Add("enc-", id, name, difficulty, size, success)
	if fight then
		ns.Print(L["%s: %d messages from the group arrived during the fight, %d of your sends were held back."]:format(
			fight.name or "?", fight.received, fight.held))
	end
	fight = nil
end)

ns.On("ADDON_RESTRICTION_STATE_CHANGED", function(_, kind, state) Add("restrict", kind, state) end)
ns.On("PLAYER_REGEN_DISABLED", function() Add("combat", true) end)
ns.On("PLAYER_REGEN_ENABLED", function() Add("combat", false) end)
ns.On("PLAYER_ENTERING_WORLD", function() if session then Zone() end end)
ns.On("ZONE_CHANGED_NEW_AREA", function() if session then Zone() end end)
ns.On("GROUP_ROSTER_UPDATE", function() if session then Group() end end)
