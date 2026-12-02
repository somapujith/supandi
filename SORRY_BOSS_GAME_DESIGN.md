# Sorry Boss: Game Design and Implementation Spec

Version 0.1, 2026-12-03. Written by Claude Code at the user's request: they asked Claude to design the characters, their actions and the rules. This file is the source of truth. If code and this spec disagree, ask the user, then update this file.

Numbers in this spec are the starting tuning. The live numbers are in `data/`. When tuning changes a number in `data/`, update the matching table here in the same commit.

---

## 1. Overview
Sorry Boss is a comedy roguelike deckbuilder for 1 to 4 players.

A team of well-meaning but disaster-prone employees works for an impossible Boss. Each fight is a **Job**: a stubborn problem such as a goat in the records room, a furious customer or a surprise inspection. The heroes make **Progress** on the problem with cards. The problem pushes back with **Demands**, and those wear down the heroes' **Job Security**. Every hero causes **Mishaps**: clutter cards that jam the hand. Mishaps also fill the **Sorry Meter**, and a full meter lets a hero apologise their way out of trouble.

## 2. Pillars
1. **Funny because of the rules, not only the text.** Each hero's mechanic is a joke you can play: the Helper takes orders too literally, the Hunter brags until he gets hurt, the Minister's plots go off late, and the Crow can't resist shiny things.
2. **Mess is a resource.** Mishaps hurt you, but they power the Sorry Meter and several hero cards. Making a mess and then cleaning it up is the core loop.
3. **Readable.** Every Demand is shown before it happens. Everything random comes from seeded streams, so any run can be replayed exactly.
4. **Co-op ready.** The rules engine treats the team as a list of heroes from day one. Solo play is a team of one.

## 3. Tone and IP rules
- The comedy is warm slapstick about workplace chaos. Nobody is cruel and nothing is gory.
- **Hard rule:** no names, art or text from the Tinkle comics. That includes Suppandi, Shikari Shambu, Tantri the Mantri, Raja Hooja, Kalia, Kapish and every other Tinkle character. The heroes are original archetypes: **The Helper, The Hunter, The Minister, The Crow**. Their looks (section 19) are designed to be clearly different from any existing character.

## 4. Glossary
| Term | Meaning |
|---|---|
| Job | A fight. |
| Hard Job | An elite fight. |
| Boss Job | The fight at the end of an act. |
| Trouble | An enemy's hit points. A problem is sorted when its Trouble reaches 0. |
| Progress | Damage dealt to enemies. It lowers Trouble. |
| Pressure | Damage enemies deal. It lowers Job Security. |
| Job Security | A hero's hit points. At 0 the hero is out of the fight. |
| Cool Head | Block. It absorbs Progress or Pressure before Trouble or Job Security drops. |
| Demand | An enemy's intent for its next action. |
| Mishap | A clutter card added to a hero's piles. |
| Sorry Meter | A per-hero meter filled by Mishaps (section 7). |
| Say Sorry | Spend a full Sorry Meter to cancel one Demand and clear your hand of Mishaps. |
| Literal | A card's numbers are doubled, then it adds Mishaps (section 8). |
| Energy | Spent to play cards. 3 per turn. |
| Scheme | A delayed effect that goes off after a number of turns (the Minister). |
| Trap | Progress waiting on an enemy that goes off when it next acts on a Demand (the Hunter). |
| Bravado | The Hunter's swagger: extra Progress per hit, halved when he is hurt. |
| Shiny | The Crow's stash, spent for bonus effects. |

## 5. Combat rules
### 5.1 Setup
1. Each hero's deck is shuffled into their draw pile (RNG stream `shuffle`).
2. Each enemy rolls its starting Trouble within its range (stream `encounters`) and gets its passive statuses.
3. Each hero gets their trait status (section 10).
4. `combat_start` triggers fire.
5. Each enemy picks its first Demand (stream `enemy_ai`).
6. The first hero turn begins.

### 5.2 Hero turn
All living heroes act in the same phase, in any order. In solo play this is one hero. At the start of the turn, for each hero:
1. Cool Head drops to 0.
2. Energy is set to 3 (`energy_per_turn`).
3. Schemes count down by 1, and any that reach 0 go off (section 10.3).
4. `turn_start` triggers fire.
5. The hero draws 5 cards (`hand_size`). If the draw pile is empty, the discard pile is shuffled into it. If the hand already holds 10 cards (`max_hand_size`), an extra drawn card goes to the discard pile instead.

