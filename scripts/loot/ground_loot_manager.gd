extends RefCounted
class_name TwilightGroundLootManager
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")

const CURRENCY = preload("res://scripts/loot/currency_drops.gd")
const LOOT = preload("res://scripts/loot/ground_loot.gd")
const GRADES = preload("res://scripts/catalog_grade_policy.gd")
const GROUND_SOURCE = preload("res://scripts/resources/current523_source_ground_selection.gd")
const SOURCE_ITEMS = preload("res://scripts/loot/patch523_monster_drops.gd")
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")
const ITEM_IMAGES = preload("res://scripts/ui/item_visual_resolver.gd")
const TRANSFER = preload("res://scripts/loot/inventory_ground_transfer.gd")
const RETIRED_ITEMS = preload("res://scripts/loot/retired_runtime_items523.gd")
## How long a floor item lies before it disappears (seconds). The original
## ConstantData row 53822 LandDropItemCheckNeglectTime = 1800 (a land drop
## left alone that long is removed); lifetime() reads it from the installed
## original table and this constant is that same value for a game without the
## pack. Before 2026-12-10 floor items vanished after 600 s, the value of the
## neighbouring row 53812 LandDropItemCheckPeriod = 600, which is the server's
## sweep interval (how often neglected land drops are looked for), not the
## lifetime. TWILIGHT checks every 0.5 s (tick), so an item goes at its
## neglect time rather than at the next 600 s sweep after it.
const LIFETIME: float = 1800.0
const NEGLECT_CONSTANT_ID: int = 53822
const NEGLECT_CONSTANT_NAME: String = "LandDropItemCheckNeglectTime"
static var _lifetime_memo: float = 0.0
static var _lifetime_identity: Dictionary = {}
const MIN_VISIBLE_MS: int = 850
const OCCUPANCY_CELL: float = 64.0
const DUNGEON_BOSS = preload("res://scripts/monsters/dungeon_boss_rules523.gd")
const SEPARATION: float = 36.0
## Bag items put on the floor before this time (2026-12-01 00:00 KST) may have
## lain invisible (legacy-name items had no floor picture until the
## inventory-icon fallback). If such a floor record outlived its lifetime
## while the game was closed, loading returns it to the bag once instead of
## dropping it (user 2026-11-20: "바닥에 안떨어지고 삭제되고").
const INVISIBLE_DROP_RECOVERY_BEFORE: float = 1796050800.0
## Records returned to the bag by the last restore() (for the log/tests).
var recovered_to_bag: Array = []
var world: Node
var records: Dictionary = {}
var views: Dictionary = {}
var current_map: String = ""
var current_batch: String = ""
var expiry_timer: float = 0.0
var revision: int = 0
var _pruning: bool=false
var _restoring: bool=false
# Only the active map participates in placement. Spatial buckets keep a burst
# of boss drops independent of the number of items left in distant maps.
var occupancy: Dictionary = {}
var occupancy_probes: int = 0
# Transient visual bindings supplied by the source consumer owner. Never added
# to ground ownership records, item receipts or saved drop quantities.
var source_ground_bindings: Dictionary = {}

## Only the hunting reward uses this floor route (2026-12-12). Identity
## comes from the existing intangible wallet, never an ItemClass name.
static func hunt_diamond(record: Dictionary) -> bool:
	var item: Variant = record.get("item_record")
	var amount: Variant = record.get("quantity")
	return record.get("item_name") == CURRENCY.DIAMOND and item is Dictionary and item.get("name") == CURRENCY.DIAMOND \
		and item.get("source") == "original_wallet" and item.get("source_currency_id") == CURRENCY.WALLET_CURRENCY_IDS[CURRENCY.DIAMOND] \
		and item.get("source_intangible_id") == CURRENCY.WALLET_INTANGIBLE_IDS[CURRENCY.DIAMOND] and item.get("hunt_reward") == true \
		and not record.has("physical_item") and not record.get("player_dropped",false) and not str(record.get("hunt_batch","")).is_empty() \
		and (amount is int or amount is float) and amount >= 1 and amount <= 10*DUNGEON_BOSS.max_quantity() and amount == int(amount)

static func _native_stack_record(record: Dictionary) -> bool:
	var physical: Variant=record.get("physical_item",{})
	return physical is Dictionary and physical.get("data") is Dictionary and physical.data.has("source_native_stack_receipt")

