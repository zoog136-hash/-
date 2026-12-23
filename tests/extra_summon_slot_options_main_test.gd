extends "res://tests/pvp_card_collection_main_test.gd"
## The extra summon slot (11) left original rows of its secondary buff unread
## that the same card gives as the main doll or relic: PvP rows, HP/MP
## regeneration, stun and fear resistance/accuracy and more. Actual Main with
## the original pack: every card's rows, then a card per option through the real
## slot, read where the game reads it and with real hits on an AI user and on a
## monster.
const Doll = preload("res://scripts/cards/native_doll_subslot.gd")
const Relic = preload("res://scripts/cards/native_relic_subslot.gd")
const Main = preload("res://scripts/cards/active_card_options523.gd")
const DollUnlock = preload("res://scripts/cards/native_doll_unlock_item.gd")
const RelicUnlock = preload("res://scripts/cards/native_relic_unlock_item.gd")
## Original option (@ SpecialResistanceType) -> the number it changes and the
## rows of all dolls and relics.
const CONNECTED: Dictionary = {
	"PVPDamageReduction":["pvp_damage_reduction", 13, 8], "PVPDamageReductionPercent":["pvp_damage_reduction_pct", 1, 0],
	"PiercePVPDamageReduction":["pvp_reduction_ignore", 1, 1], "PVPMeleeAdditionDamage":["pvp_melee_damage", 4, 2],
	"PVPRangeAdditionDamage":["pvp_ranged_damage", 1, 2], "PVPMagicAdditionDamage":["pvp_magic_damage", 1, 0],
	"RegenHP":["hp_tick", 5, 4], "RegenMP":["mp_tick", 28, 10], "AbsoluteRegenHP":["hp_tick", 0, 1], "AbsoluteRegenMP":["mp_tick", 1, 0],
	"SpecialResistance@6":["stun_resistance", 26, 9], "HitSpecialResistance@6":["stun_accuracy", 18, 7],
	"SpecialResistance@8":["fear_resistance", 13, 4], "HitSpecialResistance@8":["fear_accuracy", 3, 3],
	"PierceMeleeEvasion":["melee_evasion_ignore", 4, 5], "PierceRangeEvasion":["ranged_evasion_ignore", 1, 3],
	"CriticalMeleeDamage":["melee_critical", 3, 1], "CriticalRangeDamage":["ranged_critical", 1, 1], "MagicCritical":["magic_rate", 1, 0],
	"DamageReductionPercent":["reduction_pct", 1, 0], "PVEDamageReductionPercent":["reduction_pct", 0, 2], "PVEPierceDamageReductionPercent":["pve_amp", 0, 2],
	"AttackDrainHP":["drain", 1, 2], "FinalBlowProbability":["final_pct", 1, 0], "FinalBlowAdditionalDmg":["final_damage", 1, 0], "FinalBlowAdditionalScale":["final_scale", 1, 0]}
## Nothing reads these, or only for a target state no monster or AI user has:
## they stay listed as waiting.
const WAITING: Array[String] = ["IgnorePVPDamageReductionPercent", "IgnoreDamageReductionPercent", "PierceMagicShieldPercent"]
const DOLLS: Array[int] = [25002, 392, 402, 422, 11692, 13763, 20382, 12502, 24382, 25152, 24754, 23694, 25072, 24702, 24712]
const RELICS: Array[int] = [21458, 21528, 21868, 22443, 23371, 23391, 23491, 23731, 25022]

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("EXTRA_SUMMON_SLOT_FAIL: ", label)
	return ok

func run() -> void:
	if PRESENCE.definitions():
		if await enter():
			pack_ran = true
			projected("마법인형", Doll, 1)
			projected("성물", Relic, 2)
			world.hud._open_catalog_browser("성물")
			await frames()
			worn()
		await leave()
	print("EXTRA_SUMMON_SLOT_RESULT ", JSON.stringify(PRESENCE.skipped({"checks":checks, "failures":failures, "evidence":evidence}, pack_ran, "extra summon slot options on actual Main")))
	quit(0 if failures.is_empty() else 1)

func rows(identity: String, relic: bool) -> Array:
	return Relic.definition(identity).get("effects", []) if relic else Doll.subslot_row(identity).get("effects", [])

func option(effect: Dictionary) -> String:
	var kind: int = int(effect.bonus.BonusApplicationTypeID)
	var target: int = int(effect.bonus.BonusApplicationTargetID)
	if kind == 0 and target == 0: return str(effect.type.Name)
	return "%s@%d" % [effect.type.Name, target] if kind == 2 else ""

func shown(effect: Dictionary) -> float:
	return float(effect.bonus.Value) / (1.0 if effect.unit.Name == "Value" else float(effect.ui_unit.Denominator))