During the turn a hero may, in any order:
- play a card by paying its Energy cost;
- **Say Sorry** once their meter is full (section 7);
- end their turn.

When a hero ends their turn:
1. `turn_end` triggers fire.
2. Ethereal cards in hand are exhausted, Retain cards stay, and every other card goes to the discard pile.
3. The hero's `clear_turn_end` statuses are removed (section 9).

The enemy turn starts once every living hero has ended their turn.

### 5.3 Enemy turn
Each living enemy acts in order (left to right):
1. Its Cool Head drops to 0.
2. `demand_start` triggers fire. This is when Traps go off. If the enemy is sorted by them, it does nothing more.
3. If its Demand was not cancelled, the Demand happens. A Demand aimed at a hero who is already out picks another living hero (stream `enemy_ai`).
4. `turn_end` triggers fire, and its `clear_turn_end` statuses are removed.
5. It picks its next Demand.

When every enemy has acted, the **round ends**: `round_end` statuses on everyone lose 1 stack, except stacks gained during this enemy turn (section 9). Then the turn number goes up and a new hero turn starts.

### 5.4 Hits
One hit of Progress or Pressure is worked out in this order:
1. Start from the base amount.
2. Add the attacker's flat bonuses (Focus and Bravado: +1 per stack).
3. Multiply by the attacker's outgoing multipliers (Distracted ×0.75).
4. Multiply by the target's incoming multipliers (Rattled ×1.5).
5. Round down, with a minimum of 0.
6. Cool Head absorbs what it can. The rest lowers Trouble or Job Security.

Traps and other hits marked `unmodified` skip steps 2 and 3.

Gaining Cool Head from any effect (a card, a Demand or a trigger) adds Steady (+1 per stack), then multiplies by Fumbling (×0.75), then rounds down.

### 5.5 End of a Job
- The team wins as soon as every enemy's Trouble is 0.
- The team loses as soon as every hero's Job Security is 0.
- Win and loss are checked after every hit, so an effect stops as soon as the Job is decided.

## 6. Cards
- **Types:** Attack, Skill, Power and Mishap. A played Power stays in effect for the rest of the Job and leaves the deck for that Job. Playing a Power you already have adds to its stacks: the numbers add up and it still triggers once. For example, two Clumsy Genius give 2 Mishaps and 2 Energy each turn, and two Master Plans make one Scheme of 18.
- **Cost:** 0 to 3 Energy. Cost −1 means the card is unplayable.
- **Rarity:** starter, common, uncommon, rare, special (Mishaps).
- **Keywords:**
  - *Exhaust:* the card leaves play for the rest of the Job after it is played.
  - *Retain:* the card is not discarded at end of turn.
  - *Ethereal:* the card is exhausted if it is still in hand at end of turn.
  - *Literal (N):* see section 8.
- **Upgrades:** each card has one upgraded form, written as overrides in its data. Upgrade sources (Tea Breaks and events) arrive in M3.
- **Targets:** a card needs an enemy target if any of its effects targets `enemy`.

## 7. Mishaps and the Sorry Meter
- **Mishap:** costs 1 Energy and has Exhaust. Playing it just spends Energy to clean it up.
- **Big Mess:** unplayable and Ethereal. It clogs the hand for one turn.
- Each Mishap a hero gains adds 1 to that hero's Sorry Meter, up to 5 (`sorry_meter_max`). It doesn't matter whether the Mishap comes from the hero's own cards or an enemy's Demand.
- **Say Sorry** needs a full meter and a target enemy with a Demand that has not been cancelled. It empties the meter, cancels that enemy's Demand for this enemy turn, and exhausts every Mishap in the hero's hand. A hero can Say Sorry as often as they refill the meter.

## 8. Literal
- A card with **Literal (N)** has its numbers doubled when played. Afterwards, N Mishaps are added to the hero's discard pile.
- "Numbers" means the `amount` and `bonus_per` values of these effects: Progress, Pressure, Cool Head, Apply Status, Draw, Gain Sorry and Strip Cool Head (`literal_doubled_ops`). Hit counts, costs, Scheme timers, Shiny costs and Mishap counts are not doubled.
- **Take It Literally** (a Helper card) makes the next card played this turn Literal (1). If that card already has Literal (N), it adds 1 Mishap to N.

