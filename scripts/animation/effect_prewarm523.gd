extends RefCounted
## Reads the effects a session meets first (an area touched, a teleport, a
## block, a doubled potion, a stun ...) while the map entry's loading screen is
## up. The first effect of a session read the whole effect index and each of
## these its own original table inside the frame of the hit or tap (PC 9 to
## 20 ms). Tables, index and selections are read here on the main thread; the
## pages follow on a worker, one picture at a time (pump). Draws nothing.
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const COOKED = preload("res://scripts/resources/cooked_actor_store.gd")
const EVENTS = preload("res://scripts/animation/event_pictures523.gd")
const PROCS = preload("res://scripts/skills/original_procs523.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")

## ItemConsumeEffectSpriteID of the HP (four grades), MP and speed potions.
const POTION_SPRITES: Array[int] = [16007, 189, 194, 197, 190, 191, 751]

static var _waiting: Array = [] # detached pictures whose pages are still to be read
## What the last map entry prepared: {name: "prepared" or why not} and its time.
static var last: Dictionary = {}

## The facing native_option_combat.emit_option_effect draws an option in.
const OPTION_FACING: int = 5
## The pictures of the options the learned skills fire in a fight (a counter, an
## evade, a proc): the first one of a session read its file inside the hit (PC 9
## to 22 ms). [name, selection, facing] each, for the skills learned now.
static func option_selections(world: Node) -> Array:
	var context: Dictionary = world.player.original_source_preview._reference_request_context
	var result: Array = []
	var seen: Dictionary = {}
	var learned: Dictionary = world.original_skills.invokes.learned_pictures()
	for option: int in learned.options + learned.aimed:
		var row: Dictionary = ROWS.row("InvokeOption", option)
		for field: String in ["AttackerEffectSpriteID", "TargetEffectSpriteID", "AttackerEffectSpriteGroupID"]:
			if row.is_empty() or int(row.get(field, 0)) <= 0: continue
			var grouped: bool = field.ends_with("GroupID")
			var turns: int = maxi(1, EFFECT.SOURCE.table_where("SpriteGroupData", "SpriteGroupID", int(row[field])).size()) if grouped else 1
			for turn: int in turns:
				# A group's own request names its turn (source_invokes523.show).
				var picture: Dictionary = EFFECT.kept_invoke_effect(row, field, context.merged({"sprite_group_turn":turn}) if grouped else context)
				var sprite: int = int(picture.get("sprite_id", 0))
				if seen.has(sprite): continue
				seen[sprite] = true
				result.append(["option_%d_%s%d" % [option, field.left(1), turn], picture, OPTION_FACING if option in learned.options else world.player.motion.facing8])
	for spell: int in learned.spells:
		var row: Dictionary = ROWS.row("SpellClass", spell)
		for stage: String in EFFECT.STAGES:
			if row.is_empty() or int(row.get(EFFECT.STAGES[stage], 0)) <= 0: continue
			var picture: Dictionary = EFFECT.kept_spell_row(row, stage, context)
			var sprite: int = int(picture.get("sprite_id", 0))
			if seen.has(sprite): continue
			seen[sprite] = true
			result.append(["spell_%d_%s" % [spell, stage], picture, world.player.motion.facing8])
	return result