## Seconds a new floor item stays: the original LandDropItemCheckNeglectTime
## when the original tables are installed, else LIFETIME (the same value).
static func lifetime() -> float:
	var source: Script = preload("res://scripts/resources/current523_definition_rows.gd")
	if source.not_installed(): return LIFETIME
	var identity: Dictionary = source.identity()
	if _lifetime_memo > 0.0 and identity == _lifetime_identity: return _lifetime_memo
	var row: Dictionary = source.row("ConstantData", NEGLECT_CONSTANT_ID)
	var value: String = str(row.get("Value", ""))
	_lifetime_memo = float(int(value)) if row.get("Name") == NEGLECT_CONSTANT_NAME and value.is_valid_int() and int(value) > 0 else LIFETIME
	_lifetime_identity = identity.duplicate(true)
	return _lifetime_memo

func configure(owner_world: Node) -> void:
	world = owner_world

func new_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()

func begin_hunt_batch() -> String:
	current_batch = new_id()
	return current_batch

func item_record(item_name: String) -> Dictionary:
	# Drop grades come from the very same catalog that performed the roll.
	var catalog: Dictionary = world.get("loot_catalog")
	return (catalog.get("by_name", {}) as Dictionary).get(item_name, {})

func _icon(item_name: String) -> Texture2D:
	var images: Dictionary = (world.get("catalog_image_index") as Dictionary).get("아이템", {})
	return preload("res://scripts/ui/item_visual_resolver.gd").texture(item_record(item_name),item_name,images,true)

func _index_record(record: Dictionary) -> void:
	if str(record["map_id"]) != current_map: return
	var key := Vector2i((_position(record) / OCCUPANCY_CELL).floor())
	if not occupancy.has(key): occupancy[key] = {}
	occupancy[key][str(record["id"])] = true

func _unindex_record(record: Dictionary) -> void:
	if str(record["map_id"]) != current_map: return
	var key := Vector2i((_position(record) / OCCUPANCY_CELL).floor())
	if not occupancy.has(key): return
	_occupied_prefix = 0
	occupancy[key].erase(str(record["id"]))
	if occupancy[key].is_empty(): occupancy.erase(key)

func _occupied(point: Vector2) -> bool:
	var low := Vector2i(((point - Vector2.ONE * SEPARATION) / OCCUPANCY_CELL).floor())
	var high := Vector2i(((point + Vector2.ONE * SEPARATION) / OCCUPANCY_CELL).floor())
	for y: int in range(low.y, high.y + 1):
		for x: int in range(low.x, high.x + 1):
			for id: String in occupancy.get(Vector2i(x, y), {}):
				occupancy_probes += 1
				if records.has(id) and _position(records[id]).distance_squared_to(point) < SEPARATION * SEPARATION:
					return true
	return false

func _position(record: Dictionary) -> Vector2:
	return Vector2(float(record["position"][0]), float(record["position"][1]))

# For a burst at one origin, occupied candidates stay occupied until a
# removal, relocation or map reset. Never remember a terrain rejection,
# a successful probe or a staged (not yet published) position.
var _spot_origin := Vector2.INF
var _occupied_prefix := 0
## A drop lies where its monster's body can see it, so nobody walks around a
## wall for it. Past this many places (12 rings, as far as the pickup looks for
## drops) the nearest one behind a wall is taken instead.
const SIGHT_PLACES: int = 193
## Places behind a wall, known for the other drops of the same frame.
var _behind_wall: Dictionary[int, bool] = {}
var _behind_frame: int = -1

func _find_spot(origin: Vector2) -> Vector2:
	if _spot_origin != origin or _behind_frame != Engine.get_process_frames():
		_behind_wall.clear()
		_behind_frame = Engine.get_process_frames()
	if _spot_origin != origin:
		_spot_origin = origin
		_occupied_prefix = 0
	var behind := Vector2.INF
	for index: int in range(_occupied_prefix, 257):
		if index >= SIGHT_PLACES and behind.is_finite(): return behind
		var ring: int = (index + 15) >> 4
		var side: int = (index - 1) & 15 if index else 0
		var point: Vector2 = origin + Vector2.from_angle(float(side) * TAU / 16.0) * float(ring * 38)
		if not bool(world.call("_is_walkable_world", point)): continue
		if not _occupied(point):
			if index == 0 or index >= SIGHT_PLACES: return point
			if not _behind_wall.has(index):
				if bool(world.call("_has_line_of_sight_world", origin, point)): return point
				_behind_wall[index] = true
			if not behind.is_finite(): behind = point
		elif index == _occupied_prefix: _occupied_prefix += 1
	var cell: Vector2i = world.call("_nearest_walkable_cell", world.call("_world_to_cell", origin))
	var fallback: Vector2 = world.call("_cell_to_world", cell)
	return fallback if bool(world.call("_is_walkable_world", fallback)) and not _occupied(fallback) else Vector2.INF

