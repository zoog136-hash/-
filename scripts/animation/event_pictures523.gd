extends RefCounted
## One-shot original pictures of world events whose sprite stands in its own
## small table: teleport (TeleportEffect), standing up again (ConstantData), the
## ground touched to walk there and the grave of a dead character (SpecialSprite).
## Display only; a picture the installed pack lacks is simply not drawn.
const SOURCE = preload("res://scripts/resources/current523_source_bank.gd")
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const REVIVE := "ResurrcetionSpriteID" # the original's own spelling

static func _play(world: Node, table: String, row: Dictionary, field: String, point: Vector2) -> bool:
	if row.is_empty() or not is_instance_valid(world) or not is_instance_valid(world.get("player")): return false
	var preview: Variant = world.player.get("original_source_preview")
	return is_instance_valid(preview) and preview.notify_current_source_table_effect(table, row, field, point, 0)

## The TeleportEffect row of the character's level.
static func teleport_row(level: int) -> Dictionary:
	if not SOURCE.source_tables({}).get("ok", false): return {}
	for row: Dictionary in SOURCE.table_rows("TeleportEffect"):
		if level >= int(row.MinLevel) and level <= int(row.MaxLevel): return row
	return {}

static func leave(world: Node, point: Vector2) -> void:
	_play(world, "TeleportEffect", teleport_row(int(world.level)), "LeaveEffectSpriteID", point)

## After the arrival has settled: a new Land may bind the body again, which
## clears the pictures on it.
static func arrive(world: Node) -> void:
	_arrive.call_deferred(weakref(world))

static func _arrive(owner: WeakRef) -> void:
	var world: Variant = owner.get_ref()
	if is_instance_valid(world) and is_instance_valid(world.get("player")): _play(world, "TeleportEffect", teleport_row(int(world.level)), "EnterEffectSpriteID", world.player.global_position)

static func special_row(name: String) -> Dictionary:
	if not SOURCE.source_tables({}, ["SpecialSprite"]).get("ok", false): return {}
	for row: Dictionary in SOURCE.table_rows("SpecialSprite"):
		if row.get("Name") == name: return row
	return {}

## "Elemental Critical" over the struck body, in the colour of its element.
static func elemental_critical(world: Node, channel: String, point: Vector2) -> bool:
	return _play(world, "SpecialSprite", special_row(channel.capitalize() + "_Critical"), "SpriteID", point)

## 엘리멘탈 웨폰's cut with a melee weapon (InvokeOption 34, AttackerEffect-
## SpriteGroup "Elf_ElementalWeapon_Fire" ...). Each picture of a group is one
## whole cut (0.46 s, eight facings) and the two are mirrored, and both together
## last longer than an attack takes: they take turns, one per attack, in their
## Order (추정: the tables give the order only).
const SWING_OPTIONS := {"fire":24312, "water":24322, "wind":24332, "earth":24342}
static var _swing_rows: Dictionary = {} # element -> rows; never an empty answer
static var _swing_pictures: Dictionary = {} # element -> {turn: selection}
static func _ordered(group: int) -> Array:
	var rows: Array = ROWS.related("SpriteGroupData", "SpriteGroupID", group)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.Order) < int(b.Order))
	return rows

static func swing_rows(element: String) -> Array:
	if _swing_rows.has(element): return _swing_rows[element]
	if not SWING_OPTIONS.has(element) or not SOURCE.source_tables({}).get("ok", false): return []
	var rows: Array = _ordered(int(ROWS.row("InvokeOption", int(SWING_OPTIONS[element])).get("AttackerEffectSpriteGroupID", 0)))
	if not rows.is_empty(): _swing_rows[element] = rows
	return rows

## The selected picture of that turn, looked up once; one the installed pack
## lacks is asked again, since an add-on can bring it.
static func swing_picture(world: Node, element: String, turn: int) -> Dictionary:
	var rows: Array = swing_rows(element)
	if rows.is_empty(): return {}
	var at: int = turn % rows.size()
	var known: Dictionary = _swing_pictures.get_or_add(element, {})
	if known.has(at): return known[at]
	var picture: Dictionary = EFFECT.select_table_effect("SpriteGroupData", rows[at], "SpriteID", world.player.original_source_preview._reference_request_context, 0)
	if picture.get("ok", false): known[at] = picture
	return picture

static func elemental_swing(world: Node, element: String, turn: int, facing: int) -> bool:
	var picture: Dictionary = swing_picture(world, element, turn)
	return picture.get("ok", false) and world.player.original_source_preview._spawn_current523_source_effect(picture, world.player.global_position, facing)

## One event of a SpriteGroup whose pictures are each a whole event by
## themselves. Different Orders: they take turns like the cuts above. The same
## Order throughout: one is drawn by its Probability (추정: the tables do not say
## how a group plays). The drawing uses no roll of the game's own generator.
static var _groups: Dictionary = {} # group -> {rows, pictures, turn}
static var _groups_generation: int = -1
static func group(id: int) -> Dictionary:
	if _groups_generation != ROWS.cache_generation():
		_groups_generation = ROWS.cache_generation()
		_groups.clear()
	if _groups.has(id): return _groups[id]
	var own: Dictionary = {"rows":_ordered(id) if SOURCE.source_tables({}).get("ok", false) else [], "pictures":{}, "turn":0}
	if not own.rows.is_empty(): _groups[id] = own
	return own

