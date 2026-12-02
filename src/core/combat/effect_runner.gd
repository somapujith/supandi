class_name EffectRunner
extends RefCounted
## Interprets effect ops (spec 16.3) against a CombatEngine. Stateless: every function is static.


static func run(engine: CombatEngine, effects: Array[Dictionary], ctx: EffectContext) -> void:
	for effect: Dictionary in effects:
		if engine.is_over():
			return
		_run_one(engine, effect, ctx)


static func _run_one(engine: CombatEngine, effect: Dictionary, ctx: EffectContext) -> void:
	var op := EffectData.op_of(effect)
	var hero := ctx.actor as HeroState
	match op:
		&"progress", &"pressure":
			_hit(engine, effect, ctx)
		&"cool_head":
			var gain := amount(engine, effect, ctx)
			for target: Combatant in targets(engine, effect, ctx, &"self"):
				engine.gain_cool_head(target, gain)
		&"strip_cool_head":
			var strip := amount(engine, effect, ctx)
			for target: Combatant in targets(engine, effect, ctx, &"enemy"):
				engine.strip_cool_head(target, strip)
		&"draw":
			if hero != null:
				engine.draw_cards(hero, amount(engine, effect, ctx))
		&"gain_energy":
			if hero != null:
				engine.gain_energy(hero, amount(engine, effect, ctx))
		&"apply_status":
			var status_id := StringName(str(effect.get("status", "")))
			var stacks_to_add := amount(engine, effect, ctx)
			for target: Combatant in targets(engine, effect, ctx, &"self"):
				engine.add_status(target, status_id, stacks_to_add)
		&"remove_status":
			var status_id := StringName(str(effect.get("status", "")))
			for target: Combatant in targets(engine, effect, ctx, &"self"):
				engine.set_status(target, status_id, 0)
		&"halve_status":
			var status_id := StringName(str(effect.get("status", "")))
			if ctx.actor != null:
				engine.set_status(ctx.actor, status_id, floori(ctx.actor.stacks(status_id) / 2.0))
		&"spend_status":
			_spend(engine, effect, ctx)
		&"add_mishap":
			var count: int = amount(engine, effect, ctx) if effect.has("amount") else 1
			var card_id := StringName(str(effect.get("card", engine.db.config_name("mishap_card"))))
			var pile := StringName(str(effect.get("pile", "discard")))
			for target: Combatant in targets(engine, effect, ctx, &"self"):
				if target is HeroState:
					engine.add_mishaps(target as HeroState, count, card_id, pile)
		&"gain_sorry":
			if hero != null:
				engine.gain_sorry(hero, amount(engine, effect, ctx))
		&"fill_sorry":
			if hero != null:
				engine.gain_sorry(hero, engine.db.config_int("sorry_meter_max"))
		&"clean_up":
			if hero != null:
				var removed := engine.clean_up(hero)
				var per_card := EffectData.to_effects(effect.get("per_card", []))
				for i: int in removed:
					run(engine, per_card, ctx)
		&"scheme":
			if hero != null:
				_make_scheme(engine, hero, effect, ctx)
		&"advance_schemes":
			if hero != null:
				engine.advance_schemes(hero, amount(engine, effect, ctx))
		&"cancel_demand":
			for target: Combatant in targets(engine, effect, ctx, &"enemy"):
				if target is EnemyState:
					engine.cancel_demand(target as EnemyState)
		_:
			push_error("Unknown effect op: %s" % op)


## Resolves an "amount" field: a number or a token, plus any bonus_per * bonus_source.
static func amount(engine: CombatEngine, effect: Dictionary, ctx: EffectContext) -> int:
	var raw: Variant = effect.get("amount", 0)
	var value: int = 0
	if raw is String:
		match str(raw):
			"$stacks":
				value = ctx.stacks
			"$spent":
				value = ctx.spent
		value *= int(effect.get("amount_mult", 1))
	else:
		value = int(raw)
	if effect.has("bonus_per"):
		value += int(effect["bonus_per"]) * _bonus_count(str(effect.get("bonus_source", "")), ctx)
	return value


