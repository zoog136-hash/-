extends SceneTree
## The original 523 카드 뽑기 result window (source_main_card_gacha_window.gd,
## BMShop/BM_Gacha) for granted cards, with the grade light of
## source_main_card_grade_fx. Without arguments (no original files): the
## card set follows the count (1 / up to 5 / more, ten a page), the
## full-screen tap turns the page's cards, then pages and then closes, the HUD routes non-fusion
## reveals to it, 영웅 이상 are the lit grades and a pack without the light
## scenes leaves the cell as before. Real input: -- --pack=<private original
## main UI pack directory> (ui43 or later): BM_Gacha mounts each set with
## the client card prefabs and 영웅 이상 light up.
const WINDOW=preload("res://scripts/ui/original_ui/source_main_card_gacha_window.gd")
const GRADE_FX=preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const SOURCE_PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
var checks: int=0
var failures: Array[String]=[]

class FakeHud extends Node:
	var messages: Array[String]=[]
	func show_message(text: String) -> void:
		messages.append(text)

class FakePack extends RefCounted:
	var manifest: Dictionary={"scenes":{}}

class CellScene extends Node2D:
	var source_nodes: Dictionary = {}

class EffectWindow extends WINDOW:
	var settled_cards: Array[String] = []
	func _node_size(_out: Dictionary, _suffix: String) -> Vector2:
		return Vector2(90, 120)
	func _reveal(_root: Node2D, _out: Dictionary, _cell: String, card: Dictionary) -> Dictionary:
		settled_cards.append(card.name)
		return {"lit":true}

## 자동 사용 without a scene: _retry deals the next pack's cards.
class AutoWindow extends WINDOW:
	var packs: Array = []
	var waits: Array[float] = []
	func is_open() -> bool:
		return not results.is_empty()
	func _remaining() -> int:
		return packs.size()
	func _locked() -> bool:
		return false
	func _show_pack_controls() -> void:
		pass
	func _stage() -> Dictionary:
		return {"ok":true}
	func open_card(index: int) -> Dictionary:
		_size_opened()
		opened[index] = true
		return {"ok":true,"opened":true}
	func _retry(_guard: int) -> Dictionary:
		if packs.is_empty():return {"ok":false}
		results = packs.pop_front()
		opened.clear()
		_size_opened()
		page = 0
		return {"ok":true}
	func _auto_later(seconds: float) -> void:
		_auto_step += 1
		waits.append(seconds)

class AutoHud extends Node:
	var _replacing_gacha: bool = false
	var card_reveal_stage: Node = null
	var original_main_ui_controller: Node = null
	func original_gacha_reveal_open() -> bool:
		return card_reveal_stage != null

## The next pack's window that cannot mount.
class RefusedWindow extends WINDOW:
	func _pack_id(_reference: String) -> int:
		return 1
	func open_window(_parent_node: Node) -> Dictionary:
		return {"ok":false,"handled":false}

func _check_auto_use() -> void:
	var window := AutoWindow.new()
	var hud := AutoHud.new()
	window._hud = weakref(hud)
	window._retry_key = "팩"
	window.results = cards(2, "희귀")
	window.open_all()
	var shown: Dictionary = window._pack_controls()
	check(shown[WINDOW.RETRY_BUTTON] and shown[WINDOW.OPTION] and not shown[WINDOW.AUTO_BUTTON] and not shown[WINDOW.AUTO_STOP_BUTTON], "a settled pack offers 재사용 and the options")
	window._toggle_auto("Nd_Auto")
	shown = window._pack_controls()
	check(shown[WINDOW.AUTO_BUTTON] and not shown[WINDOW.RETRY_BUTTON] and shown[WINDOW.OPTION + "/Nd_Auto/Btn_On"], "the checked option turns the button into 자동 사용")
	window.packs = [cards(12, "일반"), cards(1, "영웅"), cards(1, "일반")]
	check(window._auto_start().ok and window.auto_running and window.packs.size() == 2, "자동 사용 uses the next pack")
	check(window._pack_controls()[WINDOW.AUTO_STOP_BUTTON], "자동 사용 중지 stands while it runs")
	var steps: int = 0
	while window.auto_running and steps < 40:
		window._auto_next(window._auto_step)
		steps += 1
	check(not window.auto_running and window.packs.is_empty() and window.page_open(), "every page is opened and the packs run out: %d steps" % steps)
	check(window.auto_use, "the option itself stays checked")
	window._toggle_auto("Nd_Auto_Option")
	window.packs = [cards(1, "일반"), cards(1, "영웅"), cards(1, "일반")]
	window._auto_start()
	steps = 0
	while window.auto_running and steps < 40:
		window._auto_next(window._auto_step)
		steps += 1
	check(window.packs.size() == 1 and window.has_hero(), "a card of 영웅 이상 stops it when that option is checked")
	window.packs = [cards(1, "일반"), cards(1, "일반")]
	window._auto_start()
	window._next()
	check(window.page_open() and window._next().get("auto", false) and window.is_open() and window.auto_running, "the full-screen tap opens the cards but does not end the run")
	var stale: int = window._auto_step
	window._auto_stop()
	window._auto_next(stale)
	check(not window.auto_running and window.packs.size() == 1, "after 자동 사용 중지 no waiting step uses another pack")
	window._auto_start()
	hud._replacing_gacha = true
	window.close()
	check(window.auto_running and window.auto_use and window.stop_at_hero, "the next pack's result keeps the run")
	hud._replacing_gacha = false
	window.close()
	check(not window.auto_running and not window.auto_use and not window.stop_at_hero, "closing the window clears both options")
	var refused := RefusedWindow.new()
	refused._hud = weakref(hud)
	hud.card_reveal_stage = Node.new()
	hud.add_child(hud.card_reveal_stage)
	hud.card_reveal_stage.set_meta("original_bag_slot","팩")
	refused.auto_use = true
	refused.stop_at_hero = true
	refused.auto_running = true
	refused.open(null, cards(1), "변신")
	check(refused._retry_key == "팩" and not refused.auto_running and not refused.auto_use and not refused.stop_at_hero, "a result that cannot open leaves no run for a later pack")
	hud.free()