## [name, selection] of every picture prepared for this character.
static func selections(world: Node) -> Array:
	var context: Dictionary = world.player.original_source_preview._reference_request_context
	var status: RefCounted = world.original_skills.status_pictures
	var teleport: Dictionary = EVENTS.teleport_row(int(world.level))
	var result: Array = [
		["touch", EFFECT.select_table_effect("SpecialSprite", EVENTS.special_row("MovementTouchSelector"), "SpriteID", context)],
		["leave", EFFECT.select_table_effect("TeleportEffect", teleport, "LeaveEffectSpriteID", context)],
		["arrive", EFFECT.select_table_effect("TeleportEffect", teleport, "EnterEffectSpriteID", context)],
		["block", EFFECT.select_combat_result("block", context)],
		["revive", EFFECT.select_table_effect("ConstantData", EVENTS.revive_row(), "Value", context)],
	]
	if world.original_skills.stat("dualPotionPct") > 0.0:
		result.append(["double_potion", EFFECT.select_table_effect("BuffChainingEffect", ROWS.row("BuffChainingEffect", 21), "EffectSpriteId", context, 0)])
	var given: Dictionary = world.original_skills.local_runtime.elemental_weapon()
	if given.has("melee_reduction_ignore_pct"):
		for row: Dictionary in EVENTS.swing_rows(str(given.element)): result.append(["elemental_swing_%d" % int(row.Order), EVENTS.swing_picture(world, str(given.element), int(row.Order))])
	var groups: Dictionary = {}
	var learned: Dictionary = world.original_skills.catalog.learned
	if int(learned.get(EVENTS.PARRY, 0)) > 0:
		for kind: String in EVENTS.PARRY_OPTIONS: groups[EVENTS.parry_group(kind)] = true
	for id: String in PROCS.data():
		if int(learned.get(id, 0)) <= 0: continue
		for option: Dictionary in PROCS.data()[id].get("options", []):
			for wave: Dictionary in option.get("waves", []):
				if wave.has("caster_group"): groups[int(wave.caster_group)] = true
	for group: int in groups:
		for at: int in EVENTS.group(group).rows.size(): result.append(["group_%d_%d" % [group, at], EVENTS.group_picture(world, group, at)])
	# The first use of a kind also builds its sprite -> Bonus row map (PC 19 to
	# 24 ms): a counter shield does that inside the hit it stops.
	var kinds: Array = ["BuffShieldEffectSpriteID", "BuffPierceShieldEffectSpriteID", "OnBuffRemovedEffectSpriteID"]
	if PROCS.data().keys().any(func(id: String) -> bool: return PROCS.data()[id].has("drain_sprite") and int(world.original_skills.catalog.learned.get(id, 0)) > 0): kinds.append_array(["KillNPCDrainEffectSpriteID", "KillPCDrainEffectSpriteID"])
	for kind: String in kinds: EFFECT.bonus_row(kind, 0, context)
	for sprite: int in POTION_SPRITES:
		result.append(["potion_%d" % sprite, EFFECT.select_table_effect("Bonus", EFFECT.bonus_row("ItemConsumeEffectSpriteID", sprite, context), "Value", context)])
	EVENTS.awaken_row({}) # its table only
	for kind: String in status.COMMON_STATUS:
		for row: Dictionary in status.status_rows(int(status.COMMON_STATUS[kind])):
			var alone: Dictionary = EFFECT.select_table_effect(status.ATTR, row, "Value", context)
			if alone.get("ok", false): result.append([kind, alone])
			else: # an aura: one picture for a walking body, one for a standing one
				for action: int in [status.WALK_ACTION, status.STAND_ACTION]: result.append(["%s_%d" % [kind, action], EFFECT.select_table_effect(status.ATTR, row, "Value", context, action)])
	return result

## Under a loading screen. Pictures only where the cooked pack alone is drawn
## from (the phone): building one from the raw bank decodes its frames.
static func prepare(world: Node) -> void:
	if not COOKED.available() or not is_instance_valid(world.get("player")) or not is_instance_valid(world.player.get("original_source_preview")) or world.get("original_skills") == null: return
	var started: int = FRAME_HITCH.now()
	clear()
	last = {}
	world.original_skills.summons.read_rows()
	for item: Array in selections(world) + option_selections(world):
		if not item[1].get("ok", false) or EFFECT.raw_effects_in_play:
			last[item[0]] = str(item[1].get("reason", "selected"))
			continue
		var preview: Node2D = world.player.original_source_preview
		var view: Node2D = preview._make_selected_current_source_effect(item[1], item[2] if item.size() > 2 else 0)
		last[item[0]] = "prepared" if view != null else str(preview.source_effect_status.get("reason", ""))
		if view != null: _waiting.append(view)
	last["usec"] = FRAME_HITCH.now() - started
	FRAME_HITCH.detail("effect.prewarm", started)

## The next page of the first waiting picture; its textures stay in the shared
## reserve, which lets go of the oldest when it is full.
static func pump() -> void:
	if _waiting.is_empty() or not _waiting[0].prepare_looping_pages(): return
	_waiting.pop_front().free()

static func clear() -> void:
	for view: Node2D in _waiting: view.free()
	_waiting.clear()
