-- Layout D, Bars: one bar per owner, the spell icon in front, like the raid cooldown lists raiders know.
--   ready     the bar is full in the class colour
--   active    just cast, the effect still runs (Shield Wall, Innervate ...): a bright bar that drains like a
--             battery running empty, with the seconds of the effect left
--   cooldown  a dim bar that fills up again until the spell is back, with the time left
--   dead      grey
-- Click a full bar to request the cooldown.
local _, ns = ...
local L = ns.L
local W = ns.W

ns.Layouts = ns.Layouts or {}

local TEXTURE = "Interface\\Buttons\\WHITE8x8" -- plain colour, no shading
local GAP = 1
local COL_GAP = 6

local function Lighter(r, g, b, amount)
	return r + (1 - r) * amount, g + (1 - g) * amount, b + (1 - b) * amount
end

local function MakeRow(parent)
	local row = CreateFrame("Button", nil, parent)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetPoint("TOPLEFT")
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	row.back = row:CreateTexture(nil, "BACKGROUND")
	row.back:SetTexture(TEXTURE)
	row.fill = row:CreateTexture(nil, "BORDER")
	row.fill:SetTexture(TEXTURE)
	row.spark = row:CreateTexture(nil, "ARTWORK")
	row.spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
	row.spark:SetBlendMode("ADD")
	row.spark:SetWidth(10)
	row.name = W.Text(row, "GameFontHighlightSmall")
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.name:SetShadowOffset(1, -1)
	row.time = W.Text(row, "GameFontHighlightSmall")
	row.time:SetJustifyH("RIGHT")
	row.time:SetShadowOffset(1, -1)
	row.mark = row:CreateTexture(nil, "OVERLAY") -- asked: a gold edge on the right
	row.mark:SetColorTexture(1, 0.82, 0, 1)
	row.mark:SetWidth(2)
	-- active effect: the bar pulses (an additive glow fading in and out) inside a green frame, so a running
	-- Shield Wall catches the eye instead of passing as a slightly lighter bar
	row.glow = row:CreateTexture(nil, "OVERLAY")
	row.glow:SetTexture(TEXTURE)
	row.glow:SetBlendMode("ADD")
	row.glow:SetVertexColor(W.ACTIVE[1], W.ACTIVE[2], W.ACTIVE[3], 1)
	row.pulse = row.glow:CreateAnimationGroup()
	row.pulse:SetLooping("BOUNCE")
	local fade = row.pulse:CreateAnimation("Alpha")
	fade:SetFromAlpha(0.05)
	fade:SetToAlpha(0.5)
	fade:SetDuration(0.5)
	fade:SetSmoothing("IN_OUT")
	row.edges = {}
	for i = 1, 4 do
		local edge = row:CreateTexture(nil, "OVERLAY")
		edge:SetColorTexture(W.ACTIVE[1], W.ACTIVE[2], W.ACTIVE[3], 1)
		row.edges[i] = edge
	end
	row:RegisterForClicks("LeftButtonUp")
	row:SetScript("OnClick", W.OnOwnerClick)
	row:SetScript("OnEnter", W.OwnerTooltip)
	row:SetScript("OnLeave", GameTooltip_Hide)
	return row
end

-- Places the parts of a row for the size the options ask for
local function SizeRow(row, width, height)
	if row.sizedW == width and row.sizedH == height then return end
	row.sizedW, row.sizedH = width, height
	row:SetSize(width, height)
	row.icon:SetSize(height, height)
	local barW = width - height - 1
	row.back:ClearAllPoints()
	row.back:SetPoint("TOPLEFT", height + 1, 0)
	row.back:SetSize(barW, height)
	row.fill:ClearAllPoints()
	row.fill:SetPoint("TOPLEFT", height + 1, 0)
	row.fill:SetHeight(height)
	row.spark:SetHeight(height * 2)
	row.name:ClearAllPoints()
	row.name:SetPoint("LEFT", height + 4, 0)
	row.name:SetWidth(barW - 58) -- room for "aktiv 12" on the right
	row.time:ClearAllPoints()
	row.time:SetPoint("RIGHT", -3, 0)
	row.mark:ClearAllPoints()
	row.mark:SetPoint("TOPRIGHT")
	row.mark:SetHeight(height)
	row.glow:ClearAllPoints()
	row.glow:SetPoint("TOPLEFT", row.back)
	row.glow:SetPoint("BOTTOMRIGHT", row.back)
	local e = row.edges -- top, bottom, left, right of the bar
	for _, edge in ipairs(e) do edge:ClearAllPoints() end
	e[1]:SetPoint("TOPLEFT", row.back) e[1]:SetPoint("TOPRIGHT", row.back) e[1]:SetHeight(1)
	e[2]:SetPoint("BOTTOMLEFT", row.back) e[2]:SetPoint("BOTTOMRIGHT", row.back) e[2]:SetHeight(1)
	e[3]:SetPoint("TOPLEFT", row) e[3]:SetPoint("BOTTOMLEFT", row) e[3]:SetWidth(1)
	e[4]:SetPoint("TOPRIGHT", row.back) e[4]:SetPoint("BOTTOMRIGHT", row.back) e[4]:SetWidth(1)
	row.barW = barW
end

-- part: 0..1 of the bar filled
local function SetFill(row, part, r, g, b, a, spark)
	part = math.max(0, math.min(1, part))
	if part <= 0.001 then
		row.fill:Hide()
		row.spark:Hide()
		return
	end
	row.fill:Show()
	row.fill:SetWidth(row.barW * part)
	row.fill:SetTexCoord(0, part, 0, 1)
	row.fill:SetVertexColor(r, g, b, a)
	row.spark:SetShown(spark and part < 0.995)
	if spark then
		row.spark:ClearAllPoints()
		row.spark:SetPoint("CENTER", row.fill, "RIGHT", 0, 0)
	end