func _check_effect_dispatch() -> void:
	var window := EffectWindow.new()
	window.results = cards(2)
	var scene := CellScene.new()
	root.add_child(scene)
	window._scene = scene
	var requested: Array[String] = []
	var callbacks: Array[Callable] = []
	var batch: Dictionary = window._reel_data
	for i: int in range(2):
		var panel := Node2D.new()
		panel.hide()
		scene.add_child(panel)
		var origin := Node2D.new()
		origin.name = "SourceContentOrigin"
		panel.add_child(origin)
		scene.source_nodes[i] = panel
		window._out["Root/Nd_CardSet_Five/Card_%02d/Panel" % i] = {"chain":[], "offset":i, "member":"fixture"}
	window.reveal_effect = func(host: Node2D, area: Rect2, result: Dictionary, settled: Callable) -> bool:
		check(host.name == "SourceContentOrigin" and area == Rect2(0, -120, 90, 120), "reel uses the authored panel's bounds")
		check(batch.has("portraits") == (result.name == "카드 1"), "only Open All shares portrait lookups")
		requested.append(result.name)
		callbacks.append(settled)
		return true
	check(window.open_card(0).opened and not window.open_card(0).opened and not window.is_opened(1),
		"the first tap requests a reel once without opening another card")
	check(requested == ["카드 0"] and window.settled_cards.is_empty(), "the native grade effect waits for the existing reel")
	callbacks[0].call()
	check(window.settled_cards == ["카드 0"], "reel completion plays the original result effect")
	check(window.open_all().opened == 1 and requested == ["카드 0", "카드 1"] and window.page_open(),
		"open-all starts only remaining reels and leaves paging available")
	check(not batch.has("portraits"), "Open All releases all portrait references before returning")
	window.close()
	check(not window.is_open() and not window.reveal_effect.is_valid(), "closing releases the native window without waiting for a reel")

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

static func cards(count: int, grade: String="영웅") -> Array:
	var rows: Array=[]
	for index: int in count:rows.append({"name":"카드 %d" % index,"grade":grade})
	return rows

