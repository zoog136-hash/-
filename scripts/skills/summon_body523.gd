extends "res://scripts/orim523/orim523_actor_view.gd"
## The original body of a creature a skill summons (summon_actor.gd): Companion ->
## NpcClass.Sprite, the core actions every field NPC is drawn with, and beside
## them the actions only a summon uses: the pose its NpcAttack.MotionType names
## (9 SpellDir: action 18, 31 AltAttack: action 30) and Appear (95). The rows
## declare no Disappear action for these sprites, so one that leaves is gone.
## The extra actions are a request of their own (npc_<sprite>_cast.twca): the
## core request stays the one the field's NPCs make. Without them the body
## strikes with its attack action and just stands there when it comes.
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const BANK = PREVIEW.REFERENCE_BANK
## NpcAttack.MotionType -> extra role.
const STRIKE_ROLES: Dictionary = {9:"cast", 31:"alt"}
const EXTRA_ACTIONS: Dictionary = {"appear":95, "cast":18, "alt":30}
## 엘리멘탈 가디언 (group 12) throws its magic; the creatures of 서먼 가디언
## (group 1) strike in one way here.
const GROUP_ROLES: Dictionary = {12:["appear", "cast", "alt"], 1:["appear"]}

var group: int = 0
var _extra: PREVIEW = null
var _extra_done: bool = false
var _extra_waits: Array = []
var _extra_role: String = ""
var _extra_first: PackedInt32Array = [] # pages of its first action's first picture
var _extra_facing: int = -1
var _extra_clock: float = 0.0
## An enemy is before it: only then are its strikes' pictures read ahead. They
## were read at every turn of a walk, drawn by nobody, and pushed the field's
## monsters out of the shared reserve (phone 523.2622: 511 of 545 never drawn).
var fighting: bool = false

## The Companion row a summoning spell calls at this level: the highest of its
## group and class. The client lets a wizard choose among the lower ones
## (group 12 alone is MaxLevelSelected); TWILIGHT 근사: always the highest.
static func companion(spell: int, class_id: int, level: int) -> Dictionary:
	if ROWS.not_installed(): return {}
	var wanted: int = 0
	for link: Dictionary in ROWS.related("SpellBonus", "SpellClassID", spell):
		var bonus: Dictionary = ROWS.row("Bonus", int(link.get("BonusID", -1)))
		if str(ROWS.row("BonusType", int(bonus.get("BonusTypeID", -1))).get("Name", "")) == "SummonCompanion": wanted = int(bonus.get("Value", 0))
	var found: Dictionary = {}
	for row: Dictionary in ROWS.rows("Companion") if wanted > 0 else []:
		if int(row.get("CompanionGroupID", 0)) != wanted or int(row.get("ClassID", 0)) != class_id: continue
		if found.is_empty() or (int(row.Level) <= level and (int(row.Level) > int(found.Level) or int(found.Level) > level)): found = row
	return found

static func name_of(npc_id: int) -> String:
	return str(ROWS.row("DescData_Korean", int(ROWS.row("NpcClass", npc_id).get("DescId", 0))).get("Description", "")).strip_edges()

## The request of the extra actions beside `core` (a selection()).
static func extra_selection(core: Dictionary, roles: Array) -> Dictionary:
	var out: Dictionary = core.duplicate()
	out["request_key"] = str(core.get("request_key", "")) + ":cast"
	out["role_actions"] = {}
	out["loop_policy"] = {}
	for role: String in roles:
		out.role_actions[role] = int(EXTRA_ACTIONS[role])
		out.loop_policy[role] = false
	for field: String in ["optional_role_actions", "optional_role_actor_ids", "run_status"]: out[field] = {}
	return out

## "" once the body can be drawn, BANK.ROLE_DEFERRED while workers still read
## it (ask again on a later frame), else why it cannot be drawn.
func prepare(npc_id: int, companion_group: int, waits: Array) -> String:
	group = companion_group
	cached_frames = true
	boss = true # its next pictures are read ahead on workers, whatever their size
	selection_status = selection(npc_id)
	if not selection_status.get("ok", false): return str(selection_status.get("reason", "unavailable"))
	var pose: Dictionary = prepare_first_cooked_pose(selection_status)
	if pose.get("status") == "pending": return BANK.ROLE_DEFERRED
	if _in_background(_configure_selection, waits): return ""
	return str(selection_status.get("reason", "unavailable"))

