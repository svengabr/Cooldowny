# Changelog

## 0.4.0

- Known limit: CooldownY does not work during boss encounters. It relies on addon messages between players, and
  the game can block those there. Outside boss encounters it works as before.
- `/cd log` records the addon messages in boss fights: every send with the result the game gave, every message
  that arrived, encounter start and end, and the game's addon restrictions. After each boss a chat line says
  how many messages arrived and how many of yours were held back. `tools/comm_report.lua` (in the GitHub repository) turns the saved
  recording into a report per fight, and with two raiders' files shows which messages reached the other.

## 0.3.1

- Fix: clicking a ready player reached nobody but yourself. The request and its chat whisper went to the
  name as addon messages deliver it ("Name-…"), which Forever cannot whisper. They now go to the player's
  name as the raid shows it, the same name Blizzard's whisper menu uses.

## 0.3.0

- A fresh install starts small: only the essentials are ticked, Rebirth, Innervate, Lay on Hands and the tank
  cooldowns (Shield Wall, Last Stand, Challenging Shout, Challenging Roar, Frenzied Regeneration). Offensive
  cooldowns and interrupts start off. Existing installs keep the spells they had.
- New option "Only in raids" (on by default): the window stays hidden in a 5-player party.

## 0.2.1

- Much lighter on the frame rate: the window used to rebuild everything four times a second and read the
  whole raid roster each time, a small hitch every quarter second. Now it only counts the times down and
  rebuilds when new reports arrive (or once a second); the roster is read once per group change.
- Spells with charges count their recharge as the cooldown.
- The name is written CooldownY everywhere in the game.

## 0.2.0

- Offensive cooldowns get a block of their own under an "Offensives" heading in every layout, between the
  raid cooldowns and the interrupts.
- Translated into French, Spanish, Italian, Brazilian Portuguese, Russian, Korean and Chinese (simplified
  and traditional), besides English and German.
- Frenzied Regeneration (druid) among the defensives.
- Fix: in a raid, reports of players whose name came with a realm were dropped as if from strangers, so only
  your own cooldowns showed. Player names are now matched without the realm.
- `/cd gif` shows the Bars layout on the neutral stage for half a minute; `tools/make_gif.py --record` films
  it with ffmpeg and makes a smooth animated GIF.
- Interrupts get a block of their own under an "Interrupts" heading in every layout, and stay out of
  Coming up.
- `/cd shots`: the pictures match their step (they were one step late), the window is centred and drawn
  larger, and the options are shown alone. `tools/crop_shots.py` cuts the pictures down for the gallery.
- Spell icons the client did not have at login are asked for again.
- `/cd` is the main command now; `/cdy` and `/cooldowny` keep working.
- Interrupts, off until ticked: Kick, Counterspell, Earth Shock, Pummel, Shield Bash, Feral Charge, Silence,
  Hammer of Justice. For bosses whose casts the raid must stop.
- Offensive cooldowns: Recklessness, Death Wish, Arcane Power, Adrenaline Rush, Rapid Fire (on by default),
  Combustion, Presence of Mind, Blade Flurry, Bestial Wrath, Inner Focus, Elemental Mastery (off by default).
- A running effect (Shield Wall up, Recklessness on) shows in every layout with the seconds it has left.
  The demo always has one running. In the Bars layout an active bar pulses inside a green frame.
- `/cd shots` takes screenshots of the demo on a neutral background (world and the rest of the interface
  hidden): every layout, the request alert and the options tabs.
- The package leaves out the logo sources.

## 0.1.1

- Ready board keeps a row for every spell: with nobody ready it turns grey and shows who gets it back first,
  so the window no longer jumps when cooldowns start or end. Coming up keeps its height too.
- Spell columns: the spell icon turns grey when nobody has it ready.

## 0.1.0

- First version: every client reports its own raid cooldowns, the raid leader and assists see them.
- Four layouts, picked on cards with a live preview: Ready board, Icon tray, Spell columns, Bars (one bar per
  player in class colour; a cast drains it while the effect runs, then it fills up again).
- Background opacity, optional title line and spell names; names in their class colour without a box.
- Click a ready player to request the cooldown: centered alert with sound on their screen, plus a whisper.
- Group members without Cooldowny are listed, with a button that asks them to install it.
- Demo mode (`/cdy demo`) with made-up raid members, also without a group.
- Raid utility and defensives, each can be ticked on and off; own spells by spell ID.
