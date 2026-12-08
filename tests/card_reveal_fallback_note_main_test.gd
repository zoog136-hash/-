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
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	check(QA.enter_game(world),"actual Main entry")
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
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
	else:
		check(NOTE.last.begins_with("gacha:") and NOTE.last.split(":").size()>=2,"a fallback records its window and reason: "+NOTE.last)
		check(field==NOTE.last and not " " in field,"the heartbeat carries the reason as one token: "+field)
	print("CARD_REVEAL_FALLBACK_NOTE_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"original_window":original,"note":NOTE.last}))
	world.queue_free();await process_frame
	quit(0 if failures.is_empty() else 1)
