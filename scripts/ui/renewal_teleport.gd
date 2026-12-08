extends VBoxContainer
var hud: Node
var world: Node
var listing: ItemList
var detail: Label
var travel: Button
var destinations: Array[Dictionary] = []
var selected_index: int = -1

func configure(controller: Node) -> void:
	hud = controller
	world = hud.get_parent()
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var heading := Label.new()
	heading.text = "아덴 텔레포트 · 현재 월드 25개 지역"
	add_child(heading)
	listing = preload("res://scripts/ui/native_touch_list.gd").new()
	listing.name = "NpcTeleportDestinations"
	listing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	listing.size_flags_vertical = Control.SIZE_EXPAND_FILL
	listing.item_selected.connect(_select)
	add_child(listing)
	detail = Label.new()
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(detail)
	travel = preload("res://scripts/ui/native_touch_button.gd").new()
	travel.name = "NpcTeleportConfirm"
	travel.text = "지역 선택"
	travel.custom_minimum_size.y = 44
	travel.pressed.connect(_travel)
	add_child(travel)
	_refresh()

func _refresh() -> void:
	# Old TWILIGHT maps are never listed (user rule 2026-12-08): travel is the
	# original 523 teleport window. This window only says so.
	listing.clear()
	destinations.clear()
	selected_index = -1
	detail.text = "원본 523 순간이동 창에서만 이동할 수 있습니다"
	travel.disabled = true

func _select(index: int) -> void:
	if index < 0 or index >= destinations.size():
		return
	selected_index = index
	var row: Dictionary = destinations[index]
	var req: Dictionary = POLICY.quote(
		str(row["id"]),world.get("maps_by_id"),str(world.get("active_map_id")),
		int(world.get("level")),int(world.get("gold"))
	)
	var rule: Dictionary = POLICY._rule(str(row["id"]))
	detail.text = "%s · 필요 레벨 %d · 비용 %d 아데나%s" % [
		str(row["name"]), int(rule["min_level"]), int(rule["price"]),
		"" if bool(req.get("ok",false)) else " · " + str(req.get("reason",""))
	]
	travel.disabled = not bool(req.get("ok",false))
	travel.text = "선택한 지역으로 이동" if not travel.disabled else "이동할 수 없습니다"

func _travel() -> void:
	if selected_index < 0 or selected_index >= destinations.size():
		return
	var map_id: String = str(destinations[selected_index]["id"])
	if hud.has_signal("npc_teleport_requested"):
		hud.emit_signal("npc_teleport_requested",map_id)