end

local function SetActive(row, on)
	row.glow:SetShown(on)
	for _, edge in ipairs(row.edges) do edge:SetShown(on) end
	if on and not row.pulse:IsPlaying() then
		row.pulse:Play()
	elseif not on and row.pulse:IsPlaying() then
		row.pulse:Stop()
	end
end

local function Paint(row, spell, owner, preview)
	row.owner, row.preview = owner, preview
	SetActive(row, owner.activeLeft ~= nil and not owner.dead)
	row:EnableMouse(not preview)
	if row.iconTex ~= spell.icon then
		row.iconTex = spell.icon
		row.icon:SetTexture(spell.icon)
	end
	W.SetText(row.name, ns.DisplayName(owner.name))
	local r, g, b = ns.ClassColor(owner.class)
	row.mark:SetShown(owner.asked == true)
	if owner.dead then
		row.back:SetVertexColor(0.25, 0.25, 0.25, 0.6)
		SetFill(row, 0)
		row.icon:SetDesaturated(true)
		row.icon:SetVertexColor(0.5, 0.5, 0.5)
		row.name:SetTextColor(0.5, 0.5, 0.5)
		W.SetText(row.time, "|cffff8080" .. L["dead"] .. "|r")
	elseif owner.activeLeft then
		local active = spell.entry.active or 1
		row.back:SetVertexColor(r * 0.25, g * 0.25, b * 0.25, 0.75)
		local lr, lg, lb = Lighter(r, g, b, 0.35)
		SetFill(row, owner.activeLeft / active, lr, lg, lb, 1, true)
		row.icon:SetDesaturated(false)
		row.name:SetTextColor(1, 1, 1)
		W.SetText(row.time, W.ActiveText(owner))
	elseif owner.ready then
		row.back:SetVertexColor(r * 0.25, g * 0.25, b * 0.25, 0.75)
		SetFill(row, 1, r, g, b, 0.9)
		row.icon:SetDesaturated(false)
		row.name:SetTextColor(1, 1, 1)
		W.SetText(row.time, "")
	else
		-- on cooldown: grey, so it stands apart from the coloured ready bars at a glance; only a faint hint of
		-- the class colour in the part that has filled up again
		row.back:SetVertexColor(0.1, 0.1, 0.1, 0.75)
		local part = owner.dur > 0 and (1 - owner.left / owner.dur) or 0
		local gr, gg, gb = 0.28 + r * 0.1, 0.28 + g * 0.1, 0.28 + b * 0.1
		SetFill(row, part, gr, gg, gb, 0.8)
		row.icon:SetDesaturated(true)
		row.icon:SetVertexColor(0.6, 0.6, 0.6)
		row.name:SetTextColor(0.6, 0.6, 0.6)
		W.SetText(row.time, "|cffbbbbbb" .. ns.FormatTime(owner.left) .. "|r")
	end
	if not owner.dead and (owner.ready or owner.activeLeft) then row.icon:SetVertexColor(1, 1, 1) end
end

local function Create(parent, preview)
	local obj = { preview = preview }
	local f = CreateFrame("Frame", nil, parent)
	obj.frame = f
	obj.rows = W.Pool(function() return MakeRow(f) end)
	obj.sections = W.Sections(f, 100)

	function obj:Render(model)
		local db = ns.db
		local width, height = db.barWidth or 150, db.barHeight or 16
		self.rows:ReleaseAll()
		-- blocks: the cooldowns, then offensives and interrupts, each under a heading of its own
		local blocks, order, total = {}, {}, 0
		for _, spell in ipairs(model.spells) do
			for _, owner in ipairs(spell.owners) do
				if not (db.hideWaiting and not owner.ready and not owner.activeLeft) then
					local key = spell.section or "main"
					if not blocks[key] then
						blocks[key] = {}
						order[#order + 1] = key
					end
					local list = blocks[key]
					list[#list + 1] = { spell = spell, owner = owner }
					total = total + 1
				end
			end
		end
		local twoCols = db.barTwoCols and total > 1
		local w = twoCols and (2 * width + COL_GAP) or width
		local y = 0
		local function Block(list)
			local cols = (twoCols and #list > 1) and 2 or 1
			local perCol = math.ceil(#list / cols)
			for i, item in ipairs(list) do
				local row = self.rows:Acquire()
				SizeRow(row, width, height)
				Paint(row, item.spell, item.owner, self.preview)
				local col = math.floor((i - 1) / math.max(perCol, 1))
				local line = (i - 1) - col * perCol
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", f, "TOPLEFT", col * (width + COL_GAP), y - line * (height + GAP))
			end
			y = y - perCol * (height + GAP)
		end
		self.sections:Begin()
		for i, key in ipairs(order) do
			local head = self.sections:Enter(key ~= "main" and key or nil)
			if head then
				if i > 1 then y = y - 4 end
				head:ClearAllPoints()
				head:SetPoint("TOPLEFT", 0, y)
				y = y - 16
			end
			Block(blocks[key])
		end
		self.sections:Finish(w)
		local h = math.max(1, -y - GAP)
		f:SetSize(w, h)
		return w, h
	end

	return obj
end

ns.Layouts.bars = {
	order = 4,
	title = L["Bars"],
	text = L["One bar per player in class colour. A cast drains it, then it fills up again."],
	Create = Create,
}