func _run() -> void:
	_check_effect_dispatch()
	_check_auto_use()
	var window=WINDOW.new()
	window.results=cards(1)
	check(window._card_set()[0]=="Nd_CardSet_One","one card: Nd_CardSet_One")
	window.results=cards(5)
	check(window._card_set()[0]=="Nd_CardSet_Five","five cards: Nd_CardSet_Five")
	window.results=cards(6)
	check(window._card_set()[0]=="Nd_CardSet" and window.pages()==1,"six to ten cards: Nd_CardSet")
	window.results=cards(12)
	check(window.pages()==2 and window._card_set()[0]=="Nd_CardSet","more than ten: pages of ten")
	window.page=1
	check(window._card_set()[0]=="Nd_CardSet_Five","the last page (two cards) uses its own count: "+str(window._card_set()))
	var closed: Array=[]
	window.page=0
	window.on_closed=func() -> void:closed.append(true)
	window._next()
	check(window.page==0 and window.page_open() and closed.is_empty(),"the full-screen tap first turns the page's closed cards")
	window._next()
	check(window.page==1 and closed.is_empty(),"then turns the page")
	window.open_all()
	window._next()
	check(closed==[true],"the last tap closes and releases the reveal")
	check(GRADE_FX.lit("영웅") and GRADE_FX.lit("전설") and GRADE_FX.lit("신화") and not GRADE_FX.lit("희귀") and not GRADE_FX.lit("일반"),"영웅 이상 light up")
	var old_pack=FakePack.new()
	window._pack=old_pack
	var spec: Dictionary={}
	GRADE_FX.cell_spec(window,spec,"Nd_CardSet_One/Card_00/","전설")
	check(spec.get("Nd_CardSet_One/Card_00/Fx_Glow",{}).get("exclude",false) and spec.get("Nd_CardSet_One/Card_00/Fx_Result_Start",{}).get("exclude",false),"a pack without the light scenes leaves the cell as before")
	for member: String in GRADE_FX.members():old_pack.manifest.scenes[member]={}
	spec={}
	GRADE_FX.cell_spec(window,spec,"Nd_CardSet_One/Card_00/","전설")
	check(not spec.has("Nd_CardSet_One/Card_00/Fx_Glow") and spec.get("Nd_CardSet_One/Card_00/Fx_Glow/Fx_Greade",{}).get("exclude",false) and spec.get("Nd_CardSet_One/Card_00/Fx_Outline_Front",{}).get("visible",false),"with the scenes the glow stays and the light is mounted in place")
	var renewal: String=FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	check(renewal.contains("try_open_overlay_window(\"card_gacha_result\",[views,category,title,release,effect,reel_data])") and renewal.contains("\"card_gacha_result\""),"the HUD routes card acquisitions to the original window")
	var pack_dir: String=""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--pack="):pack_dir=value.trim_prefix("--pack=")
	if not pack_dir.is_empty():await _real_pack(pack_dir)
	print("ORIGINAL_UI_CARD_GACHA_WINDOW_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"real_input_checked":not pack_dir.is_empty()}))
	quit(0 if failures.is_empty() else 1)

func _real_pack(pack_dir: String) -> void:
	var receipt: Variant=JSON.parse_string(FileAccess.get_file_as_string(pack_dir.path_join("receipt.json")))
	check(receipt is Dictionary,"pack receipt readable")
	if not receipt is Dictionary:return
	var pack=SOURCE_PACK.new()
	var loaded: Dictionary=pack.open(pack_dir,str(receipt.manifest_sha256))
	check(loaded.get("ok",false),"pack opens: "+str(loaded))
	if not loaded.get("ok",false):return
	if not pack.manifest.get("scenes",{}).has(WINDOW.ROOT):
		print("original_ui_card_gacha_window_test: pack without BM_Gacha (before ui43); not mounted")
		return
	var world:=Node.new()
	var hud:=FakeHud.new()
	world.add_child(hud)
	root.add_child(world)
	var parent:=Node2D.new()
	root.add_child(parent)
	var window=WINDOW.new()
	check(window.configure(pack,hud).get("ok",false),"window configures")
	var mixed: Array=[{"name":"영웅 카드","grade":"영웅"},{"name":"희귀 카드","grade":"희귀"},{"name":"신화 카드","grade":"신화"}]
	for case: Array in [[cards(1,"전설"),"Nd_CardSet_One",1],[mixed,"Nd_CardSet_Five",2],[cards(8,"일반"),"Nd_CardSet",0]]:
		var opened: Dictionary=window.open(parent,case[0],"변신","크리스터의 영웅 변신 카드 선택 상자")
		check(opened.get("handled",false) and opened.filled.set==case[1] and int(opened.filled.shown)==(case[0] as Array).size(),"BM_Gacha mounts %s: %s" % [case[1],str(opened).left(300)])
		check(int(opened.get("filled",{}).get("lights",-1))==0 and int(opened.get("filled",{}).get("backs",-1))==(case[0] as Array).size(),"%s: dealt face down: %s" % [case[1],str(opened.get("filled",{}))])
		var outlines: Dictionary={}
		if pack.manifest_sha256==WINDOW.PackVersion.EXPECTED_SHA256:
			for pair: Array in window.page_cells():
				var grade: String=window.results[int(pair[0])].grade
				if not GRADE_FX.OUTLINE.has(grade):continue
				var path: String="%s/Card_%02d/Fx_Outline_Front" % [case[1],int(pair[1])]
				var player: Node2D=GRADE_FX.project(window,window._scene,window._out,path)
				check(player!=null and player.get("_playback_clip")==GRADE_FX.OUTLINE[grade],"the exact outline is ready before turning "+grade)
				if player!=null:outlines[player]=GRADE_FX.OUTLINE[grade]
		var turned: Dictionary=window.open_all()
		for player: Node2D in outlines:
			var state: Dictionary=player.playback_status()
			check(state.playing and state.loop and state.clip==outlines[player],"the original grade clip loops on the same player")
		check(int(turned.get("lit",-1))==int(case[2]),"%s: %d lit cards once turned: %s" % [case[1],int(case[2]),str(turned)])
		await process_frame
		window.close()
	await process_frame
	parent.queue_free()
	world.queue_free()
