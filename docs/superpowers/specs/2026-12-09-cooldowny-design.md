# Cooldowny – design

Date: 2026-12-09. Approved by Sven in chat ("bitte alles umsetzen"), from the canvas drafts
https://claude.ai/artifact/DWLsTcYwMJFCd9U8hL4h5d

## Intent

A lightweight WoW: Forever addon that everyone in the raid installs. It shows the raid leader which raid
cooldowns are ready, lets him request one with a click, and shows who has not installed it yet so he can
ask them to.

## Goals

- Every client reports only its own cooldowns. No inspects, no combat log, no guessing.
- Window for raid leader and assists by default, a toggle for everyone else.
- Three layouts, switchable in the options on cards with a live preview (like Guildy's online-style cards):
  A Ready board, B Icon tray, C Spell columns.
- Click a ready player: addon whisper (centered alert + sound on the owner's screen) plus an optional chat
  whisper with the spell link.
- Raid utility, defensives and own spells by ID; every spell can be ticked on and off (like ForeverADF).
- List of group members without Cooldowny, with a button that whispers them an install request.
- Demo mode: the window with made-up players and running timers, without a group, to see every layout.

## Non-goals

- No guessing for players without the addon (they are listed as missing instead).
- No combat log, no inspect, no secure frames.
- Languages: English and German only for now.

## Constraints (Forever client)

- Forever shortens classic durations: durations come from the game, never from a table. The table's base
  cooldown is only a fallback until a first reading.
- Secret values: own cooldowns may be secret in combat (`C_Secrets.ShouldSpellCooldownBeSecret`). Then the
  reporter falls back to its own UNIT_SPELLCAST_SUCCEEDED plus the duration learned earlier.
- `SendAddonMessage` can answer `AddOnMessageLockdown` or a throttle: the snapshot stays due and is sent
  again every few seconds and when combat ends. Timers already known keep running on the viewer.
- Viewer fallback: UNIT_SPELLCAST_SUCCEEDED of group units, when not secret, restarts a known cooldown.

## Approaches considered

1. Owner reports via addon messages (chosen): exact, cheap, needs everyone installed (which is the premise).
2. Viewer infers from casts like ForeverCDs: works without the addon, but guesses and casts are secret in
   instances.
3. Hybrid with inspects for talents: costly and slow; not needed when the owner's client knows its spells.

## Protocol (prefix `Cooldowny`, version 1)

- `H1|<ids>` to the group: "send your state". `ids` = the sender's own custom spell IDs, so reporters add
  them for this session.
- `S1|<dead>|key:rem:dur,...` to the group: full snapshot of the sender's known tracked spells. Sent by every
  member, also with no spells (so the viewer knows the addon is there).
- `R1|<key>|<target>` whisper to the owner: a request.

## Left to the builder

Widget details, sizes, exact strings, pooling.
