extends RefCounted
## Original 523 town NPCs on a current523 source field and their original talk.
## Placement: EarthObjectSpawn -> its one-cell Territories row on the field's
## Land; identity: EarthObjectClass + DescData_Korean name ("title^name");
## functions: EarthObjectDialogActions -> DialogActionType.
## Talk text: DialogData_Korean rows named by data/npc/source523_npc_dialog_links.json
## (row identities only; the client tables have no NPC->dialog column, see
## tools/npc/build_source523_npc_dialog_links.py). Text is read from the
## installed original archive; nothing is invented when a link is missing.
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const SPAWNS = preload("res://scripts/maps/current523_source_spawns.gd")
const LINKS_PATH: String = "res://data/npc/source523_npc_dialog_links.json"
const INPUTS = preload("res://scripts/npc/source523_town_npc_inputs.gd")
const ID_PREFIX: String = INPUTS.ID_PREFIX
const PLACEMENT: String = INPUTS.PLACEMENT
const ACTIONS: Dictionary = INPUTS.ACTIONS
const EXCLUDED_NAME_TAGS: Array[String] = INPUTS.EXCLUDED_NAME_TAGS
const APPROX_NAME_TAGS: Array[String] = INPUTS.APPROX_NAME_TAGS
const APPROX_CATEGORIES: Array[String] = INPUTS.APPROX_CATEGORIES
## A tapped NPC opens one function directly, without the talk window (user
## request 2026-11-19 "NPC는 누르면 대화 안나오고 바로 상점 메뉴로"); with
## several, the shop first.
const PRIMARY_ORDER: Array[String] = ["shop", "warehouse", "teleport", "craft", "buyback", "restore", "quest"]
const INTERACT_DISTANCE: float = 190.0
static var _links: Dictionary = {}
static var _links_loaded: bool = false

static func is_town_npc_id(id: String) -> bool:
	return id.begins_with(ID_PREFIX)

static func _first(table: String, id: int) -> Dictionary:
	return INPUTS._first(table, id)

static func _tagged(text: String, tags: Array[String] = EXCLUDED_NAME_TAGS) -> bool:
	return INPUTS._tagged(text, tags)

static func local_server_set(set_id: int) -> bool:
	return INPUTS.local_server_set(set_id)

static func display_name(full: String) -> Dictionary:
	return INPUTS.display_name(full)

static func actions_for_class(class_id: int) -> Array[String]:
	return INPUTS.actions_for_class(class_id)

## Rebuilds field.data.npc_spawn from the original town NPC rows of its Land.
static func apply(field: Object) -> Dictionary:
	var summary: Dictionary = {"ok": false, "placed": 0, "skipped": {}, "placement_policy": PLACEMENT}
	if field == null or not field.get("data") is Dictionary: summary.reason = "no_field"; return summary
	field.data.npc_spawn = []
	var identity: Dictionary = SPAWNS.land_identity(field)
	if identity.is_empty():
		summary.reason = "definition_unavailable"
		field.set_meta("current523_town_npc_summary", summary)
		return summary
	var land_id: int = int(identity.land_id)
	var candidates: Variant = INPUTS.region(land_id)
	if candidates == null:
		if DEF.row_count("EarthObjectSpawn") <= 0:
			summary.reason = "definition_unavailable"
			field.set_meta("current523_town_npc_summary", summary)
			return summary
		candidates = INPUTS.project_regions(land_id).get(land_id, [])
	var bounds: Rect2i = field.get("source_bounds") if field.get("source_bounds") is Rect2i else Rect2i()
	var cells: Dictionary = {}
	var placed: Array = []
	for candidate: Dictionary in candidates:
		var reason: String = str(candidate.get("skip", ""))
		if not reason.is_empty():
			summary.skipped[reason] = int(summary.skipped.get(reason, 0)) + 1
			continue
		var cell := Vector2i(candidate.source_position[0], candidate.source_position[1])
		if bounds.has_area() and not bounds.has_point(cell): reason = "outside_field"
		elif cells.has(cell): reason = "same_cell"
		if not reason.is_empty():
			summary.skipped[reason] = int(summary.skipped.get(reason, 0)) + 1
			continue
		var point: Vector2 = field.coordinates.to_world(Vector2(cell))
		if not point.is_finite(): summary.skipped["invalid_point"] = int(summary.skipped.get("invalid_point", 0)) + 1; continue
		cells[cell] = true
		var record: Dictionary = candidate.duplicate(true)
		record.position = [point.x, point.y]
		placed.append(record)
		if not record.twilight_approximation.is_empty(): summary.approximated = int(summary.get("approximated", 0)) + 1
	field.data.npc_spawn = placed
	summary.placed = placed.size()
	summary.ok = true
	field.set_meta("current523_town_npc_summary", summary)
	return summary