func spawn(item_name: String, origin: Vector2, quantity: int = 1, batch: String = "", metadata: Dictionary = {}) -> Button:
	var staged: Dictionary=stage_spawn(item_name,origin,quantity,batch,metadata)
	# No call/yield from a transaction can change geometry between the
	# immediately paired stage and commit. Never skip the revalidation on
	# externally staged records (inventory transfer can save before publish).
	return _commit_spawn(staged) if not staged.is_empty() else null

## One of many like the one just spawned (a boss with several times the drops):
## it is owned by the floor and saved from now on, its picture follows within the
## next frames, LATE_VIEWS a frame, and no second one after a slow one (the first
## picture of an item or a grade is read from the pack). A map entry shows all of them at once.
const LATE_VIEWS: int = 2
const LATE_VIEW_USEC: int = 5000
var _late: Array[String] = []
func spawn_later(item_name: String, origin: Vector2, batch: String, metadata: Dictionary, quantity: int = 1) -> void:
	var record: Dictionary = stage_spawn(item_name, origin, quantity, batch, metadata)
	if record.is_empty(): return
	records[record.id] = record
	_index_record(record)
	revision += 1
	_late.append(str(record.id))

func _show_late() -> void:
	var shown: int = 0
	var started: int = Time.get_ticks_usec()
	while shown < LATE_VIEWS and not _late.is_empty() and (shown == 0 or Time.get_ticks_usec() - started < LATE_VIEW_USEC):
		var id: String = _late.pop_front()
		if not records.has(id) or views.has(id) or str(records[id].map_id) != current_map: continue
		_create_view(records[id])
		revision += 1
		shown += 1

func stage_spawn(item_name: String, origin: Vector2, quantity: int = 1, batch: String = "", metadata: Dictionary = {}) -> Dictionary:
	var item: Dictionary = metadata["item_record"] if metadata.has("item_record") else item_record(item_name)
	if item.is_empty() or quantity < 1 or not origin.is_finite(): return {}
	var started: int = FRAME_HITCH.now()
	var point: Vector2 = _find_spot(origin)
	FRAME_HITCH.detail("drop.position", started)
	if not point.is_finite(): return {}
	started = FRAME_HITCH.now()
	var now: float = Time.get_unix_time_from_system()
	var record: Dictionary = {"id":new_id(), "item_name":item_name, "grade":str(item.get("grade", "일반")), "quantity":quantity,
		"map_id":current_map, "position":[point.x, point.y], "created_at":now, "expires_at":now + lifetime(), "state":"ground", "hunt_batch":batch}
	while records.has(str(record.id)):record.id=new_id()
	# Whitelist transferable payload; never allow callers to override ownership IDs.
	for key: String in ["physical_item","item_record","player_dropped"]:
		if metadata.has(key): record[key] = metadata[key]
	# Snapshot only explicitly identified awakening materials at spawn time.
	# Old name-only floor saves never acquire provenance during reload.
	if preload("res://scripts/cards/source_awakening_items.gd").recognized(item):record["item_record"]=item.duplicate(true)
	FRAME_HITCH.detail("drop.stage", started)
	return record

func publish_spawn(staged: Dictionary) -> Button:
	if staged.is_empty() or not staged.get("id") is String or records.has(staged.id) or staged.get("map_id")!=current_map or staged.get("state")!="ground":return null
	var point: Variant=staged.get("position")
	if not point is Array or point.size()!=2:return null
	var position:=Vector2(float(point[0]),float(point[1]))
	if not position.is_finite() or not bool(world.call("_is_walkable_world",position)) or _occupied(position):return null
	return _commit_spawn(staged)

func _commit_spawn(staged: Dictionary) -> Button:
	var started: int = FRAME_HITCH.now()
	var record: Dictionary=staged.duplicate(true)
	records[record.id]=record;_index_record(record);revision+=1
	started = FRAME_HITCH.detail_next("drop.commit", started)
	var view: Button = _create_view(record)
	FRAME_HITCH.detail("drop.view", started)
	return view

func _floor_button() -> TwilightGroundLoot:
	return LOOT.new()