## 9. Statuses
Statuses are data (`data/statuses.json`). A status has a number of stacks and may have:
- a flat bonus to hits or to Cool Head;
- a multiplier;
- a **decay** rule:
- **triggers**: effects that run on a combat event, either for the owner only (`self`) or for any combatant's event (`any`).

| Status | Kind | Effect | Decay |
|---|---|---|---|
| Focus | buff | +1 Progress or Pressure per hit per stack | none |
| Steady | buff | +1 Cool Head per gain per stack | none |
| Distracted | debuff | Deals 25% less Progress or Pressure | round_end |
| Rattled | debuff | Takes 50% more Progress or Pressure | round_end |
| Fumbling | debuff | Gains 25% less Cool Head | round_end |
| Bravado | buff | +1 Progress per hit per stack. Loses half its stacks (rounded up) when the owner loses Job Security, unless the owner is Fearless | none |
| Trapped | debuff | When the enemy's Demand starts, it takes this much unmodified Progress, then the Trap is removed | none |
| Shiny | resource | The Crow's stash | none |
| Take It Literally | buff | The next card played is Literal (1) | clear_turn_end |

Hero traits, Powers and enemy passives are also statuses with triggers (sections 10 and 11).

## 10. Heroes
Each hero has 10 starting cards, a trait and a card pool. Job Security is per hero.

### 10.1 The Helper: "Yes, Boss! Right away, Boss!"
An eager intern who does exactly what they are told, word for word. **Mechanic: Literal.** Huge effects that leave Mishaps behind, and cards that turn those Mishaps into value.
- Job Security 80. **Trait: Good Intentions.** Whenever you Say Sorry, draw 2 cards.
- **Starting deck:** Get To It ×4, Brace ×4, Do Exactly As Told, Tidy Up.

| Card | Type | Rarity | Cost | Text (upgrade in brackets) |
|---|---|---|---|---|
| Get To It | Attack | starter | 1 | Make 6 (9) Progress. |
| Brace | Skill | starter | 1 | Gain 5 (8) Cool Head. |
| Do Exactly As Told | Attack | starter | 1 | Make 5 (7) Progress. Literal (1). |
| Tidy Up | Skill | starter | 1 (0) | Gain 3 Cool Head. Exhaust every Mishap in your hand; gain 3 Cool Head for each. |
| Take It Literally | Skill | common | 0 | Your next card this turn is played Literally. (Also draw 1.) |
| Fetch! | Skill | common | 1 (0) | Draw 2 cards. Literal (1). |
| Polish Everything | Skill | common | 1 | Gain 6 (8) Cool Head. Literal (1). |
| Sorry Sorry Sorry | Skill | common | 1 | Gain 4 (6) Cool Head. Gain 2 (3) Sorry. |
| Overdo It | Attack | uncommon | 2 | Make 8 (11) Progress on ALL enemies. Literal (2). |
| Learn From Mistakes | Attack | uncommon | 1 | Make 4 Progress, +2 (3) for each Mishap in your hand, draw pile and discard pile. |
| Eager to Please | Power | uncommon | 1 | Whenever you gain Sorry, gain 2 (3) Cool Head. |
| Clumsy Genius | Power | rare | 1 (0) | At the start of your turn, add a Mishap to your hand and gain 1 Energy. |
| Grand Apology | Skill | rare | 1 | Fill your Sorry Meter. Exhaust. (Retain.) |
| Exactly What You Said | Attack | rare | 2 | Make 13 (17) Progress. Literal (3). |

### 10.2 The Hunter: "I once wrestled a tiger. Twice."
A self-declared legend of the wilds who is much braver before anything bites back. **Mechanic: Bravado and Traps.** Bravado builds big hits but halves whenever he is hurt, so he keeps his Cool Head up or lets Traps do the work.
- Job Security 75. **Trait: Big Talk.** Start each Job with 2 Bravado.
- **Starting deck:** Fire! ×4, Take Cover ×4, Tall Tale, Bear Trap.

