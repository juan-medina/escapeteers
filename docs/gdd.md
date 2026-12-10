# GAME DESIGN DOCUMENT: ESCAPETEERS

**Working Title:** Escapeteers  
**Genre:** Top-Down Squad Dungeon Crawler / Horde Survival  
**Target Platform:** PC  
**Inspiration:** Cannon Fodder (Squad movement & attrition), Gauntlet (Dungeon rooms & key-door progression), Vampire Survivors (Zero-button auto-combat)  

---

## 1. High Concept
Lead an auto-battling fellowship of survivors through a procedurally generated dungeon divided into a central hub and four color-gated wings. Choose your starting leader, steer your growing party through themed encounter chambers and optional special event rooms, draft new heroes (including secret allies), collect dungeon potions and Reroll Coins, upgrade hero classes with battle XP, log discoveries in the Dungeon Codex, survive wandering patrols and localized spike hazards, hunt down color-coded keys to unlock wing doors, confront optional Wing Boss Lairs, and reach Wing 4's sunlit Exit Door to break free for high scores.

---

## 2. Core Design Pillars
- **The Fellowship Formation:** Your squad surrounds you in layered rings. Standing still forms a protective circle around you; walking parts the vanguard ahead and causes the group to flow around your flanks and rear in a trailing crescent.
- **Stick-Only Spatial Control:** No manual combat or stance buttons. All shooting, melee strikes, and healing trigger automatically based on proximity, targeting priority, and cooldowns. When out of combat, the squad automatically builds sprint speed to keep exploration brisk. Gameplay focuses on spatial navigation: closing distance for melee units, keeping ranged units in line of sight, dodging telegraphed mechanics, and steering trailing companions away from hazards.
- **Squad Drafting & Class Progression:** Rescue mystery survivors waiting in dungeon rooms to draft a new hero from a set of candidates (favoring underrepresented classes, with early healer availability). Defeating enemies awards squad experience; leveling up lets you upgrade an active hero class (weighted toward lower-level classes when four or more classes are active), boosting stats of all current and future squad members of that class while healing existing members of that class to full. Reroll Coins let you spend **2 coins** to reroll Recruit or Level-Up offers (guaranteeing 2 new choices) or **6 coins** to choose any eligible hero or active class directly.
- **Color-Coded Key, Door & Shortcut Progression:** Four colored sectors (**Green**, **Yellow**, **Blue**, **Red**) gate deeper dungeon wings. Matching keys sit in lateral branches; key chambers conceal wall levers that open Zelda-style shortcut loops back toward the locked sector door.
- **Mindful Hazard Navigation & Special Event Rooms:** Cycling floor spike traps punish careless steering—especially while sprinting out of combat—requiring wide turns so trailing allies stay safe. Optional **Special Event Chambers** triggered via Cursed Chests raise spatial pressure through **Blood Spike Arenas**, **Cursed Ambush** lock-ins, **Cursed Obelisks**, and **Rune Plates**.
- **Wing Boss Lairs & Unified Enrage:** Each of the four wings hides an optional Wing Boss Lair against one of four non-repeating named bosses drawn from the eight-boss pool (**Elozeny**, **Esparraghorn**, **Mardelock**, **Sharnrisu**, **RightBigEye**, **Adirban**, **Sunastall**, **Starnatz**). Instead of separate disconnected phases, all bosses trigger a unified **Enrage** below **50% HP** with enhanced attack patterns and time-stacking escalation, rewarding decisive ~25/75 balanced squads and punishing pure stall compositions.

---

## 3. World & Level Design
The dungeon is procedurally generated as an ascending labyrinth of interconnected rooms and corridors structured around directional progression, exploration, and lock-and-key advancement:

