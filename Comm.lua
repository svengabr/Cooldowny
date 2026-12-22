-- Addon messages: every client reports its own cooldowns, the viewer collects them, requests go to the owner.
--
--   H1|<ids>               to the group: "send me your state"; ids = the sender's own spell ids (comma list)
--   S1|<dead>|k:rem:dur,.. to the group: full snapshot of the sender's tracked spells, also when empty
--   R1|<key>|<target>      whisper to the owner: please use this cooldown (target may be empty)
--
-- The Forever client can hold back addon messages (AddOnMessageLockdown, throttles): a snapshot that did
-- not go out stays due and is sent again every few seconds and when combat ends. The viewer keeps counting
-- down what it already knows, so a late message only matters for casts made during the lockdown.
local _, ns = ...
local L = ns.L
local Try, Plain = ns.Try, ns.Plain

local Comm = {}
ns.Comm = Comm

local PREFIX = "Cooldowny"
Comm.PREFIX = PREFIX
local RESEND = 3 -- seconds between tries of a snapshot that did not go out
local ASK_TIME = 10 -- seconds a requested name stays marked
local NUDGE_AGAIN = 300 -- seconds before the same player is asked again to install the addon
local GRACE = 8 -- seconds a member may take to answer before he counts as missing

Comm.players = {} -- [name] = { spells = { [key] = { readyAt, dur } }, dead, seen }

-------------------------------------------------------------------------------
-- Sending
-------------------------------------------------------------------------------

local function Send(msg, channel, target)
	if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) or not channel then return false, true end
	local result = Try(C_ChatInfo.SendAddonMessage, PREFIX, msg, channel, target)
	ns.Fire("CDY_SENT", msg, channel, result) -- for the recording of /cd log (Probe.lua)
	if result == 0 or result == true then return true end
	local codes = Enum and Enum.SendAddonMessageResult
	local hopeless = codes and (result == codes.NotInGroup or result == codes.InvalidPrefix
		or result == codes.InvalidMessage or result == codes.TargetOffline or result == codes.InvalidChatType)
	return false, hopeless == true
end

-- Forever blocks chat messages in encounters and on some maps; the send then fails without an error
function Comm.ChatLocked()
	local locked = C_ChatInfo and Try(C_ChatInfo.InChatMessagingLockdown)
	return Plain(locked) == true or ns.IsSecret(locked)
end

local function Whisper(text, name)
	local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
	if not send or Comm.ChatLocked() then return false end
	local ok = pcall(send, text, "WHISPER", nil, name)
	return ok
end

-------------------------------------------------------------------------------
-- Reporter: the player's own cooldowns
-------------------------------------------------------------------------------

local known = {} -- list of { key, id, entry }: the tracked spells the player has
local state = {} -- [key] = { readyAt, dur }
local lastSent -- [key] = readyAt of the last snapshot that went out
local lastDead
local lastSentAt = 0 -- when a snapshot last went out
local HEARTBEAT = 60 -- seconds: a snapshot goes out at least this often while in a group
local due = false
local extraIds = {} -- [id] = true: own spells of viewers, reported for this session
local dead = false

