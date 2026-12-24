extends RefCounted
## The lasting pictures of original states: a stun over the head (쇼크 스턴
## 15873), sleep, silence, the slow aura (18953), a buff's aura. The chain is
## the original's own: BuffClass -> BuffBonus -> Bonus StatusEffectID ->
## StatusEffectAttr 8 / 48 -> sprite. A state whose rows name no sprite shows
## nothing. Display only: this reads the running states and never starts,
## extends or ends one.
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const COOKED = preload("res://scripts/resources/cooked_actor_store.gd")
const EVENTS = preload("res://scripts/animation/event_pictures523.gd")
const PREWARM = preload("res://scripts/animation/effect_prewarm523.gd")
const GROUP_VIEW = preload("res://scripts/animation/sprite_group_view523.gd")
const ATTR := "StatusEffectAttr"
## StatusEffectAttrType of a state's own picture; 48 is an aura on the body.
const OWN_PICTURE: int = 8
const STEP: float = 0.1
## Pictures drawn on monsters at once, only on bodies inside the screen (the
## player's own always show); fewer with the player's 이펙트 수 제한. One picture
## is 1 to 5 MB of texture, shared by every body in the same state.
const TARGET_LIMIT: int = 32
const TARGET_LIMIT_LOW: int = 12
const SCREEN_MARGIN: float = 160.0
## An area debuff starts its pictures over the next frames: 32 made in one frame
## held it for 15 ms and more on a PC.
const STARTS_PER_FRAME: int = 2
## A state given without a spell row of its own (a monster's plain stunning
## hit, a converted skill): the row every ordinary NPC stun, the common 사일런스
## and the common 슬로우 use. The original has no picture for NPC_hold.
const COMMON_STATUS: Dictionary = {"stun":21, "silence":2031, "slow":1002}
## IDs of the original rows (tools/skills/build_status_pictures523.py), so that
## the first stun of a fight reads no table: "skills" holds the debuffs a
## skill's own spell tree puts on a target.
const DATA := "res://data/skills/status_pictures523.json"
## An aura is drawn for a walking body (action 0) and a standing one (3).
const WALK_ACTION: int = 0
const STAND_ACTION: int = 3

var owner_ref: WeakRef
var _clock: float = STEP
var _player_key: String = ""
var _player_wanted: Dictionary = {} # sprite -> StatusEffectAttr row
var _player_shown: Dictionary = {} # sprite -> picture
var _targets: Array[Dictionary] = []
var _actions: Dictionary = {} # sprite -> 1, or 2 with an action for each body pose
var _starts: int = 0
var _absent: Dictionary = {} # sprite -> why the installed pack cannot draw it
static var _data: Dictionary = {}

func _init(service: Object = null) -> void:
	owner_ref = weakref(service) if service != null else null

func _world() -> Node:
	var service: Variant = owner_ref.get_ref() if owner_ref != null else null
	return service.world if service != null and is_instance_valid(service.world) else null

static func _int(value: Variant) -> int:
	return int(value) if value is int or value is float else 0

## The original rows of the states, buffs and skills that have a picture.
static func data() -> Dictionary:
	if _data.is_empty(): _data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	return _data

static func skills() -> Dictionary: return data().get("skills", {})

## The sprite rows of one StatusEffectID, in table order. `Parts`: the sprites of
## a SpriteGroup in playing order; `Value` is the first.
static func status_rows(status_id: int) -> Array:
	return data().statuses.get(str(status_id), []).map(func(row: Array) -> Dictionary: return {"ID":int(row[0]), "StatusEffectID":status_id, "StatusEffectAttrType":int(row[1]), "Value":int(row[2]), "Parts":row.slice(2)})

## The StatusEffectIDs with a picture that a buff's own BuffBonus rows name.
static func buff_statuses(buff_id: int) -> Array:
	return data().buffs.get(str(buff_id), []).map(func(id: float) -> int: return int(id))

## The rows of what `skill_id`'s own buff lays on the caster. A learned upgrade
## (버서커(라이징)) shows its own.
func aura_rows(skill_id: String) -> Array:
	var entry: Dictionary = _upgraded(data().auras, skill_id)
	var result: Array = []
	for buff: Variant in entry.get("buffs", []):
		for status_id: int in buff_statuses(int(buff)):
			for row: Dictionary in status_rows(status_id):
				if not result.has(row): result.append(row)
	return result

