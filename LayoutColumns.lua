-- Layout C, Spell columns: every spell a column with all its owners under it. Ready names are lit in their
-- class colour, the others grey with the time left. Click a lit name to request it.
-- The head is the spell icon; the spell name next to it is optional (Spell names in the options).
local _, ns = ...
local L = ns.L
local W = ns.W

ns.Layouts = ns.Layouts or {}

local GAP_X, GAP_Y = 10, 8
local ROW = 15
local ICON = 18

local function Create(parent, preview)
	local obj = { preview = preview }
	local f = CreateFrame("Frame", nil, parent)
	obj.frame = f

	obj.heads = W.Pool(function()
		local h = CreateFrame("Frame", nil, f)
		h.icon = W.Icon(h, ICON)
		h.icon:SetPoint("TOPLEFT", 0, 0)
		W.SpellTooltip(h.icon)
		h.label = W.Text(h, "GameFontNormalSmall")
		h.label:SetPoint("LEFT", h.icon, "RIGHT", 5, 0)
		h.label:SetJustifyH("LEFT")
		h.label:SetWordWrap(false)
		h.line = h:CreateTexture(nil, "ARTWORK")
		h.line:SetColorTexture(1, 0.82, 0, 0.25)
		h.line:SetHeight(1)
		h.line:SetPoint("TOPLEFT", h.icon, "BOTTOMLEFT", 0, -2)
		return h
	end)
	obj.interruptHead = W.Header(f, L["Interrupts"], 100)
	obj.rows = W.Pool(function()
		local b = W.NameButton(f)
		b:SetHeight(ROW)
		b.text:SetPoint("LEFT", 1, 0)
		b.text:SetJustifyH("LEFT")
		return b
	end)

	function obj:Render(model)
		local db = ns.db
		local names = db.spellNames == true
		local perRow = db.colPerRow or 6
		local colW = db.colWidth or 100
		local head = ICON + 5
		self.heads:ReleaseAll()
		self.rows:ReleaseAll()
		local x, y, lineHeight, col, count = 0, 0, 0, 0, 0
		local interruptHead = false
		for _, spell in ipairs(model.spells) do
			local owners = {}
			for _, owner in ipairs(spell.owners) do
				if not (db.hideWaiting and not owner.ready) then owners[#owners + 1] = owner end
			end
			if #owners > 0 and spell.interrupt and not interruptHead then
				-- the interrupts start a new line of columns, under a heading of their own
				interruptHead = true
				if col > 0 then
					col, x = 0, 0
					y = y - lineHeight - GAP_Y
					lineHeight = 0
				end
				self.interruptHead:ClearAllPoints()
				self.interruptHead:SetPoint("TOPLEFT", 0, y)
				y = y - 18
			end
			if #owners > 0 then
				count = count + 1
				local h = self.heads:Acquire()
				h:ClearAllPoints()
				h:SetPoint("TOPLEFT", f, "TOPLEFT", x, y)
				h:SetSize(colW, head)
				h.icon:SetIcon(spell.icon)
				h.icon.tex:SetDesaturated(spell.ready == 0) -- nobody ready: the head turns grey too
				h.icon:SetAlpha(spell.ready == 0 and 0.45 or 1)
				h.icon.spellId, h.icon.preview = spell.entry.linkId, self.preview
				h.icon:EnableMouse(not self.preview)
				h.label:SetWidth(colW - ICON - 5)
				h.label:SetText(names and spell.label or "")
				h.label:SetShown(names)
				h.line:SetWidth(colW)
				local yy = y - head
				for _, owner in ipairs(owners) do
					local b = self.rows:Acquire()
					W.PaintOwner(b, owner, self.preview, W.OwnerState(owner))
					b:ClearAllPoints()
					b:SetPoint("TOPLEFT", f, "TOPLEFT", x, yy)
					b:SetWidth(colW)
					b.text:SetWidth(colW - 36)
					yy = yy - ROW
				end
				lineHeight = math.max(lineHeight, y - yy)
				col = col + 1
				if col >= perRow then
					col, x = 0, 0
					y = y - lineHeight - GAP_Y
					lineHeight = 0
				else
					x = x + colW + GAP_X
				end
			end
		end
		local cols = math.min(perRow, math.max(1, count))
		local width = cols * (colW + GAP_X) - GAP_X
		local height = -y + lineHeight
		if col == 0 and count > 0 then height = -y - GAP_Y end
		height = math.max(height, 1)
		self.interruptHead:SetShown(interruptHead)
		self.interruptHead:SetLineWidth(width)
		f:SetSize(width, height)
		return width, height
	end

	return obj
end

ns.Layouts.columns = {
	order = 3,
	title = L["Spell columns"],
	text = L["Every owner under their spell. Shows the most, needs the widest window."],
	Create = Create,
}
