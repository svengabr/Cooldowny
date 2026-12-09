-- /cdy shots: screenshots for the CurseForge gallery. Turns the demo on, then shows every layout, the request
-- alert and each options tab in turn and takes a screenshot of each (Screenshot(), saved in the client's
-- Screenshots folder). Puts everything back as it was afterwards.
local _, ns = ...
local L = ns.L

local Shots = {}
ns.Shots = Shots

local WAIT = 2 -- seconds per step: lets the window settle and the demo timers move
local running = false

local function Snap()
	if Screenshot then pcall(Screenshot) end
end

function Shots.Run()
	if running then
		ns.Print(L["Screenshots are already being taken."])
		return
	end
	if InCombatLockdown() then
		ns.Print(L["Not in combat, please."])
		return
	end
	running = true
	local db = ns.db
	local before = { demo = ns.Demo.on, layout = db.layout }

	-- each step sets up one picture; the picture is taken WAIT seconds later
	local steps = {}
	for _, id in ipairs(ns.LAYOUTS) do
		steps[#steps + 1] = function()
			db.layout = id
			ns.Fire("CDY_CHANGED")
		end
	end
	steps[#steps + 1] = function() -- the request alert as the owner sees it, over the default layout
		db.layout = before.layout
		ns.Fire("CDY_CHANGED")
		local entry = ns.Entry("innerv") or ns.entries[1]
		if entry then ns.Alert.Show(entry, "Thornbark", "Rainsong", false) end
	end
	for _, tab in ipairs({ "layout", "general", "spells" }) do
		steps[#steps + 1] = function()
			ns.Alert.HideAll()
			ns.ShowOptions(true, tab)
		end
	end

	local index = 0
	local function Next()
		if index > 0 then Snap() end
		index = index + 1
		local step = steps[index]
		if not step then
			ns.ShowOptions(false)
			db.layout = before.layout
			ns.SetDemo(before.demo)
			ns.Fire("CDY_CHANGED")
			running = false
			ns.Print(L["Done: %d screenshots in the Screenshots folder of the game."]:format(#steps))
			return
		end
		step()
		C_Timer.After(WAIT, Next)
	end

	ns.Print(L["Taking screenshots, about %d seconds. Please do not move."]:format((#steps + 1) * WAIT))
	ns.ShowOptions(false)
	ns.SetDemo(true)
	C_Timer.After(WAIT, Next)
end