## The entry of `skill_id`, or of the learned upgrade that replaces it.
func _upgraded(entries: Dictionary, skill_id: String) -> Dictionary:
	var entry: Dictionary = entries.get(skill_id, {})
	var service: Variant = owner_ref.get_ref() if owner_ref != null else null
	if entry.is_empty() or service == null or service.catalog == null: return entry
	var last: float = -1.0
	while last != float(entry.spell_id): # 세인트 카운터 -> (디바인) -> (슈프림)
		last = float(entry.spell_id)
		for id: String in entries:
			if entries[id].get("requires") == entry.spell_id and int(service.catalog.learned.get(id, 0)) > 0: entry = entries[id]
	return entry

## What `skill_id` shows on a target it put `kind` on ("" for a debuff without
## a control). A learned upgrade (쇼크 스턴(베테랑)) shows its own.
func debuff_rows(skill_id: String, kind: String) -> Array:
	var entry: Dictionary = _upgraded(skills(), skill_id)
	if entry.is_empty(): return []
	var chosen: Dictionary = {}
	for buff: Dictionary in entry.buffs:
		if buff.kind == kind:
			chosen = buff
			break
		# The game's own control may be a near one (데스 브레이커).
		if chosen.is_empty() and not kind.is_empty() and buff.kind in ["stun", "hold", "fear", "silence"]: chosen = buff
	var result: Array = []
	if not chosen.is_empty():
		for status_id: int in buff_statuses(int(chosen.id)): result.append_array(status_rows(status_id))
	return result

## The rows of a status key. A follow-up chain (skill_service._child_key) names
## the BuffClass it put on, so a replacing or sub-spell shows its own picture.
func _key_rows(key: String, kind: String) -> Array:
	var id: String = key.trim_prefix("approx523:")
	var buff: String = id.get_slice(":", 0)
	if not key.begins_with("approx523:") or not buff.is_valid_int(): return debuff_rows(id, kind)
	var result: Array = []
	for status_id: int in buff_statuses(int(buff)): result.append_array(status_rows(status_id))
	return result if not result.is_empty() else debuff_rows(id.substr(buff.length() + 1), kind)

## A control was just put on `target` by `skill` (status_service.apply).
func on_target(skill: Dictionary, target: Node2D, kind: String) -> void:
	if _world() == null or not is_instance_valid(target) or target.get(kind + "_remaining") == null: return
	var rows: Array = _key_rows(str(skill.get("id", "")), kind)
	if rows.is_empty() and COMMON_STATUS.has(kind): rows = status_rows(int(COMMON_STATUS[kind]))
	for row: Dictionary in rows: _add(target, row, kind, "")
	_clock = STEP

## It stays while the control's timer runs, or the debuff's own key.
func _add(target: Node2D, row: Dictionary, kind: String, source: String) -> void:
	for entry: Dictionary in _targets:
		if entry.sprite != _int(row.Value) or entry.target.get_ref() != target or entry.life != target.get("life_id"): continue
		if not kind.is_empty(): entry.kinds[kind] = true
		else: entry.sources[source] = true
		return
	_targets.append({"target":weakref(target), "life":target.get("life_id"), "sprite":_int(row.Value), "row":row, "kinds":{} if kind.is_empty() else {kind:true}, "sources":{} if source.is_empty() else {source:true}, "picture":{}})

static func _runs(entry: Dictionary, target: Node, debuffs: Dictionary) -> bool:
	for kind: String in entry.kinds:
		if float(target.get(kind + "_remaining")) > 0.0: return true
	if entry.sources.is_empty(): return false
	var running: Dictionary = debuffs.get(target.get_instance_id(), {}).get("sources", {})
	for source: String in entry.sources:
		if running.has(source): return true
	return false

## Debuffs without a control (아머 브레이크, 프라임 소드, 하트 시커 marks): the
## status service's keys end with the skill's id.
var _source_rows: Dictionary = {}
func _marks(debuffs: Dictionary) -> void:
	for entry: Dictionary in debuffs.values():
		for source: String in entry.sources:
			if not _source_rows.has(source):
				var rows: Array = []
				if source.begins_with("approx523:"): rows = _key_rows(source, "")
				else:
					for id: String in skills():
						if source.ends_with(":" + id) and not source.begins_with("status:"): rows = debuff_rows(id, "")
				_source_rows[source] = rows
			if _source_rows[source].is_empty(): continue
			var target: Variant = entry.target.get_ref()
			if not is_instance_valid(target) or target.get("dead") == true: continue
			for row: Dictionary in _source_rows[source]: _add(target, row, "", source)

