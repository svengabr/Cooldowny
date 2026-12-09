-- Layout A, Ready board: the cooldowns ready now, grouped by spell, each owner a clickable name; under them
-- what comes back next, soonest first.
local _, ns = ...
local L = ns.L
local W = ns.W

ns.Layouts = ns.Layouts or {}

local WIDTH = 260
local ICON = 18
local LINE = 15

local function Create(parent, preview)
	local obj = { preview = preview }
	local f = CreateFrame("Frame", nil, parent)
	obj.frame = f

	obj.readyHead = W.Header(f, L["Ready now"], WIDTH)
	obj.readyHead:SetPoint("TOPLEFT", 0, 0)
	obj.soonHead = W.Header(f, L["Coming up"], WIDTH)
	obj.none = W.Text(f, "GameFontDisableSmall", L["Nothing ready right now."])

	obj.rows = W.Pool(function()
		local row = CreateFrame("Frame", nil, f)
		row.icon = W.Icon(row, ICON)
		row.icon:SetPoint("TOPLEFT", 0, 0)
		row.label = W.Text(row, "GameFontHighlightSmall")
		return row
	end)
	obj.chips = W.Pool(function()
		local b = W.NameButton(f)
		b:SetHeight(LINE - 2)
		b.text:SetPoint("LEFT", 2, 0)
		return b
	end)
	obj.soon = W.Pool(function()
		local row = CreateFrame("Button", nil, f)
		row:SetSize(WIDTH, LINE)
		row.icon = W.Icon(row, 14)
		row.icon:SetPoint("LEFT", 0, 0)
		row.name = W.Text(row, "GameFontHighlightSmall")
		row.name:SetPoint("LEFT", 18, 0)
		row.name:SetWidth(78)
		row.name:SetJustifyH("LEFT")
		row.name:SetWordWrap(false)
		row.spell = W.Text(row, "GameFontDisableSmall")
		row.spell:SetPoint("LEFT", 102, 0)
		row.spell:SetWidth(WIDTH - 102 - 92)
		row.spell:SetJustifyH("LEFT")
		row.spell:SetWordWrap(false)
		row.track = row:CreateTexture(nil, "ARTWORK")
		row.track:SetColorTexture(0.13, 0.13, 0.13, 1)
		row.track:SetSize(50, 6)
		row.track:SetPoint("RIGHT", -38, 0)
		row.bar = row:CreateTexture(nil, "OVERLAY")
		row.bar:SetColorTexture(0.79, 0.64, 0.15, 1)
		row.bar:SetHeight(6)
		row.bar:SetPoint("LEFT", row.track, "LEFT", 0, 0)
		row.time = W.Text(row, "GameFontHighlightSmall")
		row.time:SetPoint("RIGHT", 0, 0)
		row.time:SetJustifyH("RIGHT")
		row:SetScript("OnEnter", W.OwnerTooltip)
		row:SetScript("OnLeave", GameTooltip_Hide)
		return row
	end)

	function obj:Render(model)
		local db = ns.db
		self.rows:ReleaseAll()
		self.chips:ReleaseAll()
		self.soon:ReleaseAll()
		local y = -18
		local any = false
		for _, spell in ipairs(model.spells) do
			local shown = {}
			for _, owner in ipairs(spell.owners) do
				if owner.left == 0 then shown[#shown + 1] = owner end
			end
			if spell.ready > 0 then
				any = true
				local row = self.rows:Acquire()
				row:SetPoint("TOPLEFT", 0, y)
				row:SetWidth(WIDTH)
				row.icon:SetIcon(spell.icon)
				row.label:ClearAllPoints()
				row.label:SetPoint("TOPLEFT", ICON + 6, -2)
				row.label:SetText(spell.label)
				-- the names flow after the spell name and wrap inside the row
				local x = ICON + 6 + math.ceil(row.label:GetStringWidth()) + 6
				local line = 0
				for _, owner in ipairs(shown) do
					local chip = self.chips:Acquire()
					W.PaintOwner(chip, owner, self.preview, nil)
					local text = owner.dead and (ns.DisplayName(owner.name) .. " " .. L["(dead)"]) or ns.DisplayName(owner.name)
					chip.text:SetText(text)
					local w = math.ceil(chip.text:GetStringWidth()) + 4
					if x + w > WIDTH and x > ICON + 6 then
						line = line + 1
						x = ICON + 6
					end
					chip:SetWidth(w)
					chip:ClearAllPoints()
					chip:SetPoint("TOPLEFT", f, "TOPLEFT", x, y - 1 - line * LINE)
					x = x + w + 6
				end
				local height = math.max(ICON, (line + 1) * LINE)
				row:SetHeight(height)
				y = y - height - 2
			end
		end
		self.none:ClearAllPoints()
		if any then
			self.none:Hide()
		else
			self.none:SetPoint("TOPLEFT", 0, y)
			self.none:Show()
			y = y - 16
		end

		local rows = db.soonRows or 6
		if rows > 0 then
			local waiting = {}
			for _, spell in ipairs(model.spells) do
				for _, owner in ipairs(spell.owners) do
					if owner.left > 0 and not owner.dead then waiting[#waiting + 1] = { owner = owner, spell = spell } end
				end
			end
			table.sort(waiting, function(a, b) return a.owner.left < b.owner.left end)
			if #waiting > 0 then
				y = y - 6
				self.soonHead:ClearAllPoints()
				self.soonHead:SetPoint("TOPLEFT", 0, y)
				self.soonHead:Show()
				y = y - 18
				for i = 1, math.min(rows, #waiting) do
					local item = waiting[i]
					local row = self.soon:Acquire()
					row.owner, row.preview = item.owner, self.preview
					row:EnableMouse(not self.preview)
					row:SetPoint("TOPLEFT", 0, y)
					row.icon:SetIcon(item.spell.icon)
					row.name:SetText(ns.DisplayName(item.owner.name))
					row.name:SetTextColor(ns.ClassColor(item.owner.class))
					row.spell:SetText(item.spell.label)
					local done = item.owner.dur > 0 and (1 - item.owner.left / item.owner.dur) or 0
					row.bar:SetWidth(math.max(1, 50 * math.min(1, math.max(0, done))))
					row.time:SetText(ns.FormatTime(item.owner.left))
					y = y - LINE
				end
			else
				self.soonHead:Hide()
			end
		else
			self.soonHead:Hide()
		end
		local height = -y
		f:SetSize(WIDTH, height)
		return WIDTH, height
	end

	return obj
end

ns.Layouts.ready = {
	order = 1,
	title = L["Ready board"],
	text = L["What is ready now, by spell. Below: what comes back next."],
	Create = Create,
}