-- C_SpellBook.IsSpellKnown is what Forever has (Blizzard's own cooldown broadcaster uses it); the old globals
-- IsPlayerSpell and IsSpellKnown only exist when Blizzard's deprecated spellbook addon is loaded
local function IsKnown(id)
	local book = C_SpellBook
	local yes = book and Plain(Try(book.IsSpellKnown, id))
	if yes == nil then yes = Plain(Try(IsPlayerSpell, id)) end
	if yes == nil then yes = Plain(Try(IsSpellKnown, id)) end
	return yes == true
end

local function RefreshKnown()
	known = {}
	for _, entry in ipairs(ns.entries) do
		if not entry.foreign then
			for index = #entry.ids, 1, -1 do -- highest rank first
				if IsKnown(entry.ids[index]) then
					known[#known + 1] = { key = entry.key, id = entry.ids[index], entry = entry }
					break
				end
			end
		end
	end
	for id in pairs(extraIds) do
		local key = ns.CustomKey(id)
		if not ns.byKey[key] or ns.byKey[key].foreign then
			local entry = ns.Entry(key)
			if entry and IsKnown(id) then known[#known + 1] = { key = key, id = id, entry = entry } end
		end
	end
end

-- A cooldown begun before the client started can come with a start 2^32 ms in the future: turned back
local WRAP = 2 ^ 32 / 1000
local function Left(start, duration, now)
	if start > now then start = start - WRAP end
	return math.min(duration, math.max(0, start + duration - now))
end

-- Seconds left and the full duration; nil when the client keeps the cooldown secret
local function ReadCooldown(start, duration, now)
	-- a secret value must not even be compared with nil, so ask issecretvalue first
	if ns.IsSecret(start) or ns.IsSecret(duration) then return nil end
	if type(start) ~= "number" or type(duration) ~= "number" then return 0 end
	if duration <= 2 or start <= 0 then return 0 end -- nothing running, or only the global cooldown
	return Left(start, duration, now), duration
end

-- A spell with charges reports its recharge in GetSpellCharges, not in GetSpellCooldown (Blizzard's own
-- cooldown broadcaster reads it the same way). Nil when the spell has no charges or one is recharging.
local function ReadCharges(id, now)
	local charges = C_Spell and C_Spell.GetSpellCharges and Try(C_Spell.GetSpellCharges, id)
	if ns.IsSecret(charges) then return nil end
	if type(charges) ~= "table" then return nil end
	local current, max = Plain(charges.currentCharges), Plain(charges.maxCharges)
	if type(current) ~= "number" or type(max) ~= "number" or current >= max then return nil end
	return ReadCooldown(charges.cooldownStartTime, charges.cooldownDuration, now)
end

local function ReadSpell(id, now)
	local left, dur = ReadCharges(id, now)
	if left and left > 0 then return left, dur end
	local info = C_Spell and C_Spell.GetSpellCooldown and Try(C_Spell.GetSpellCooldown, id)
	if ns.IsSecret(info) then return nil end
	if type(info) == "table" then
		-- isOnGCD is only reliable inside SPELL_UPDATE_COOLDOWN; ReadCooldown skips the global cooldown by length
		return ReadCooldown(info.startTime, info.duration, now)
	end
	local start, duration = Try(GetSpellCooldown, id)
	return ReadCooldown(start, duration, now)
end

local function ReadItems(items, now)
	local get = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
	local best, bestDur = 0, nil
	for _, item in ipairs(items) do
		local start, duration = Try(get, item)
		local left, dur = ReadCooldown(start, duration, now)
		if left == nil then return nil end
		if left > best then best, bestDur = left, dur end
	end
	return best, bestDur
end

local function Duration(key, entry)
	return (state[key] and state[key].dur) or ns.db.learned[key] or entry.base or 0
end

local function Scan()
	local now = GetTime()
	local seen = {}
	for _, k in ipairs(known) do
		local left, dur
		if k.entry.items then left, dur = ReadItems(k.entry.items, now) else left, dur = ReadSpell(k.id, now) end
		local s = state[k.key] or { readyAt = 0 }
		if left ~= nil then
			s.readyAt = left > 0 and now + left or 0
			if dur and dur > 2 then
				s.dur = dur
				ns.db.learned[k.key] = math.floor(dur + 0.5)
			end
		end
		s.dur = s.dur or Duration(k.key, k.entry)
		state[k.key] = s
		seen[k.key] = true
	end
	for key in pairs(state) do if not seen[key] then state[key] = nil end end
end

local function Changed()
	if not lastSent or lastDead ~= dead then return true end
	local count = 0
	for key, s in pairs(state) do
		count = count + 1
		local before = lastSent[key]
		if before == nil then return true end
		if (before == 0) ~= (s.readyAt == 0) or math.abs(before - s.readyAt) > 2 then return true end
	end
	for _ in pairs(lastSent) do count = count - 1 end
	return count ~= 0
end

local function Snapshot()
	local now = GetTime()
	local parts = {}
	for _, k in ipairs(known) do -- built-in spells first, so a cut drops custom ones
		local s = state[k.key]
		if s then
			local left = s.readyAt > now and math.ceil(s.readyAt - now) or 0
			parts[#parts + 1] = ("%s:%d:%d"):format(k.key, left, math.floor((s.dur or 0) + 0.5))
		end
	end
	local msg = "S1|" .. (dead and 1 or 0) .. "|" .. table.concat(parts, ",")
	while #msg > 250 and #parts > 0 do -- never happens with real classes; keeps the message legal anyway
		table.remove(parts)
		msg = "S1|" .. (dead and 1 or 0) .. "|" .. table.concat(parts, ",")
	end
	return msg
end

-- Puts the own state into the store at once (the group echo can be late or held back)
local function StoreSelf()
	if not ns.self then return end
	local p = Comm.players[ns.self] or {}
	p.spells, p.dead, p.seen = {}, dead, GetTime()
	for key, s in pairs(state) do p.spells[key] = { readyAt = s.readyAt, dur = s.dur } end
	Comm.players[ns.self] = p
end

function Comm.SendState()
	StoreSelf()
	ns.Fire("CDY_DATA")
	local channel = ns.GroupChannel()
	if not channel then
		due = false
		return
	end
	local ok, hopeless = Send(Snapshot(), channel)
	if ok then
		lastSentAt = GetTime()
		lastSent, lastDead = {}, dead
		for key, s in pairs(state) do lastSent[key] = s.readyAt end
		due = false
	else
		due = not hopeless
	end
end

local scanQueued = false
local function QueueScan(force)
	if force then lastSent = nil end
	if scanQueued then return end
	scanQueued = true
	C_Timer.After(0.25, function()
		scanQueued = false
		Scan()
		if Changed() then Comm.SendState() end
	end)
end
Comm.QueueScan = QueueScan

local answerQueued = false
local function AnswerLater()
	if answerQueued then return end
	answerQueued = true
	C_Timer.After(0.3 + math.random() * 2.7, function()
		answerQueued = false
		Scan()
		Comm.SendState()
	end)
end

-------------------------------------------------------------------------------
-- Viewer: what the others report
-------------------------------------------------------------------------------

local lastHello = 0
local graceUntil = 0
local firstSeen = {} -- [name] = when the member was first seen in the roster

-- Asks the group for their state (when the window opens, after a reload, on becoming lead)
function Comm.Hello(force)
	local now = GetTime()
	if not force and now - lastHello < 15 then return end
	local channel = ns.GroupChannel()
	if not channel then return end
	lastHello = now
	graceUntil = now + GRACE
	Send("H1|" .. table.concat(ns.CustomIds(), ","), channel)
end

local function OnState(name, text)
	local deadFlag, list = text:match("^S1|(%d)|(.*)$")
	if not deadFlag then return end
	local now = GetTime()
	local p = { spells = {}, dead = deadFlag == "1", seen = now }
	for key, left, dur in list:gmatch("([%w]+):(%d+):(%d+)") do
		if ns.Entry(key) then
			left, dur = tonumber(left), tonumber(dur)
			p.spells[key] = { readyAt = left > 0 and now + left or 0, dur = dur }
		end
	end
	Comm.players[name] = p
	ns.Fire("CDY_DATA")
end

local MAX_EXTRA = 40 -- own spells of other viewers this client reports at most
local function OnHello(text)
	local ids = text:match("^H1|(.*)$") or ""
	local grew, extra, taken = false, 0, 0
	for _ in pairs(extraIds) do extra = extra + 1 end
	for id in ids:gmatch("(%d+)") do
		id = tonumber(id)
		taken = taken + 1
		if taken > ns.MAX_CUSTOM or extra >= MAX_EXTRA then break end
		if id and not extraIds[id] and ns.SpellName(id) then
			extra = extra + 1
			extraIds[id] = true
			grew = true
		end
	end
	if grew then RefreshKnown() end
	AnswerLater()
end

local function OnRequest(from, text)
	local key, target = text:match("^R1|([%w]+)|(.*)$")
	if not key or not ns.db.allowRequests then return end
	local entry = ns.Entry(key)
	if not entry then return end
	target = target:gsub("|", ""):sub(1, 48) -- a player name; no escape codes on the alert
	target = target ~= "" and target or nil
	ns.Alert.Show(entry, from, target)
end

local GROUP_CHANNELS = { RAID = true, PARTY = true, INSTANCE_CHAT = true }

ns.On("CHAT_MSG_ADDON", function(_, prefix, text, channel, sender)
	if Plain(prefix) ~= PREFIX then return end
	text, channel = Plain(text), Plain(channel)
	local name = ns.ShortName(sender)
	if type(text) ~= "string" or not name or name == ns.self then return end
	-- only group members count: a stranger must not add owners, ring the alert or make the client broadcast
	if not ns.InRoster(name) then return end
	local kind = text:sub(1, 2)
	if kind == "S1" and GROUP_CHANNELS[channel] then
		OnState(name, text)
	elseif kind == "H1" and GROUP_CHANNELS[channel] then
		OnHello(text)
	elseif kind == "R1" and channel == "WHISPER" then
		OnRequest(name, text)
	end
end)

-- Group members' casts restart cooldowns the viewer already knows, while messages are held back.
-- In instances the client may keep casts secret; then this simply does nothing.
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
	unit, spellID = Plain(unit), Plain(spellID)
	if type(unit) ~= "string" or type(spellID) ~= "number" then return end
	local key = ns.keyOfSpell[spellID]
	if not key then return end
	if unit == "player" then
		local s, entry = state[key], ns.byKey[key]
		-- creating a soulstone starts nothing; only using it (a cast id) starts the item cooldown
		local starts = not (entry and entry.items)
		for _, id in ipairs(entry and entry.casts or {}) do if id == spellID then starts = true end end
		if s and starts and (s.dur or 0) > 0 then
			-- start it from the known duration; the next readable scan corrects it, and when the client keeps the
			-- cooldown secret this is all there is
			s.readyAt = GetTime() + s.dur
		end
		QueueScan()
		return
	end
	if not (unit:find("^raid%d") or unit:find("^party%d")) then return end
	local p = Comm.players[ns.UnitFullName(unit) or ""]
	local s = p and p.spells[key]
	if s and s.readyAt <= GetTime() + 1 and (s.dur or 0) > 0 then
		s.readyAt = GetTime() + s.dur
		ns.Fire("CDY_DATA")
	end
end)

-- Members in the group that have not reported: { name, class }
function Comm.Missing(roster)
	local list = {}
	local now = GetTime()
	for _, m in ipairs(roster or ns.Roster()) do
		if m.online and m.name ~= ns.self and not Comm.players[m.name] then
			local since = firstSeen[m.name] or now
			if now > graceUntil and now - since > GRACE then list[#list + 1] = m end
		end
	end
	table.sort(list, function(a, b) return a.name < b.name end)
	return list
end

-- Members running the addon, and members in all
function Comm.Reporting(roster)
	local have, total = 0, 0
	for _, m in ipairs(roster or ns.Roster()) do
		total = total + 1
		if m.name == ns.self or Comm.players[m.name] then have = have + 1 end
	end
	return have, total
end

-------------------------------------------------------------------------------
-- Requests and reminders
-------------------------------------------------------------------------------

local asked = {} -- [name .. ":" .. key] = when

function Comm.Asked(name, key)
	local at = asked[name .. ":" .. key]
	return at ~= nil and GetTime() - at < ASK_TIME
end

local function FriendlyTarget()
	if not (Try(UnitIsPlayer, "target") and Try(UnitIsFriend, "player", "target")) then return nil end
	return ns.UnitFullName("target")
end

function Comm.Request(key, owner)
	local entry = ns.Entry(key)
	if not entry or not owner then return end
	local target = FriendlyTarget()
	asked[owner .. ":" .. key] = GetTime()
	ns.Fire("CDY_DATA")
	if ns.Demo.on then
		ns.Alert.Show(entry, ns.self or "You", target, true)
		return
	end
	if owner == ns.self then
		ns.Alert.Show(entry, ns.self, target)
		return
	end
	-- the roster name ("First Surname"), as Blizzard's whisper menu sends it on Forever. Not the addon message
	-- sender: its "-suffix" is no realm a whisper can reach, so both the request and the chat whisper got lost.
	local to = owner
	Send("R1|" .. key .. "|" .. (target or ""), "WHISPER", to)
	if ns.db.whisper then
		local link = ns.SpellLink(entry.linkId) or entry.label
		local text = target and L["[CooldownY] Please use %s on %s."]:format(link, target)
			or L["[CooldownY] Please use %s now."]:format(link)
		Whisper(text, to)
	end
end

local nudged = {} -- [name] = when

-- Whispers every member without the addon to install it; returns how many were asked
function Comm.Nudge()
	local count, now = 0, GetTime()
	for _, m in ipairs(Comm.Missing()) do
		if not nudged[m.name] or now - nudged[m.name] > NUDGE_AGAIN then
			if Whisper(L["Hi! Our raid uses the addon CooldownY for raid cooldowns. Please install it (CurseForge: CooldownY) and type /reload. Thanks!"], m.name) then
				nudged[m.name] = now
				count = count + 1
			end
		end
	end
	return count
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------

local wasInGroup = false

local function RosterChanged()
	local now = GetTime()
	local inRoster, joined, count = {}, false, 0
	local roster = ns.Roster()
	for _, m in ipairs(roster) do
		inRoster[m.name] = true
		count = count + 1
		if not firstSeen[m.name] then
			firstSeen[m.name] = now
			joined = true
		end
	end
	-- forget players only when every member's name could be read: a name the client hides for a moment
	-- (zoning, still loading) must not wipe that player's cooldowns
	local members = ns.InGroup() and (Plain(Try(GetNumGroupMembers)) or 0) or 0
	if count >= members then
		for name in pairs(Comm.players) do if not inRoster[name] and name ~= ns.self then Comm.players[name] = nil end end
		for name in pairs(firstSeen) do if not inRoster[name] then firstSeen[name] = nil end end
	end
	local inGroup = ns.InGroup()
	-- a new member: ask for states again (throttled), so the window does not list them as missing
	if joined and wasInGroup and inGroup and (ns.IsLead() or ns.db.showOther) then Comm.Hello() end
	if inGroup and not wasInGroup then
		-- just joined: tell the group what this client has, and ask what they have
		AnswerLater()
		if ns.IsLead() or ns.db.showOther then C_Timer.After(1, function() Comm.Hello(true) end) end
	end
	wasInGroup = inGroup
	ns.Fire("CDY_DATA")
end

ns.On("CDY_READY", function()
	if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then Try(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
	dead = Plain(Try(UnitIsDeadOrGhost, "player")) == true
	RefreshKnown()
	Scan()
	StoreSelf()
	wasInGroup = ns.InGroup()
	for _, m in ipairs(ns.Roster()) do firstSeen[m.name] = GetTime() end
	if wasInGroup then
		AnswerLater()
		C_Timer.After(2, function() Comm.Hello(true) end)
	end
	lastSentAt = GetTime()
	C_Timer.NewTicker(RESEND, function()
		-- a held-back snapshot again, or a heartbeat: a viewer that lost or missed this client gets it back
		if due or (ns.InGroup() and GetTime() - lastSentAt > HEARTBEAT) then Comm.SendState() end
	end)
	-- rarely needed safety net: a cooldown that ended or started without an event of its own
	C_Timer.NewTicker(5, function() QueueScan() end)
end)

ns.On("SPELL_UPDATE_COOLDOWN", function() QueueScan() end)
ns.On("BAG_UPDATE_COOLDOWN", function() QueueScan() end)
ns.On("SPELLS_CHANGED", function() RefreshKnown() QueueScan() end)
ns.On("CDY_SPELLS", function() RefreshKnown() QueueScan(true) end)
ns.On("PLAYER_REGEN_ENABLED", function() QueueScan() if due then Comm.SendState() end end)
ns.On("GROUP_ROSTER_UPDATE", RosterChanged)

local function DeadChanged()
	local now = Plain(Try(UnitIsDeadOrGhost, "player")) == true
	if now ~= dead then
		dead = now
		QueueScan(true)
	end
end
ns.On("PLAYER_DEAD", DeadChanged)
ns.On("PLAYER_ALIVE", DeadChanged)
ns.On("PLAYER_UNGHOST", DeadChanged)