## Looked up once, also when the installed pack lacks it (an add-on counts only
## after a restart).
static func group_picture(world: Node, id: int, at: int) -> Dictionary:
	var own: Dictionary = group(id)
	if not own.pictures.has(at): own.pictures[at] = EFFECT.select_table_effect("SpriteGroupData", own.rows[at], "SpriteID", world.player.original_source_preview._reference_request_context, 0)
	return own.pictures[at]

static func group_event(world: Node, id: int, point: Vector2, facing: int) -> bool:
	var own: Dictionary = group(id)
	var rows: Array = own.rows
	if rows.is_empty(): return false
	var at: int = int(own.turn) % rows.size()
	if int(rows[0].Order) == int(rows[-1].Order):
		var left: int = randi() % maxi(1, rows.reduce(func(sum: int, row: Dictionary) -> int: return sum + int(row.Probability), 0))
		at = 0
		while at < rows.size() - 1 and left >= int(rows[at].Probability):
			left -= int(rows[at].Probability)
			at += 1
	own.turn = at + 1 # also past one the pack lacks
	var picture: Dictionary = group_picture(world, id, at)
	return picture.get("ok", false) and world.player.original_source_preview._spawn_current523_source_effect(picture, point, facing)

## 패링 (투사): the parry of a melee or a ranged attack, on the player
## (InvokeOption 39 Defence_PhysicalDamage_Evasion, TargetEffectSpriteGroupID).
## A critical one (15378 / 15428, group 18) is drawn in its place (추정: the
## tables do not say whether both are).
const PARRY := "lmref_2cb13ca603ee3b56"
const PARRY_OPTIONS := {"melee":15368, "ranged":15398, "critical_melee":15378, "critical_ranged":15428}
static var _parry_groups: Dictionary = {} # kind -> group
static var _parry_ask_at: int = 0
static func parry_group(kind: String) -> int:
	if not _parry_groups.has(kind):
		var row: Dictionary = ROWS.row("InvokeOption", int(PARRY_OPTIONS.get(kind, 0)))
		if row.is_empty(): return 0
		_parry_groups[kind] = int(row.get("TargetEffectSpriteGroupID", 0))
	return _parry_groups[kind]

static func parried(world: Node, foe: Node2D, kind: String, critical: bool = false) -> bool:
	if critical: kind = "critical_" + kind
	if not PARRY_OPTIONS.has(kind) or Time.get_ticks_msec() < _parry_ask_at: return false
	var id: int = parry_group(kind)
	if id <= 0: # no pack: looking for it takes 0.4 ms, not at every parry
		_parry_ask_at = Time.get_ticks_msec() + 10000
		return false
	return group_event(world, id, world.player.global_position, facing_to(world, foe.global_position))

static func facing_to(world: Node, point: Vector2) -> int:
	var way: Vector2 = point - world.player.global_position
	return posmod(roundi(way.angle() / (PI / 4.0)), 8) if way != Vector2.ZERO else world.player.motion.facing8

## TargetEffectSpriteID of an InvokeOption, selected once for the installed
## tables, also when they lack it.
static var _option_pictures: Dictionary = {} # option -> selection
static var _option_generation: int = -1
static func invoke_target(world: Node, option: int, point: Vector2, facing: int = 0) -> bool:
	if _option_generation != ROWS.cache_generation():
		_option_generation = ROWS.cache_generation()
		_option_pictures.clear()
	if not _option_pictures.has(option): _option_pictures[option] = EFFECT.select_invoke_effect(ROWS.row("InvokeOption", option), "TargetEffectSpriteID", world.player.original_source_preview._reference_request_context)
	var picture: Dictionary = _option_pictures[option]
	return picture.get("ok", false) and world.player.original_source_preview._spawn_current523_source_effect(picture, point, facing)

## The value kind that holds a card's own picture by deck and grade (crossed
## swords of its colour). Kind 32 repeats the lowest grade's; when the original
## shows that one is not known.
const AWAKEN_KIND: int = 42
static func awaken_row(card: Dictionary) -> Dictionary:
	for row: Dictionary in ROWS.rows("BuffCardSkillAwakenValue"):
		if int(row.BuffCardSkillAwakenValueTypeID) == AWAKEN_KIND and int(row.BuffCardDeckID) == int(card.get("BuffCardDeckID", 0)) and int(row.GradeID) == int(card.get("GradeID", 0)): return row
	return {}

## A worn card's skill awakening going off, on its owner.
static func skill_awakening(world: Node, card: Dictionary) -> bool:
	return _play(world, "BuffCardSkillAwakenValue", awaken_row(card), "Value", world.player.global_position)

static func touch_ground(world: Node, point: Vector2) -> bool:
	return _play(world, "SpecialSprite", special_row("MovementTouchSelector"), "SpriteID", point)

static func revive_row() -> Dictionary:
	if not SOURCE.source_tables({}).get("ok", false): return {}
	for row: Dictionary in SOURCE.table_rows("ConstantData"):
		if row.get("Name") == REVIVE: return row
	return {}

static func revive(world: Node) -> void:
	_play(world, "ConstantData", revive_row(), "Value", world.player.global_position)