| Card | Type | Rarity | Cost | Text (upgrade in brackets) |
|---|---|---|---|---|
| Fire! | Attack | starter | 1 | Make 6 (9) Progress. |
| Take Cover | Skill | starter | 1 | Gain 5 (8) Cool Head. |
| Tall Tale | Skill | starter | 1 | Gain 2 (3) Bravado. Draw 1 card. |
| Bear Trap | Skill | starter | 1 | Set a 10 (14) Trap on an enemy. |
| Double Barrel | Attack | common | 1 | Make 4 (5) Progress twice. |
| Brag | Skill | common | 0 | Gain 2 (3) Bravado. Add a Mishap to your discard pile. |
| Camouflage | Skill | common | 1 | Gain 8 (11) Cool Head. Retain. |
| Wild Shot | Attack | common | 1 | Make 4 Progress on a random enemy 3 (4) times. |
| Lure | Skill | common | 1 | Apply 2 (3) Rattled. Set a 5 (7) Trap. |
| Trophy Shot | Attack | uncommon | 2 | Make 12 (16) Progress. If this sorts the enemy, gain 1 Energy and draw 2 cards. |
| Trap Line | Skill | uncommon | 1 | Set a 6 (9) Trap on ALL enemies. |
| Point Blank | Attack | uncommon | 1 | Make 3 (6) Progress, +1 for each Bravado. |
| Fearless | Power | uncommon | 1 (0) | You no longer lose Bravado when you lose Job Security. |
| Legendary Hunt | Power | rare | 2 | At the start of your turn, gain 2 (3) Bravado. |
| Big Game | Attack | rare | 2 | Make 18 (24) Progress. |

### 10.3 The Minister: "Leave it to me. I have a plan."
A smooth-talking chief of paperwork whose schemes arrive fashionably late. **Mechanic: Schemes and Blame.** A **Scheme (N)** goes off at the start of your turn after N turns. If its target is already sorted, it picks a random living enemy. The Minister also hands Mishaps on to enemies as debuffs.
- Job Security 72. **Trait: Paper Trail.** Whenever one of your Schemes goes off, gain 3 Cool Head.
- **Starting deck:** Issue Decree ×4, Make Excuses ×4, Cunning Plan, Delegate.

| Card | Type | Rarity | Cost | Text (upgrade in brackets) |
|---|---|---|---|---|
| Issue Decree | Attack | starter | 1 | Make 6 (9) Progress. |
| Make Excuses | Skill | starter | 1 | Gain 5 (8) Cool Head. |
| Cunning Plan | Skill | starter | 1 | Scheme (2): make 16 (22) Progress on an enemy. |
| Delegate | Skill | starter | 0 | Draw 2 (3) cards. Add a Mishap to your hand. |
| Shift the Blame | Skill | common | 1 (0) | Exhaust every Mishap in your hand. For each, apply 1 Rattled and 1 Distracted to an enemy. |
| Flattery | Skill | common | 1 | Apply 2 (3) Distracted. Draw 1 card. |
| Red Herring | Skill | common | 1 | Gain 6 (8) Cool Head. Scheme (1): gain 6 (8) Cool Head. |
| Backroom Deal | Skill | common | 0 | Gain 1 Energy. Add a Mishap to your draw pile. (Also draw 1.) |
| Long Con | Skill | uncommon | 2 | Scheme (3): make 28 (36) Progress on ALL enemies. |
| Royal Decree | Attack | uncommon | 2 | Make 10 (14) Progress on ALL enemies. |
| Conspiracy | Power | uncommon | 1 (0) | Whenever one of your Schemes goes off, draw 1 card. |
| Hasten the Plot | Skill | uncommon | 0 | Your Schemes go off 1 turn sooner. Draw 1 (2) cards. |
| Master Plan | Power | rare | 2 | At the start of your turn, Scheme (2): make 9 (12) Progress on a random enemy. |
| Scapegoat | Skill | rare | 2 (1) | Cancel an enemy's Demand. Exhaust. |

### 10.4 The Crow: "Ooh. Shiny."
A quick-witted courier crow with a stash of very important trinkets. **Mechanic: Shiny.** Cheap multi-hits, stealing Cool Head, and spending Shiny on bonus effects.
- Job Security 72. **Trait: Magpie.** Start each Job with 3 Shiny.
- **Starting deck:** Peck ×4, Flutter ×4, Snatch, Show Off.

