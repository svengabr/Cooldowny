-- The window: title, who runs the addon, the chosen layout, and the members without CooldownY with a button
-- that asks them to install it. Shown to raid leader and assists by default (options), always in the demo.
local _, ns = ...
local L = ns.L
local W = ns.W

local Board = {}
ns.Board = Board

local PAD = 8
local HEAD = 20
local REFRESH = 0.25 -- seconds between countdown steps
local REBUILD = 1 -- seconds after which a step rebuilds the model anyway (deaths, asked marks, missing list)

local frame, layouts, current
local footer

-- The window hangs from its top-left corner (x, y from the screen centre), so it grows downwards and to the
-- right when owners or the missing list come and go, instead of jumping around its middle.
local function SavePosition()
	local left, top = frame:GetLeft(), frame:GetTop()
	local ux, uy = UIParent:GetCenter()
	if not left or not ux then return end
	local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	ns.db.x, ns.db.y = math.floor(left * scale - ux + 0.5), math.floor(top * scale - uy + 0.5)
end

local function ApplyPosition()
	if not frame then return end
	local scale = (ns.db.scale or 100) / 100
	frame:ClearAllPoints()
	if ns.Shots and ns.Shots.staged then
		-- /cd shots: in the middle of the screen and larger, so the gallery pictures show it well
		frame:SetScale(scale * ns.Shots.ZOOM)
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, ns.Shots.offsetY or 0)
		return
	end
	frame:SetScale(scale)
	frame:SetPoint("TOPLEFT", UIParent, "CENTER", ns.db.x / scale, ns.db.y / scale)
end
Board.ApplyPosition = ApplyPosition