func tick(delta: float) -> void:
	_clock += delta
	if _clock < STEP: return
	_clock = 0.0
	PREWARM.pump()
	_starts = STARTS_PER_FRAME
	var world: Node = _world()
	if world == null or not is_instance_valid(world.player): return
	_tick_player(world)
	var debuffs: Dictionary = world.original_skills.status.debuffs
	if not debuffs.is_empty(): _marks(debuffs)
	var limit: int = TARGET_LIMIT_LOW if bool(world.presentation_settings.get("limit_effect_count", false)) else TARGET_LIMIT
	for index: int in range(_targets.size() - 1, -1, -1):
		var entry: Dictionary = _targets[index]
		var target: Variant = entry.target.get_ref()
		if not is_instance_valid(target) or target.get("dead") == true or target.get("life_id") != entry.life or not _runs(entry, target, debuffs):
			_end(entry.picture)
			_targets.remove_at(index)
		elif limit > 0 and _on_screen(target) and not _outranked(entry, target):
			_show(world, target, entry.row, entry.picture)
			limit -= 1
		else: _rest(entry.picture)
	if _starts <= 0: _clock = STEP

static func _on_screen(body: Node2D) -> bool:
	return body.is_visible_in_tree() and body.get_viewport().get_visible_rect().grow(SCREEN_MARGIN).has_point(body.get_global_transform_with_canvas().origin)

## StatusEffectGroupLink: of the states of one group the highest priority shows.
static func outranks(first: int, second: int) -> bool:
	for link: Array in data().groups:
		if int(link[0]) != first: continue
		for other: Array in data().groups:
			if int(other[0]) == second and int(other[1]) == int(link[1]) and int(link[2]) > int(other[2]): return true
	return false

func _outranked(entry: Dictionary, target: Node2D) -> bool:
	if not data().groups.any(func(link: Array) -> bool: return int(link[0]) == int(entry.row.StatusEffectID)): return false
	for other: Dictionary in _targets:
		if not is_same(other, entry) and other.target.get_ref() == target and outranks(int(other.row.StatusEffectID), int(entry.row.StatusEffectID)): return true
	return false

## Kept but not drawn: off the screen, over the limit or outranked.
func _rest(picture: Dictionary) -> void:
	for action: int in [-1, WALK_ACTION, STAND_ACTION]:
		if picture.has(action) and is_instance_valid(picture[action]):
			picture[action].hide()
			picture[action].set_process(false)

func _tick_player(world: Node) -> void:
	var key: String = _player_states(world)
	if key != _player_key:
		_player_key = key
		_announce(world)
		_player_wanted = _wanted(world)
		for sprite: int in _player_shown.keys():
			if _player_wanted.has(sprite): continue
			_end(_player_shown[sprite])
			_player_shown.erase(sprite)
	for sprite: int in _player_wanted:
		if not _player_shown.has(sprite): _player_shown[sprite] = {}
		_show(world, world.player, _player_wanted[sprite], _player_shown[sprite])

## A skill buff that names a picture for its start or its end (카므플라주's
## smoke 6082). Not for the buffs a map entry or a loaded save already finds.
var _announced: Variant = null # the skill IDs running at the last look, null after clear()
func _announce(world: Node) -> void:
	var running: Dictionary = {}
	if world.hp > 0:
		for buff: Variant in world.active_skill_buffs.values(): running[str(buff.get("skill_id", ""))] = true
	if _announced != null and world.hp > 0:
		for id: String in running:
			if not _announced.has(id): world.original_skills.show_bonus_picture({"id":id}, "OnBuffCreatedEffectSpriteID", world.player.global_position)
		for id: String in _announced:
			if not running.has(id): world.original_skills.show_bonus_picture({"id":id}, "OnBuffRemovedEffectSpriteID", world.player.global_position)
	_announced = running

## What the player's running states are, as one comparable text.
func _player_states(world: Node) -> String:
	if world.hp <= 0: return ""
	var parts: PackedStringArray = []
	for buff: Variant in world.active_skill_buffs.values(): parts.append(str(buff.get("skill_id", "")))
	parts.append("|")
	for buff: Variant in world.active_item_buffs.values():
		if buff is Dictionary and buff.get("source_buff_class") is Dictionary: parts.append(str(_int(buff.source_buff_class.get("ID"))))
	parts.append("|")
	for id: Variant in world.patch523_npc_spells.player_buffs: parts.append(str(id))
	for kind: String in COMMON_STATUS:
		if float(world.player.get(kind + "_remaining") if world.player.get(kind + "_remaining") != null else 0.0) > 0.0: parts.append(kind)
	return ",".join(parts)

