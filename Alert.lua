-- The request on the owner's screen: the spell's icon, who asks, and on whom. Up to three at once, each for
-- ten seconds or until clicked, with the raid warning sound.
local _, ns = ...
local L = ns.L
local W = ns.W

local Alert = {}
ns.Alert = Alert

local MAX = 3
local SHOW_FOR = 10
local TOP = -150
local STEP = 78

local slots = {}

local function Make(index)
	local f = CreateFrame("Button", nil, UIParent, "BackdropTemplate")
	f:SetSize(300, 70)
	f:SetFrameStrata("HIGH")
	f:SetBackdrop(W.BACKDROP)
	f:SetBackdropColor(0.03, 0.03, 0.04, 0.94)
	f:SetBackdropBorderColor(1, 0.82, 0, 1)
	f:SetPoint("TOP", UIParent, "TOP", 0, TOP - (index - 1) * STEP)
	f.icon = W.Icon(f, 50)
	f.icon:SetPoint("LEFT", 10, 0)
	f.icon:SetBackdropBorderColor(1, 0.82, 0, 1)
	f.from = W.Text(f, "GameFontHighlightSmall")
	f.from:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 12, -1)
	f.spell = W.Text(f, "GameFontNormalLarge")
	f.spell:SetPoint("TOPLEFT", f.from, "BOTTOMLEFT", 0, -3)
	f.target = W.Text(f, "GameFontHighlight")
	f.target:SetPoint("TOPLEFT", f.spell, "BOTTOMLEFT", 0, -3)
	f:RegisterForClicks("AnyUp")
	f:SetScript("OnClick", function(self) self:Hide() end)
	W.Tooltip(f, L["Click to close"])
	f:Hide()
	return f
end

-- All alert frames, made if needed (/cd shots moves them onto its stage)
function Alert.Frames()
	for i = 1, MAX do slots[i] = slots[i] or Make(i) end
	return slots
end

function Alert.HideAll()
	for _, f in ipairs(slots) do f:Hide() end
end

function Alert.Show(entry, from, target, demo)
	local slot
	for i = 1, MAX do
		slots[i] = slots[i] or Make(i)
		if not slots[i]:IsShown() then
			slot = slots[i]
			break
		end
	end
	if not slot then -- all three busy: the oldest makes room
		table.sort(slots, function(a, b) return (a.shownAt or 0) < (b.shownAt or 0) end)
		slot = slots[1]
		for i, f in ipairs(slots) do
			f:ClearAllPoints()
			f:SetPoint("TOP", UIParent, "TOP", 0, TOP - (i - 1) * STEP)
		end
	end
	slot.icon:SetIcon(entry.icon)
	slot.from:SetText((demo and (L["Demo"] .. ": ") or "") .. L["%s asks you for"]:format(from and ns.DisplayName(from) or "?"))
	slot.spell:SetText(entry.label)
	slot.target:SetText(target and L["on %s"]:format(target) or L["now, please"])
	local width = math.max(slot.from:GetStringWidth(), slot.spell:GetStringWidth(), slot.target:GetStringWidth())
	slot:SetWidth(math.max(240, width + 50 + 40))
	local stamp = GetTime()
	slot.shownAt = stamp
	slot:Show()
	C_Timer.After(SHOW_FOR, function()
		if slot.shownAt == stamp then slot:Hide() end
	end)
	if ns.db.sound then
		local sound = SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959
		pcall(PlaySound, sound, "Master")
	end
end
