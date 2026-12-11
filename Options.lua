-- The options window (/cd), built on first use. Three tabs:
--   Layout   three cards with a live preview of each layout (click one to use it), its settings, the demo
--   General  when the window shows, requests
--   Spells   every tracked spell with a tick box, own spells by ID
local _, ns = ...
local L = ns.L
local W = ns.W

local WIDTH, HEIGHT = 900, 580
local CARD_W, CARD_H = 206, 240

local window
local tabs, pages = {}, {}
local checks, sliders = {}, {}
local cards = {}
local spellRows = {}
local demoButton

-------------------------------------------------------------------------------
-- Controls
-------------------------------------------------------------------------------

local function Check(parent, key, text, x, y, tooltip, width)
	local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	box:SetSize(24, 24)
	box:SetPoint("TOPLEFT", x, y)
	box.label = W.Text(box, "GameFontHighlightSmall", text)
	box.label:SetPoint("LEFT", box, "RIGHT", 2, 0)
	if width then -- wraps instead of running out of the window
		box.label:SetWidth(width)
		box.label:SetJustifyH("LEFT")
		box.label:SetWordWrap(true)
	end
	box:SetHitRectInsets(0, -math.min(box.label:GetStringWidth() or 0, width or 220), 0, 0)
	box:SetScript("OnClick", function(self)
		ns.db[key] = self:GetChecked() and true or false
		ns.Fire("CDY_CHANGED")
	end)
	if tooltip then W.Tooltip(box, text, tooltip) end
	box.key = key
	checks[#checks + 1] = box -- a list: one setting can have a box in more than one layout
	return box
end

local function Slider(parent, key, text, low, high, x, y, unit)
	local slider = CreateFrame("Slider", nil, parent)
	slider:SetOrientation("HORIZONTAL")
	slider:SetSize(200, 16)
	slider:SetPoint("TOPLEFT", x, y - 16)
	slider:EnableMouse(true)
	local track = slider:CreateTexture(nil, "BACKGROUND")
	track:SetColorTexture(1, 1, 1, 0.15)
	track:SetPoint("LEFT")
	track:SetPoint("RIGHT")
	track:SetHeight(4)
	slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
	local thumb = slider:GetThumbTexture()
	if thumb then thumb:SetSize(24, 24) end
	slider.label = W.Text(slider, "GameFontHighlightSmall")
	slider.label:SetPoint("BOTTOMLEFT", slider, "TOPLEFT", 0, 2)
	slider:SetMinMaxValues(low, high)
	slider:SetValueStep(1)
	if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
	slider.text, slider.unit = text, unit or ""
	slider:SetScript("OnValueChanged", function(self, value)
		value = math.floor(value + 0.5)
		self.label:SetText(("%s: |cffffffff%d%s|r"):format(self.text, value, self.unit))
		if ns.db[key] ~= value then
			ns.db[key] = value
			ns.Fire("CDY_CHANGED")
		end
	end)
	sliders[key] = slider
	return slider
end

local function Button(parent, text, width, onClick)
	local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	button:SetSize(width, 22)
	button:SetText(text)
	ns.W.FitButton(button, width)
	button:SetScript("OnClick", onClick)
	return button
end

-------------------------------------------------------------------------------
-- Layout tab: cards with previews
-------------------------------------------------------------------------------

local function RenderPreviews()
	local model = ns.Model.Preview()
	for _, card in ipairs(cards) do
		local obj = card.obj
		obj.frame:SetScale(1)
		local w, h = obj:Render(model)
		W.FinishPools()
		local boxW, boxH = card.box:GetWidth() - 10, card.box:GetHeight() - 10
		local scale = math.min(boxW / math.max(w, 1), boxH / math.max(h, 1), 0.85)
		obj.frame:SetScale(scale)
		obj.frame:ClearAllPoints()
		obj.frame:SetPoint("TOPLEFT", card.box, "TOPLEFT", (5 + (boxW - w * scale) / 2) / scale, -5 / scale)
		local on = ns.db.layout == card.id
		card:SetBackdropBorderColor(on and 1 or 0.35, on and 0.82 or 0.35, on and 0 or 0.35, 1)
		card.mark:SetShown(on)
	end
end

local function BuildLayoutPage(page)
	local head = W.Header(page, L["Pick a layout"], WIDTH - 40)
	head:SetPoint("TOPLEFT", 20, -8)
	local hint = W.Text(page, "GameFontDisableSmall", L["The previews show made-up raid members. Click a card to use that layout."])
	hint:SetPoint("TOPLEFT", 20, -28)

	local defs = {}
	for id, def in pairs(ns.Layouts) do defs[#defs + 1] = { id = id, def = def } end
	table.sort(defs, function(a, b) return a.def.order < b.def.order end)
	for i, item in ipairs(defs) do
		local card = CreateFrame("Button", nil, page, "BackdropTemplate")
		card:SetSize(CARD_W, CARD_H)
		card:SetPoint("TOPLEFT", 20 + (i - 1) * (CARD_W + 10), -48)
		card:SetBackdrop(W.FLAT)
		card:SetBackdropColor(0.08, 0.08, 0.1, 1)
		card.id = item.id
		card.mark = card:CreateTexture(nil, "OVERLAY")
		card.mark:SetSize(20, 20)
		card.mark:SetPoint("TOPLEFT", 8, -7)
		card.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
		card.title = W.Text(card, "GameFontNormal", item.def.title)
		card.title:SetPoint("TOPLEFT", 32, -10)
		card.text = W.Text(card, "GameFontHighlightSmall", item.def.text)
		card.text:SetPoint("TOPLEFT", 10, -32)
		card.text:SetWidth(CARD_W - 20)
		card.text:SetJustifyH("LEFT")
		card.text:SetSpacing(2)
		card.box = CreateFrame("Frame", nil, card, "BackdropTemplate")
		card.box:SetPoint("TOPLEFT", 8, -84)
		card.box:SetPoint("BOTTOMRIGHT", -8, 8)
		card.box:SetBackdrop(W.FLAT)
		card.box:SetBackdropColor(0.02, 0.02, 0.03, 1)
		card.box:SetBackdropBorderColor(0.25, 0.25, 0.25, 1)
		card.box:SetClipsChildren(true)
		card.obj = item.def.Create(card.box, true)
		card:SetScript("OnClick", function(self)
			ns.db.layout = self.id
			ns.Fire("CDY_CHANGED")
			ns.RefreshOptions()
		end)
		cards[#cards + 1] = card
	end

	local y = -48 - CARD_H - 18
	local head2 = W.Header(page, L["Settings for this layout"], WIDTH - 40)
	head2:SetPoint("TOPLEFT", 20, y)
	y = y - 26
	Slider(page, "scale", L["Scale"], 60, 150, 24, y, "%")
	Slider(page, "bgAlpha", L["Background opacity"], 0, 100, 24, y - 46, "%")
	-- three columns: window sliders, layout sliders, layout checks (labels wrap inside their column)
	local X2, X3, CHECK_W = 300, 570, 280
	page.groups = {
		ready = {
			Slider(page, "soonRows", L["Rows in Coming up (0 hides it)"], 0, 15, X2, y),
			Check(page, "spellNames", L["Show spell names"], X3, y + 4, L["Off: only the icon. Its tooltip names the spell."], CHECK_W),
		},
		tray = {
			Slider(page, "iconSize", L["Icon size"], 24, 56, X2, y, " px"),
			Slider(page, "perRow", L["Icons per row"], 4, 16, X2, y - 46),
			Check(page, "hoverOpen", L["Open the owner list on mouseover"], X3, y + 4, nil, CHECK_W),
			Check(page, "quickRequest", L["Click an icon to request from the first ready player"], X3, y - 28,
				L["Without this, a click opens the list of owners and you pick one."], CHECK_W),
		},
		columns = {
			Slider(page, "colPerRow", L["Columns per row"], 3, 10, X2, y),
			Slider(page, "colWidth", L["Column width"], 70, 150, X2, y - 46, " px"),
			Check(page, "hideWaiting", L["Only players who are ready"], X3, y + 4, nil, CHECK_W),
			Check(page, "spellNames", L["Show spell names"], X3, y - 28, L["Off: only the icon. Its tooltip names the spell."], CHECK_W),
		},
		bars = {
			Slider(page, "barWidth", L["Bar width"], 100, 220, X2, y, " px"),
			Slider(page, "barHeight", L["Bar height"], 12, 24, X2, y - 46, " px"),
			Check(page, "barTwoCols", L["Two columns"], X3, y + 4, nil, CHECK_W),
			Check(page, "hideWaiting", L["Only players who are ready"], X3, y - 28, nil, CHECK_W),
		},
	}

	demoButton = Button(page, L["Start demo"], 150, function() ns.SetDemo(not ns.Demo.on) end)
	demoButton:SetPoint("BOTTOMLEFT", 20, 6)
	local demoText = W.Text(page, "GameFontDisableSmall",
		L["Shows the window with made-up raid members and running timers, also without a group."])
	demoText:SetPoint("LEFT", demoButton, "RIGHT", 10, 0)
	demoText:SetWidth(420)
	demoText:SetJustifyH("LEFT")
end

-------------------------------------------------------------------------------
-- General tab
-------------------------------------------------------------------------------

local function BuildGeneralPage(page)
	local head = W.Header(page, L["Window"], 340)
	head:SetPoint("TOPLEFT", 20, -8)
	local y = -30
	local rows = {
		{ "enabled", L["Show the window"] },
		{ "showLead", L["Show it when I am raid leader or assist"], L["In a party: when you are the party leader."] },
		{ "showOther", L["Show it for me otherwise too"], L["For healers or officers who want to see the cooldowns without leading."] },
		{ "raidOnly", L["Only in raids"], L["Hidden in a 5-player party."] },
		{ "hideOoc", L["Hide out of combat"] },
		{ "locked", L["Lock position"] },
		{ "showHeader", L["Show the title line"], L["Title, demo tag and how many have CooldownY. Off: only the cooldowns."] },
		{ "showMissing", L["List members without CooldownY"], L["Under the cooldowns, with a button that whispers them to install it."] },
	}
	for _, r in ipairs(rows) do
		Check(page, r[1], r[2], 20, y, r[3])
		y = y - 26
	end

	local head2 = W.Header(page, L["Requests"], 340)
	head2:SetPoint("TOPLEFT", 400, -8)
	y = -30
	local rows2 = {
		{ "allowRequests", L["Let others request my cooldowns"], L["Shows their request in the middle of your screen."] },
		{ "sound", L["Play a sound on a request"] },
		{ "whisper", L["Also send my requests as a whisper"], L["A chat whisper with the spell link, in case the alert is missed."] },
	}
	for _, r in ipairs(rows2) do
		Check(page, r[1], r[2], 400, y, r[3])
		y = y - 26
	end
	local test = Button(page, L["Test the alert"], 150, function()
		local entry = ns.byKey.innerv or ns.entries[1]
		if entry then ns.Alert.Show(entry, ns.self or "Yorric", "Rainsong", true) end
	end)
	test:SetPoint("TOPLEFT", 404, y - 6)

	local about = W.Text(page, "GameFontDisableSmall",
		L["Every raid member needs CooldownY: each client reports only its own cooldowns, nothing is guessed. Who does not have it is listed under the cooldowns."])
	about:SetPoint("BOTTOMLEFT", 20, 10)
	about:SetWidth(WIDTH - 40)
	about:SetJustifyH("LEFT")
end

-------------------------------------------------------------------------------
-- Spells tab
-------------------------------------------------------------------------------

local function SpellRow(parent)
	local row = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	row:SetSize(20, 20)
	row:SetHitRectInsets(0, -150, 0, 0) -- stays inside its column
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(16, 16)
	row.icon:SetPoint("LEFT", row, "RIGHT", 2, 0)
	row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	row.label = W.Text(row, "GameFontHighlightSmall")
	row.label:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
	-- the column is 172 wide and checkbox and icon take 42: longer names end in "..." (the tooltip has them)
	row.label:SetWidth(122)
	row.label:SetJustifyH("LEFT")
	row.label:SetWordWrap(false)
	row:SetScript("OnClick", function(self, mouse)
		local entry = self.entry
		if not entry then return end
		if mouse == "RightButton" then
			self:SetChecked(ns.IsEnabled(entry.key))
			if entry.custom and ns.RemoveCustom(entry.key) then
				ns.Print(L["Removed %s."]:format(entry.label))
				ns.RefreshOptions()
			end
			return
		end
		ns.SetEnabled(entry.key, self:GetChecked())
	end)
	row:SetScript("OnEnter", function(self)
		local entry = self.entry
		if not entry then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if entry.linkId and GameTooltip.SetSpellByID then
			pcall(GameTooltip.SetSpellByID, GameTooltip, entry.linkId)
		else
			GameTooltip:SetText(entry.label, 1, 0.82, 0)
		end
		if entry.custom then GameTooltip:AddLine(L["Your own entry. Right-click to remove it."], 1, 1, 1, true) end
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", GameTooltip_Hide)
	return row
end

local function BuildSpellsPage(page)
	local groups = {
		{ id = "utility", title = L["Raid utility"], x = 20 },
		{ id = "defensive", title = L["Defensives"], x = 192 },
		{ id = "offensive", title = L["Offensives"], x = 364 },
		{ id = "interrupt", title = L["Interrupts"], x = 536 },
		{ id = "custom", title = L["Your own"], x = 708 },
	}
	page.heads = {}
	for _, g in ipairs(groups) do
		local head = W.Header(page, g.title, 160)
		head:SetPoint("TOPLEFT", g.x, -8)
		page.heads[g.id] = g
	end
	page.add = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
	page.add:SetSize(90, 22)
	page.add:SetAutoFocus(false)
	page.add:SetNumeric(true)
	page.addButton = Button(page, L["Add"], 70, function()
		local name, err = ns.AddCustom(page.add:GetText())
		if name then
			ns.Print(L["Added %s."]:format(name))
			page.add:SetText("")
			page.add:ClearFocus()
			ns.RefreshOptions()
		elseif err then
			ns.Print(err)
		end
	end)
	page.add:SetScript("OnEnterPressed", function() page.addButton:Click() end)
	page.add:SetScript("OnEscapePressed", page.add.ClearFocus)
	page.addLabel = W.Text(page, "GameFontNormalSmall", L["Add your own spell (spell ID)"])
	page.addHint = W.Text(page, "GameFontDisableSmall",
		L["Players who have the spell report it once your window is open. Right-click your own spell to remove it."])
	page.addHint:SetWidth(170)
	page.addHint:SetJustifyH("LEFT")
end

local function RefreshSpells(page)
	for _, row in ipairs(spellRows) do row:Hide() end
	local counts = { utility = 0, defensive = 0, offensive = 0, interrupt = 0, custom = 0 }
	local index = 0
	for _, entry in ipairs(ns.entries) do
		local g = page.heads[entry.group] or page.heads.custom
		local n = counts[g.id]
		counts[g.id] = n + 1
		index = index + 1
		local row = spellRows[index] or SpellRow(page)
		spellRows[index] = row
		row.entry = entry
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", g.x, -30 - n * 22)
		row.icon:SetTexture(ns.EntryIcon(entry))
		row.label:SetText(entry.label)
		row:SetChecked(ns.IsEnabled(entry.key))
		row:Show()
	end
	local y = -30 - counts.custom * 22 - 10
	page.addLabel:ClearAllPoints()
	page.addLabel:SetPoint("TOPLEFT", 708, y)
	page.addLabel:SetWidth(170)
	page.addLabel:SetJustifyH("LEFT")
	page.add:ClearAllPoints()
	page.add:SetPoint("TOPLEFT", 714, y - 30)
	page.addButton:ClearAllPoints() -- under the field: next to it, it would stick out of the window
	page.addButton:SetPoint("TOPLEFT", page.add, "BOTTOMLEFT", -6, -4)
	page.addHint:ClearAllPoints()
	page.addHint:SetPoint("TOPLEFT", 708, y - 88)
end

-------------------------------------------------------------------------------
-- Window
-------------------------------------------------------------------------------

local function SelectTab(id)
	window.tab = id
	for key, page in pairs(pages) do page:SetShown(key == id) end
	for key, tab in pairs(tabs) do
		local on = key == id
		tab:SetBackdropBorderColor(on and 1 or 0.4, on and 0.82 or 0.4, on and 0 or 0.4, 1)
		tab:SetBackdropColor(on and 0.16 or 0.07, on and 0.13 or 0.07, on and 0.04 or 0.08, 1)
		tab.text:SetTextColor(on and 1 or 0.85, on and 0.82 or 0.85, on and 0 or 0.85)
	end
	ns.RefreshOptions()
end

local function Build()
	window = CreateFrame("Frame", "CooldownyOptions", UIParent, "BackdropTemplate")
	window:Hide()
	window:SetSize(WIDTH, HEIGHT)
	window:SetPoint("CENTER")
	window:SetFrameStrata("DIALOG")
	window:SetToplevel(true)
	window:SetBackdrop(W.BACKDROP)
	window:SetBackdropColor(0.05, 0.05, 0.07, 0.97)
	window:SetBackdropBorderColor(0.6, 0.6, 0.6)
	window:EnableMouse(true)
	window:SetMovable(true)
	window:SetClampedToScreen(true)
	window:RegisterForDrag("LeftButton")
	window:SetScript("OnDragStart", window.StartMoving)
	window:SetScript("OnDragStop", window.StopMovingOrSizing)
	table.insert(UISpecialFrames, "CooldownyOptions")

	local title = W.Text(window, "GameFontNormalLarge", L["CooldownY - Options"])
	title:SetPoint("TOP", 0, -14)
	local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -4, -4)

	local defs = { { "layout", L["Layout"] }, { "general", L["General"] }, { "spells", L["Spells"] } }
	for i, d in ipairs(defs) do
		local tab = CreateFrame("Button", nil, window, "BackdropTemplate")
		tab:SetSize(120, 24)
		tab:SetPoint("TOPLEFT", 20 + (i - 1) * 126, -42)
		tab:SetBackdrop(W.FLAT)
		tab.text = W.Text(tab, "GameFontNormal", d[2])
		tab.text:SetPoint("CENTER")
		tab:SetScript("OnClick", function() SelectTab(d[1]) end)
		tabs[d[1]] = tab
		local page = CreateFrame("Frame", nil, window)
		page:SetPoint("TOPLEFT", 0, -74)
		page:SetPoint("BOTTOMRIGHT", 0, 44)
		pages[d[1]] = page
	end
	BuildLayoutPage(pages.layout)
	BuildGeneralPage(pages.general)
	BuildSpellsPage(pages.spells)

	local closeButton = Button(window, CLOSE or L["Close"], 110, function() window:Hide() end)
	closeButton:SetPoint("BOTTOMRIGHT", -18, 14)
	local reset = Button(window, L["Reset position"], 140, function()
		ns.ResetPosition()
		ns.Print(L["Position reset."])
	end)
	reset:SetPoint("RIGHT", closeButton, "LEFT", -10, 0)
	local foot = W.Text(window, "GameFontDisableSmall", L["/cd opens this window. Shift + drag moves the cooldown window."])
	foot:SetPoint("BOTTOMLEFT", 20, 20)

	SelectTab("layout")
end

function ns.RefreshOptions()
	if not window or not window:IsShown() then return end
	for _, box in ipairs(checks) do box:SetChecked(ns.db[box.key] == true) end
	for key, slider in pairs(sliders) do
		local value = ns.db[key] or 0
		slider:SetValue(value)
		-- OnValueChanged does not fire when the value is the one the slider already had
		slider.label:SetText(("%s: |cffffffff%d%s|r"):format(slider.text, value, slider.unit))
	end
	local page = pages.layout
	for id, group in pairs(page.groups) do
		for _, control in ipairs(group) do control:SetShown(id == ns.db.layout) end
	end
	demoButton:SetText(ns.Demo.on and L["Stop demo"] or L["Start demo"])
	if window.tab == "layout" then RenderPreviews() end
	if window.tab == "spells" then RefreshSpells(pages.spells) end
end

-- Opens or closes the window on a tab ("layout", "general", "spells"); used by /cd shots
function ns.ShowOptions(show, tab)
	if not window then Build() end
	window:SetShown(show)
	if show then SelectTab(tab or window.tab or "layout") end
end

function ns.ToggleOptions()
	if not window then Build() end
	if window:IsShown() then
		window:Hide()
	else
		window:Show()
		ns.RefreshOptions()
	end
end

ns.On("CDY_CHANGED", function() ns.RefreshOptions() end)
ns.On("CDY_DEMO", function() ns.RefreshOptions() end)
ns.On("CDY_SPELLS", function() ns.RefreshOptions() end)
