-- Reads the recordings of `/cd log` (Probe.lua) and says, fight by fight, whether addon messages got through.
--
--   luajit tools/comm_report.lua <Cooldowny.lua> [<Cooldowny.lua> ...]
--
-- The file is the character's saved variables in the game folder:
--   _forever_/WTF/Account/<ACCOUNT>/<Realm>/<Character>/SavedVariables/Cooldowny.lua
-- The game writes it at logout or /reload. Give two or more files (the raid lead's and another raider's, both
-- recorded in the same raid) to also see which of one player's messages reached the other and how late. Their
-- clocks are matched by server time, so delays are good to about a second.
local RESULTS = { [0] = "Success", "InvalidPrefix", "InvalidMessage", "AddonMessageThrottle", "InvalidChatType",
	"NotInGroup", "TargetRequired", "InvalidChannel", "ChannelThrottle", "GeneralError", "NotInGuild",
	"AddOnMessageLockdown", "TargetOffline" }
local RESTRICTIONS = { [0] = "Combat", "Encounter", "ChallengeMode", "PvPMatch", "Map", "Chat" }
local BLOCKING = { Encounter = true, Chat = true, ChatLockdown = true } -- what can stop addon messages
local BEFORE = 60 -- seconds before a pull that serve as the comparison

local function Clock(seconds)
	seconds = math.floor(seconds + 0.5)
	return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

local function Load(path)
	local chunk, err = loadfile(path)
	if not chunk then error("cannot read " .. path .. ": " .. tostring(err), 0) end
	local env = {}
	setfenv(chunk, env)
	chunk()
	local probe = type(env.CooldownyDB) == "table" and env.CooldownyDB.probe
	if type(probe) ~= "table" or type(probe.sessions) ~= "table" or #probe.sessions == 0 then
		return {}
	end
	return probe.sessions
end

local function Held(result) return result ~= 0 and result ~= true end

-- Restriction intervals, encounters and the message lists of one session
local function Digest(session)
	local d = { session = session, fights = {}, intervals = {}, sends = {}, recvs = {}, echoes = {}, zones = {} }
	local open = {} -- [name] = since
	local fight
	local last = 0
	local function Begin(name, t) if not open[name] then open[name] = t end end
	local function Finish(name, t)
		if open[name] then
			table.insert(d.intervals, { name = name, from = open[name], to = t })
			open[name] = nil
		end
	end
	for _, e in ipairs(session.entries or {}) do
		local t, kind = e[1], e[2]
		last = t
		if kind == "state" then
			if e[4] == true or e[4] == "secret" then Begin(e[3], t) else Finish(e[3], t) end
		elseif kind == "restrict" then
			local name = RESTRICTIONS[e[3]] or tostring(e[3])
			if e[4] == 2 then Begin(name, t) elseif e[4] == 0 then Finish(name, t) end
		elseif kind == "send" then
			table.insert(d.sends, { t = t, kind = e[3], channel = e[4], result = e[5] })
		elseif kind == "recv" then
			table.insert(d.recvs, { t = t, from = e[3], kind = e[4], channel = e[5] })
		elseif kind == "echo" then
			table.insert(d.echoes, { t = t, kind = e[4] })
		elseif kind == "zone" then
			table.insert(d.zones, { t = t, name = e[3], type = e[4] })
		elseif kind == "enc+" then
			fight = { id = e[3], name = e[4], from = t }
		elseif kind == "enc-" then
			if not fight or fight.id ~= e[3] then fight = { id = e[3], name = e[4], from = t } end
			fight.to, fight.success = t, e[7]
			table.insert(d.fights, fight)
			fight = nil
		end
	end
	for name in pairs(open) do Finish(name, last) end
	if fight then
		fight.to, fight.unfinished = last, true
		table.insert(d.fights, fight)
	end
	d.last = last
	return d
end