- **Hub-and-Wings Progression (Quick / Daily & Standard Runs):** Before selecting a leader, players choose between **Quick / Daily** (**2 color-gated wings**, 30 rooms, 2 keys/doors, 2 random bosses, ~15–20 min) and **Standard** (**4 color-gated wings**, 50 rooms, 4 keys/doors, 4 bosses, ~30–40 min). Both use fresh random dungeon seeds; the party begins in a central hub chamber and unlocks colored quadrant wings (**Blue**, **Green**, **Yellow**, **Red** in randomized order) until reaching the final wing's open **Exit Door**.
- **Themed Room Encounters & Wandering Patrols:** Each encounter room draws from eight chamber themes (**Slime Pit**, **Bone Swarm**, **Archer Garrison**, **Necro Crypt**, **Armored Orc Barracks**, **Hellhound Kennel**, **Hellbat Roost**, **Ghostfire Sanctum**) without repeating adjacent themes. Cleared rooms remain dynamic over time via **Wandering Patrols** that can reclaim explored territory.
- **Four Optional Special Event Chambers:** Marked by a central Cursed Chest (skippable if untouched):
  - **Blood Spike Arena (Trap Arena):** Outer blood spike rings erupt inward toward the center (dealing heavy HP damage to heroes while leaving monsters unharmed) until all spawned enemies are defeated to disarm the spikes and unlock the chest.
  - **Cursed Ambush (Lock-In Waves):** Sliding stone barriers seal every doorway while three escalating pentagram waves materialize—culminating in double Necromancers and escorts—until all waves fall.
  - **Cursed Obelisks (Shield Pylons):** Exits remain open while four corner orbs project purple immunity tethers onto guards (knockback, slow, and stun still apply); shattering all four obelisks exposes and clears the room.
  - **Rune Plates (Hold-the-Zone):** Exits remain open while three arcane circles form around the chest under a steady enemy trickle. Standing in a circle charges it (leaving decays progress slowly; stepping onto a different circle resets the prior one). Each completed rune emits a knockback shockwave; finishing the third purges remaining foes.
- **Dungeon Pickups & Visibility:** Pickups render on a dedicated front layer with magnetic pull toward the leader (plus pop-bounce drops from chests and defeated enemies), while the leader renders on top so both items and the player stay readable in large squads:
  - **Reroll Coin:** Spinning gold coin awarded by Special Event (`2` coins) and Boss Lair (`3` coins) chests plus sparse chamber/corridor spawns (with one guaranteed near the entrance), spent for **2-coin Rerolls** or **6-coin Direct Hero Picks**.
  - **Health Potion:** Ruby flask dropped mid-combat by defeated enemies only when the squad is injured (no magnetic pull at full HP), restoring 44% max HP across 4 rapid waves.
  - **Speed Potion:** Azure elixir scattered in chambers and corridors boosting movement speed by 40% and attack speed by 30% for 12 seconds.
  - **Fury Potion:** Golden draught dropped mid-combat by defeated enemies while foes remain alive, increasing squad attack damage by 35% for 12 seconds.
  - **XP Elixir:** Violet flask guaranteed from Special Event and Boss Lair chests (plus rare room/corridor finds), pouring 35% of a level's XP across 5 rapid pulses.
- **Atmospheric Dungeon Lighting:** Wall-mounted torches along corridors and candle posts across chambers carve warm pools of visibility out of dungeon darkness, complemented by Torchero's mobile flame aura.
- **Color-Coded Doors, Keys & Shortcut Levers:** Sealed sector doors block passage north. Claiming each wing key unlocks the matching door, and a hidden wall lever inside the key chamber opens a direct shortcut tunnel (stocked with a Speed Potion) back toward the locked gate.
- **Localized Spike Trap Areas:** Cycling floor spikes placed sparingly at corridor chokepoints, room corners, and key approaches harm heroes and ground monsters alike while flying enemies and bosses pass over them unharmed.

---

## 4. The Squad (The Escapeteers)
Before entering the dungeon, the player selects a starting hero class to act as the lead character and focal point of the fellowship. Mystery survivors waiting in dungeon chambers trigger recruitment drafts upon contact, while fallen companions leave behind **Tombstones** in the dungeon.

### Progression, HUD & Meta Tracking
- **Squad Experience, Weighted Rolls & Stat Scaling:** Defeating enemies fills the squad XP bar. Leveling up presents active squad classes (weighted toward lower-level classes when four or more classes are held). Upgrading a class restores existing members of that class to full HP, compounds health and damage, and reduces cooldowns via an attack-speed divisor formula (`base / (1.0 + (level - 1) * rate)`) so attack cadence scales smoothly without reaching zero cooldown.
- **Tactical HUD, Telegraphs & Throttled Audio:** Features a live squad health grid, live per-class DPS breakdown, XP tracker, Escapee tracker, boss health bar with live `[ENRAGED]` stack tags, toggleable dungeon map (explored rooms, danger levels, keys, sealed doors), Game Over Score Card, per-leader Escape Mastery badges (`QK` / `STD` / `Q+S`) on Hero Select, and a **Dungeon Codex** logging **Heroes**, **Enemies**, **Bosses**, **Events**, **Items**, **Mechanics**, and **Feats**. Combat audio uses a 3-tier throttled SFX hierarchy so critical alerts (deaths, telegraphs, trap triggers) always cut through dense horde skirmishes.

