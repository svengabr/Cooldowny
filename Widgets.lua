-- Small building blocks shared by the layouts, the window and the options.
local _, ns = ...

local W = {}
ns.W = W

W.GOLD = { 1, 0.82, 0 }
W.WHITE8 = "Interface\\Buttons\\WHITE8x8"
W.BACKDROP = {
	bgFile = W.WHITE8,
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	edgeSize = 14,
	insets = { left = 3, right = 3, top = 3, bottom = 3 },
}
W.FLAT = { bgFile = W.WHITE8, edgeFile = W.WHITE8, edgeSize = 1 }

-- Sets a text only when it changed: the window redraws four times a second and most texts stay the same.
-- A font string set this way must always be set this way, or the remembered text goes stale.
function W.SetText(fs, text)
	if fs.cdyText ~= text then
		fs.cdyText = text
		fs:SetText(text)
	end
end

function W.Text(parent, font, text)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
	if text then
		fs:SetText(text)
		fs.cdyText = text
	end
	return fs
end

-- Widens a button so its label fits (translations run longer than English)
function W.FitButton(button, minWidth)
	local fs = button:GetFontString()
	local need = fs and (fs:GetStringWidth() + 28) or 0
	button:SetWidth(math.max(minWidth or 0, math.ceil(need)))
	return button
end

-- A gold section heading with a thin line under it; returns the label
function W.Header(parent, text, width)
	local label = W.Text(parent, "GameFontNormalSmall", text)
	label:SetTextColor(W.GOLD[1], W.GOLD[2], W.GOLD[3])
	label.line = parent:CreateTexture(nil, "ARTWORK")
	label.line:SetColorTexture(W.GOLD[1], W.GOLD[2], W.GOLD[3], 0.35)
	label.line:SetHeight(1)
	label.line:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -2)
	label.line:SetWidth(width or 200)
	label.SetLineWidth = function(self, w) self.line:SetWidth(w) end
	local show, hide = label.Show, label.Hide
	label.Show = function(self) show(self) self.line:Show() end
	label.Hide = function(self) hide(self) self.line:Hide() end
	label.SetShown = function(self, on) if on then self:Show() else self:Hide() end end
	return label
end

-- The spell blocks after the main cooldowns, in this order; Model sorts spell.section the same way
W.SECTIONS = { "offensive", "interrupt" }
local SECTION_TITLES = { offensive = "Offensives", interrupt = "Interrupts" }

-- The headings over those blocks. Per render: Begin, then Enter(spell.section) for every spell drawn (it
-- returns the heading to place when the spell opens a new block), then Finish(width).
function W.Sections(parent, width)
	local s = { heads = {}, used = {} }
	for _, key in ipairs(W.SECTIONS) do s.heads[key] = W.Header(parent, ns.L[SECTION_TITLES[key]], width) end
	function s:Begin() self.used, self.current = {}, nil end
	function s:Enter(section)
		if section == self.current then return nil end
		self.current = section
		local head = section and self.heads[section]
		if head then self.used[section] = true end
		return head
	end
	function s:Finish(w)
		for key, head in pairs(self.heads) do
			head:SetShown(self.used[key] == true)
			head:SetLineWidth(w)
		end
	end
	return s
end

-- A spell icon with a thin black border
function W.Icon(parent, size)
	local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	frame:SetSize(size, size)
	frame:SetBackdrop(W.FLAT)
	frame:SetBackdropColor(0, 0, 0, 1)
	frame:SetBackdropBorderColor(0, 0, 0, 1)
	frame.tex = frame:CreateTexture(nil, "ARTWORK")
	frame.tex:SetPoint("TOPLEFT", 1, -1)
	frame.tex:SetPoint("BOTTOMRIGHT", -1, 1)
	frame.tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	frame.SetIcon = function(self, texture)
		if self.texture ~= texture then
			self.texture = texture
			self.tex:SetTexture(texture)
		end
	end
	return frame
end

-- Spell tooltip on an icon, for layouts that show the icon without the name. Set frame.spellId and
-- frame.preview when painting.
function W.SpellTooltip(frame)
	frame:SetScript("OnEnter", function(self)
		if self.preview or not self.spellId then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetSpellByID(self.spellId)
		GameTooltip:Show()
	end)
	frame:SetScript("OnLeave", GameTooltip_Hide)
end

