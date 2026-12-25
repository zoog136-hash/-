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
static func swing_rows(element: String) -> Array:
	if _swing_rows.has(element): return _swing_rows[element]
	if not SWING_OPTIONS.has(element) or not SOURCE.source_tables({}).get("ok", false): return []
	var rows: Array = ROWS.related("SpriteGroupData", "SpriteGroupID", int(ROWS.row("InvokeOption", int(SWING_OPTIONS[element])).get("AttackerEffectSpriteGroupID", 0)))
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.Order) < int(b.Order))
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