func _create_view(record: Dictionary) -> Button:
	var view: TwilightGroundLoot = _floor_button()
	var item_name: String = str(record["item_name"])
	var item_data: Dictionary = floor_presentation_item(record)
	var visual_slot: String = "scroll" if bool(item_data.get("crafting_scroll",false)) else ("material" if bool(item_data.get("crafting_material",false)) else str(item_data.get("slot","")))
	var started: int = FRAME_HITCH.now()
	var diamond: bool = hunt_diamond(record)
	var ground_request: Dictionary = {} if diamond else _source_ground_request(item_data,str(record["id"]))
	FRAME_HITCH.detail("drop.visual_request", started)
	var icon: Texture2D = null
	var images: Dictionary = world.catalog_image_index.get("아이템",{})
	if not diamond and ground_request.is_empty():
		started = FRAME_HITCH.now()
		icon = ITEM_IMAGES.texture(item_data,item_name,images,true)
		FRAME_HITCH.detail("drop.view_icon", started)
	# The original inventory icon is the floor picture when no original floor
	# body can be drawn (legacy-name items had none and lay invisible).
	# Only its original 523 image route is drawn (ground_loot._refresh_fallback).
	var inventory_icon: Callable = func() -> Dictionary: return ITEM_IMAGES.describe_source523(item_data,item_name)
	var name_font: FontFile
	var hud: Variant = world.get("hud")
	if is_instance_valid(hud) and hud.has_method("original_item_name_font"):
		name_font = hud.original_item_name_font()
	if diamond:
		var controller: Variant = hud.get("original_main_ui_controller") if is_instance_valid(hud) else null
		var art: Texture2D = controller.wallet_diamond_texture() if is_instance_valid(controller) and controller.has_method("wallet_diamond_texture") else null
		inventory_icon = func() -> Dictionary: return {"route":"source523_images","texture":art}
	started = FRAME_HITCH.now()
	view.configure(record, icon, visual_slot, ground_request, inventory_icon, name_font)
	started = FRAME_HITCH.detail_next("drop.view_configure", started)
	(world.get("drops_root") as Node).add_child(view)
	FRAME_HITCH.detail("drop.view_attach", started)
	view.pressed.connect(world._on_ground_drop_clicked.bind(view))
	views[record["id"]] = view
	started = FRAME_HITCH.now()
	_spread_name(view)
	FRAME_HITCH.detail("drop.spread", started)
	return view

# Reuse the active map's placement cells. Small piles are cheaper to walk
# directly. During activate(), the cells can contain records whose buttons
# haven't been attached yet. Never return those as interaction candidates.
# The exact distance and eligibility checks still belong to each caller.
var _views_awaiting_activation := false
func nearby_view_ids(origin: Vector2, radius: float) -> Variant:
	if views.size() < 40 or _views_awaiting_activation or not origin.is_finite(): return views
	var extent := Vector2.ONE * radius
	var low := Vector2i(((origin - extent) / OCCUPANCY_CELL).floor())
	var high := Vector2i(((origin + extent) / OCCUPANCY_CELL).floor())
	if views.size() <= (high.x - low.x + 1) * (high.y - low.y + 1): return views
	var ids: Array[String] = []
	for y: int in range(low.y, high.y + 1):
		for x: int in range(low.x, high.x + 1):
			var bucket: Variant = occupancy.get(Vector2i(x, y))
			if bucket == null: continue
			for id: String in bucket:
				if views.has(id): ids.append(id)
	return ids

## Names of drops within NAME_SPREAD_RADIUS that would overlap this one's.
const NAME_SPREAD_RADIUS := 160.0
func _spread_name(view: Button) -> void:
	if not view.has_method("spread_name") or not view.is_visible_in_tree(): return
	var origin: Vector2 = view.get_meta("world_position", Vector2.INF)
	var others: Array = []
	# spread_name tests for any overlap at each height, independent of order.
	for id: String in nearby_view_ids(origin, NAME_SPREAD_RADIUS):
		var other: Variant = views[id]
		if other == view or not is_instance_valid(other) or not other.is_visible_in_tree(): continue
		if (other.get_meta("world_position", Vector2.INF) as Vector2).distance_to(origin) > NAME_SPREAD_RADIUS: continue
		var rect: Rect2 = other.name_rect()
		if rect.has_area(): others.append(rect)
	if not others.is_empty(): view.spread_name(others)

func floor_item_record(record: Dictionary) -> Dictionary:
	var item_name: String = str(record.get("item_name", ""))
	var own: Variant = record.get("item_record")
	if own is Dictionary and own.get("name") == item_name: return own
	var catalog: Dictionary = item_record(item_name)
	# Older floor saves may carry the exact item only inside the moved
	# instance. Use it for display without promoting it into a pickup proof.
	if record.has("physical_item") and TRANSFER.payload_valid(record):
		var physical: Variant = record.physical_item.data.get("record")
		if physical is Dictionary and physical.get("name") == item_name:
			if not catalog.is_empty() or not SOURCE_ITEMS.current_original_definition(physical).get("original_item",{}).is_empty():
				return physical
	return catalog