## Every card: its connected rows are applied once, in the main card's unit.
func projected(category: String, slot: GDScript, column: int) -> void:
	var counts: Dictionary = {}
	var waiting: Dictionary = {}
	for identity: String in world.option_awakening.core.catalog[category]:
		var expected: Dictionary = {}
		var source: Array = rows(identity, slot == Relic)
		if source.is_empty(): continue
		var effects: Dictionary = slot.effects(world.option_awakening, identity)
		for effect: Dictionary in source:
			var name: String = option(effect)
			if WAITING.has(name): waiting[name] = int(waiting.get(name, 0)) + 1
			if not CONNECTED.has(name): continue
			counts[name] = int(counts.get(name, 0)) + 1
			var field: String = {"6":"stun", "8":"fear"}.get(name.get_slice("@", 1), "") + ("_accuracy" if name.begins_with("Hit") else "_resistance")
			if not name.contains("@"):
				var main: Dictionary = Main.direct_stat(name, str(effect.unit.Name), shown(effect))
				field = str(main.get("field", ""))
				check(is_equal_approx(float(main.get("amount", 0.0)), shown(effect)), "the main card's unit: " + name)
			expected[field] = float(expected.get(field, 0.0)) + shown(effect)
		for field: String in expected:
			check(is_equal_approx(float(effects.stats.get(field, 0.0)), expected[field]), "%s gives %s %s: %s" % [identity, field, expected[field], effects.stats.get(field, 0.0)])
		check(effects.pending.all(func(effect: Dictionary) -> bool: return not CONNECTED.has(option(effect))), "no connected row waits: " + identity)
		check(source.all(func(effect: Dictionary) -> bool: return not WAITING.has(option(effect)) or effects.pending.has(effect)), "a row without a reader stays listed: " + identity)
	evidence[category] = [counts, waiting]
	for name: String in CONNECTED: check(int(counts.get(name, 0)) == int(CONNECTED[name][column]), "original %s rows of %s: %d" % [category, name, counts.get(name, 0)])

func readers() -> Dictionary:
	var out: Dictionary = {"stun_resistance":world._stun_resistance_stat(), "stun_accuracy":world._stun_accuracy_stat(), "fear_resistance":world._fear_resistance_stat(), "fear_accuracy":world._fear_accuracy_stat(),
		"melee_evasion_ignore":world._evasion_ignore("melee"), "ranged_evasion_ignore":world._evasion_ignore("ranged"),
		"melee_critical":world._player_critical_damage(1000, "melee"), "ranged_critical":world._player_critical_damage(1000, "ranged"), "magic_rate":world._all_equipped_records().reduce(func(sum: int, record: Dictionary) -> int: return sum + world._record_critical_bonus(record, "magic"), 0),
		"reduction_pct":world._pve_reduction_percent("", false), "drain":world._equipped_numeric_sum("source_card_attack_drain_hp"),
		"final_pct":world._equipped_numeric_sum("source_card_final_blow_pct"), "final_damage":world._equipped_numeric_sum("source_card_final_blow_damage"), "final_scale":world._equipped_numeric_sum("source_card_final_blow_scale")}
	for key: String in world.PVP_STAT_CODES: if key != "pvp_reduction_ignore_pct": out[key] = world._pvp_stat(key)
	world._refresh_equipment_effects()
	out["hp_tick"] = world.equipment_effects.hp_tick_amount
	out["mp_tick"] = world.equipment_effects.mp_tick_amount
	out["pve_amp"] = world.equipment_effects.pve_damage_amp_pct
	return out

## HP one real hit takes from the monster.
func monster_loss(kind: String) -> int:
	world.rng.seed = 20261207
	npc.max_hp = 100000000; npc.hp = npc.max_hp
	world._deal_successful_player_hit(npc, 1000, false, kind)
	return npc.max_hp - npc.hp

func ai_loss(actor: TwilightAiUser, kind: String) -> int:
	world.rng.seed = 20261207
	actor.max_hp = 100000000; actor.hp = actor.max_hp
	actor.damage_reduction = 0; actor.pvp_reduction = 100
	world._deal_successful_player_hit(actor, 1000, false, kind)
	return actor.max_hp - actor.hp

func hits(actor: TwilightAiUser) -> Dictionary:
	var out: Dictionary = {"suffered":suffered(actor), "monster_suffered":world._pve_damage_after_item_buffs(RAW, 0.0, "melee", false)}
	for kind: String in ["melee", "ranged", "magic"]:
		out["ai_" + kind] = ai_loss(actor, kind)
		out["monster_" + kind] = monster_loss(kind)
	return out