local function MissingNames(missing)
	local names = {}
	for _, m in ipairs(missing) do
		local r, g, b = ns.ClassColor(m.class)
		names[#names + 1] = ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, ns.DisplayName(m.name))
	end
	return table.concat(names, ", ")
end

-- Background and border follow the opacity option; at 0 only the content is left
function Board.ApplyAlpha()
	if not frame then return end
	local alpha = (ns.db.bgAlpha or 55) / 100
	frame:SetBackdropColor(0.03, 0.03, 0.04, alpha)
	frame:SetBackdropBorderColor(0.45, 0.45, 0.45, math.min(1, alpha * 1.5))
end

local function Build()
	frame = CreateFrame("Frame", "CooldownyFrame", UIParent, "BackdropTemplate")
	frame:SetBackdrop(W.BACKDROP)
	Board.ApplyAlpha()
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", function(self)
		if not ns.db.locked and IsShiftKeyDown() then self:StartMoving() end
	end)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		SavePosition()
	end)
	frame:Hide()

	frame.title = W.Text(frame, "GameFontNormal", "CooldownY")
	frame.title:SetPoint("TOPLEFT", PAD + 2, -PAD)
	frame.count = W.Text(frame, "GameFontHighlightSmall")
	frame.count:SetPoint("TOPRIGHT", -PAD - 2, -PAD - 1)
	frame.demo = W.Text(frame, "GameFontNormalSmall", L["Demo"])
	frame.demo:SetTextColor(0.4, 0.8, 1)
	frame.demo:SetPoint("LEFT", frame.title, "RIGHT", 6, 0)

	W.Tooltip(frame, "CooldownY", function()
		return ns.db.locked and L["Locked. /cd lock unlocks it."] or L["Shift + drag: move. /cd: options."]
	end)

	frame.content = CreateFrame("Frame", nil, frame)
	frame.content:SetPoint("TOPLEFT", PAD, -(PAD + HEAD))

	footer = CreateFrame("Frame", nil, frame)
	footer.text = W.Text(footer, "GameFontHighlightSmall")
	footer.text:SetPoint("TOPLEFT", 0, 0)
	footer.text:SetJustifyH("LEFT")
	footer.text:SetWordWrap(true)
	footer.button = CreateFrame("Button", nil, footer, "UIPanelButtonTemplate")
	footer.button:SetSize(130, 20)
	footer.button:SetText(L["Ask to install"])
	W.FitButton(footer.button, 130)
	footer.button:SetPoint("TOPLEFT", footer.text, "BOTTOMLEFT", 0, -4)
	footer.button:SetScript("OnClick", function()
		if ns.Demo.on then
			ns.Print(L["Demo: this would whisper %d players to install CooldownY."]:format(#ns.Demo.MISSING))
			return
		end
		local count = ns.Comm.Nudge()
		if count > 0 then
			ns.Print(L["Asked %d players to install CooldownY."]:format(count))
		else
			ns.Print(L["Everyone without CooldownY was asked in the last 5 minutes."])
		end
	end)
	W.Tooltip(footer.button, L["Ask to install"],
		L["Whispers everyone without CooldownY a short note to install it. Each player at most every 5 minutes."])

	layouts = {}
	ApplyPosition()
end

function Board.ShouldShow()
	local db = ns.db
	if ns.Demo.on then return true end
	if not db or not db.enabled or not ns.InGroup() then return false end
	if db.raidOnly and not ns.InRaid() then return false end
	local lead = ns.IsLead()
	if not ((lead and db.showLead) or (not lead and db.showOther)) then return false end
	if db.hideOoc and not InCombatLockdown() then return false end
	return true
end

local function Layout()
	local id = ns.db.layout
	if not layouts[id] then
		local def = ns.Layouts[id] or ns.Layouts.ready
		layouts[id] = def.Create(frame.content, false)
	end
	for key, obj in pairs(layouts) do obj.frame:SetShown(key == id) end
	return layouts[id]
end

local model -- the model last drawn; the countdown steps only advance its times
local builtAt = 0

local function Draw()
	current = Layout()
	local w, h = current:Render(model)
	W.FinishPools()
	current.frame:ClearAllPoints()
	current.frame:SetPoint("TOPLEFT", 0, 0)
	frame.content:SetSize(w, h)
	-- the header (title, demo tag, count) can be switched off: then only the layout is left
	local header = ns.db.showHeader ~= false
	frame.title:SetShown(header)
	frame.count:SetShown(header)
	frame.demo:SetShown(header and model.demo)
	W.SetText(frame.count, L["%d/%d have it"]:format(model.have, model.total))
	local head = header and HEAD or 0
	frame.content:ClearAllPoints()
	frame.content:SetPoint("TOPLEFT", PAD, -(PAD + head))
	local width = (header and math.max(w, 170) or w) + PAD * 2
	local height = PAD + head + h + PAD

	if ns.db.showMissing and model.total > 0 then
		if #model.missing > 0 then width = math.max(width, footer.button:GetWidth() + PAD * 2) end
		footer:ClearAllPoints()
		footer:SetPoint("TOPLEFT", frame.content, "BOTTOMLEFT", 0, -8)
		footer:SetWidth(width - PAD * 2)
		footer.text:SetWidth(width - PAD * 2)
		if #model.missing > 0 then
			W.SetText(footer.text, ("|cffff9a9a%s|r %s"):format(L["Without CooldownY (%d):"]:format(#model.missing),
				MissingNames(model.missing)))
			footer.button:Show()
			local fh = footer.text:GetStringHeight() + 4 + 20
			footer:SetHeight(fh)
			height = height + 8 + fh
		else
			W.SetText(footer.text, "|cff7cfc7c" .. L["Everyone in the group runs CooldownY."] .. "|r")
			footer.button:Hide()
			local fh = footer.text:GetStringHeight()
			footer:SetHeight(fh)
			height = height + 8 + fh
		end
		footer:Show()
	else
		footer:Hide()
	end
	frame:SetSize(width, height)
end

-- Builds the model from the reports and draws it
function Board.Render()
	if not frame or not frame:IsShown() then return end
	model, builtAt = ns.Model.Live(), GetTime()
	Draw()
end

local wasShown = false
function Board.Update()
	if not frame then return end
	local show = Board.ShouldShow()
	frame:SetShown(show)
	if show then
		if not wasShown and not ns.Demo.on then ns.Comm.Hello() end
		Board.Render()
	end
	wasShown = show
end

local dirty = false
local elapsed = 0
local function OnUpdate(_, dt)
	elapsed = elapsed + dt
	if elapsed < REFRESH then return end
	elapsed = 0
	if not (frame and frame:IsShown()) then return end
	local now = GetTime()
	if dirty or not model or now - builtAt >= REBUILD or now < builtAt then
		dirty = false
		Board.Render()
	else
		-- nothing new arrived: only the times move on
		ns.Model.Advance(model, now)
		Draw()
	end
end

ns.On("CDY_READY", function()
	Build()
	frame:SetScript("OnUpdate", OnUpdate)
	C_Timer.After(1, Board.Update)
end)
ns.On("CDY_CHANGED", function() ApplyPosition() Board.ApplyAlpha() Board.Update() end)
ns.On("CDY_DEMO", function() Board.Update() end)
ns.On("CDY_POSITION", ApplyPosition)
ns.On("CDY_DATA", function() dirty = true end)
ns.On("CDY_SPELLS", function() dirty = true end)
ns.On("GROUP_ROSTER_UPDATE", function() Board.Update() end)
ns.On("PARTY_LEADER_CHANGED", function() Board.Update() end)
ns.On("PLAYER_REGEN_DISABLED", function() C_Timer.After(0, Board.Update) end)
ns.On("PLAYER_REGEN_ENABLED", function() Board.Update() end)
ns.On("PLAYER_ENTERING_WORLD", function() Board.Update() end)