func floor_presentation_item(record: Dictionary) -> Dictionary:
	var item: Dictionary = floor_item_record(record)
	if item.get("source") != "twilight_dungeon_adaptation" or item.get("declared_bless") != 1:
		return item
	var declared: Variant = item.get("declared_source_item")
	if not SOURCE_ITEMS._source_integer(declared) or int(declared) <= 0 or RETIRED_ITEMS.item(int(declared)):
		return item
	var id: int = int(declared)
	var original: Dictionary = IDENTITY.row(id)
	var title: String = IDENTITY.original_name(id) if not original.is_empty() else ""
	# An Orim token owns its local inventory key. The explicit original
	# relationship supplies the floor picture and pickup icon only.
	if not title.is_empty() and item.get("name") == "TWILIGHT · " + title:
		return item.merged({"source_item_class_id":id})
	return item

## `shown` with the blessing the bag writes before a name (lineage_inventory_ui.gd
## _display_item_name): a blessed or cursed scroll on the floor and its plain one
## have the same original name. `physical`: the floor's own piece, or null.
static func blessing_name(record: Dictionary, key: String, shown: String, physical: Variant = null) -> String:
	var prefix: String = blessing_word(record, key, physical)
	return shown if shown.begins_with(prefix) else prefix + shown

static func blessing_word(record: Dictionary, key: String, physical: Variant = null) -> String:
	var states: Array = [str(record.get("bless_state", ""))]
	if physical is Dictionary and physical.get("data") is Dictionary: states.append(str(physical.data.get("bless_state", "")))
	if "cursed" in states or key.ends_with(" · 저주"): return "저주받은 "
	return "축복받은 " if "blessed" in states or key.ends_with(" · 축복") else ""

# Resolution of a legacy source row has already verified its ItemClass.
# Icon-only mappings deliberately retain the original display-name path.
func _legacy_title(item: Dictionary, item_name: String, identity: int) -> String:
	if identity > 0:
		var title := IDENTITY.original_name(identity)
		if not title.is_empty(): return title
	return IDENTITY.display_name(item,item_name)

func _source_ground_request(item: Dictionary, ground_id: String = "") -> Dictionary:
	var item_name: String = str(item.get("name",""))
	var physical: Variant = records.get(ground_id, {}).get("physical_item")
	if item.get("source_m_native_item") != true:
		# Entries of older suppliers (legacy name rows, held quest rewards)
		# still name one original ItemClass: its own SpriteID body is shown on
		# the floor like a native drop (presentation only, no ownership).
		var identity: int = IDENTITY.item_class_id(item,item_name)
		var row: Dictionary = IDENTITY.row(identity)
		var approximation: bool = false
		if row.is_empty() and identity <= 0:
			# Names without an original Korean name (item_icon_identity.json):
			# the floor body of the mapped original item (a TestItem row uses an
			# original row with the same floor SpriteID).
			var mapped: Dictionary = IDENTITY.icon_identity(item,item_name)
			# TWILIGHT 근사 pairings (another item's floor body) stay empty.
			if not mapped.is_empty() and mapped.get("approximation", false) != true and not IDENTITY.SOURCE.not_installed():
				var source_row: Dictionary = IDENTITY.SOURCE.row("ItemClass", int(mapped.ground_item_class_id))
				if source_row.get("ID") == int(mapped.ground_item_class_id): row = source_row
				approximation = mapped.get("approximation", false) == true
		if row.is_empty(): return {}
		var visual_context: Dictionary = {}
		var owner: Variant = world.get("player")
		if is_instance_valid(owner) and owner.get("source_visual_context") is Dictionary: visual_context = owner.get("source_visual_context").duplicate(true)
		return {"required":true,"original_item":row.duplicate(true),"source_bank_context":visual_context,"source_owner_context":{},"source_binding":{},"identity_only":true,"twilight_approximation":approximation,"display_name":blessing_name(item,item_name,_legacy_title(item,item_name,identity),physical)}
	var owner_context: Dictionary = {}
	var has_owner_context: bool = not ground_id.is_empty() and has_method("source_item_context")
	var original: Dictionary = {}
	if has_owner_context:
		# Integration269 reads the actual current floor/physical selection. Keep
		# its complete provenance and explicit non-authorization flags intact.
		var supplied: Variant = call("source_item_context",ground_id)
		if supplied is Dictionary: owner_context = supplied.duplicate(true)
		else: owner_context = {"ok":false,"reason":"current_ground_owner_context_invalid"}
		if owner_context.get("ok") == true and owner_context.get("ground_id") == ground_id and owner_context.get("original_item") is Dictionary:
			original = owner_context.original_item.duplicate(true)
	else:
		# Compatibility with the earlier local checkpoint does not fabricate the
		# later owner's floor proof. Its missing renderer relationship stays held.
		original = SOURCE_ITEMS.item_definition(item).get("original_item",{})
	var configured: Dictionary = source_ground_bindings.get(str(item.get("source_item_class_id",-1)),{})
	# A source-row reader may supply the current full row for the same already
	# identified native item when the drop-definition pack is unavailable here.
	# The selector checked that complete row against the pinned current tables.
	if original.is_empty() and not has_owner_context: original = configured.get("original_item",{})
	var context: Dictionary = {}
	var player: Variant = world.get("player")
	if is_instance_valid(player) and player.get("source_visual_context") is Dictionary:
		context = player.get("source_visual_context").duplicate(true)
	if configured.get("original_item") == original:
		context.merge(configured.get("source_bank_context",{}),true)
	return {"required":true,"original_item":original,"source_bank_context":context,"source_owner_context":owner_context,
		"source_binding":configured.get("source_binding",{}) if configured.get("original_item") == original else {},
		"display_name":blessing_name(item,item_name,IDENTITY.display_name(item,item_name),physical)}