func choose(identity: String, relic: bool) -> void:
	if not relic:
		world._on_secondary_doll_requested(identity)
		return
	world._on_secondary_relic_requested(identity)
	# Without a scroll a relic waits; a save from before the scroll timer has none.
	world.option_awakening.progress.erase("native_relic_summon_time")
	world.option_awakening.progress.revision += 1
	world._invalidate_equipment_static()

## The relic window names what the extra slot applies.
func labelled(identity: String) -> void:
	var view: Control = world.hud.relic_reference_view
	if not check(is_instance_valid(view), "the relic window is open"): return
	view._refresh_secondary(world.option_awakening.core.catalog["성물"][identity])
	var line: String = view.secondary_effects.text.get_slice("\n", 0)
	check(line.begins_with("추가 슬롯 적용: ") and not line.contains("_"), "the relic window names each number: " + line)
	evidence["shown:" + identity] = line

func worn() -> void:
	world.level = 95
	var cards: Dictionary = world.option_awakening.core.catalog["마법인형"]
	world.card_draw_fusion.owned["마법인형"]["source:m508:2:28"] = true
	world.equipped_catalog["마법인형"] = cards["source:m508:2:28"]
	world.option_awakening.progress[DollUnlock.FIELD] = DollUnlock.marker()
	world.option_awakening.progress[RelicUnlock.FIELD] = RelicUnlock.marker()
	world._invalidate_equipment_static()
	var actor: TwilightAiUser = fighter()
	npc = monster()
	var used: Dictionary = {}
	var chosen: Dictionary = {}
	for relic: bool in [false, true]:
		var category: String = "성물" if relic else "마법인형"
		for card: int in RELICS if relic else DOLLS:
			var identity: String = ""
			for snapshot: String in ["m508", "m523"]:
				var candidate: String = "source:%s:%d:%d" % [snapshot, 98 if relic else 2, card]
				if world.option_awakening.core.catalog[category].has(candidate): identity = candidate
			if check(not identity.is_empty(), "card is in the catalog: %d" % card): chosen[identity] = relic
	# Owned first: a new card can complete a collection with values of its own.
	for identity: String in chosen: world.card_draw_fusion.owned["성물" if chosen[identity] else "마법인형"][identity] = true
	world._update_hud()
	for identity: String in chosen:
		var relic: bool = chosen[identity]
		var before: Dictionary = readers()
		var hit: Dictionary = hits(actor)
		choose(identity, relic)
		check(world.option_awakening.active_subslot_identity(relic) == identity, "in the extra slot: %s %s" % [identity, world.hud.message_label.text])
		if relic: labelled(identity)
		var after: Dictionary = readers()
		var now: Dictionary = hits(actor)
		var gain: Dictionary = {}
		for effect: Dictionary in rows(identity, relic):
			if not CONNECTED.has(option(effect)): continue
			used[option(effect)] = true
			var key: String = CONNECTED[option(effect)][0]
			gain[key] = float(gain.get(key, 0.0)) + shown(effect)
		evidence[identity] = [gain, hit, now]
		for key: String in before:
			check(is_equal_approx(float(after[key]) - float(before[key]), float(gain.get(key, 0.0))), "%s changes %s by %s: %s -> %s" % [identity, key, gain.get(key, 0.0), before[key], after[key]])
		for kind: String in ["melee", "ranged", "magic"]:
			# Reduction ignore, drained HP and the PvE increase are the only
			# other parts of this fixed 1000 hit.
			var added: float = float(gain.get("pvp_%s_damage" % kind, 0.0)) + float(gain.get("pvp_reduction_ignore", 0.0)) + float(gain.get("drain", 0.0))
			check(int(now["ai_" + kind]) - int(hit["ai_" + kind]) == int(added), "%s real %s hit on an AI user: %d -> %d" % [identity, kind, hit["ai_" + kind], now["ai_" + kind]])
			var ordinary: float = float(gain.get("drain", 0.0)) + 10.0 * float(gain.get("pve_amp", 0.0))
			check(int(now["monster_" + kind]) - int(hit["monster_" + kind]) == int(ordinary), "%s real %s hit on a monster has no PvP part: %d -> %d" % [identity, kind, hit["monster_" + kind], now["monster_" + kind]])
		if gain.has("pvp_damage_reduction") or gain.has("pvp_damage_reduction_pct"):
			check(int(now.suffered) < int(hit.suffered) and now.monster_suffered == hit.monster_suffered, "%s lowers an AI strike, not a monster's: %d -> %d" % [identity, hit.suffered, now.suffered])
		choose("", relic)
		check(readers() == before, "releasing the slot restores every number: " + identity)
	for name: String in CONNECTED: check(used.has(name), "a worn card covers " + name)
