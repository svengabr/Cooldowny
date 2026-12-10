-- What the layouts draw: the enabled spells with their owners, sorted, plus who runs the addon.
-- Built from the real reports (Comm.lua) or from the demo (Demo.lua); the layouts never look at either.
local _, ns = ...
local Try, Plain = ns.Try, ns.Plain

local Model = {}
ns.Model = Model

local function SortOwners(a, b)
	if a.dead ~= b.dead then return not a.dead end
	if a.left ~= b.left then return a.left < b.left end
	return a.name < b.name
end

-- players: [name] = { class, dead, spells = { [key] = { readyAt, dur } } }
-- classes: [name] = class file; units: [name] = unit token (for the death check)
local function Build(players, classes, units, now, have, total, missing, demo, offline)
	offline = offline or {}
	local spells, byKey = {}, {}
	local function Spell(key)
		if byKey[key] then return byKey[key] end
		local entry = ns.Entry(key)
		if not entry or not ns.IsEnabled(key) then return nil end
		local spell = { key = key, entry = entry, label = entry.label, icon = ns.EntryIcon(entry), owners = {}, ready = 0 }
		byKey[key] = spell
		return spell
	end
	-- spells in the order of the list, so the window does not reshuffle when someone reports
	for _, entry in ipairs(ns.entries) do Spell(entry.key) end
	for name, p in pairs(players) do
		local unit = units[name]
		-- an offline player cannot cast either: drawn like a dead one
		local dead = p.dead or offline[name] or (unit and Plain(Try(UnitIsDeadOrGhost, unit)) == true) or false
		for key, s in pairs(p.spells) do
			local spell = Spell(key)
			if spell then
				local left = s.readyAt > now and (s.readyAt - now) or 0
				local dur = s.dur or 0
				local owner = { name = name, class = p.class or classes[name], left = left, dur = dur,
					dead = dead, ready = left == 0 and not dead, asked = ns.Comm.Asked(name, key), key = key }
				-- just cast: the effect still runs (Shield Wall, Innervate ...); seconds of it left
				local active = spell.entry.active
				if active and left > 0 and dur - left < active then owner.activeLeft = active - (dur - left) end
				if owner.activeLeft and not dead and (owner.activeLeft > (spell.activeLeft or 0)) then
					spell.activeLeft = owner.activeLeft -- the longest effect still running on this spell
				end
				spell.owners[#spell.owners + 1] = owner
				if owner.ready then spell.ready = spell.ready + 1 end
				if left > 0 and (not spell.nextLeft or left < spell.nextLeft) then spell.nextLeft = left end
			end
		end
	end
	for _, entry in ipairs(ns.entries) do
		local spell = byKey[entry.key]
		if spell and #spell.owners > 0 then spells[#spells + 1] = spell end
	end
	for key, spell in pairs(byKey) do
		if spell.entry.foreign and #spell.owners > 0 then spells[#spells + 1] = spell end
	end
	for _, spell in ipairs(spells) do table.sort(spell.owners, SortOwners) end
	-- offensives, then interrupts come last, each as a block of its own: the layouts put a heading over them
	local blocks = { main = {} }
	for _, key in ipairs(ns.W.SECTIONS) do blocks[key] = {} end
	for _, spell in ipairs(spells) do
		local group = spell.entry.group
		spell.section = blocks[group] and group ~= "main" and group or nil
		spell.interrupt = spell.section == "interrupt"
		local list = blocks[spell.section or "main"]
		list[#list + 1] = spell
	end
	spells = blocks.main
	for _, key in ipairs(ns.W.SECTIONS) do
		for _, spell in ipairs(blocks[key]) do spells[#spells + 1] = spell end
	end
	return { spells = spells, have = have, total = total, missing = missing, demo = demo, now = now }
end

function Model.Live()
	local now = GetTime()
	if ns.Demo.on then
		local players = ns.Demo.Players()
		local count = 0
		for _ in pairs(players) do count = count + 1 end
		return Build(players, {}, {}, now, count, count + #ns.Demo.MISSING, ns.Demo.MISSING, true)
	end
	local classes, units, offline = {}, {}, {}
	local roster = ns.Roster() -- read once per render, shared by everything below
	for _, m in ipairs(roster) do
		classes[m.name], units[m.name] = m.class, m.unit
		if not m.online then offline[m.name] = true end
	end
	if ns.self then classes[ns.self] = classes[ns.self] or ns.selfClass end
	local have, total = ns.Comm.Reporting(roster)
	return Build(ns.Comm.players, classes, units, now, have, total, ns.Comm.Missing(roster), false, offline)
end

-- A still picture of the demo raid, for the layout previews
function Model.Preview()
	local players = ns.Demo.Still()
	local count = 0
	for _ in pairs(players) do count = count + 1 end
	return Build(players, {}, {}, GetTime(), count, count + #ns.Demo.MISSING, ns.Demo.MISSING, true)
end