| Card | Type | Rarity | Cost | Text (upgrade in brackets) |
|---|---|---|---|---|
| Peck | Attack | starter | 1 | Make 3 (4) Progress twice. |
| Flutter | Skill | starter | 1 | Gain 6 (9) Cool Head. |
| Snatch | Attack | starter | 1 | Remove up to 5 (7) Cool Head from an enemy. Make 5 (7) Progress. Gain 1 Shiny. |
| Show Off | Attack | starter | 1 | Make 6 (8) Progress. Spend 2 Shiny to make 8 (10) more. |
| Peck Peck Peck | Attack | common | 1 | Make 2 Progress 4 (5) times. |
| Caw! | Skill | common | 1 | Apply 1 (2) Distracted to ALL enemies. Gain 1 Shiny. |
| Hoard | Skill | common | 1 | Gain 4 (6) Cool Head. Gain 2 (3) Shiny. |
| Glint | Skill | common | 0 | Draw 1 (2) card(s). Spend 1 Shiny to draw 2 more. |
| Trinket Toss | Attack | common | 0 | Spend 1 Shiny to make 8 (11) Progress. |
| Dive Bomb | Attack | uncommon | 2 | Make 18 (24) Progress. |
| Pilfer | Skill | uncommon | 1 | Remove up to 12 (16) Cool Head from an enemy. Gain 2 Shiny. |
| Gleaming Nest | Power | uncommon | 1 (0) | At the start of your turn, gain 1 Shiny. |
| Murder of Crows | Power | rare | 2 | At the start of your turn, make 3 (4) Progress on ALL enemies. |
| Treasure Trove | Attack | rare | 1 | Spend all your Shiny. Make 5 (7) Progress for each Shiny spent. |

## 11. Enemies and Demands
Each enemy has a Trouble range, optional passive statuses, a set of moves (Demands) and an AI rule:
- **weighted:** a weighted random pick (stream `enemy_ai`). The same move can't be picked more than `max_repeat` times in a row. An optional `first` move is always used on turn 1.
- **sequence:** the moves cycle in a fixed order.

Every Demand shows an intent (attack, defend, buff, debuff, mishap, or a combination) and, for attacks, the Pressure per hit after modifiers.

### 11.1 Act 1 enemies
| Enemy | Trouble | AI | Demands |
|---|---|---|---|
| Stubborn Goat | 44–48 | weighted, max 2 in a row | Headbutt: 11 Pressure. Chew the Paperwork: add 2 Mishaps to the hero's discard pile. Dig In: gain 8 Cool Head and 1 Focus. |
| Angry Customer | 46–50 | weighted, max 2 in a row | Complain: 6 Pressure ×2. Demand a Refund: 8 Pressure and 1 Distracted. Escalate: gain 2 Focus. |
| Leaky Tap | 22–26 | sequence | Drip: 5 Pressure. Drip. Flood: 4 Pressure and a Big Mess shuffled into the hero's draw pile. |
| Rival Clerk | 38–42 | weighted, first Gossip | Take Credit: 8 Pressure and 2 Fumbling. Gossip: 1 Rattled on the hero and gain 6 Cool Head. File a Complaint: 13 Pressure. |
| Office Pigeon | 14–16 | weighted, max 2 in a row | Peck: 3 Pressure ×2. Coo: gain 4 Cool Head and 1 Focus. |

### 11.2 Hard Jobs (elites)
| Enemy | Trouble | Passive | Demands |
|---|---|---|---|
| The Auditor | 84–88 | **Nitpick 1:** whenever any hero gains a Mishap, gains 1 Focus. | Red Pen: 12 Pressure. Recount: add 2 Mishaps to the hero's hand and gain 10 Cool Head. Stern Look: 2 Rattled and 2 Fumbling. (weighted, first Recount, max 1 in a row) |
| Runaway Bull | 96–100 | none | Sequence: Snort (gain 3 Focus), Stamp (7 Pressure and a Big Mess in the discard pile), Charge (18 Pressure). |

### 11.3 Boss Job
| Enemy | Trouble | Passive | Demands (sequence) |
|---|---|---|---|
| The Inspector | 200 | **Unimpressed 2:** whenever any hero Says Sorry, gains 2 Focus. | Surprise Inspection (6 Pressure ×2 and a Mishap in the discard pile), Red Tape (gain 15 Cool Head; 2 Distracted on every hero), Surprise Inspection, Final Warning (26 Pressure). |

## 12. Encounters (Act 1)
- **Jobs:** Stubborn Goat; Angry Customer; Leaky Tap ×2; Rival Clerk; Office Pigeon ×3.
- **Hard Jobs:** The Auditor; Runaway Bull.
- **Boss Job:** The Inspector.

## 13. Run structure (M3)
The user approved building M3 on 2026-12-03. The names below are Claude's and live in data, so they are easy to change. All tuning numbers are in `data/config/run.json`.