func bind_source_ground_definition(original_item: Dictionary, context: Dictionary = {}, source_binding: Dictionary = {}) -> Dictionary:
	# Accept a full current row from the image/data source reader for an existing
	# item view. The unresolved ground renderer relationship remains pending.
	var selected: Dictionary = GROUND_SOURCE.select(original_item,context,source_binding)
	if selected.get("reason") != "current523_ground_original_member_and_renderer_role_unresolved": return selected
	source_ground_bindings[str(original_item.ID)] = {"original_item":original_item.duplicate(true),
		"source_binding":source_binding.duplicate(true),"source_bank_context":context.duplicate(true)}
	for id: String in views:
		var view: Button = views[id]
		if not is_instance_valid(view) or not records.has(id): continue
		var record: Dictionary = records[id]
		var item: Dictionary = floor_item_record(record)
		if item.get("source_item_class_id") == original_item.ID:
			view.call("configure_source_ground",_source_ground_request(item,id))
	return selected

func hide_map() -> void:
	for view: Button in views.values():
		if is_instance_valid(view):
			view.get_parent().remove_child(view)
			view.queue_free()
	views.clear()

func activate(map_id: String) -> void:
	hide_map()
	_views_awaiting_activation = false
	current_map = map_id
	prune()
	_occupied_prefix = 0
	occupancy.clear()
	for record: Dictionary in records.values(): _index_record(record)
	for record: Dictionary in records.values():
		if str(record["map_id"]) == current_map:
			if not bool(world.call("_is_walkable_world", _position(record))):
				var position_value: Vector2 = _find_spot(_position(record))
				if not position_value.is_finite(): continue
				_unindex_record(record)
				record["position"] = [position_value.x, position_value.y]
				_index_record(record)
			_create_view(record)
	revision += 1

## Moves every floor record of `from_id` to `to_id`, its position through
## `convert` (world point -> world point on the new map). Records whose point
## does not convert stay where they are. Views are rebuilt by activate().
## Returns how many records moved.
func rebind_map(from_id: String, to_id: String, convert: Callable = Callable()) -> int:
	if from_id == to_id: return 0
	var moved: int = 0
	for record: Dictionary in records.values():
		if str(record["map_id"]) != from_id: continue
		var point: Vector2 = _position(record)
		if convert.is_valid(): point = convert.call(point)
		if not point.is_finite(): continue
		_unindex_record(record)
		record["map_id"] = to_id
		record["position"] = [point.x, point.y]
		_index_record(record)
		moved += 1
	if moved > 0:
		if from_id == current_map: _views_awaiting_activation = true
		revision += 1
	return moved

## Original 523 field (current523_source_field.gd "m523_land_<LandID>"): its
## floor is kept and shown when that field is entered again.
static func source_field_map(map_id: String) -> bool:
	return map_id.begins_with("m523_land_") and map_id.trim_prefix("m523_land_").is_valid_int()

func valid_view(view: Button) -> bool:
	if not is_instance_valid(view) or view.is_queued_for_deletion(): return false
	var id: String = str(view.get_meta("id", ""))
	if not records.has(id) or views.get(id) != view or view.get_parent() != world.get("drops_root"): return false
	var record: Dictionary = records[id]
	return str(record["map_id"]) == current_map and str(record["state"]) == "ground" and float(record["expires_at"]) > Time.get_unix_time_from_system()

