# Sorry Boss

A comedy roguelike deckbuilder for 1 to 4 players, built in Godot 4.7 with GDScript. A team of well-meaning, disaster-prone employees works for an impossible Boss. Every fight is a Job, every enemy action is a Demand, and every hero leaves Mishaps behind. Fill the Sorry Meter, and you can apologise your way out of trouble.

The full design is in [SORRY_BOSS_GAME_DESIGN.md](SORRY_BOSS_GAME_DESIGN.md).

## Play it
1. Install Godot **4.7.2** (standard build, not .NET).
2. Open `project.godot` in the Godot editor and press **F5**.
3. On the main menu:
   - **New Run:** pick a hero and a seed, then climb the Act 1 map. Fight Jobs and Hard Jobs, take rewards, rest at Tea Breaks, shop in the Supply Room, and deal with Office Gossip, then beat The Inspector.
   - **Continue:** resume your saved run. The game saves after every choice.
   - **Practice Fight:** play one fight with any hero against any encounter.

### Playing a fight
- **Play a card:** click it. If it needs a target, click the enemy next. Right-click or Esc cancels.
- **Read the enemies:** each enemy shows its next Demand above it, including the Pressure it will deal.
- **Say Sorry:** once your Sorry Meter is full, use it to cancel one Demand and clear the Mishaps from your hand.
- **Snacks:** single-use items, used from your Snack slots at no Energy cost.

### The heroes
- **The Helper:** takes orders literally. Literal cards double their numbers, then leave Mishaps behind.
- **The Hunter:** big talk and Bravado, which is halved whenever he gets hurt. Traps go off when an enemy acts.
- **The Minister:** Schemes that go off a few turns later, and Blame that hands Mishaps to enemies.
- **The Crow:** quick pecks, steals Cool Head, and spends Shiny things for bonus effects.

## Run the tests
Godot's console build is `Godot_v4.7.2-stable_win64_console.exe`, called `godot` below.

```
godot --headless --path . --import
godot --headless --path . -s addons/gut/gut_cmdln.gd -gconfig=res://.gutconfig.json
godot --headless --path . -s res://tests/simulate_runs.gd -- --runs=20 --bot=greedy
godot --headless --path . -s res://tests/simulate_full_runs.gd -- --runs=20
```

1. The first command imports the project. Run it after a fresh clone.
2. The second runs every unit test (GUT 9.7.1). Exit code 0 means they all passed.
3. The third simulates single fights with a bot, for every hero against every encounter.
4. The fourth simulates whole Act 1 runs with a bot, saving and reloading the run at every room.

The two simulators exit with code 1 if any game invariant breaks.

## Project layout
| Path | What it holds |
|---|---|
| `src/core/` | Game rules, with no UI. It runs headless and is fully tested. |
| `src/ui/`, `scenes/` | Menus, map, fight and room screens. They send commands to the rules and animate the events that come back. |
| `data/` | All content and tuning in JSON: cards, heroes, statuses, enemies, encounters, Perks, Snacks, events and run settings. |
| `tests/` | Unit tests, test helpers and fixtures, and both simulators. |
| `assets/art/` | Hero, enemy and background art. Prompts are in `assets/art/PROMPTS.md`. |
| `docs/DECISIONS.md` | Why things are the way they are. |

## Status
- **Done:**
  - M1, the combat engine;
  - M2, four heroes and the Act 1 enemies;
  - M3, the run structure: map, rewards, rooms, Perks, Snacks and saving;
  - a playable UI for fights and full Act 1 runs.
- **Next:** M4 polish (audio, more art, animation) and M5 (Acts 2 and 3, more content, balance), then M6, co-op.

## Credits
- **Rules, content, tests:** Claude Code.
- **UI, frontend and art:** Codex.
- All characters are original. Nothing in this game uses names, art or text from the Tinkle comics.
