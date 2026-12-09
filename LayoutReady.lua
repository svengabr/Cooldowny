-- Layout A, Ready board: the cooldowns ready now, grouped by spell, each owner a clickable name; under them
-- what comes back next, soonest first.
local _, ns = ...
local L = ns.L
local W = ns.W

ns.Layouts = ns.Layouts or {}

local WIDE, NARROW = 260, 190 -- with and without the spell names
local WIDTH = WIDE -- size of the pooled rows when made; Render sets the real one
local ICON = 18
local LINE = 15

local function Create(parent, preview)
	local obj = { preview = preview }
	local f = CreateFrame("Frame", nil, parent)
	obj.frame = f

	obj.readyHead = W.Header(f, L["Ready now"], WIDTH)
	obj.readyHead:SetPoint("TOPLEFT", 0, 0)
	obj.soonHead = W.Header(f, L["Coming up"], WIDTH)
	obj.interruptHead = W.Header(f, L["Interrupts"], WIDTH)
	obj.none = W.Text(f, "GameFontDisableSmall", L["Nothing ready right now."])

	obj.rows = W.Pool(function()
		local row = CreateFrame("Frame", nil, f)
		row.icon = W.Icon(row, ICON)
		row.icon:SetPoint("TOPLEFT", 0, 0)
		W.SpellTooltip(row.icon)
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
		-- the spell names are optional: the icon is enough (its tooltip names the spell)
		local names = db.spellNames == true
		local width = names and WIDE or NARROW
		self.readyHead:SetLineWidth(width)
		self.soonHead:SetLineWidth(width)
		self.interruptHead:SetLineWidth(width)
		local y = -18
		local anyRow, interruptHead = false, false
		for _, spell in ipairs(model.spells) do
			-- every spell keeps its row, so the window does not jump when cooldowns come and go: with nobody
			-- ready the row turns grey and names the player who gets it back first, with the time
			local shown = {}
			for _, owner in ipairs(spell.owners) do
				-- ready (or dead) owners, and owners whose effect still runs (Shield Wall up), with its time
				if owner.left == 0 or owner.activeLeft then shown[#shown + 1] = owner end
			end
			local active = false
			for _, owner in ipairs(shown) do if owner.activeLeft then active = true end end
			local waiting = spell.ready == 0 and not active
			if waiting then
				local first
				for _, owner in ipairs(spell.owners) do
					if not owner.dead and owner.left > 0 and (not first or owner.left < first.left) then first = owner end
				end
				if first then shown = { first } end
			end
			if #shown > 0 then
				if spell.interrupt and not interruptHead then -- the interrupts get a heading of their own
					interruptHead = true
					y = y - 4
					self.interruptHead:ClearAllPoints()
					self.interruptHead:SetPoint("TOPLEFT", 0, y)
					y = y - 18
				end
				local row = self.rows:Acquire()
				row:SetPoint("TOPLEFT", 0, y)
				row:SetWidth(width)
				row.icon:SetIcon(spell.icon)
				row.icon.tex:SetDesaturated(waiting)
				row.icon:SetAlpha(waiting and 0.45 or 1)
				row.icon.spellId, row.icon.preview = spell.entry.linkId, self.preview
				row.icon:EnableMouse(not self.preview)
				row.label:ClearAllPoints()
				row.label:SetPoint("TOPLEFT", ICON + 6, -2)
				row.label:SetText(names and spell.label or "")
				row.label:SetShown(names)
				local grey = waiting and 0.5 or 1
				row.label:SetTextColor(grey, grey, grey)
				-- the names flow after the spell name (or the icon) and wrap inside the row
				local x = ICON + 6 + (names and (math.ceil(row.label:GetStringWidth()) + 6) or 0)
				local line = 0
				for _, owner in ipairs(shown) do
					local chip = self.chips:Acquire()
					W.PaintOwner(chip, owner, self.preview, nil)
					local text = ns.DisplayName(owner.name)
					if owner.dead then
						text = text .. " " .. L["(dead)"]
					elseif owner.activeLeft then
						text = text .. " " .. W.ActiveText(owner)
					elseif owner.left > 0 then
						text = text .. " " .. ns.FormatTime(owner.left)
					end
					chip.text:SetText(text)
					local w = math.ceil(chip.text:GetStringWidth()) + 4
					if x + w > width and x > ICON + 6 then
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
				anyRow = true
			end
		end
		self.interruptHead:SetShown(interruptHead)
		self.none:ClearAllPoints()
		if anyRow then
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
					-- interrupts come back every few seconds: they would crowd the list
					if owner.left > 0 and not owner.dead and not spell.interrupt then waiting[#waiting + 1] = { owner = owner, spell = spell } end
				end
			end
			table.sort(waiting, function(a, b) return a.owner.left < b.owner.left end)
			-- the list keeps its height (the rows it may show) while anyone is tracked, so the window does
			-- not jump when a cooldown starts or ends
			if anyRow then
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
					row:SetWidth(width)
					row.icon:SetIcon(item.spell.icon)
					row.name:SetText(ns.DisplayName(item.owner.name))
					row.name:SetTextColor(ns.ClassColor(item.owner.class))
					row.name:SetWidth(names and 78 or width - 18 - 92)
					row.spell:SetText(item.spell.label)
					row.spell:SetShown(names)
					local done = item.owner.dur > 0 and (1 - item.owner.left / item.owner.dur) or 0
					row.bar:SetWidth(math.max(1, 50 * math.min(1, math.max(0, done))))
					row.time:SetText(ns.FormatTime(item.owner.left))
					y = y - LINE
				end
				y = y - LINE * (rows - math.min(rows, #waiting))
			else
				self.soonHead:Hide()
			end
		else
			self.soonHead:Hide()
		end
		local height = -y
		f:SetSize(width, height)
		return width, height
	end

	return obj
end

ns.Layouts.ready = {
	order = 1,
	title = L["Ready board"],
	text = L["What is ready now, by spell. Below: what comes back next."],
	Create = Create,
}
