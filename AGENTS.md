# Sorry Boss: instructions for Codex

Read `CLAUDE.md` first. Its hard rules apply to you too, above all the IP rule. The spec `SORRY_BOSS_GAME_DESIGN.md` is the source of truth for the game and its art direction.

## Your role
Claude Code builds the game code. You do two jobs, each only when Claude asks for it.
1. **Art.** Characters, enemies, backgrounds, card art, icons and UI art, made with your image generation tool.
2. **Milestone review.** Check the code against the hard rules in `CLAUDE.md` and against the spec. Report what you find, ranked most severe first, each with a file and line. Do not edit files during a review.

## Art rules
- Every design must be original. Never draw, name or copy the look of anything from the Tinkle comics (Suppandi, Shikari Shambu, Tantri the Mantri, Raja Hooja, Kalia, Kapish or others). The heroes are original archetypes: The Helper, The Hunter, The Minister, The Crow.
- Follow the spec's art direction, and keep one style across every asset. When Claude gives you a style reference image, match it.
- Do not put text, numbers, logos or watermarks inside images unless asked.
- When you finish, reply with the absolute path of each image you saved. Claude copies the files into `assets/art/` and records the prompts in `assets/art/PROMPTS.md`.

## Do not
- Edit `src/`, `data/`, `tests/` or `addons/` unless Claude's request says to.
- Add dependencies or addons.