## The builds and reads of the original bank go to worker tasks and are spread
## over frames, as for the town's NPCs (source523_town_npc_bodies.gd).
## `waits`: the reads the caller lets finish before it asks again.
static func _in_background(work: Callable, waits: Array) -> bool:
	var kept: Array = [BANK.background_loading, BANK.role_build_budget, BANK.member_verify_budget]
	BANK.background_loading = BANK.LOADER.inputs_on()
	BANK.role_build_budget = 1
	BANK.member_verify_budget = 2
	BANK.background_wait.clear()
	var done: bool = work.call()
	waits.assign(BANK.background_wait)
	BANK.background_wait.clear()
	BANK.background_loading = kept[0]; BANK.role_build_budget = kept[1]; BANK.member_verify_budget = kept[2]
	return done

## False while the extra actions, or the first picture of the first one, are
## still being read.
func extras_settled(facing: int) -> bool:
	if _extra_done:
		if not is_instance_valid(_extra) or not _extra.cooked_actor(): return true
		if _extra_facing != facing:
			_extra_facing = facing
			_extra_first = _pages_ahead([GROUP_ROLES[group][0]], facing)
		else: STORE.pump_ahead_pages()
		return Array(_extra_first).all(func(page: int) -> bool: return STORE.cached_page_texture(_extra._cooked, page) != null)
	if BANK.LOADER.pending(_extra_waits): return false
	var roles: Array = GROUP_ROLES.get(group, [])
	if roles.is_empty() or not is_instance_valid(_preview): _extra_done = true; return true
	var selected: Dictionary = extra_selection(selection_status, roles)
	# A phone pack without them holds no original files either.
	if STORE.phone_required and not STORE.has_entry(STORE.selection_inputs(selected)): _extra_done = true; return true
	var made := PREVIEW.new()
	made.cached_frames = true
	if not _in_background(made._configure_selected_roles.bind(selected, str(roles[0])), _extra_waits):
		var problem: String = str(made.reference_bank_status.get("error", ""))
		made.free()
		if problem == BANK.ROLE_DEFERRED: return false
		_extra_done = true
		return true
	_extra_done = true
	made._reference_request_context = selected.get("source_bank_context", {}).duplicate(true)
	made._reference_card_context = selected.duplicate(true)
	made.source_selection_status = selected
	made._load_reference_overlay_bindings(selected)
	made.hide()
	add_child(made)
	_extra = made
	return false # its first picture is asked for in the next frame

## Asks workers for the first pictures of `roles` toward `facing`; the pages of
## the first of them.
func _pages_ahead(roles: Array, facing: int) -> PackedInt32Array:
	var wanted: PackedInt32Array = []
	var first: PackedInt32Array = []
	for role: String in roles:
		var pages: PackedInt32Array = STORE.next_pages(_extra._cooked, _extra._cooked_entry, role, stored_direction(facing), -1, 1)
		if first.is_empty(): first = pages
		wanted.append_array(pages)
	STORE.request_ahead(_extra._cooked, wanted)
	return first

## Plays an extra action once; false when this body does not have it.
func play(role: String, facing: int) -> bool:
	if not is_instance_valid(_extra) or not _extra._playback_tracks.has(role): return false
	_extra_clock = 0.0
	if not _extra.restart_reference_source(role, _sequence) or not _extra.advance_reference_source(0.0, role, stored_direction(facing)): return false
	_extra_role = role
	_preview.hide()
	_extra.show()
	return true

func playing() -> String:
	return _extra_role

func _stop_extra() -> void:
	_extra_role = ""
	_extra_facing = -1
	_extra.hide()
	_preview.show()

func advance(delta: float, state: String, facing: int, sequence: int, attacking: bool, dead: bool) -> void:
	if not _extra_role.is_empty():
		_extra_clock += maxf(delta, 0.0)
		if state != "walk" and _extra_clock < _extra.role_direction_seconds(_extra_role, stored_direction(facing)) \
				and _extra.advance_reference_source(maxf(delta, 0.0), _extra_role, stored_direction(facing)):
			_extra.look_ahead_cooked(stored_direction(facing), true)
			return
		_stop_extra()
	elif fighting and is_instance_valid(_extra) and _extra_facing != facing and _extra.cooked_actor():
		_extra_facing = facing
		_pages_ahead(GROUP_ROLES[group].filter(func(role: String) -> bool: return role != "appear"), facing)
	super.advance(delta, state, facing, sequence, attacking, dead)

func displayed_body_bounds() -> Rect2:
	return _extra.displayed_body_bounds() if not _extra_role.is_empty() else super.displayed_body_bounds()
