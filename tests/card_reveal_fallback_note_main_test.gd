extends SceneTree
## A card result that cannot open its original window (BM_Gacha 카드 뽑기,
## Change_Fusion_All 합성 결과) records why in card_reveal_fallback_note and the
## phone report heartbeat (frame_hitch_probe "card_fallback"); one that opens
## clears it. Presentation only: the result is not granted or saved here.
## Without the private UI pack the original window is unavailable; with
## --source523-pack the window opens.
const QA=preload("res://tests/qa_class_selection.gd")
const RULES=preload("res://scripts/card_draw_fusion.gd")
const NOTE=preload("res://scripts/ui/card_reveal_fallback_note.gd")
const PROBE=preload("res://scripts/boot/frame_hitch_probe.gd")
var checks: int=0
var failures: Array[String]=[]

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok: failures.append(label)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	# CARD_GRADE_PHONE=1: the Android original-UI blend path (no screen copy).
	if OS.get_environment("CARD_GRADE_PHONE")=="1":
		preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available=false
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world),"actual Main entry")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	# Test-only: a living player, so no death dialog covers the result window.
	world.max_hp=999999;world.hp=999999
	world.death_recovery.state=world.death_recovery.fresh()
	var overlay: Variant=world.death_recovery.get("death_overlay")
	if overlay is Node and is_instance_valid(overlay):(overlay as Node).queue_free()
	for i: int in range(30): await process_frame
	var record: Dictionary={}
	for raw: Variant in world.hud.catalog_data.get("변신",[]):
		if raw is Dictionary and not str(raw.get("grade","")).is_empty():
			record=raw
			break
	# Without the original tables there is no catalog card: a plain result row
	# still reaches the same presentation decision.
	if record.is_empty():record={"name":"테스트 카드","grade":"일반","id":"test:1"}
	NOTE.last="stale"
	var controller: Variant=world.hud.original_main_ui_controller
	var original: bool=is_instance_valid(controller) and controller.has_method("feature_window_available") and controller.feature_window_available("card_gacha_result")
	world.hud.present_card_reveal("변신",{"ok":true,"results":[{"id":RULES.card_id(record) if record.has("sourceId") or record.has("source_card_id") else str(record.get("id","")),"name":record.get("name",""),"grade":record.get("grade","")}],"title":"test"},false)
	await process_frame
	var field: String=str(PROBE.alive_fields("test").get("card_fallback",""))
	if original:
		check(NOTE.last.is_empty() and field=="-","an opened original window clears the note: "+NOTE.last)
		var window: Object=controller.feature_window("card_gacha_result")
		check(NOTE.cell.is_empty(),"no cell is recorded before a card is opened")
		if DisplayServer.get_name()=="headless":
			print("CARD_REVEAL_FALLBACK_NOTE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"original_window":original,"note":NOTE.last,"cell":"headless"}))
			world.queue_free();await process_frame
			quit(0 if failures.is_empty() else 1)
			return
		window.open_all()
		for i: int in range(240):
			await process_frame
			if not NOTE.cell.is_empty(): break
		var parts: PackedStringArray=NOTE.cell.split(":")
		if not OS.get_environment("CARD_GRADE_OUTPUT").is_empty():root.get_texture().get_image().save_png(OS.get_environment("CARD_GRADE_OUTPUT").path_join("note_cell.png"))
		check(parts.size()==9 and parts[0].begins_with("Sp_Card_") and parts[1]=="110x134" and parts[7].begins_with("px"),"an opened cell records its frame as drawn: "+NOTE.cell)
		check(str(PROBE.alive_fields("test").get("card_cell",""))==NOTE.cell,"the heartbeat carries the cell")
		print("CARD_REVEAL_CELL ",NOTE.cell)
	else:
		check(NOTE.last.begins_with("gacha:") and NOTE.last.split(":").size()>=2,"a fallback records its window and reason: "+NOTE.last)
		check(field==NOTE.last and not " " in field,"the heartbeat carries the reason as one token: "+field)
	print("CARD_REVEAL_FALLBACK_NOTE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"original_window":original,"note":NOTE.last}))
	world.queue_free();await process_frame
	quit(0 if failures.is_empty() else 1)
