# CooldownY - Raid Cooldown Tracker

> ## ⚠️ Discontinued
>
> **CooldownY is no longer developed.** It does not work during boss encounters: it relies on addon messages
> between players, and WoW: Forever can block those there. We don't know of a way around it, and without boss
> fights a raid cooldown tracker is of little use.
>
> The last version stays available under [Releases](https://github.com/svengabr/Cooldowny/releases) and works
> outside boss encounters, but there will be no further updates. Thank you to everyone who tried it.

A lightweight raid cooldown tracker for WoW: Forever. Everyone in the raid installs it. The raid leader
sees which raid cooldowns are ready, requests one with a click, and sees who has not installed it yet.

From the creator of [GuildY](https://www.curseforge.com/wow/addons/guildy) and [RaidY](https://raidy.app).

![CooldownY: the Bars layout in the demo](media/cooldowny.gif)

## What it does

- Every client reports only its own cooldowns to the group. Nothing is guessed from casts and nobody is
  inspected, so what the window shows is what the owner's game says.
- The window shows for the raid leader and assists (in a party: the leader). Everyone else can switch it on.
- Four layouts, picked in the options on cards with a live preview:
  - **Ready board**: what is ready now, grouped by spell, and below it what comes back next.
  - **Icon tray**: one icon per spell with the number of ready players. The smallest window.
  - **Spell columns**: every owner under their spell. Shows the most.
  - **Bars**: one bar per player in class colour. A cast drains it while the effect runs, then it fills up
    again in grey until the spell is back.
- Background opacity, scale, and optional title line and spell names, so the window can be as small as you like.
- Click a ready player and they get your request in the middle of his screen, with a sound and, if you want,
  a whisper with the spell link.
- Under the cooldowns: who in the group runs CooldownY and who does not. **Ask to install** whispers the
  missing players a short note.
- **Demo mode** shows the window with made-up raid members and running timers, without a group.

## Spells

| Group | Spells |
| --- | --- |
| Raid utility | Rebirth, Soulstone Resurrection, Innervate, Tranquility, Mana Tide Totem, Blessing of Protection, Lay on Hands, Divine Intervention, Fear Ward, Power Infusion |
| Defensives | Shield Wall, Last Stand, Challenging Shout, Challenging Roar, Frenzied Regeneration; off until ticked: Divine Shield, Ice Block, Evasion |
| Offensives | Recklessness, Death Wish, Arcane Power, Adrenaline Rush, Rapid Fire; off until ticked: Combustion, Presence of Mind, Blade Flurry, Bestial Wrath, Inner Focus, Elemental Mastery |
| Interrupts | all off until ticked: Kick, Counterspell, Earth Shock, Pummel, Shield Bash, Feral Charge, Silence, Hammer of Justice |

Each can be ticked on and off. Anything else you add by spell ID; players who have it report it once your
window is open.

## Commands

`/cd` opens the options. `/cd demo` starts and stops the demo. `/cd show`, `/cd hide`, `/cd lock`,
`/cd reset` and `/cd missing` do what they say. `/cd shots` runs the demo and takes screenshots of
every layout, the request alert and the options. Hold Shift and drag to move the window.

`/cd log` records the addon messages in boss fights: what was sent, what arrived, and whether the game held
messages back. After each boss it prints a line in chat. The recording is saved at logout or `/reload`, and
`luajit tools/comm_report.lua <file>` (from the repository) turns it into a report per fight. The file is
`WTF/Account/<ACCOUNT>/<Realm>/<Character>/SavedVariables/Cooldowny.lua`. `/cd log` again stops it,
`/cd log clear` deletes the recordings.

## About me

I'm Sven. I've been a software developer for over 20 years, and I write and maintain my World of Warcraft
addons in my free time. They are free and open source, and they will stay that way.

## License

GPL-3.0-or-later