func _wanted(world: Node) -> Dictionary:
	var rows: Array = []
	if world.hp <= 0: return {}
	for buff: Variant in world.active_skill_buffs.values(): rows.append_array(aura_rows(str(buff.get("skill_id", "")).trim_prefix("approx523:")))
	var ids: Array = world.patch523_npc_spells.player_buffs.keys()
	for buff: Variant in world.active_item_buffs.values():
		if buff is Dictionary and buff.get("source_buff_class") is Dictionary: ids.append(_int(buff.source_buff_class.get("ID")))
	var own: bool = false
	for id: Variant in ids:
		for status_id: int in buff_statuses(int(id)):
			for row: Dictionary in status_rows(status_id):
				rows.append(row)
				own = own or _int(row.StatusEffectAttrType) == OWN_PICTURE
	# A spell's own state picture replaces the common one of the same control.
	if not own:
		for kind: String in COMMON_STATUS:
			if float(world.player.get(kind + "_remaining") if world.player.get(kind + "_remaining") != null else 0.0) > 0.0: rows.append_array(status_rows(int(COMMON_STATUS[kind])))
	var result: Dictionary = {}
	for row: Dictionary in rows:
		if not rows.any(func(other: Dictionary) -> bool: return outranks(int(other.StatusEffectID), int(row.StatusEffectID))): result[_int(row.Value)] = row
	return result

## Keeps `picture` {standing, walking} running on `body` in the action the body
## is in. Its first pages are read on a worker; until then nothing is drawn.
func _show(world: Node, body: Node2D, row: Dictionary, picture: Dictionary) -> void:
	var sprite: int = _int(row.Value)
	if _absent.has(sprite): return
	if not _actions.has(sprite):
		var alone: Dictionary = EFFECT.select_table_effect(ATTR, row, "Value", world.player.original_source_preview._reference_request_context)
		if alone.get("ok", false): _actions[sprite] = 1
		elif str(alone.get("reason", "")) == "current523_effect_original_action_selection_not_unique": _actions[sprite] = 2
		else:
			_absent[sprite] = str(alone.get("reason", ""))
			return
	var walking: bool = body.get("velocity") is Vector2 and not (body.velocity as Vector2).is_zero_approx()
	var action: int = -1 if int(_actions[sprite]) == 1 else (WALK_ACTION if walking else STAND_ACTION)
	if not picture.has(action) or not is_instance_valid(picture[action]):
		if _starts <= 0: return
		_starts -= 1
		var view: Node2D = _make(world, row, action)
		if view == null:
			_absent[sprite] = str(world.player.original_source_preview.source_effect_status.get("reason", ""))
			return
		picture[action] = view
	var shown: Node2D = picture[action]
	if not shown.is_inside_tree():
		if not shown.prepare_looping_pages(): return
		body.add_child(shown)
		shown.position = Vector2.ZERO
	for other: int in [-1, WALK_ACTION, STAND_ACTION]:
		if not picture.has(other) or not is_instance_valid(picture[other]): continue
		picture[other].visible = other == action
		picture[other].set_process(other == action and body.is_visible_in_tree())

func _make(world: Node, row: Dictionary, action: int) -> Node2D:
	var preview: Node2D = world.player.original_source_preview
	var parts: Array = row.get("Parts", [])
	if parts.size() < 2: return preview.make_looping_table_effect(ATTR, row, "Value", action)
	var of_part := func(sprite: int) -> Node2D:
		var part: Dictionary = row.duplicate()
		part["Value"] = sprite
		return preview.make_looping_table_effect(ATTR, part, "Value", action)
	var group: Node2D = GROUP_VIEW.new()
	if group.configure(parts, of_part): return group
	group.free()
	return null

func _end(picture: Dictionary) -> void:
	for action: int in [-1, WALK_ACTION, STAND_ACTION]:
		if picture.has(action) and is_instance_valid(picture[action]):
			if picture[action].is_inside_tree(): picture[action].queue_free()
			else: picture[action].free()
	picture.clear()

## The original grave (SpecialSprite Character_Dead_Effect) where the character
## fell. Skill time stands still until the character is up again; the first
## tick after that finds other states and takes it away.
func lie_dead() -> void:
	var world: Node = _world()
	if world == null: return
	clear()
	var row: Dictionary = EVENTS.special_row("Character_Dead_Effect")
	if row.is_empty(): return
	var view: Node2D = world.player.original_source_preview.make_looping_table_effect("SpecialSprite", row, "SpriteID")
	if view == null: return
	world.player.add_child(view)
	view.advance_reference_source(0.0, "idle", view._overlay_facing)
	_player_shown[_int(row.SpriteID)] = {-1:view}
	_player_key = "dead"

## A map change or another character.
func clear() -> void:
	for entry: Dictionary in _targets: _end(entry.picture)
	_targets.clear()
	for sprite: int in _player_shown: _end(_player_shown[sprite])
	_player_shown.clear()
	_player_wanted.clear()
	_player_key = ""
	_announced = null
	_absent.clear()
	_actions.clear()
	_source_rows.clear()