### 13.1 The run
- A run is one team (solo for now) climbing an act. In M3 it is **Act 1 only**: beating the Boss Job wins the run. Acts 2 and 3 come in M5.
- **Carried between nodes:** each hero's deck, Job Security and max Job Security. The team also carries **Pay** (money, starting at 99), **Perks** (always-on bonuses) and **Snacks** (single-use items, up to 3 slots per hero).
- The run is lost when every hero is out.

### 13.2 The map (stream `map`)
- 15 floors in a grid 7 columns wide, then the Boss Job on floor 16.
- 6 paths start at random columns on floor 1, and the first two start in different columns, so floor 1 always offers a choice. Each path climbs one floor at a time to the same column or a neighbouring one. Paths may merge, but edges never cross: a step from column c to c+1 is not allowed if an edge already goes from c+1 to c on that floor. Only nodes on a path exist, and edges join them.
- **Fixed floors:**
  - floor 1 is always a Job;
  - floor 9 is always a Bonus;
  - floor 15 is always a Tea Break;
  - floor 16 is the Boss Job.
- **Other floors** pick a weighted type: Job 42, Office Gossip 22, Hard Job 16, Tea Break 12, Supply Room 8. Two rules apply:
  - Hard Jobs and Tea Breaks never appear before floor 6;
  - a node never has the same type as its parent when that type is Hard Job, Tea Break or Supply Room;
  - for the same reason, a floor just below a fixed floor never gets that fixed type when it is one of those three. For example, floor 14 is never a Tea Break.
- Banned types are removed before the weighted pick. If none are left, the node is a Job.
- **Moving:** the team starts below floor 1 and may enter any floor-1 node. After that it may enter only nodes joined to the current one.

### 13.3 Node types
| Node | What happens |
|---|---|
| Job | A normal fight from the act's normal pool (stream `encounters`), never the same encounter twice in a row. Then rewards. |
| Hard Job | A fight from the hard pool, then rewards plus a Perk. |
| Boss Job | The act's boss, then rewards. Winning it wins the run. |
| Tea Break | Each hero chooses: **Rest** (recover 30% of max Job Security, rounded down) or **Upgrade** one card in their deck. |
| Supply Room | A shop: buy cards, Perks and Snacks, or pay to remove one card. |
| Office Gossip | An event: read the story, pick an option, and its effects happen. |
| Bonus | Gain a random Perk. |

### 13.4 Rewards (streams `loot` and `card_rewards`)
- **Pay:** Job 10–20, Hard Job 25–35, Boss Job 70–80, plus any Pay-bonus Perks.
- **Card choice:** each hero is offered 3 different cards from their own pool (never starter cards), and may take one or skip.
  - Job rarity weights: common 60, uncommon 37, rare 3.
  - Hard Job weights: common 50, uncommon 40, rare 10.
  - Boss Job offers rare cards only.
- **Snack:** 40% chance after any fight, if a slot is free.
- **Perk:** after a Hard Job, one random Perk the team doesn't own.
- Rewards can be claimed in any order, and anything not claimed is lost on leaving.

### 13.5 Supply Room (streams `loot` and `card_rewards`)
- **Stock:** 5 cards from the hero's pool (rolled with Job weights), 2 Perks, 2 Snacks, and one card removal.
- **Prices:**
  - cards: common 45–55, uncommon 68–82, rare 135–165;
  - Perks and Snacks: the price in their data, ±10%;
  - card removal: 75, rising by 25 after each use in the run.
- Each item can be bought once.

### 13.6 Office Gossip (events)
- Each event is data: a title, a story and 2 to 3 options.
- An option has run effects and may have a requirement, for example at least N Pay.
- The event is picked at random (stream `events`) from those not yet seen this run. Once every event of the act has been seen, repeats are allowed.
- Effects that touch heroes apply to every living hero. Random picks inside an effect (which card, Perk or Snack) use the `loot` stream. Raising max Job Security also raises current Job Security by the same amount. An event can knock a hero out, and if every hero is out the run is lost.
- **Run effects:**
  - Pay: `gain_pay`, `lose_pay`;
  - Job Security: `heal` (an amount or a percent), `lose_job_security`, `gain_max_job_security`;
  - cards: `add_card` (a given card, or a random one of a rarity), `upgrade_random`, `remove_mishaps`, `add_deck_mishap`;
  - items: `gain_perk` (a given or random Perk), `gain_snack` (a given or random Snack).

