-- Layout C, Spell columns: every spell a column with all its owners under it. Ready names are lit in their
-- class colour, the others dim with the time left. Click a lit name to request it.
local _, ns = ...
local L = ns.L
local W = ns.W

ns.Layouts = ns.Layouts or {}

local GAP_X, GAP_Y = 8, 10
local ROW = 14
local HEAD = 22

local function Create(parent, preview)
	local obj = { preview = preview }
	local f = CreateFrame("Frame", nil, parent)
	obj.frame = f

	obj.heads = W.Pool(function()
		local h = CreateFrame("Frame", nil, f)
		h.icon = W.Icon(h, 18)
		h.icon:SetPoint("TOPLEFT", 0, 0)
		h.label = W.Text(h, "GameFontNormalSmall")
		h.label:SetPoint("TOPLEFT", 22, -1)
		h.label:SetJustifyH("LEFT")
		h.label:SetJustifyV("TOP")
		h.label:SetMaxLines(2)
		return h
	end)
	obj.rows = W.Pool(function()
		local b = W.NameButton(f)
		b:SetHeight(ROW)
		b.text:SetPoint("LEFT", 1, 0)
		return b
	end)

	function obj:Render(model)
		local db = ns.db
		local perRow = db.colPerRow or 6
		local colW = db.colWidth or 100
		self.heads:ReleaseAll()
		self.rows:ReleaseAll()
		local count = #model.spells
		local x, y, lineHeight, col = 0, 0, 0, 0
		for _, spell in ipairs(model.spells) do
			local h = self.heads:Acquire()
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", x, y)
			h:SetSize(colW, HEAD)
			h.icon:SetIcon(spell.icon)
			h.label:SetWidth(colW - 24)
			h.label:SetText(spell.label)
			local yy = y - HEAD
			for _, owner in ipairs(spell.owners) do
				if not (db.hideWaiting and not owner.ready) then
					local b = self.rows:Acquire()
					W.PaintOwner(b, owner, self.preview, W.OwnerState(owner))
					b:ClearAllPoints()
					b:SetPoint("TOPLEFT", f, "TOPLEFT", x, yy)
					b:SetWidth(colW)
					b.text:SetWidth(colW - 40)
					b.text:SetJustifyH("LEFT")
					yy = yy - ROW
				end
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
		local cols = math.min(perRow, math.max(1, count))
		local width = cols * (colW + GAP_X) - GAP_X
		local height = -y + lineHeight
		if col == 0 and count > 0 then height = -y - GAP_Y end
		height = math.max(height, 1)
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