-- Recycles frames: ReleaseAll starts a new render, Acquire hands out a free one (or makes one), and
-- W.FinishPools hides what the render did not use. Frames that stay in use are never hidden in between,
-- so a click or tooltip on them survives the 4 renders a second.
local dirty = {}
function W.Pool(make)
	local pool = { items = {}, used = 0 }
	function pool:Acquire()
		self.used = self.used + 1
		local item = self.items[self.used]
		if not item then
			item = make()
			self.items[self.used] = item
		end
		if not item:IsShown() then item:Show() end
		return item
	end
	function pool:ReleaseAll()
		self.used = 0
		dirty[self] = true
	end
	function pool:HideUnused()
		for i = self.used + 1, #self.items do
			if self.items[i]:IsShown() then self.items[i]:Hide() end
		end
	end
	return pool
end

function W.FinishPools()
	for pool in pairs(dirty) do
		pool:HideUnused()
		dirty[pool] = nil
	end
end

function W.Tooltip(frame, title, text)
	frame:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(type(title) == "function" and title(self) or title, 1, 0.82, 0)
		local body = type(text) == "function" and text(self) or text
		if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
		GameTooltip:Show()
	end)
	frame:HookScript("OnLeave", GameTooltip_Hide)
end

-- What a click on a player does: request the cooldown (not in the previews)
function W.OnOwnerClick(button)
	if button.preview or not button.owner or not button.owner.ready then return end
	ns.Comm.Request(button.owner.key, button.owner.name)
end

-- Tooltip of a player under a spell
function W.OwnerTooltip(button)
	local owner = button.owner
	if not owner or button.preview then return end
	GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
	GameTooltip:SetText(owner.name, ns.ClassColor(owner.class))
	local entry = ns.Entry(owner.key)
	if entry then GameTooltip:AddLine(entry.label, 1, 0.82, 0) end
	if owner.dead then
		GameTooltip:AddLine(ns.L["Dead: cannot cast it."], 1, 0.5, 0.5)
	elseif owner.ready then
		GameTooltip:AddLine(ns.L["Ready. Click to request it."], 0.5, 1, 0.5)
	else
		if owner.activeLeft then
			GameTooltip:AddLine(ns.L["Active for %s more."]:format(ns.FormatTime(owner.activeLeft)), 0.5, 1, 0.5)
		end
		GameTooltip:AddLine(ns.L["Ready in %s."]:format(ns.FormatTime(owner.left)), 1, 1, 1)
	end
	GameTooltip:Show()
end

-- A clickable player name: text plus a flat background whose colour tells ready, asked, waiting
function W.NameButton(parent)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetBackdrop(W.FLAT)
	b.text = W.Text(b, "GameFontHighlightSmall")
	b.text:SetWordWrap(false)
	b.right = W.Text(b, "GameFontHighlightSmall")
	b.right:SetPoint("RIGHT", -3, 0)
	b.right:SetJustifyH("RIGHT")
	b:RegisterForClicks("LeftButtonUp")
	b:SetScript("OnClick", W.OnOwnerClick)
	b:SetScript("OnEnter", W.OwnerTooltip)
	b:SetScript("OnLeave", GameTooltip_Hide)
	return b
end

-- Colours a name button for its owner; right = text on the right (time), or nil
function W.PaintOwner(b, owner, preview, right)
	b.owner, b.preview = owner, preview
	b:EnableMouse(not preview)
	-- just the name in its class colour, no box: dimmed while waiting, grey when dead
	local r, g, bl = ns.ClassColor(owner.class)
	W.SetText(b.text, ns.DisplayName(owner.name))
	if owner.dead then
		b.text:SetTextColor(0.5, 0.5, 0.5)
	elseif owner.ready or owner.activeLeft then
		b.text:SetTextColor(r, g, bl)
	else
		b.text:SetTextColor(0.55, 0.55, 0.55) -- waiting: plain grey, clearly apart from the ready colours
	end
	b:SetBackdropColor(0, 0, 0, 0)
	if owner.asked then
		b:SetBackdropBorderColor(1, 0.82, 0, 0.9) -- the one outline left: this name was just asked
	else
		b:SetBackdropBorderColor(0, 0, 0, 0)
	end
	W.SetText(b.right, right or "")
	b.right:SetShown(right ~= nil)
end

-- Just cast and the effect still runs (Shield Wall up): light green "active 7"
W.ACTIVE = { 0.5, 1, 0.5 }
function W.ActiveText(owner)
	return "|cff80ff80" .. ns.L["active %s"]:format(math.ceil(owner.activeLeft)) .. "|r"
end

-- Text on the right of a player: time left, dead, active, or asked
function W.OwnerState(owner)
	if owner.dead then return "|cffff8080" .. ns.L["dead"] .. "|r" end
	if owner.activeLeft then return W.ActiveText(owner) end
	if owner.asked then return "|cffffd100" .. ns.L["asked"] .. "|r" end
	if owner.ready then return nil end
	return ns.FormatTime(owner.left)
end