## 14. Perks and Snacks (M3)
- **Perks** (`data/perks.json`):
  - Most Perks give each hero a status at the start of every Job, so their effects use the existing status triggers (section 9).
  - A few have run-level hooks: `heal_after_job` (recover N Job Security after each won fight) and `pay_bonus_percent`.
  - A status may also carry `energy_per_turn_bonus` (extra Energy each turn per stack).
- **Snacks** (`data/snacks.json`):
  - A Snack is a one-use effect list. In combat a hero uses one with the `use_snack(hero, slot, target)` command; it costs no Energy. Snacks that target an enemy need a target.
  - Snacks are carried in the hero's slots, and the slots are synced back to the run after each fight.

## 15. Co-op (M6)
- 1 to 4 heroes. All heroes act in the same hero phase (already true in the engine).
- Demands pick a target hero. Some Demands hit every hero.
- Each hero has their own deck, Energy, Sorry Meter and piles.
- Still to decide in M6: shared or separate rewards, how enemy Trouble scales with team size, and networking (local first).

## 16. Architecture
### 16.1 Folders
- `src/core/`: rules only; runs headless, with no Node or scene-tree access.
  - `content/`: data loading and validation.
  - `combat/`: the engine and its state.
  - `rng/`: the RNG service.
- `src/ui/`: scenes and scripts that send commands and animate events (M4).
- `data/`: all content and tuning, in JSON.
  - `config/`, `cards/`, `heroes.json`, `statuses.json`, `enemies.json`, `encounters.json`.
- `tests/`: GUT tests, fixtures (`tests/fixtures/data/` holds test-only content), and `simulate_runs.gd`.
- `assets/art/`: art made by Codex. Prompts are recorded in `assets/art/PROMPTS.md`.
- `docs/DECISIONS.md`: the decision log.

### 16.2 Commands and events
The UI never edits state. It calls `CombatEngine` commands, which return an error code (empty means OK):
- `play_card(hero, card_uid, target)`
- `say_sorry(hero, enemy)`
- `end_turn(hero)`

Every change produces a `CombatEvent` (type plus data), and the UI animates from `take_events()`. Queries such as `can_play` and `demand_preview` never change state.

Demand previews can change mid-turn, for example when a card applies Distracted. The engine sends `demand_updated` for every enemy at the start of each hero turn. After any other command, the UI calls `demand_preview` again.

### 16.3 Data formats and effect ops
A card's or Demand's effects are a list of ops. The ops are listed below; every op takes a `target` token where one applies.

| Op | Fields |
|---|---|
| `progress` / `pressure` | `amount`, `hits`, `target`, `unmodified`, `bonus_per` + `bonus_source`, `on_defeat` |
| `cool_head` | `amount`, `target` |
| `strip_cool_head` | `amount`, `target` |
| `draw` | `amount` |
| `gain_energy` | `amount` |
| `apply_status` | `status`, `amount`, `target` |
| `remove_status` | `status`, `target` |
| `halve_status` | `status` (the remaining stacks round down) |
| `spend_status` | `status`, `amount` (a number or `"all"`), `then`, `else` |
| `add_mishap` | `amount`, `card`, `pile`: `hand`, `draw` or `discard`; `target` |
| `gain_sorry` | `amount` |
| `fill_sorry` | (no fields) |
| `clean_up` | `per_card`: effects run once for each Mishap exhausted from the hand |
| `scheme` | `turns`, `effects`, `target` |
| `advance_schemes` | `amount` |
| `cancel_demand` | `target` |

