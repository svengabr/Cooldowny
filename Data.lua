-- The cooldowns Cooldowny knows out of the box.
--
-- key      stable id, used in the saved variables and in the addon messages (keep it short)
-- name     English name, for readers of this file only: the label comes from the client, in its language
-- class    class file of the owners
-- group    "utility" (raid utility), "defensive", "offensive" or "interrupt" (all off by default: for bosses
--          whose casts the raid must stop)
-- ids      spell ids of all ranks. The highest rank the player knows is the one read.
-- items    for cooldowns that live on items (Soulstone): the item ids, read with the item cooldown
-- casts    spell ids whose successful cast starts the cooldown when the ids above are not cast directly
-- label    spell id whose client name and icon stand for the entry, when not ids[1]
-- base     fallback duration in seconds, used only until the game reported the real one once. Forever
--          shortens several classic cooldowns, so the real duration always comes from the game.
-- icon     fallback icon (file name in Interface\Icons) when the client has no texture
-- active   seconds the effect lasts after the cast (fallback; Forever may differ): the Bars layout draws it
-- default  ticked on a fresh install
local _, ns = ...

ns.Spells = {
	{ key = "rebirth", name = "Rebirth", class = "DRUID", group = "utility",
		ids = { 20484, 20739, 20742, 20747, 20748 }, base = 1800, icon = "Spell_Nature_Reincarnation", default = true },
	{ key = "soul", name = "Soulstone Resurrection", class = "WARLOCK", group = "utility",
		ids = { 693, 20752, 20755, 20756, 20757 }, items = { 5232, 16892, 16893, 16895, 16896 },
		casts = { 20707, 20762, 20763, 20764, 20765 }, label = 20707, base = 1800,
		icon = "Spell_Shadow_SoulGem", default = true },
	{ key = "innerv", active = 20, name = "Innervate", class = "DRUID", group = "utility",
		ids = { 29166 }, base = 360, icon = "Spell_Nature_Lightning", default = true },
	{ key = "tranq", active = 10, name = "Tranquility", class = "DRUID", group = "utility",
		ids = { 740, 8918, 9862, 9863 }, base = 300, icon = "Spell_Nature_Tranquility", default = true },
	{ key = "tide", active = 12, name = "Mana Tide Totem", class = "SHAMAN", group = "utility",
		ids = { 16190, 17354, 17359 }, base = 300, icon = "Spell_Frost_SummonWaterElemental", default = true },
	{ key = "bop", active = 10, name = "Blessing of Protection", class = "PALADIN", group = "utility",
		ids = { 1022, 5599, 10278 }, base = 300, icon = "Spell_Holy_SealOfProtection", default = true },
	{ key = "loh", name = "Lay on Hands", class = "PALADIN", group = "utility",
		ids = { 633, 2800, 10310 }, base = 3600, icon = "Spell_Holy_LayOnHands", default = true },
	{ key = "di", name = "Divine Intervention", class = "PALADIN", group = "utility",
		ids = { 19752 }, base = 3600, icon = "Spell_Nature_TimeStop", default = true },
	{ key = "fward", name = "Fear Ward", class = "PRIEST", group = "utility",
		ids = { 6346 }, base = 30, icon = "Spell_Holy_Excorcism", default = true },
	{ key = "pi", active = 15, name = "Power Infusion", class = "PRIEST", group = "utility",
		ids = { 10060 }, base = 180, icon = "Spell_Holy_PowerInfusion", default = true },

	{ key = "swall", active = 10, name = "Shield Wall", class = "WARRIOR", group = "defensive",
		ids = { 871 }, base = 1800, icon = "Ability_Warrior_ShieldWall", default = true },
	{ key = "lstand", active = 20, name = "Last Stand", class = "WARRIOR", group = "defensive",
		ids = { 12975 }, base = 600, icon = "Spell_Holy_AshesToAshes", default = true },
	{ key = "cshout", active = 6, name = "Challenging Shout", class = "WARRIOR", group = "defensive",
		ids = { 1161 }, base = 600, icon = "Ability_BullRush", default = true },
	{ key = "croar", active = 6, name = "Challenging Roar", class = "DRUID", group = "defensive",
		ids = { 5209 }, base = 600, icon = "Ability_Druid_ChallangingRoar", default = true },
	{ key = "frenzy", active = 10, name = "Frenzied Regeneration", class = "DRUID", group = "defensive",
		ids = { 22842, 22895, 22896 }, base = 180, icon = "Ability_BullRush", default = true },
	{ key = "dshield", active = 12, name = "Divine Shield", class = "PALADIN", group = "defensive",
		ids = { 642, 1020 }, base = 300, icon = "Spell_Holy_DivineIntervention" },
	{ key = "iblock", active = 10, name = "Ice Block", class = "MAGE", group = "defensive",
		ids = { 11958 }, base = 300, icon = "Spell_Frost_Frost" },
	{ key = "evasion", active = 15, name = "Evasion", class = "ROGUE", group = "defensive",
		ids = { 5277 }, base = 300, icon = "Spell_Shadow_ShadowWard" },

	{ key = "reck", active = 15, name = "Recklessness", class = "WARRIOR", group = "offensive",
		ids = { 1719 }, base = 1800, icon = "Ability_CriticalStrike", default = true },
	{ key = "dwish", active = 30, name = "Death Wish", class = "WARRIOR", group = "offensive",
		ids = { 12328 }, base = 180, icon = "Spell_Shadow_DeathPact", default = true },
	{ key = "apower", active = 15, name = "Arcane Power", class = "MAGE", group = "offensive",
		ids = { 12042 }, base = 180, icon = "Spell_Nature_Lightning", default = true },
	{ key = "combust", name = "Combustion", class = "MAGE", group = "offensive",
		ids = { 11129 }, base = 180, icon = "Spell_Fire_SealOfFire" },
	{ key = "pom", name = "Presence of Mind", class = "MAGE", group = "offensive",
		ids = { 12043 }, base = 180, icon = "Spell_Nature_EnchantArmor" },
	{ key = "arush", active = 15, name = "Adrenaline Rush", class = "ROGUE", group = "offensive",
		ids = { 13750 }, base = 300, icon = "Spell_Shadow_ShadowWordDominate", default = true },
	{ key = "bflurry", active = 15, name = "Blade Flurry", class = "ROGUE", group = "offensive",
		ids = { 13877 }, base = 120, icon = "Ability_Warrior_PunishingBlow" },
	{ key = "rfire", active = 15, name = "Rapid Fire", class = "HUNTER", group = "offensive",
		ids = { 3045 }, base = 300, icon = "Ability_Hunter_RunningShot", default = true },
	{ key = "bwrath", active = 18, name = "Bestial Wrath", class = "HUNTER", group = "offensive",
		ids = { 19574 }, base = 120, icon = "Ability_Druid_FerociousBite" },
	{ key = "ifocus", name = "Inner Focus", class = "PRIEST", group = "offensive",
		ids = { 14751 }, base = 180, icon = "Spell_Frost_WindWalkOn" },
	{ key = "emastery", name = "Elemental Mastery", class = "SHAMAN", group = "offensive",
		ids = { 16166 }, base = 180, icon = "Spell_Nature_WispHeal" },

	{ key = "kick", name = "Kick", class = "ROGUE", group = "interrupt",
		ids = { 1766, 1767, 1768, 1769 }, base = 10, icon = "Ability_Kick" },
	{ key = "cspell", name = "Counterspell", class = "MAGE", group = "interrupt",
		ids = { 2139 }, base = 30, icon = "Spell_Frost_IceShock" },
	{ key = "eshock", name = "Earth Shock", class = "SHAMAN", group = "interrupt",
		ids = { 8042, 8044, 8045, 8046, 10412, 10413, 10414 }, base = 6, icon = "Spell_Nature_EarthShock" },
	{ key = "pummel", name = "Pummel", class = "WARRIOR", group = "interrupt",
		ids = { 6552, 6554 }, base = 10, icon = "INV_Gauntlets_04" },
	{ key = "sbash", name = "Shield Bash", class = "WARRIOR", group = "interrupt",
		ids = { 72, 1671, 1672 }, base = 12, icon = "Ability_Warrior_ShieldBash" },
	{ key = "fcharge", name = "Feral Charge", class = "DRUID", group = "interrupt",
		ids = { 16979 }, base = 15, icon = "Ability_Hunter_Pet_Bear" },
	{ key = "silence", name = "Silence", class = "PRIEST", group = "interrupt",
		ids = { 15487 }, base = 45, icon = "Spell_Shadow_ImpPhaseShift" },
	{ key = "hoj", name = "Hammer of Justice", class = "PALADIN", group = "interrupt",
		ids = { 853, 5588, 5589, 10308 }, base = 60, icon = "Spell_Holy_SealOfMight" },
}