func take(view: Button, from: Vector2, radius: float) -> Dictionary:
	if not valid_view(view): return {}
	var id: String = str(view.get_meta("id", ""))
	var record: Dictionary = records[id]
	if from.distance_to(_position(record)) > radius: return {}
	if Time.get_ticks_msec() - (view as TwilightGroundLoot).visible_since < MIN_VISIBLE_MS: return {}
	if not bool(world.call("_has_line_of_sight_world", from, _position(record))): return {}
	# Remove authoritative ID before issuing the inventory grant. Reentrant or
	# stale callbacks cannot claim the same item twice.
	if not _remove(id):return {}
	record["state"]="collected"
	return record

func _remove(id: String) -> bool:
	if _native_stack_record(records.get(id,{})):
		var owner: Script=load("res://scripts/loot/current523_native_stack.gd")
		if not owner.call("can_remove_floor",records[id]):return false
	if records.has(id): _unindex_record(records[id])
	if views.has(id):
		var view: Button = views[id]
		if is_instance_valid(view):
			view.get_parent().remove_child(view)
			view.queue_free()
		views.erase(id)
	records.erase(id)
	revision += 1
	return true

func clear_map(map_id: String) -> void:
	for id: String in records.keys():
		if str(records[id]["map_id"]) == map_id: _remove(id)

func tick(delta: float) -> void:
	if not _late.is_empty(): _show_late()
	expiry_timer += delta
	if expiry_timer >= 0.5:
		expiry_timer = 0.0
		prune()

## An owned original stack leaves the floor in a save of its own (expire_floor).
## Only the floor's tick may start one: `owned` false is for a caller inside a
## save. There the second save failed (or raced the first), and saving stopped
## for the session: a stack that ran out on the death screen lost the revive.
func prune(owned: bool = true) -> void:
	if _pruning or _restoring:return
	_pruning=true
	var now: float=Time.get_unix_time_from_system()
	for id: String in records.keys():
		if float(records[id]["expires_at"])>now:continue
		if _native_stack_record(records[id]):
			if not owned:continue
			var owner: Script=load("res://scripts/loot/current523_native_stack.gd")
			owner.call("expire_floor",world,records[id].duplicate(true))
		else:_remove(id)
	_pruning=false

func snapshot() -> Array:
	prune(false)
	return records.values().duplicate(true)

## Same expiry boundary as snapshot(); native stack validation only reads
## borrowed records synchronously. Saved/transaction snapshots stay detached.
func native_stack_validation_records() -> Array:
	prune(false)
	return records.values()

func restore(saved: Variant) -> void:
	_restoring=true
	recovered_to_bag.clear()
	hide_map()
	records.clear()
	_occupied_prefix = 0
	occupancy.clear()
	var now: float = Time.get_unix_time_from_system()
	# Only accepted floor records reserve an ID. Keep the first valid record
	# across maps without rescanning the records already restored.
	var restored_physical_ids: Dictionary = {}
	if saved is Array:
		for entry: Variant in saved:
			if not entry is Dictionary: continue
			var record: Dictionary = (entry as Dictionary).duplicate(true)
			var item_name: String = str(record.get("item_name", ""))
			if record.get("item_record") is Dictionary and record.item_record.get("hunt_reward",false):
				if not hunt_diamond(record) or str(record.get("id","")).is_empty(): continue
			var point: Variant = record.get("position", [])
			var item: Dictionary = floor_item_record(record)
			if item.is_empty() or not point is Array or point.size() < 2: continue
			if not TRANSFER.can_collect(world,record): continue
			var physical_id: String = str(record.physical_item.id) if record.has("physical_item") else ""
			if not physical_id.is_empty():
				if restored_physical_ids.has(physical_id): continue
				if physical_id.is_valid_int(): world.next_item_instance_id = maxi(world.next_item_instance_id,int(physical_id)+1)
			if not (point[0] is float or point[0] is int) or not (point[1] is float or point[1] is int): continue
			if not Vector2(float(point[0]), float(point[1])).is_finite(): continue
			var map_id: String = str(record.get("map_id", current_map))
			var native_stack: bool=_native_stack_record(record)
			if not (world.get("maps_by_id") as Dictionary).has(map_id) and not native_stack and not source_field_map(map_id): continue
			var expires: float = float(record.get("expires_at", now + lifetime()))
			if expires <= now and not native_stack and is_finite(expires) and _recover_expired_player_drop(record, item_name): continue
			if (expires <= now and not native_stack) or not is_finite(expires) or str(record.get("state", "ground")) != "ground": continue
			var id: String = str(record.get("id", new_id()))
			if id.is_empty() or records.has(id): continue
			var quantity: int = int(record.get("quantity", 1))
			if quantity < 1: continue
			record.merge({"id":id, "item_name":item_name, "grade":str(item.get("grade", "일반")), "quantity":quantity,
				"map_id":map_id, "created_at":float(record.get("created_at", now)), "expires_at":expires, "state":"ground", "hunt_batch":str(record.get("hunt_batch", ""))}, true)
			records[id] = record
			if not physical_id.is_empty(): restored_physical_ids[physical_id] = true
	var source_catalog: Variant = world.get("catalog_db")
	var gameplay_items: Variant = world.get("item_db")
	if source_catalog is Dictionary and gameplay_items is Array:
		GRADES.synchronize_ground_grades(source_catalog.get("아이템", []), gameplay_items, records.values())
	activate(current_map)
	_restoring=false


