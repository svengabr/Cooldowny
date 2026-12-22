# AGENTS.md

Notes for AI agents working on Cooldowny (folder and saved variables: Cooldowny / CooldownyDB).

**Status: discontinued by Sven on 2026-12-22**, because it does not work during boss encounters. Last version: 0.4.0.
Sven wants it removed from CurseForge; the GitHub repository stays. Do not tag a release: the workflow uploads to CurseForge.

## What the addon does

Raid cooldown tracker for WoW: Forever. Everyone in the raid runs it; each client reports its own cooldowns
by addon message, the raid leader's client draws them. Design: `docs/superpowers/specs/2026-12-09-cooldowny-design.md`.
UI drafts (not shipped): `drafts/` and https://claude.ai/artifact/DWLsTcYwMJFCd9U8hL4h5d

- `Data.lua` - built-in spells (key, ranks, items, fallback duration).
- `Locale.lua` - English keys, German overrides. `Locales/<code>.lua` - the other client languages (esES also
  serves esMX); `luajit tests/locales.lua` checks they have every key and keep the format specifiers.
- `Core.lua` - namespace, helpers, saved variables, spell index, roster, event bus (`ns.On`, `ns.Fire`), slash command.
- `Comm.lua` - protocol (H1/S1/R1), reporter (own cooldowns), viewer store, requests, missing list, nudge.
- `Demo.lua` - made-up raid for the demo and the previews.
- `Model.lua` - what the layouts draw, from Comm or Demo.
- `Widgets.lua` - shared widgets.
- `LayoutReady.lua`, `LayoutTray.lua`, `LayoutColumns.lua`, `LayoutBars.lua` - the four layouts: `Create(parent, preview)` returns
  an object with `frame` and `Render(model)` returning width and height.
- `Board.lua` - the window around the layout, visibility, missing list with the install button.
- `Alert.lua` - the request on the owner's screen.
- `Options.lua` - options window: Layout (cards with previews), General, Spells.
- `Shots.lua` - `/cd shots`: demo screenshots for the CurseForge gallery.
- `Probe.lua` - `/cd log`: records sends (with the client's result), received messages, encounters, combat and
  the addon restrictions into `CooldownyDB.probe`. `luajit tools/comm_report.lua <SavedVariables/Cooldowny.lua> ...`
  reports per boss fight whether messages got through; with two raiders' files it matches sends to receipts.

Internal events: CDY_READY, CDY_CHANGED (options), CDY_DATA (cooldown data), CDY_SPELLS (spell list), CDY_DEMO, CDY_POSITION,
CDY_SENT (every SendAddonMessage with its result, for Probe).

## Client facts to respect

- Interface 16001. Forever shortens classic cooldowns: durations come from the game; `base` in Data.lua is only
  the fallback until the first reading (stored in `CooldownyDB.learned`).
- Secret values: never compare or index a value without `ns.Plain` first; not even `~= nil` (use `ns.IsSecret`).
- `ns.Try` passes every return value on (GetRaidRosterInfo has 8). Addon messages count only from group members:
  S1/H1 on group channels, R1 by whisper. Player keys keep the realm for other realms (`ns.DisplayName` draws them).
- Forever names have a surname: `UnitName` returns it as the second value (not the realm). Always use
  `ns.UnitFullName(unit)` (Blizzard's `GetUnitName(unit, true)`), never `UnitName` directly.
- Checked with the wow-api MCP against build 1.60.1.71309 (2026-12-09): `IsPlayerSpell`/`IsSpellKnown` and the
  global `SendChatMessage` exist only in Blizzard's deprecated addons; use `C_SpellBook.IsSpellKnown` and
  `C_ChatInfo.SendChatMessage`. Blizzard ships its own cooldown sync (`Blizzard_CooldownBroadcaster`, prefix
  CDSyncTR) but sends through `C_Commentator`, which addons cannot use; its cooldown reading (isOnGCD) and
  channel rule (INSTANCE_CHAT) are mirrored here.
- `SendAddonMessage` may answer AddOnMessageLockdown or a throttle; Comm keeps the snapshot due and resends.
- Not yet verified in the client (2026-12-09): own spell cooldowns readable in combat, UNIT_SPELLCAST_SUCCEEDED
  of group units in instances. Fallbacks exist for both.
- CooldownY does not work during boss encounters (Sven and a CurseForge user, 2026-12-22); the README banner says
  so. Messages still got through in Onyxia on 2026-12-13. Likely cause, not yet confirmed with a `/cd log`
  recording: the client's lockdown (`Enum.AddOnRestrictionType` Encounter and Chat,
  `ADDON_RESTRICTION_STATE_CHANGED`, `C_ChatInfo.InChatMessagingLockdown`, send result AddOnMessageLockdown (11)).
  `/cd log` and `tools/comm_report.lua` show when and where it is active.

## Rules

- English only in the repo, other languages in `Locale.lua` and the TOC notes.
- Conventional Commits.
- `luajit tests/smoke.lua` runs the files against stubbed API (catches nil errors, proves nothing in game).
- luacheck: `docker run --rm -v "$PWD:/data" -w /data ghcr.io/lunarmodules/luacheck .`

## Release

Like ForeverADF: tag `vX.Y.Z` after a CHANGELOG section; `.github/workflows/release.yml` packages it. The
CurseForge project 1863848 (`## X-Curse-Project-ID` in the TOC). The release workflow still needs the repo secret `CF_API_KEY`.