### Formation & Engagement Behaviors
- **Multi-Ring Inner Support & Auto-Rotate Frontline:** Healers and ranged units shelter in inner rear rings; melee fighters form the outward-facing perimeter shield that parts ahead on movement and trails backline allies in a crescent.
- **Melee Leashing vs. Anchors:** Melee heroes step out within a formation leash to strike nearby threats and regroup when moving; pure ranged attackers and healers hold their formation posts.
- **Navmesh Steering:** Companions path around walls and obstacles while maintaining line of sight.

### Hero Archetypes & Skills

#### 1. Archer (Ranged Physical)
- **Role:** Long-range single-target sniper.
- **Abilities:** *Snipe Arrow* — high-damage long-range shots with heavy knockback to push advancing enemies back.
- **Positioning:** Formation anchor; requires clear line of sight.

#### 2. Armored Axeman (Melee Brawler)
- **Role:** Frontline AoE cleaver.
- **Abilities:** *Axe Chop* (light stagger cleave) and *Whirlwind Cleave* (chance on attack for high-burst, high-knockback heavy cleave).
- **Positioning:** Melee leash brawler.

#### 3. Knight (Melee Tank)
- **Role:** High-health frontline tank and threat anchor.
- **Abilities:** *Passive Taunt* (draws aggro ahead of backliners and forces struck foes onto the Knight), *Sword Strike* (no-knockback slash holding enemies in place), and *Heavy Swing* (shield-bash cleave that stuns nearby targets).
- **Positioning:** Anchors the frontline arc on a melee leash.

#### 4. Knight Templar (Melee Shock Infantry)
- **Role:** Defensive frontline polearm defender specializing in knockback spacing.
- **Abilities:** *Pike Thrust* (long-reach thrust with strong standard knockback) and *Heavy Smite* (empowered burst strike with heavy knockback).
- **Positioning:** Melee leash space-creator.

#### 5. Priest (Support Healer & Crowd Control)
- **Role:** Dedicated squad triage, sustain, and disruption.
- **Abilities:**
  - *Divine Heal:* Urgent-triage heal (`<= 75%` HP) first, top-off healing (`< 100%` HP) when idle, using strong single-cast healing on a conservative cooldown (`3.2s` base, `-0.035` growth) so early squads thrive with one Priest while larger late squads are rewarded for stacking additional Priests.
  - *Holy Smite:* When no ally needs urgent triage healing, damages and stuns a distant enemy.
- **Positioning:** Sheltered in the inner formation core.

