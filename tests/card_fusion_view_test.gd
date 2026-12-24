extends SceneTree
const Cards = preload("res://scripts/cards/card_fusion523.gd")
const Fusion = preload("res://scripts/ui/card_fusion_view.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, reason: String) -> void:
	if not condition:
		failures.append(reason)
		printerr("CARD_FUSION_VIEW_FAIL: " + reason)

func _run() -> void:
	var catalog: Dictionary = {}
	for category: String in Cards.CATEGORIES:
		var rows: Array = []
		for grade: String in Cards.GRADES:
			rows.append({"sourceId": category + "-" + grade, "name": category + " " + grade, "grade": grade})
		catalog[category] = rows
	var service = Cards.new()
	service.configure(catalog)
	var earned: Dictionary = {"owned": {"변신": {"source:변신-고급": true,"source:변신-일반":true}}, "spare": {"변신": {"source:변신-고급": 4}}, "pity": {}}
	service.import_state(earned)
	var before: Dictionary = service.export_state()
	var view: Control = Fusion.new()
	root.add_child(view)
	view.configure(catalog, service.export_state(), "변신")
	await process_frame
	var overall: Label = view.find_child("CardFusionOverall", true, false) as Label
	var materials: Label = view.find_child("CardFusionMaterialsCount", true, false) as Label
	var roster: ItemList = view.find_child("CardFusionOwnedList", true, false) as ItemList
	var confirm: Button = view.find_child("CardFusionConfirm", true, false) as Button
	check(overall != null and overall.text.contains("총 6장"), "all owned copies remain counted")
	check(materials != null and materials.text.contains("등록 0 / 4장"), "stage starts empty")
	check(roster != null and roster.item_count == 1 and roster.get_item_metadata(0).copies == 5 and roster.get_item_text(0) == "4" and roster.get_item_tooltip(0).contains("보유 5장"), "right list only contains spendable duplicates")
	check(confirm != null and confirm.disabled, "opening fusion doesn't register any copies")
	roster.item_selected.emit(0)
	roster.item_selected.emit(0)
	check(confirm.disabled and view.registered_materials[0].count == 2, "two taps register two copies of the selected card")
	view._remove_material("source:변신-고급")
	check(view.registered_materials[0].count == 1, "removing a material leaves the other registered copy")
	view._auto_register()
	check(not confirm.disabled and view.registered_materials[0].count == 4, "auto fills the exact four eligible copies")
	var emitted: Array = []
	view.fuse_requested.connect(func(category: String, grade: String, selection: Array[String]) -> void:
		emitted.append([category,grade,selection]))
	view.call("_request")
	check(emitted == [["변신","고급",["source:변신-고급","source:변신-고급","source:변신-고급","source:변신-고급"]]], "fusion request carries the exact chosen copies")
	check(service.export_state() == before, "registration does not spend anything")
	view.set_category("성물")
	check(confirm.disabled, "other category stays locked without duplicate cards")
	check(overall.text.contains("총 0장"), "other category does not borrow ownership")
	view.set_category("변신")
	check(view.registered_materials.is_empty(), "changing category discards the old selection")
	service.import_state({"owned": {"변신": {"source:변신-고급": true}}, "spare": {}, "pity": {}})
	view.set_collection_state(service.export_state())
	check(overall.text.contains("총 1장"), "updated collection state refreshes count immediately")
	check(confirm.disabled, "permanent unlock alone cannot be spent")
	service.import_state({
		"owned":{"변신":{"source:변신-희귀":true}}, "spare":{"변신":{"source:변신-희귀":40}},
		"pity":{"변신":{"희귀":29}}, "source_fusion_point_lanes":{"변신":{"희귀":true}}
	})
	view.set_collection_state(service.export_state())
	view._select_grade("희귀",false)
	view._auto_register()
	check(view._pity.text.contains("희귀 29/20") and view._point_reward.is_visible_in_tree(), "fallback displays the full balance and its claim")
	check(not confirm.disabled and view.registered_materials[0].count==40, "a pending claim leaves ten fusions available on the fallback form")
	view.queue_free()
	await process_frame
	if failures.is_empty(): print("CARD_FUSION_VIEW_OK")
	quit(0 if failures.is_empty() else 1)