local function Between(list, from, to)
	local out = {}
	for _, x in ipairs(list) do if x.t >= from and x.t <= to then out[#out + 1] = x end end
	return out
end

-- Seconds each restriction was active within [from, to]
local function Overlap(d, from, to)
	local seconds = {}
	for _, iv in ipairs(d.intervals) do
		local a, b = math.max(iv.from, from), math.min(iv.to, to)
		if b > a then
			seconds[iv.name] = (seconds[iv.name] or 0) + (b - a)
		end
	end
	return seconds
end

local function Gap(times, from, to)
	local longest, prev = 0, from
	for _, t in ipairs(times) do
		longest = math.max(longest, t - prev)
		prev = t
	end
	return math.max(longest, to - prev)
end

local function SendLine(sends)
	if #sends == 0 then return "sent nothing" end
	local byResult, order = {}, {}
	for _, s in ipairs(sends) do
		local name = type(s.result) == "number" and (RESULTS[s.result] or tostring(s.result)) or tostring(s.result)
		if s.result == true then name = "Success" end
		if not byResult[name] then byResult[name], order[#order + 1] = 0, name end
		byResult[name] = byResult[name] + 1
	end
	local parts = {}
	for _, name in ipairs(order) do parts[#parts + 1] = byResult[name] .. " " .. name end
	return ("sent %d: %s"):format(#sends, table.concat(parts, ", "))
end

local function Fight(d, f, out)
	local duration = f.to - f.from
	local result = f.unfinished and "recording ended in the fight" or (f.success == 1 and "kill" or "wipe")
	out[#out + 1] = ("  %s (encounter %s), %s, %s, at %s into the recording"):format(tostring(f.name), tostring(f.id),
		Clock(duration), result, Clock(f.from))
	local recvs = Between(d.recvs, f.from, f.to)
	local senders, times = {}, {}
	local count = 0
	for _, r in ipairs(recvs) do
		if not senders[r.from] then senders[r.from], count = true, count + 1 end
		times[#times + 1] = r.t
	end
	local before = Between(d.recvs, f.from - BEFORE, f.from)
	out[#out + 1] = ("    received %d messages from %d players, longest silence %s (in the %d s before the pull: %d)")
		:format(#recvs, count, Clock(Gap(times, f.from, f.to)), BEFORE, #before)
	local sends = Between(d.sends, f.from, f.to)
	local held = 0
	for _, s in ipairs(sends) do if Held(s.result) then held = held + 1 end end
	out[#out + 1] = ("    %s; own messages echoed back by the server: %d"):format(SendLine(sends), #Between(d.echoes, f.from, f.to))
	local seconds = Overlap(d, f.from, f.to)
	local parts, blocked = {}, 0
	for _, name in ipairs({ "Combat", "Encounter", "Chat", "ChatLockdown", "Map", "ChallengeMode", "PvPMatch" }) do
		if seconds[name] then
			parts[#parts + 1] = name .. " " .. Clock(seconds[name])
			if BLOCKING[name] then blocked = math.max(blocked, seconds[name]) end
		end
	end
	out[#out + 1] = "    restrictions active: " .. (#parts > 0 and table.concat(parts, ", ") or "none")
	local verdict
	if held > 0 or blocked > 0 then
		verdict = ("HELD BACK: %d sends refused, message restrictions for %s of %s"):format(held, Clock(blocked), Clock(duration))
		if #recvs > 0 then verdict = verdict .. " (some messages still arrived)" end
	elseif #recvs > 0 or #Between(d.echoes, f.from, f.to) > 0 then
		verdict = "messages got through"
	elseif #sends == 0 then
		verdict = "no messages either way: nobody's cooldowns changed, or nobody else records? Not proof either way"
	else
		verdict = "sends went out but nothing came back: check the other raider's file"
	end
	out[#out + 1] = "    -> " .. verdict
end

local function Session(d, out)
	local s = d.session
	local when = s.server and os.date("%Y-%m-%d %H:%M", s.server) or "unknown time"
	out[#out + 1] = ("%s, %s, client %s, CooldownY %s, %d entries over %s%s"):format(tostring(s.player), when,
		tostring(s.client or "?"), tostring(s.addon or "?"), #(s.entries or {}), Clock(d.last), s.full and " (full, stopped early)" or "")
	local zones = {}
	for _, z in ipairs(d.zones) do
		if z.type ~= "none" and z.name and zones[#zones] ~= z.name then zones[#zones + 1] = z.name end
	end
	if #zones > 0 then out[#out + 1] = "  instances: " .. table.concat(zones, ", ") end
	if #d.fights == 0 then
		out[#out + 1] = "  no boss fight in this recording"
	end
	for _, f in ipairs(d.fights) do Fight(d, f, out) end
	-- outside the fights
	local held, total = 0, 0
	local inFight = function(t)
		for _, f in ipairs(d.fights) do if t >= f.from and t <= f.to then return true end end
		return false
	end
	for _, x in ipairs(d.sends) do
		if not inFight(x.t) then
			total = total + 1
			if Held(x.result) then held = held + 1 end
		end
	end
	local elsewhere = {}
	for _, iv in ipairs(d.intervals) do
		if BLOCKING[iv.name] and not inFight(iv.from) then
			elsewhere[iv.name] = (elsewhere[iv.name] or 0) + (iv.to - iv.from)
		end
	end
	local parts = {}
	for name, seconds in pairs(elsewhere) do parts[#parts + 1] = name .. " " .. Clock(seconds) end
	table.sort(parts)
	out[#out + 1] = ("  outside boss fights: %d sends, %d refused; message restrictions: %s"):format(total, held,
		#parts > 0 and table.concat(parts, ", ") or "none")
end

-- What player P sent (S1, H1 to the group) and whether Q's recording has it, by server time
local function Cross(a, b, out)
	local sa, sb = a.session, b.session
	if not (sa.server and sb.server) or sa.player == sb.player then return end
	local fromA, toA = sa.server, sa.server + a.last
	local fromB, toB = sb.server, sb.server + b.last
	if toA < fromB or toB < fromA then return end -- not at the same time
	local used, sent, arrived, late, delays = {}, 0, 0, 0, {}
	local fightSent, fightArrived = 0, 0
	local function InFight(t)
		for _, f in ipairs(a.fights) do if t >= f.from and t <= f.to then return true end end
		return false
	end
	for _, s in ipairs(a.sends) do
		local abs = sa.server + s.t
		if (s.kind == "S1" or s.kind == "H1") and not Held(s.result) and abs >= fromB and abs <= toB - 30 then
			sent = sent + 1
			local fight = InFight(s.t)
			if fight then fightSent = fightSent + 1 end
			for i, r in ipairs(b.recvs) do
				local at = sb.server + r.t
				if not used[i] and r.from == sa.player and r.kind == s.kind and at >= abs - 2 and at <= abs + 30 then
					used[i] = true
					arrived = arrived + 1
					if fight then fightArrived = fightArrived + 1 end
					delays[#delays + 1] = math.max(0, at - abs)
					if at - abs > 3 then late = late + 1 end
					break
				end
			end
		end
	end
	if sent == 0 then return end
	table.sort(delays)
	local worst = delays[#delays] or 0
	out[#out + 1] = ("  %s -> %s: %d of %d messages arrived (in boss fights %d of %d), %d later than 3 s, worst %s")
		:format(tostring(sa.player), tostring(sb.player), arrived, sent, fightArrived, fightSent, late, Clock(worst))
end

local paths = { ... }
if #paths == 0 then
	print("usage: luajit tools/comm_report.lua <Cooldowny.lua> [<Cooldowny.lua> ...]")
	print("The file is in _forever_/WTF/Account/<ACCOUNT>/<Realm>/<Character>/SavedVariables/ after /cd log in game.")
	os.exit(1)
end
local out, digests = {}, {}
for _, path in ipairs(paths) do
	local sessions = Load(path)
	if #sessions == 0 then
		out[#out + 1] = path .. ": no recordings (type /cd log in game, play, then /reload or log out)"
	end
	for _, session in ipairs(sessions) do
		local d = Digest(session)
		digests[#digests + 1] = d
		Session(d, out)
		out[#out + 1] = ""
	end
end
local cross = {}
for _, a in ipairs(digests) do
	for _, b in ipairs(digests) do
		if a ~= b then Cross(a, b, cross) end
	end
end
if #cross > 0 then
	out[#out + 1] = "Between the recordings (server time, good to about a second):"
	for _, line in ipairs(cross) do out[#out + 1] = line end
end
print(table.concat(out, "\n"))
