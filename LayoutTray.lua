-- Layout B, Icon tray: one icon per spell with the number of ready players on it. An icon with nobody ready
-- is grey and shows when the first one comes back. Clicking an icon opens its owners; click a ready name to
-- request it.
local _, ns = ...
local L = ns.L
local W = ns.W

ns.Layouts = ns.Layouts or {}

local GAP = 3
local FLYOUT_MIN = 180
local ROW = 15

local function Create(parent, preview)
	local obj = { preview = preview }
	local f = CreateFrame("Frame", nil, parent)
	obj.frame = f

	obj.sections = W.Sections(f, 100)
	obj.icons = W.Pool(function()
		local b = CreateFrame("Button", nil, f, "BackdropTemplate")
		b:SetBackdrop(W.FLAT)
		b:SetBackdropColor(0, 0, 0, 1)
		b.tex = b:CreateTexture(nil, "ARTWORK")
		b.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		b.count = W.Text(b, "NumberFontNormal")
		b.count:SetPoint("BOTTOMRIGHT", -2, 2)
		b.time = W.Text(b, "GameFontNormal")
		b.time:SetPoint("CENTER", 0, 0)
		b:RegisterForClicks("LeftButtonUp")
		b:SetScript("OnClick", function(self)
			if self.preview then return end
			local spell = self.spell
			if ns.db.quickRequest and spell.ready > 0 then
				for _, owner in ipairs(spell.owners) do
					if owner.ready then
						ns.Comm.Request(owner.key, owner.name)
						return
					end
				end
			end
			obj.selected = obj.selected ~= spell.key and spell.key or nil
			ns.Fire("CDY_DATA")
		end)
		b:SetScript("OnEnter", function(self)
			if self.preview then return end
			if ns.db.hoverOpen and obj.selected ~= self.spell.key then
				obj.selected = self.spell.key
				ns.Fire("CDY_DATA")
			end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.spell.label, 1, 0.82, 0)
			GameTooltip:AddLine(L["%d of %d ready"]:format(self.spell.ready, #self.spell.owners), 1, 1, 1)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", GameTooltip_Hide)
		return b
	end)

	local fly = CreateFrame("Frame", nil, f, "BackdropTemplate")
	fly:SetBackdrop(W.FLAT)
	fly:SetBackdropColor(0.03, 0.03, 0.05, 0.95)
	fly:SetBackdropBorderColor(0.42, 0.42, 0.42, 1)
	fly.title = W.Text(fly, "GameFontNormal")
	fly.title:SetPoint("TOPLEFT", 8, -6)
	fly.summary = W.Text(fly, "GameFontDisableSmall")
	fly.summary:SetPoint("TOPRIGHT", -8, -8)
	obj.fly = fly
	obj.rows = W.Pool(function()
		local b = W.NameButton(fly)
		b:SetHeight(ROW)
		b.text:SetPoint("LEFT", 5, 0)
		return b
	end)

	function obj:Render(model)
		local db = ns.db
		local size = db.iconSize or 36
		local perRow = db.perRow or 8
		self.icons:ReleaseAll()
		self.rows:ReleaseAll()
		local selected
		if self.preview and not self.selected then self.selected = "innerv" end
		local count = #model.spells
		local slot, extra = 0, 0 -- extra: room taken by the section headings
		self.sections:Begin()
		for _, spell in ipairs(model.spells) do
			local sectionHead = self.sections:Enter(spell.section)
			if sectionHead then
				-- offensives and interrupts start a new line of icons, under a heading of their own
				if slot % perRow ~= 0 then slot = slot + perRow - slot % perRow end
				local top = -(slot / perRow) * (size + GAP) - extra
				sectionHead:ClearAllPoints()
				sectionHead:SetPoint("TOPLEFT", 0, top - 2)
				extra = extra + 18
			end
			local b = self.icons:Acquire()
			b.spell, b.preview = spell, self.preview
			b:EnableMouse(not self.preview)
			b:SetSize(size, size)
			local col, line = slot % perRow, math.floor(slot / perRow)
			slot = slot + 1
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", col * (size + GAP), -line * (size + GAP) - extra)
			if not b.texPlaced then -- the corners follow the button's size by themselves
				b.texPlaced = true
				b.tex:SetPoint("TOPLEFT", 1, -1)
				b.tex:SetPoint("BOTTOMRIGHT", -1, 1)
			end
			if b.iconTex ~= spell.icon then
				b.iconTex = spell.icon
				b.tex:SetTexture(spell.icon)
			end
			local on = spell.key == self.selected
			if on then selected = spell end
			if on then
				b:SetBackdropBorderColor(1, 0.82, 0, 1)
			elseif spell.activeLeft then -- an effect of it runs right now: green frame
				b:SetBackdropBorderColor(W.ACTIVE[1], W.ACTIVE[2], W.ACTIVE[3], 1)
			else
				b:SetBackdropBorderColor(0, 0, 0, 1)
			end
			if spell.activeLeft and spell.ready == 0 then
				b.tex:SetDesaturated(false)
				b.tex:SetVertexColor(1, 1, 1)
				W.SetText(b.count, "")
				W.SetText(b.time, "|cff80ff80" .. math.ceil(spell.activeLeft) .. "|r")
			elseif spell.ready > 0 then
				b.tex:SetDesaturated(false)
				b.tex:SetVertexColor(1, 1, 1)
				W.SetText(b.count, tostring(spell.ready))
				W.SetText(b.time, "")
			else
				b.tex:SetDesaturated(true)
				b.tex:SetVertexColor(0.55, 0.55, 0.55)
				W.SetText(b.count, "")
				W.SetText(b.time, spell.nextLeft and ns.FormatTime(spell.nextLeft) or "")
			end
		end
		local cols = math.min(perRow, math.max(1, count))
		local lines = math.max(1, math.ceil(slot / perRow))
		local width = cols * (size + GAP) - GAP
		local height = lines * (size + GAP) - GAP + extra
		self.sections:Finish(width)
		if count == 0 then width, height = FLYOUT_MIN, 0 end

		if selected then
			local flyWidth = math.max(width, FLYOUT_MIN)
			fly:ClearAllPoints()
			fly:SetPoint("TOPLEFT", 0, -height - 6)
			fly:SetWidth(flyWidth)
			W.SetText(fly.title, selected.label)
			W.SetText(fly.summary, L["%d of %d ready"]:format(selected.ready, #selected.owners))
			local y = -24
			for _, owner in ipairs(selected.owners) do
				local b = self.rows:Acquire()
				W.PaintOwner(b, owner, self.preview, W.OwnerState(owner) or ("|cff7cfc7c" .. L["ready"] .. "|r"))
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", 6, y)
				b:SetPoint("RIGHT", fly, "RIGHT", -6, 0)
				y = y - ROW - 1
			end
			local flyHeight = -y + 4
			fly:SetHeight(flyHeight)
			fly:Show()
			width = flyWidth
			height = height + 6 + flyHeight
		else
			fly:Hide()
		end
		f:SetSize(width, math.max(height, 1))
		return width, math.max(height, 1)
	end

	return obj
end

ns.Layouts.tray = {
	order = 2,
	title = L["Icon tray"],
	text = L["One icon per spell, the number shows how many are ready. Smallest window."],
	Create = Create,
}
