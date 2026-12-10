# Product

<!-- impeccable:product-schema 1 -->

## Platform

WoW: Forever game addon (Lua/XML UI inside the game client, Interface 16001). Not web; the HTML drafts in `drafts/` are mockups only.

## Stack

Lua + Blizzard FrameXML widgets, same conventions as Sven's ForeverADF addon (Core/Data/Frame/Options/Locale split, saved variables, BigWigs packager release on tags).

## Users

- **Raid leader and assists** (primary viewer): mid-pull, they need to see at a glance which raid cooldowns are ready and on whom, and call them.
- **Every other raid member** (reporter): has the addon installed because the guild expects it; by default sees no window, only broadcasts their own cooldowns and receives requests. Can turn the window on.

## Product Purpose

Show the raid leader which raid cooldowns are ready right now, with one click to request one from its owner. Success: the RL stops asking "is Rebirth up?" in voice.

## Positioning

Everyone runs it, so the state is reported by the owner's own client, not guessed from casts (ForeverCDs' "assumed ready ?" problem disappears). Lightweight: reporters pay almost nothing.

## Operating Context

40-man raids on WoW: Forever. Used in combat, while the RL is also playing. Glanced at, not read. Requests travel as whisper + addon message so they work in combat.

## Capabilities and Constraints

- Spells: raid utility (Rebirth, Soulstone, Innervate, Tranquility, Mana Tide, BoP, Lay on Hands, Divine Intervention, Fear Ward, Power Infusion), defensives (Shield Wall, Last Stand, Challenging Shout/Roar, Evasion …) and custom spell IDs. Every spell can be toggled on/off, like ForeverADF's debuff list.
- Window: shown for RL + assists by default, toggle for everyone else.
- Click a ready cooldown to request it: owner gets a centered alert + whisper.
- Forever "secret values": combat log and some unit data are unavailable in combat; own cooldowns are reported via addon messages. Exact in-combat readability of own spell cooldowns still to verify in the client.
- Undecided: name of slash command (`/cdy` proposed), frame layout (see drafts).

## Brand Commitments

Name: CooldownY. Blizzard-native look like Sven's other Forever addons (gold headings, dark backdrop, standard checkboxes and red panel buttons).

## Evidence on Hand

Prior art: ForeverCDs (druidjaidan, MIT), Forever: Raid Support (raemas, all rights reserved — ideas only, no code). No screenshots or users yet.

## Product Principles

1. Glanceable in combat beats complete.
2. Reporters pay nothing: no UI, minimal messages.
3. Truth from the owner's client, never guessed.
4. Every spell is opt-in/opt-out.
