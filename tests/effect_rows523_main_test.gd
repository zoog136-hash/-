extends "res://tests/original_proc_main_base.gd"
## The original pictures of used items and of worn, guardian and shield options,
## on actual Main with the phone's effect rules (cooked pack only). Each owner
## holds a sprite number of its own original row; a bare number is refused
## while the original pack is in use, so those pictures never appeared.
## The rows are walked, not sampled: one held item per ItemConsumeEffectSpriteID
## and every option of the installed equipment and guardian tables.
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const COOKED = preload("res://scripts/resources/cooked_actor_store.gd")
const INV = preload("res://scripts/loot/patch523_item_inventory.gd")
const EQUIPMENT = preload("res://scripts/crafting/patch523_equipment_combat.gd")
const ENCHANT_SPELL = preload("res://scripts/crafting/enchant_attack_spell523.gd")
const GRANT := {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}
const TRIES := 40
var visuals: RefCounted
## What a cooked pack without this sprite answers; the picture itself is then a
## pack gap, not a refused request.
const PACK_GAPS := ["current523_item_effect_cooked_overlay_missing", "current523_effect_original_action_selection_not_unique", "current523_effect_original_action_inputs_unavailable", "current523_effect_complete_original_action_domain_missing", "current523_effect_source_declared_dummy", "current523_effect_cooked_pack_required"]

func job() -> String: return "기사"
func marker() -> String: return "EFFECT_ROWS523"

func cases() -> void:
	var kept: Array = [EFFECT.raw_effects_in_play, COOKED.COMPOSITOR.screen_copy_available]
	if COOKED.available():
		EFFECT.raw_effects_in_play = false
		COOKED.COMPOSITOR.screen_copy_available = false
		COOKED.reset_for_tests()
	else: original_domains()
	visuals = world.option_awakening.combat
	world.level = 90
	options()
	valakas()
	shields()
	await items()
	EFFECT.raw_effects_in_play = kept[0]
	COOKED.COMPOSITOR.screen_copy_available = kept[1]

func shown(sprite: int) -> bool: return str(visuals.visual_results.get(str(sprite), "")).begins_with("played")

## Shown, or refused only because the installed pack has no such picture.
func drawn(sprite: int, label: String) -> bool:
	if shown(sprite): return check(true, label)
	var reason: String = str(world.player.original_source_preview.source_effect_status.get("reason", ""))
	if reason in PACK_GAPS:
		evidence.get_or_add("pack_gaps", {})[str(sprite)] = reason
		return true
	return check(false, "%s: sprite %d %s (%s)" % [label, sprite, visuals.visual_results.get(str(sprite), "not asked"), reason])

## The option rows as the worn item record holds them, one per option.
func options() -> void:
	var target: TwilightMonster = spawn(Vector2(world.tile_size, 0))
	var seen: Dictionary = {}
	for row: Dictionary in SOURCE.rows("InvokeOption"):
		var sprite: int = int(row.get("TargetEffectSpriteID", 0))
		if sprite <= 0 or int(row.get("InvokeOptionTypeID", 0)) not in [1, 3, 5, 6, 61] or seen.has(sprite): continue
		seen[sprite] = true
		visuals.visual_results.clear()
		# An equipment record went through JSON: whole numbers may be floats.
		EQUIPMENT.emit(world, {"option":JSON.parse_string(JSON.stringify(row))}, target)
		drawn(sprite, "worn option %d" % int(row.ID))
	evidence["worn_option_sprites"] = seen.size()
	target.free()

## 발라카스의 갑옷: 발라카스의 진노 lands with its own picture. The sprite declares
## two actions that are one picture, which used to refuse it.
func valakas() -> void:
	for id: int in [76863, 76873, 76883]:
		visuals.visual_results.clear()
		visuals.emit_spell(SOURCE.row("SpellClass", id), world.player)
		drawn(23866, "발라카스의 진노 %d" % id)

func shields() -> void:
	for row: Array in [["BuffShieldEffectSpriteID", 10702], ["BuffPierceShieldEffectSpriteID", 18926]]:
		visuals.visual_results.clear()
		visuals.emit_sprite(row[1], world.player, {}, row[0])
		drawn(row[1], row[0])
	visuals.visual_results.clear()
	visuals.emit_sprite(10702, world.player, {}, "ItemConsumeEffectSpriteID")
	check(not shown(10702), "a sprite that is not a value of that BonusType stays refused")

func items() -> void:
	var by_sprite: Dictionary = {}
	for bonus: Dictionary in SOURCE.related("Bonus", "BonusTypeID", 107):
		var sprite: int = int(bonus.Value)
		if sprite <= 0: continue
		for link: Dictionary in SOURCE.related("ItemBonus", "BonusID", int(bonus.ID)):
			var raw: Dictionary = SOURCE.row("ItemClass", int(link.ItemClassID))
			if raw.get("TestItem") != false or by_sprite.get(sprite, []).size() >= TRIES: continue
			by_sprite.get_or_add(sprite, []).append(int(link.ItemClassID))
	world.inventory = {}
	world.item_instances = {}
	# One save for the whole bag; an item the game does not supply stays out.
	var refused: Dictionary = {}
	var grants: Array = []
	for sprite: int in by_sprite:
		for id: int in by_sprite[sprite]:
			var grant: Dictionary = {"item_class_id":id, "amount":2, "bless_raw":1, "enchant":0}
			var staged: Dictionary = INV.stage(world, [grant], GRANT)
			if staged.get("ok", false): grants.append(grant)
			else: refused.get_or_add(str(staged.get("error", "")), []).append(id)
	check(INV.commit(world, grants, GRANT), "the held items are supplied: " + str(world.hud.message_label.text))
	var held: Dictionary = {}
	for uid: String in world.item_instances: held[int(world.item_instances[uid].get("record", {}).get("source_item_class_id", 0))] = uid
	evidence["held"] = held.size()
	evidence["not_supplied"] = {}
	for reason: String in refused: evidence.not_supplied[reason] = refused[reason].size()
	var unused: Dictionary = {}
	var used: int = 0
	for sprite: int in by_sprite:
		var result: String = "not supplied"
		if not by_sprite[sprite].any(func(id: int) -> bool: return held.has(id)): continue
		for id: int in by_sprite[sprite]:
			if not held.has(id) or not world.item_instances.has(held[id]): continue
			result = await use(id, held[id], sprite)
			if result == "used": break
		if result == "used": used += 1
		else: unused[str(sprite)] = [by_sprite[sprite][0], result]
	evidence["item_sprites"] = by_sprite.size()
	evidence["used"] = used
	evidence["unused"] = unused

func use(id: int, uid: String, sprite: int) -> String:
	world.item_use_cooldowns = {}
	world.active_item_buffs = {}
	world.hp = 100
	world.mp = 10
	world.hud.message_label.text = ""
	visuals.visual_results.clear()
	var name: String = str(world.item_instances[uid].name)
	var before: int = int(world.inventory.get(name, 0))
	world._on_inventory_item_activated_core(name + "@@@" + uid)
	for i: int in 2: await process_frame
	if int(world.inventory.get(name, 0)) >= before and visuals.visual_results.is_empty(): return str(world.hud.message_label.text)
	drawn(sprite, "item %d" % id)
	evidence.get_or_add("item_results", {})[str(sprite)] = [id, visuals.visual_results.get(str(sprite), "not asked")]
	return "used"
