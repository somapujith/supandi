# Single-Job frontend brief

Frontend only. F5 opens a mouse-playable menu, with all data-defined heroes and encounters and a reproducible seed, then one engine-driven Job and a replay path. No core/data/test edits, dependencies or commits.

Design: a cheerful town-office desk. Cream paper (#fff3dc), ink (#302b29), teal (#177c79), coral (#d95c48), marigold (#efb744). Thick outlined panels, readable system type, 8px spacing, 10px corners. Large character portraits and Demand slips carry the identity. Quick 0.12-0.3 second feedback. Logical canvas 1440x900, scaled to the window.

Priority: enemy Demands, Job Security, Energy and playable cards; then Sorry, statuses, Schemes and piles. Disabled, targeting, command-error, multi-enemy, empty-pile and outcome states must all be usable.

Wave 0: root creates shared UiStyle primitives and API contract.
Wave 1: menu worker owns main_menu.gd and main_menu.tscn; components worker owns components/card_view.gd and components/combatant_view.gd; root owns combat.gd, combat.tscn, image generation, project settings and UI smoke runner.
Wave 2: root integrates signals and scene navigation, adds sequential event playback and final query refresh.
Wave 3: import, main-scene headless load, UI combat smoke across all heroes/encounters and existing GUT suite; rendered native-app inspection when available.

Component contract: CardView.configure(card: CardInstance, playable: bool, reason: String = "") -> void; selected(uid: int). CombatantView.configure(combatant: Combatant, db: ContentDb, portrait_path: String, mirrored: bool = false) -> void; targeted(index: int). Display-only methods set_health(hp: int, maximum: int, animated: bool = true), set_cool_head(amount: int), set_status(status_id: StringName, stacks: int), set_demand(preview: Dictionary), set_targetable(enabled: bool), pop(text: String, color: Color), mark_defeated(). Views never issue engine commands. Root is the only combat command dispatcher.

Menu creates combat scene via load/instantiate, calls configure(db, hero_id, encounter_id, seed) before add_child, adds it to root, sets current_scene and frees menu. Combat returns with change_scene_to_file.