static func _load_links() -> Dictionary:
	if _links_loaded: return _links
	_links_loaded = true
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LINKS_PATH)) if FileAccess.file_exists(LINKS_PATH) else null
	if not parsed is Dictionary or parsed.get("schema") != "twilight.source523.npc-dialog-links.v1" or parsed.get("source_zip_sha256") != DEF.SOURCE_SHA: return _links
	for link: Variant in parsed.get("links", []):
		if link is Dictionary and link.get("pages") is Array: _links[int(link.get("earth_object_class_id", -1))] = link
	return _links

## Original talk pages of one EarthObjectClass: [{id, name, text}] (empty when unlinked).
static func pages_for_class(class_id: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var link: Dictionary = _load_links().get(class_id, {})
	for page: Variant in link.get("pages", []):
		if not page is Dictionary: continue
		var row: Dictionary = INPUTS._first("DialogData_Korean", int(page.get("id", -1)))
		# The archive row must still carry the linked name: otherwise nothing is shown.
		if row.is_empty() or str(row.get("Name", "")) != str(page.get("name", "")):
			result.clear()
			return result
		result.append({"id": int(row.ID), "name": str(row.Name), "text": clean_text(str(row.get("Description", "")))})
	return result

## Original text markup (CRLF, <br></br>, <font ...>) as plain wrapped text.
static func clean_text(text: String) -> String:
	var value: String = text.replace("\r\n", "\n").replace("\r", "\n").replace("<br></br>", "\n").replace("<br/>", "\n").replace("<br>", "\n")
	var tags := RegEx.create_from_string("<[^>]*>")
	value = tags.sub(value, "", true)
	return value.strip_edges()

static func record(world: Node, npc_id: String) -> Dictionary:
	if not is_instance_valid(world) or world.get("field_map") == null: return {}
	for npc: Dictionary in world.field_map.data.get("npc_spawn", []):
		if str(npc.get("id", "")) == npc_id and npc.has("source523_earth_object_class_id"): return npc
	return {}

static func nearby(world: Node, npc: Dictionary) -> bool:
	if npc.is_empty() or not is_instance_valid(world.get("player")): return false
	var p: Array = npc.get("position", [])
	return p.size() == 2 and world.player.global_position.distance_to(Vector2(float(p[0]), float(p[1]))) <= INTERACT_DISTANCE

## One talk page: {ok, npc_id, npc_name, node_id, text, choices}. Page i links
## to page i+1; the last page carries the NPC's original function (if any).
static func resolve(world: Node, npc_id: String, node_id: String) -> Dictionary:
	var npc: Dictionary = record(world, npc_id)
	if npc.is_empty(): return {"ok": false, "reason": "원본 NPC가 아닙니다"}
	if not nearby(world, npc): return {"ok": false, "reason": "NPC와의 거리가 멉니다"}
	var pages: Array[Dictionary] = pages_for_class(int(npc.source523_earth_object_class_id))
	var index: int = 0
	if not node_id.is_empty():
		index = int(node_id.trim_prefix("p")) - 1 if node_id.begins_with("p") and node_id.trim_prefix("p").is_valid_int() else -1
		if index < 0 or index >= maxi(1, pages.size()): return {"ok": false, "reason": "등록되지 않은 대화 단계입니다"}
	var choices: Array = []
	var actions: Array = npc.get("source523_actions", [])
	if index + 1 < pages.size(): choices.append({"label": "", "next": "p%d" % (index + 2), "action": ""})
	elif not actions.is_empty(): choices.append({"label": "", "next": "", "action": str(actions[0])})
	var text: String = str(pages[index].text) if index < pages.size() else ""
	var player_name: Variant = world.get("character_name")
	if player_name is String and not str(player_name).is_empty(): text = text.replace("%user%", str(player_name))
	return {"ok": true, "npc_id": npc_id, "npc_name": str(npc.get("name", "")), "node_id": "p%d" % (index + 1),
		"text": text, "choices": choices, "source_dialog_rows": pages.map(func(page: Dictionary) -> int: return int(page.id)),
		"source_earth_object_class_id": int(npc.source523_earth_object_class_id), "text_basis": "DialogData_Korean" if not pages.is_empty() else "none"}

## The function a tap opens ("" when the NPC only talks), from the NPC's own
## original DialogActionType rows; the player must stand next to it. Reads no
## DialogData (talk text).
static func primary_action(world: Node, npc_id: String) -> String:
	var npc: Dictionary = record(world, npc_id)
	if npc.is_empty() or not nearby(world, npc): return ""
	var actions: Array = npc.get("source523_actions", [])
	for action: String in PRIMARY_ORDER:
		if actions.has(action): return action
	return ""

static func allowed_action(world: Node, npc_id: String, node_id: String, action: String) -> bool:
	var resolved: Dictionary = resolve(world, npc_id, node_id)
	for choice: Dictionary in resolved.get("choices", []):
		if str(choice.get("action", "")) == action: return true
	return false