## Living combatants named by the effect's target token (or the default when it has none).
static func targets(engine: CombatEngine, effect: Dictionary, ctx: EffectContext, default_token: StringName) -> Array[Combatant]:
	var token := StringName(str(effect.get("target", default_token)))
	var out: Array[Combatant] = []
	match token:
		&"self":
			if ctx.actor != null and ctx.actor.is_alive():
				out.append(ctx.actor)
		&"enemy", &"hero":
			if ctx.target != null and ctx.target.is_alive():
				out.append(ctx.target)
		&"all_enemies":
			for enemy: EnemyState in engine.living_enemies():
				out.append(enemy)
		&"all_heroes":
			for living_hero: HeroState in engine.living_heroes():
				out.append(living_hero)
		&"random_enemy":
			var picked_enemy := engine.pick_random_enemy()
			if picked_enemy != null:
				out.append(picked_enemy)
		&"random_hero":
			var picked_hero := engine.pick_random_hero()
			if picked_hero != null:
				out.append(picked_hero)
	return out


static func _hit(engine: CombatEngine, effect: Dictionary, ctx: EffectContext) -> void:
	var hits := maxi(1, int(effect.get("hits", 1)))
	var unmodified := bool(effect.get("unmodified", false))
	var base := amount(engine, effect, ctx)
	var default_token := &"enemy" if ctx.actor is HeroState else &"hero"
	var chosen := ctx.target
	var chosen_was_alive := chosen != null and chosen.is_alive()
	for i: int in hits:
		if engine.is_over():
			return
		for target: Combatant in targets(engine, effect, ctx, default_token):
			engine.deal_hit(ctx.actor, target, base, unmodified)
	if effect.has("on_defeat") and chosen_was_alive and not chosen.is_alive() and not engine.is_over():
		run(engine, EffectData.to_effects(effect["on_defeat"]), ctx)


static func _spend(engine: CombatEngine, effect: Dictionary, ctx: EffectContext) -> void:
	var status_id := StringName(str(effect.get("status", "")))
	var have: int = ctx.actor.stacks(status_id) if ctx.actor != null else 0
	var raw: Variant = effect.get("amount", 1)
	var need: int = have if (raw is String and str(raw) == "all") else int(raw)
	if need > 0 and have >= need:
		engine.set_status(ctx.actor, status_id, have - need)
		var inner := ctx.copy()
		inner.spent = need
		run(engine, EffectData.to_effects(effect.get("then", [])), inner)
	else:
		run(engine, EffectData.to_effects(effect.get("else", [])), ctx)


static func _make_scheme(engine: CombatEngine, hero: HeroState, effect: Dictionary, ctx: EffectContext) -> void:
	var target_index: int = -1
	if str(effect.get("target", "")) == "enemy" and ctx.target is EnemyState:
		target_index = ctx.target.index
	var tokens := {"$stacks": ctx.stacks, "$spent": ctx.spent}
	var baked := EffectData.bake(EffectData.to_effects(effect.get("effects", [])), tokens)
	var label: String = ctx.card.def.name if ctx.card != null else "Scheme"
	engine.add_scheme(hero, maxi(1, int(effect.get("turns", 1))), baked, target_index, label)


static func _bonus_count(source: String, ctx: EffectContext) -> int:
	var hero := ctx.actor as HeroState
	match source:
		"mishaps_in_hand":
			return hero.mishaps_in_hand() if hero != null else 0
		"mishaps_in_piles":
			return hero.mishaps_in_piles() if hero != null else 0
		"spent":
			return ctx.spent
	if source.begins_with("status:") and ctx.actor != null:
		return ctx.actor.stacks(StringName(source.trim_prefix("status:")))
	push_error("Unknown bonus_source: %s" % source)
	return 0
