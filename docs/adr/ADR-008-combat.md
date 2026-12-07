# ADR-008: Combat (power ranks, parries that run out, stamina abilities, masteries, armed enemies)

Status: built 2026-12-07. Numbers live in `data/combat.json`; tune them there.

## Context
The developer (2026-12-07): "work more on the power scale... a mastery on every fighting style (weapon, blade, fist)...
organize the combat mechanics better, like AC Odyssey, but with guns... your parry ability isn't infinite nor the
enemy's. Add RPG points to each one." Before this: parry and the enemy's block had no limit, enemies only punched,
and a few stat points made you hit far harder (`(attacker/target)^0.6` is very steep near 1).

## Decision

### Power scale
- One number, as in ADR-005 (own + crew; the crew still counts, the developer's choice). Mastery levels now count too.
- Hits are scaled by `((attacker + 9) / (target + 9))^0.6`. The 9 flattens the bottom (5 vs 1 is now x1.2, was x2.6)
  and changes almost nothing at the top.
- Ranks, so the number means something: Ordinary (under 2.5), Fighter (2.5), Veteran (10), Elite (40),
  Master (150), Legend (600). A rank decides how many parries someone has, how big their guard is, how often they
  swing heavy, and how hard they are to stagger.
- Soldiers and pirates are Fighters (power 4), the start brute stays Ordinary, townsfolk 1.
- Information rule: you learn someone's rank by fighting them (it joins the facts over their head). You see their weapon
  when they draw it, which is when they fight.

### The moves (AC Odyssey's shape)
| Move | Keys / pad | What it does |
|---|---|---|
| Light attack | click, F / X | the three-hit combo; with a pistol: a shot |
| Heavy attack | V / right trigger | slow, more stamina, breaks guards, can't be parried; with a pistol: a strike with the butt |
| Guard / parry | C / LB | guard soaks, a press just before the blow parries |
| Dodge | Q / B | a perfect dodge (the blow arrives as you start) gives stamina back |
| Abilities | G, H / left trigger, D-pad down | cost stamina; they follow the weapon in your hand |
| Shockwave | R / RB | as before |

Enemy warnings: **yellow** = you can parry it; **red** (grab, knockdown, heavy, gunshot) = get out of the way.

### Parries run out
- You: 2 parries, one comes back every 6 s. With none left a well-timed press is only a block. Re-pressing guard
  within 0.5 s does not open a new parry window (no mashing).
- Enemies: 0 to 4 by rank, one back every 8 s. A guarding enemy with a parry left turns your light hit and staggers you.
- Enemy guard is now finite too: soaked damage drains it; at zero they are broken and stunned, then it refills.

### Stamina pays for everything
No second bar (developer, 2026-12-07: stamina is the one resource, as in the HUD sketch). Abilities cost 25 to 60
stamina; a parry or a perfect dodge gives 20 back; Second Wind also needs 30 s between uses.

**The six abilities are placeholders.** Later the player creates their own abilities, in a system the developer will
design. Don't add more ready-made ones.

### Mastery: Fists, Blades, Guns
- Landing hits and knocking people out with a style raises it (levels 0 to 10). Each level: +2% damage with that style,
  +1 power, and **1 point of that style**.
- Each style spends its points on 2 abilities and 2 passives of 4 ranks:

| Style | Abilities | Passives |
|---|---|---|
| Fists | Kick (breaks guard, throws them back), Second Wind (heal) | Heavy Hands (fist damage), Footwork (dodge sooner) |
| Blades | Whirlwind (all round you), Lunge (dash and cut) | Keen Edge (blade damage), Duelist (parries return faster; a third at rank 4) |
| Guns | Quick Load, Deadeye (next hit counts as a head shot) | Steady Hands (gun damage), Fast Fingers (reload) |

Character stats (strength, toughness...) stay as they are: those are your body, masteries are your skill.

### Enemies with steel and powder
Soldiers carry cutlasses (some a pistol), pirates knives and cutlasses (some a pistol), captains a sabre or pistol;
townsfolk use their fists. A gunner aims for a second (red) before firing; dodging, cover or distance saves you; then
they reload and close in.

## Options considered
- **One shared skill tree** instead of per style: fewer menus, but then fighting with fists could buy gun skills.
- **Parry as a chance (dice)** instead of charges: unreadable, and untestable by the player.
- **Extra health by rank:** left out; the power formula already makes the strong slow to drop.

## Consequences
- New: `data/combat.json`, `src/sim/combat.gd` (pure rules), `src/view/player/fighting.gd`, a Combat page in the
  game menu, `tests/test_combat_v3.gd`. Mastery and perks are saved; parry charges are not.
- Not built: weapons dropping from the beaten, enemies fighting as a coordinated group, boss moves (ADR-004 R4).