- **Target tokens:** `self`; `enemy` (the chosen enemy) or `hero` (the Demand's target); `all_enemies`; `all_heroes`; `random_enemy`; `random_hero`.
- **Amounts:** an amount may be a token: `"$stacks"` (the triggering status's stacks) or `"$spent"` (what `spend_status` spent).
- **Bonus sources:** `mishaps_in_hand`, `mishaps_in_piles`, `spent`, `status:<id>`.

### 16.4 RNG service and streams
- All randomness comes from `RngService`. Game logic never calls `randi()`, `randf()` or the global random functions.
- Each stream is its own `RandomNumberGenerator`, seeded from `hash("<run seed>:<stream>")`. Drawing from one stream never changes another, so adding a random event in one system can't change outcomes in another.

| Stream | Used for |
|---|---|
| `shuffle` | deck shuffles, Mishaps shuffled into the draw pile |
| `enemy_ai` | Demand picks and Demand targets |
| `encounters` | enemy Trouble rolls, encounter picks |
| `combat_misc` | random-enemy targets, Scheme retargeting |
| `map` | map generation (M3) |
| `card_rewards` | card reward offers (M3) |
| `loot` | Pay, Perk and Snack drops (M3) |
| `events` | event outcomes (M3) |

`get_state()` and `set_state()` save and restore every stream for save games.

### 16.5 Run engine and saving (M3)
- **`RunEngine`** (`src/core/run/`) is the run-level equivalent of `CombatEngine`.
  - Commands return OK or an error code, and every change emits a `RunEvent`.
  - During a fight, `run.combat` is a normal `CombatEngine`. When the fight ends, the UI calls `run.finish_combat()`.
- **What a save holds:** a run saves to JSON with
  - its seed and RNG state (each stream's 64-bit state stored as a string, because JSON numbers lose precision);
  - the map and the current node;
  - heroes (deck, Job Security, Snacks), Pay and Perks;
  - which events have been seen;
  - the room in progress (unclaimed rewards, shop stock or the current event).
- **When it saves:** on entering a node and after each choice.
- **Fights:** a fight in progress is not saved. Loading a save made mid-fight restarts that fight from its start, with the RNG state saved on entry, so it plays out the same.

## 17. Testing and simulation
- Every rule has a GUT unit test (`tests/unit/`), and tests run headless (see `CLAUDE.md`).
- A content test loads `data/` and expects zero validation errors. It also plays every card in a sandbox fight.
- A determinism test replays the same seed and commands and expects identical event logs.
- `tests/simulate_runs.gd` plays many fights with a bot, for every hero against every encounter. It reports win rate, turns and Job Security left. It fails on any broken invariant:
  - card counts not conserved;
  - Job Security or Trouble out of bounds;
  - Energy below 0;
  - the turn cap reached.

## 18. Milestones
| Milestone | Scope | Done when |
|---|---|---|
| **M1: Combat core** | Engine, data loading and validation, RNG, statuses, Mishaps, Sorry Meter, Literal, enemy AI | Unit tests pass headless and the determinism test passes |
| **M2: Heroes and Act 1 enemies** | All four heroes and their cards, all Act 1 enemies and encounters, `simulate_runs.gd` | Every card is tested in a sandbox and the simulation finishes with no broken invariants |
| **M3: Run structure** | Map, rewards, Tea Break, Supply Room, events, Perks, Snacks, upgrades, saving | A full Act 1 run plays headless from start to boss |
| **M4: UI and art** | Combat and map scenes that animate from events, card and hero visuals, art by Codex | Act 1 is playable with mouse in the editor |
| **M5: Content and polish** | Acts 2–3, more cards, Perks and events, balance from simulations, audio | A full 3-act solo run is fun and stable |
| **M6: Co-op** | 2 to 4 heroes, local co-op first, then online | Co-op runs work end to end |

Do not start M6 until M1 to M5 work.

## 19. Art direction (for Codex)
- **Style:** original bright 2D cartoon with thick clean outlines, flat colour with soft cel shading, and big expressive faces. The palette is warm and saturated: marigold, teal, coral and cream. The setting is a cheerfully chaotic town office.
- **Must not** resemble any Tinkle character or the Tinkle art style.
- **The Helper:** a short, round, cheerful intern with rolled-up sleeves, an oversized lanyard badge, a too-big tie, a notepad and a pencil behind one ear. Eager wide eyes.
- **The Hunter:** a short, stocky, clean-shaven would-be adventurer. He wears a floppy bucket hat covered in souvenir badges and a cargo vest with far too many pockets, and has binoculars around his neck. He holds a toy cork popgun, and his knees are always shaking. No pith helmet, no moustache and no lanky build, so he stays clear of an existing Tinkle hunter.
- **The Minister:** a tall, clean-shaven chief of paperwork in a sharp modern three-piece suit with a bow tie. He has a slick side-parted hairstyle and a smug half-smile, carries rubber stamps on a lanyard, and holds a clipboard. No moustache, no beard, no turban and no long traditional coat, so he stays clear of an existing Tinkle minister.
- **Shared rule:** no hero has a moustache or beard. That keeps every hero visibly different from the Tinkle cast.
- **The Crow:** a scruffy, clever grey-and-black hooded crow in a tiny courier cap, with a satchel spilling buttons, keys and bottle caps. Its head is cocked, curious.
- **Delivery:** characters are delivered as full-body, front three-quarter views on a plain background, one character per image, with no text. Backgrounds are wide 16:9 scenes with no characters.
