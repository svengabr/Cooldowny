-- /cd shots: screenshots for the CurseForge gallery. Turns the demo on, then shows every layout, the request
-- alert and each options tab in turn and takes a screenshot of each (Screenshot(), saved in the client's
-- Screenshots folder). Puts everything back as it was afterwards.
--
-- The pictures get a neutral background: Cooldowny's frames move onto a "stage" (a dark full-screen frame
-- outside UIParent) and the rest of the interface is hidden, so neither the game world nor action bars or
-- chat show up. Combat or an error ends it at once and brings the interface back.
local _, ns = ...
local L = ns.L

local Shots = {}
ns.Shots = Shots

local WAIT = 2 -- seconds per step: lets the window settle and the demo timers move
local AFTER = 0.4 -- seconds between a picture and the next step: Screenshot() captures the end of the frame,
                  -- so changing the screen in the same frame would land in the picture
Shots.ZOOM = 1.6 -- the cooldown window is drawn this much larger while the pictures are taken
Shots.staged = false
local running = false
local stage
local moved = {} -- [frame] = its parent before the stage

local function Snap()
	if Screenshot then pcall(Screenshot) end
end

local function MakeStage()
	stage = CreateFrame("Frame", nil, nil)
	stage:SetFrameStrata("BACKGROUND")
	stage:SetAllPoints(WorldFrame)
	local back = stage:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	-- a quiet dark slate, lighter towards the top, so the dark Cooldowny frames still stand out
	local ok = false
	if back.SetGradient and CreateColor then
		back:SetColorTexture(1, 1, 1, 1)
		ok = pcall(back.SetGradient, back, "VERTICAL", CreateColor(0.07, 0.08, 0.1, 1), CreateColor(0.17, 0.18, 0.21, 1))
	end
	if not ok then back:SetColorTexture(0.12, 0.13, 0.15, 1) end
	stage:Hide()
end

-- Cooldowny's frames that can be in a picture
local function Frames()
	local list = { CooldownyFrame, CooldownyOptions }
	for _, f in ipairs(ns.Alert.Frames()) do list[#list + 1] = f end
	return list
end

local function EnterStage()
	if not stage then MakeStage() end
	stage:SetScale(UIParent:GetScale())
	stage:Show()
	Shots.staged = true
	ns.Board.ApplyPosition()
	for _, f in ipairs(Frames()) do
		if f and f:GetParent() == UIParent then
			moved[f] = UIParent
			f:SetParent(stage)
		end
	end
	UIParent:Hide()
end

local function LeaveStage()
	for f, parent in pairs(moved) do f:SetParent(parent) end
	moved = {}
	Shots.staged, Shots.offsetY = false, nil
	if CooldownyFrame then CooldownyFrame:SetAlpha(1) end
	ns.Board.ApplyPosition()
	if stage then stage:Hide() end
	if not UIParent:IsShown() then UIParent:Show() end
end

local abort -- set while running: ends the run early and cleans up

local GIF_STEPS = 40 -- /cd gif: the stage stays this many steps for a screen recording, no screenshots
local GIF_WAIT = 0.75 -- seconds per step (plus AFTER): about 30 seconds in all
local GIF_CAST = 4 -- every this many steps someone in the demo casts

-- mode "gif": the Bars layout on the stage for about 30 seconds, for a screen recording that
-- tools/make_gif.py turns into an animated GIF (screenshots come at most one a second: too choppy);
-- otherwise one picture of each layout, the alert and the options
function Shots.Run(mode)
	local gif = mode == "gif"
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
	local wait = gif and GIF_WAIT or WAIT
	if gif then
		for i = 1, GIF_STEPS do
			steps[#steps + 1] = function()
				if i == 1 then
					db.layout = "bars"
					ns.Fire("CDY_CHANGED")
				end
				if i % GIF_CAST == 1 then ns.Demo.Cast() end
			end
		end
	end
	for _, id in ipairs(gif and {} or ns.LAYOUTS) do
		steps[#steps + 1] = function()
			if CooldownyFrame then CooldownyFrame:SetAlpha(1) end
			db.layout = id
			ns.Fire("CDY_CHANGED")
		end
	end
	if not gif then steps[#steps + 1] = function() -- the request alert as the owner sees it, over the default layout
		Shots.offsetY = -160 -- the window moves down, out from under the alert at the top
		db.layout = before.layout
		ns.Fire("CDY_CHANGED")
		local entry = ns.Entry("innerv") or ns.entries[1]
		if entry then ns.Alert.Show(entry, "Thornbark", "Rainsong", false) end
	end end
	for _, tab in ipairs(gif and {} or { "layout", "general", "spells" }) do
		steps[#steps + 1] = function()
			ns.Alert.HideAll()
			Shots.offsetY = nil
			-- the options alone: the cooldown window would sit half behind them
			if CooldownyFrame then CooldownyFrame:SetAlpha(0) end
			ns.ShowOptions(true, tab)
		end
	end

	local index, taken = 0, 0
	local function Finish(message)
		abort = nil
		LeaveStage()
		ns.Alert.HideAll()
		ns.ShowOptions(false)
		db.layout = before.layout
		ns.SetDemo(before.demo)
		ns.Fire("CDY_CHANGED")
		running = false
		ns.Print(message)
	end
	abort = function(reason) Finish(reason) end

	local Next
	local function Advance()
		if not running or not abort then return end
		index = index + 1
		local step = steps[index]
		if not step then
			Finish(gif and L["The demo for the recording is over."]
				or L["Done: %d screenshots in the Screenshots folder of the game."]:format(taken))
			return
		end
		local ok, err = pcall(step)
		if not ok then
			Finish(L["Screenshots stopped: %s"]:format(tostring(err)))
			return
		end
		C_Timer.After(wait, Next)
	end
	-- take the picture of the step on screen, then change the screen a moment later
	Next = function()
		if not running or not abort then return end
		if index > 0 and not gif then
			Snap()
			taken = taken + 1
		end
		C_Timer.After(AFTER, Advance)
	end

	local seconds = math.ceil((#steps + 1) * (wait + AFTER))
	if gif then
		ns.Print(L["Showing the demo for about %d seconds for a screen recording (tools/make_gif.py --record)."]:format(seconds))
	else
		ns.Print(L["Taking screenshots, about %d seconds. The interface comes back by itself."]:format(seconds))
	end
	ns.ShowOptions(false)
	ns.SetDemo(true)
	local ok, err = pcall(EnterStage)
	if not ok then
		Finish(L["Screenshots stopped: %s"]:format(tostring(err)))
		return
	end
	C_Timer.After(WAIT, Next)
end

-- combat ends the run at once: the interface must be back
ns.On("PLAYER_REGEN_DISABLED", function()
	if abort then abort(L["Screenshots stopped: combat started."]) end
end)