#### 6. Soldier (Hybrid Spotter / Bodyguard)
- **Role:** Tactical spotter and close-range defender.
- **Abilities:** *Arrow Shot* (prioritizes unmarked foes, applying *Hunter's Mark* so the entire squad deals bonus damage) and *Sword Slash* (fast no-knockback blade strikes when enemies close in).
- **Positioning:** Short defensive melee leash near formation.

#### 7. Swordsman (Melee Duelist)
- **Role:** High-tempo single-target melee DPS.
- **Abilities:** *Quick Slash* (rapid no-knockback strikes) and *Blade Flurry* (chance on attack for a rapid 3-hit burst combo).
- **Positioning:** Melee leash duelist shredding frontline and marked targets.

#### 8. Wizard (Ranged Crowd Control)
- **Role:** Multi-target frost decelerator.
- **Abilities:** *Frost Bolt* — launches piercing ice bolts through up to **3 enemies** with no knockback, prioritizing unchilled targets and inflicting *Slow* (`Chill`).
- **Positioning:** Formation anchor.

#### 9. Lancer (Hybrid Cavalry Flanker)
- **Role:** Fast mounted flanker and piercing lancer.
- **Abilities:** *Lance Skewer* (extended-reach thrust piercing up to 3 lined-up foes with no knockback), *Shock Lance* (piercing mid-range lightning bolt through up to 3 targets), and *Cavalry Flank* (moves faster on horseback—15% faster as leader, 35% faster flanking—and prioritizes ranged and summoner foes).
- **Positioning:** Wide cavalry flank leash (`112px`) darting out to run down backliners.

#### 10. Torchero (Secret — Flame-Bearing Melee Brawler)
- **Role:** Secret illumination & burn damage-over-time brawler. Discovering Torchero once via the starting chamber's dormant torches permanently unlocks him as the 10th Starting Leader on Hero Select (previously shown as a locked silhouette) and in the normal Recruit draft pool (retiring the starting-room torch puzzle on future runs).
- **Abilities:**
  - *Torch Strike:* Fiery melee strikes inflicting *Burn* damage over time.
  - *Torchlight (Passive):* Smartly prioritizes unburned foes while living Torcheros share a single pooled squad `PointLight2D` aura (gently widening with count, leader-prioritized) to illuminate darkness without additive washout or WebGL2 light-cap issues.
- **Positioning:** Melee leash brawler spreading fire across packs.

---

## 5. Enemies, Wing Bosses & Hazards

### Enemies

#### 1. Lava Slime (Hybrid Skirmisher)
- **Role:** Slow, durable area-denial skirmisher.
- **Attacks:** *Slime Melee* (close strike) and *Lava Spike* (ranged spit when aligned horizontally in line of sight).

#### 2. Skeleton (Melee Rusher)
- **Role:** Fast close-combat swarmer and backline diver.
- **Behavior:** Charges aggressively toward the squad, weighting targeting toward fragile healers and ranged backliners; can also be raised by summoners.
- **Attacks:** *Bone Slash* and occasional burst *Bone Cleave*.

#### 3. Skeleton Archer (Ranged Artillery)
- **Role:** Mobile distance harasser.
- **Behavior:** Maintains distance and kites backward between shots; can also be raised by summoners.
- **Attacks:** *Bone Arrow* across long range with line of sight.

#### 4. Necromancer (Summoner)
- **Role:** High-priority backline spawner.
- **Behavior:** Kites away from approaching heroes while conjuring pentagram summoning circles.
- **Attacks:** *Raise Undead* — summons `Skeleton` and `Skeleton Archer` reinforcements until eliminated.

#### 5. Armored Orc (Frontline Bruiser)
- **Role:** Heavy shield-bearing disruptor in deeper wings.
- **Abilities:** *Mace Swing* (alternating mace and shield thrusts), *Crushing Slam* (heavy overhead burst), and *Iron Bulwark* (passive **75% knockback resistance** to hold ground against pushback comps).

#### 6. Hellhound (Flank Hunter)
- **Role:** High-speed backline flanker.
- **Behavior:** Sprints wide around outer melee rings to maul Healers and Ranged heroes from the sides unless intercepted by a Knight's *Taunt*.
- **Attacks:** *Infernal Bite* and *Rending Pounce*.

#### 7. Hellbat (Flying Swarmer)
- **Role:** Agile airborne pack rusher.
- **Abilities:** *Fang Swoop*, *Wing Buffet*, and *Flying* (glides above floor spikes unharmed to pressure moving squads).

#### 8. Ghostfire (Flying Ranged)
- **Role:** Floating ember caster.
- **Behavior & Abilities:** Kites heroes while hovering safely above floor traps (*Flying*), locking a short warning line before firing *Spectral Beam* (pierces up to 2 heroes).

---

### Wing Boss Lairs & Unified Boss Enrage
Each of the **4 dungeon wings** spawns 1 optional **Boss Lair** off the main path, drawing a non-repeating named boss from the boss pool. Upon engagement, stone barriers seal the arena until the boss falls. All bosses carry strong crowd-control resistance (`92%` knockback resist, floor-spike immunity, capped stun/chill durations).

#### Unified Enrage Design (No Multi-Phase Splits)
Bosses do **not** split into separate health-bar phases. Instead, every boss activates a unified **Enrage** at **50% HP**:
- **Enhanced Signature Patterns:** Each boss gains heightened mechanics immediately below half health (extra barrage shells, double charges, wider/heavier waves, chained ring pulses).
- **Stacking Escalation Over Time:** While enraged, bosses gain periodic Enrage stacks every **8.0s**, escalating damage (`+38%` per stack), reducing ability cooldowns (`-12%` per stack down to a `0.45x` floor, excluding summon cadence where noted), and increasing move speed (`+8%` per stack up to `1.50x`), visualized by a deepening crimson tint and `[ENRAGED]` / `[ENRAGED xN]` BossBar tags.
- **Design Purpose:** Even if a heavily defensive or over-healed stall squad survives early enrage cycles, stacking escalation guarantees that slow low-DPS compositions will eventually be overwhelmed, whereas well-built balanced squads finish the fight cleanly before stacks spiral out of control.

#### The Eight Wing Bosses
1. **Elozeny (Artillery Juggernaut):** Lobs *Cannon Barrage* (5 shells, 7 when enraged; lead shell targets the player leader to force active dodging), *Seismic Stomp* (wide knockback slam), and *Shield Blast* (close-range repel).
2. **Esparraghorn (Lane Charger):** Telegraphs wide red *Bull Charge* lanes that blast heroes sideways (chains **double charges** when enraged), paired with *Heavy Cleave* and *Axe Sweep*.
3. **Mardelock (Undead Warlord):** Carves wide *Sweeping Cleave* arcs (wider sweep when enraged), *Grave Slam*, and *Raise Legion* (summons `Skeleton` and `Skeleton Archer` waves from arena edges—larger waves when enraged, with summon cooldown kept unscaled by enrage CDR and moderated per-wing minion HP scaling so adds apply tactical pressure without turning into infinite meat-shields).
4. **Sharnrisu (Ring Crusher):** Alternates inner *Core Slam* and outer *Pyre Ring* zone attacks to force rapid in-and-out movement (chains follow-up pulses when enraged), backed by close-range *Magma Fist* punches.
5. **RightBigEye (Sweeping Laser):** Floating eye that glides above floor spikes while charging a rotating *Sweeping Laser* that forces the whole squad to orbit together (fires **twin opposite beams** when enraged), backed by *Tentacle Slam* and *Tentacle Lash*.
6. **Adirban (Splitter):** Starts at 3x scale and splits on defeat (`1 -> 2 -> 4`) to surround the squad with *Crimson Leap* ambushes, *Blood Slam*, and *Rending Claw* swipes under shared room-wide *Enrage* escalation.
7. **Sunastall (Solar Pillar Caster):** Casts alternating `+` and `×` *Solar Cross* sky-pillar lines (chains opposite follow-up cross when enraged), drops trailing *Pursuit Flares* on the leader, *Sunburst Repel* close knockback, and periodically blinks between arena quadrants.
8. **Starnatz (Phantom Scythe Reaper):** Telegraphs behind-squad *Phantom Ambush* blinks into a 360° scythe cyclone (chains **double ambushes** when enraged), hurls spreading 3-wave (5-wave enraged) *Crescent Fan* projectiles, and carves close *Reaper Swipe* arcs.

---

### Environmental Hazards
- **Localized Spike Trap Areas (Implemented):** Cycling floor spikes in corridors, room corners, and key approaches deal percentage-based HP damage to heroes and ground enemies alike; flying enemies and bosses ignore them. Demands wide turns while sprinting so trailing companions do not drag through active spikes.
- **Blood Spike Rings (Implemented):** Closing perimeter spike rings exclusive to the *Blood Spike Arena* event room that damage heroes only while active.

---

## 6. Balance & Combat Philosophy (Design Contract)
Future tuning, hero/enemy additions, and simulator sweeps must preserve these core balance principles:

- **Target ~25% Healer / ~75% DPS Ratio:** Late-game difficulty is calibrated assuming players draft toward roughly **1 healer per 4 heroes (~25% Priests / ~75% frontline + ranged)** as squad size grows into deeper wings. Never add artificial anti-stacking penalties or hard caps on Priests; instead let incoming damage and heal cadence naturally incentivize healers.
- **Cooldown-Led Healer Tuning (Early Accessible, Late Scaled):** Keep Priest *Divine Heal* potent per cast so a single Priest comfortably sustains small early-game squads (D1–D4). Use base cooldown and conservative cooldown growth (`3.2s` base, `-0.035` growth) as the primary pacing lever so a solo Priest falls behind once large late-game squads take multi-source focus fire.
- **Difficulty Curve & Attrition:**
  - **Early Dungeon (D1–D4):** Welcoming onboarding; all reasonable compositions should clear rooms cleanly with **0 wipes**.
  - **Mid-to-Late Wings (D5–D15):** Non-boss rooms should exert real attrition (companion losses, flanking threats, kiting pressure) rather than zero-danger steamrolls, rewarding Knights (Taunt), Wizards (Slow), Soldiers (Mark), and multi-Priest triage.
  - **Wing Boss Benchmarks:** Keep **Wing 1–2** fights brisk (**~30–50s**), and **Wing 3–4** fights intense climaxes (**~40–90s**) with no multi-minute outliers. Balanced `~25/75` and `1:6` melee/ranged compositions should win cleanly with real tension, while `1:8` low-healer or unfocused `random` builds should face heavy wipe pressure and stall compositions should die to Enrage escalation.
- **Multi-Comp Verification:** Always evaluate combat and boss changes across multiple squad archetypes (e.g., `healer_heavy` ~25% healers, `melee_stack` / `ranged_kite` ~1:6, `healer_lean` ~1:8, and `random`) rather than balancing around a single idealized party.
- **Single Calibrated Arcade Difficulty (v1.0.0):** Keep one shared combat difficulty baseline across **Quick / Daily** and **Standard** runs rather than selectable Easy/Normal/Hard presets. Casual players enter with zero pre-run difficulty friction (via welcoming D1–D4 onboarding and shorter Quick / Daily runs), while veterans scale challenge organically through optional Wing Boss Lairs, Cursed Chest event rooms, Speed Tiers, full-sweep rescues, and self-imposed challenge runs. Any unlockable Hard tier or opt-in run modifiers are deferred post-1.0 pending live player telemetry, and must favor mechanical/economy levers over raw enemy HP sponges.

---

## 7. Core Game Loop
1. **Choose Run Mode & Leader:** Pick **Quick / Daily** (2 wings) or **Standard** (4 wings) on the Run Mode screen, select a starting hero, and lead the fellowship north from the southern chamber through corridors and themed rooms.
2. **Draft, Loot & Upgrade:** Rescue stranded survivors to draft new allies (spending Reroll Coins to refresh poor rolls), scoop up Potions for instant tempo or recovery, and spend battle XP to level active hero classes.
3. **Engage Specialized Threats & Optional Events:** Out-position kiting Skeleton Archers, Ghostfires, and Necromancers, blunt flanking Hellhounds and Iron-Bulwark Orcs, and decide whether to trigger optional Cursed Chest event rooms.
4. **Navigate Hazards & Secrets:** Take wide corners around floor spikes, find hidden wall levers inside key rooms for shortcuts, and uncover secrets like dormant torches.
5. **Unlock Sectors & Challenge Boss Lairs:** Collect the four colored keys to unlock deeper wings, and optionally raid each wing's Boss Lair before Enrage overwhelms the squad.
6. **Escape Through the Sunlit Exit Door:** Reach the open **Exit Door** set into the north wall of a deep final-wing room (Wing 2 in **Quick / Daily**, Wing 4 in **Standard**, daylight pouring inward) and walk in to lead the surviving squad out.

---

## 8. Win & Lose Conditions
- **Victory Goal:** Unlock the active run mode's color-gated wings (2 in **Quick / Daily**, 4 in **Standard**) to reach the final wing's sunlit **Exit Door** (not locked behind defeating optional bosses) and step inside—the whole surviving squad marches through the bright doorway into freedom, triggering the **Victory ("Escaped!")** screen.
- **Victory Scoring & Arcade Rank:** Escaping awards a flat **Dungeon Escaped** bonus, a mode-specific **3-Tier Speed Bonus** (`Gold`, `Silver`, `Bronze`, floored at `0` beyond the Bronze par time—clock paused during Recruit, Level-Up, Map, and Pause screens; `Standard` uses `20:00 / 30:00 / 40:00` and `Quick / Daily` uses shorter calibrated par times), and repeatable **Challenge Bonuses** (`+500` to `+1,000` pts each for constraints such as *Iron Will*, *No One Left Behind*, *Cartographer*, *Dungeon Conqueror*, *Steel Vanguard*, *Ranged Barrage*, *Small Band*, and *Leave None Stranded*), combined with **Escapees Rescued**, **Dungeon Explored %**, **Bosses Defeated**, and **Fallen Companions** into a mode-scaled **Arcade Rank (`C / B / A / S / S+`)**, persistent non-grindy **Feats**, and separate persistent personal records per mode (`Best Escape Score`, `Fastest Escape Time`, `Highest Rescue %`, and boss kill records). This lets daily quick-runners, speedrunners, boss hunters, challenge builders, and 100% completionists all compete on fair ground.
- **Lose Condition:** The run ends immediately if the player's lead character falls in battle. Fallen companions leave tombstones and are permanently lost for the run, though surviving chambers still harbor unrecruited survivors to rebuild numbers.
- **Single-Session Arcade Runs (v1.0.0):** Both **Quick / Daily** (~15–20 min) and **Standard** (~30–40 min) are single-session arcade runs with pause support and no mid-run save & resume for v1.0.0. Short-session play is served by **Quick / Daily**, while any future mid-run Save & Quit bookmark is deferred post-1.0 pending live player feedback (and if ever added, must use single-slot out-of-combat suspend semantics deleted on resume to preserve permadeath and fair scoring).