## A player-dropped plain (non-receipt) floor record from before the fix that
## expired: back into the bag with its physical equipment entry. Original
## receipted stacks keep their own expiry journal and are not touched here.
func _recover_expired_player_drop(record: Dictionary, item_name: String) -> bool:
	if record.get("player_dropped") != true or str(record.get("state","ground")) != "ground" or item_name.is_empty(): return false
	var created: float = float(record.get("created_at", 0.0))
	if not is_finite(created) or created >= INVISIBLE_DROP_RECOVERY_BEFORE: return false
	var quantity: int = int(record.get("quantity", 0))
	if quantity < 1: return false
	if record.has("physical_item"):
		var physical: Variant = record.physical_item
		if not physical is Dictionary or not physical.get("data") is Dictionary or physical.data.has("source_native_stack_receipt"): return false
		preload("res://scripts/loot/inventory_ground_transfer.gd").restore_physical(world, record)
	var inventory: Dictionary = world.get("inventory")
	inventory[item_name] = int(inventory.get(item_name, 0)) + quantity
	recovered_to_bag.append({"item_name":item_name,"quantity":quantity})
	return true

# Source actor-render handoff only. This reads the actually published current
# floor selection; it does not create/collect/move/save or authenticate a grant.
func source_item_context(ground_id: String) -> Dictionary:
	var record: Variant=records.get(ground_id)
	if not record is Dictionary or record.get("id")!=ground_id or record.get("map_id")!=current_map or record.get("state")!="ground":return {"ok":false,"reason":"actual_current_ground_selection_unavailable"}
	if record.has("item_record") and (not record.item_record is Dictionary or record.item_record.get("name") != record.get("item_name")):
		return {"ok":false,"reason":"ground_original_item_record_unavailable"}
	var item: Dictionary = floor_item_record(record)
	if item.is_empty(): return {"ok":false,"reason":"ground_original_item_record_unavailable"}
	var embedded: Variant = NATIVE_FIELDS.field_view(item,"source_original_item")
	var original: Dictionary = {}
	if embedded is Dictionary and not embedded.is_empty():
		original = SOURCE_ITEMS.current_original_definition(item).get("original_item",{})
	elif embedded == null:
		# The title supplier carries the exact ItemClass row in source_item_row.
		# It has its own gameplay owner and does not use the catalog DTO.
		var declared: Variant = item.get("source_item_row")
		var item_id: Variant = item.get("source_item_class_id")
		var id: int = int(item_id) if SOURCE_ITEMS._source_integer(item_id) else 0
		if item.get("source_m_native_item") == true and item.get("source_snapshot") == "patch523" and item.get("source") == "lineagem_patch523" \
				and id > 0 and item.get("sourceId") == "m523:item:%d" % id and item.get("source_bless_raw") == 1 \
				and declared is Dictionary and declared.get("ID") == id and declared.get("TestItem") == false \
				and declared == IDENTITY.row(id):
			original = declared
			embedded = declared
	if original.is_empty() or original != embedded: return {"ok":false,"reason":"current_ground_full_original_item_identity_required"}
	var physical: Variant=record.get("physical_item",{})
	return {"ok":true,"ground_id":ground_id,"ground_record":record.duplicate(true),"map_id":current_map,"quantity":record.get("quantity"),"item_name":str(record.get("item_name","")),"position":record.get("position",[]).duplicate(),"physical_id":str(physical.get("id","")) if physical is Dictionary else "","physical_item":physical.duplicate(true) if physical is Dictionary else {},"original_item":original.duplicate(true),"item_record":item.duplicate(true),"source_definition_archive":IDENTITY.SOURCE.identity(),"source_basis":"existing_current_floor_record_and_exact_current_original_item","ownership_authorized":false,"sprite_action_selected":false,"render_observed":false}
