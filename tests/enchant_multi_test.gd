extends SceneTree
## 다중 강화 (TWILIGHT 근사): the original Enchant_All 다중 강화 page state
## (source_main_enchant_window: picks, goal, fewest scrolls) and
## World.attempt_enhancement_series over the existing single roll in the real
## Main: it rolls each target in turn up to the goal and stops at the scroll
## running out, a failure or a destroyed target; the rolls are the single
## enhancement's own (each one consumes its scroll and saves).
## Original 다중 강화 page data (Enchant_All Nd_Enchant_Multi, UITextData_Korean):
## World.enhancement_series_quote prices every level with the single roll's own
## rule (Label_Num 주문서 필요 수량, Nd_Money 수수료, Text_0 안전 인챈트 구간이 아닌
## 아이템), 48942 for a missing pick / goal, 48902 per target that reached the
## goal and 49011 when the scroll ran out.
const WINDOW=preload("res://scripts/ui/original_ui/source_main_enchant_window.gd")
var checks: int=0
var failures: Array[String]=[]

class FakeWorld extends Node:
	var series: Array=[]
	func attempt_enhancement_series(scroll: String, targets: Array, goal: int) -> Dictionary:
		series.append([scroll,targets,goal])
		return {"ok":true,"rolls":0,"stop":""}

class FakeQuoteWorld extends Node:
	var quotes: Array=[]
	var window: RefCounted
	var reached: int=3
	func enhancement_series_quote(scroll: String, targets: Array, goal: int) -> Dictionary:
		quotes.append([scroll,targets.duplicate(),goal])
		return {"scrolls":7,"cost":123456,"unsafe":goal>4,"rolls":7,"blocked":[]}
	func attempt_enhancement_series(_scroll: String, targets: Array, _goal: int) -> Dictionary:
		# The series reached the goal on the first target, then ran out.
		var next: Array=[]
		for entry: Dictionary in window._candidates:
			var row: Dictionary=entry.duplicate()
			if str(row.target_id)==str(targets[0]):row.level=reached
			next.append(row)
		window._candidates=next
		return {"ok":false,"rolls":3,"stop":"scroll"}

class FakeHud extends Node:
	var shown: Array[String]=[]
	var logged: Array[String]=[]
	var asked: Array=[]
	func append_log(text: String) -> void:
		logged.append(text)
	func show_message(text: String) -> void:
		shown.append(text)
	func confirm_action(title: String, body: String, _action: String, _callback: Callable, _maximum: int=0) -> void:
		asked.append([title,body])

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ENCHANT_MULTI_FAIL: ",label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_window_state()
	_original_page()
	await _series()
	print("ENCHANT_MULTI_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func _window_state() -> void:
	var world:=FakeWorld.new()
	var hud:=FakeHud.new()
	world.add_child(hud)
	root.add_child(world)
	var window=WINDOW.new()
	window._hud=weakref(hud)
	window._scroll="무기 마법 주문서"
	window._candidates=[{"target_id":"검@@@a","level":0,"count":1},{"target_id":"검@@@b","level":2,"count":1},{"target_id":"검@@@c","level":5,"count":2}]
	window.multi=true
	window._toggle_pick("검@@@a");window._toggle_pick("검@@@b");window._toggle_pick("검@@@c")
	window._set_goal(4)
	check(window.picked()==["검@@@a","검@@@b","검@@@c"] and window.goal()==4,"bag taps pick targets and a progress button sets the goal")
	check(window.scrolls_needed()==6,"the fewest scrolls: (4-0)+(4-2), a target past the goal needs none")
	window._toggle_pick("검@@@b")
	check(window.picked()==["검@@@a","검@@@c"],"a second tap drops a pick")
	for index: int in range(WINDOW.MULTI_MAX+5):window._toggle_pick("x@@@%d" % index)
	check(window.picked().size()==WINDOW.MULTI_MAX and hud.shown[-1].contains("%d개까지" % WINDOW.MULTI_MAX),"at most MULTI_MAX targets")
	window._reset_multi()
	check(window.picked().is_empty() and window.goal()==0,"초기화 clears picks and goal")
	check(window._multi_requested().has("notice"),"강화 시작 without picks says so")
	window._toggle_pick("검@@@a");window._set_goal(3)
	var asked: Dictionary=window._multi_requested()
	check(asked.get("started","")=="multi" and hud.asked.is_empty() and world.series.size()==1 and int(world.series[0][2])==3,"강화 시작 starts the series at once (no confirmation)")
	window._candidates=[{"target_id":"검@@@c","level":5,"count":2}]
	window._prune_picked()
	check(window.picked().is_empty(),"a target that left the list is dropped")
	var source: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_enchant_window.gd")
	check(not source.contains("다중 강화는 원본 규칙이 없어") and source.contains("\"Nd_Enchant_Bless\",\"Nd_Enchant_Smelt\",\"Nd_Enchant_Grace\""),"the 다중 강화 page is mounted (no longer kept out)")
	world.queue_free()

## The original page data over a world that quotes per level.
func _original_page() -> void:
	var world:=FakeQuoteWorld.new()
	var hud:=FakeHud.new()
	world.add_child(hud)
	root.add_child(world)
	var window=WINDOW.new()
	world.window=window
	window._hud=weakref(hud)
	window._scroll="무기 마법 주문서"
	window._candidates=[{"target_id":"검@@@a","name":"검","level":0,"count":1,"cost":10},{"target_id":"방패@@@b","name":"방패","level":1,"count":1,"cost":10}]
	window.multi=true
	var spec: Dictionary={}
	window._multi_spec(hud,spec)
	check(not spec[WINDOW.P_MULTI+"Nd_Money"].visible and world.quotes.is_empty(),"no pick / goal: no 수수료 and no quote")
	window._multi_requested()
	check(hud.shown[-1]==WINDOW.multi_text(WINDOW.MULTI_PICK) and hud.shown[-1]=="강화할 아이템과 강화 단계를 선택해 주세요.","강화 시작 without picks says the client's 48942")
	window._toggle_pick("검@@@a");window._toggle_pick("방패@@@b");window._set_goal(3)
	spec={}
	window._multi_spec(hud,spec)
	check(window.scrolls_needed()==7 and str(spec[WINDOW.P_MULTI+"Label_Num"].text)=="주문서 필요 수량 7","Label_Num is the world's per-level scroll quote")
	check(spec[WINDOW.P_MULTI+"Nd_Money"].visible and str(spec[WINDOW.P_MULTI+"Nd_Money/Text_Price"].text)=="123,456","Nd_Money shows the quoted 수수료")
	check(not spec[WINDOW.P_MULTI+"Nd_Money/Text_0"].visible,"Text_0 (안전 인챈트 구간이 아닌 아이템) stays hidden when every roll is safe")
	check(world.quotes.size()==1 and world.quotes[0]==["무기 마법 주문서",["검@@@a","방패@@@b"],3],"one quote per pick state (cached): "+str(world.quotes))
	window._set_goal(6)
	spec={}
	window._multi_spec(hud,spec)
	check(spec[WINDOW.P_MULTI+"Nd_Money/Text_0"].visible and world.quotes.size()==2,"a roll past the safe level shows Text_0 (and re-quotes)")
	window._set_goal(3)
	var started: Dictionary=window._multi_requested()
	check(str(started.get("started",""))=="multi","강화 시작 starts the series at once")
	check(hud.logged.has("다중 강화로 +3 검을 획득했습니다."),"48902 per target that reached the goal (particle 을): "+str(hud.logged))
	check(not hud.logged.any(func(line: String) -> bool: return line.contains("방패")),"no 48902 line for a target that did not reach the goal")
	check(hud.logged.has(WINDOW.multi_text(WINDOW.MULTI_HALTED)) and hud.shown[-1]=="강화 주문서를 사용할 수 없는 상태로 인해 다중 강화가 중단되었습니다.","a series stopped by the scroll says the client's 49011")
	if not preload("res://scripts/resources/current523_definition_rows.gd").not_installed():
		var rows=preload("res://scripts/resources/current523_definition_rows.gd")
		for id: int in [WINDOW.MULTI_ACQUIRED,WINDOW.MULTI_PICK,WINDOW.MULTI_HALTED]:
			check(str(rows.row("UITextData_Korean",id).get("Description","")).strip_edges()==str(WINDOW.MULTI_TEXTS[id]),"UITextData_Korean %d is the window's literal" % id)
	world.queue_free()

## user:// as it was: later suites in the same run read the saved character.
static func _snapshot(dir: String, into: Dictionary) -> void:
	for file: String in DirAccess.get_files_at(dir):into[dir.path_join(file)]=FileAccess.get_file_as_bytes(dir.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir):_snapshot(dir.path_join(sub),into)

static func _restore(dir: String, saved: Dictionary) -> void:
	var now: Dictionary={}
	_snapshot(dir,now)
	for path: String in now:
		if not saved.has(path):DirAccess.remove_absolute(path)
	for path: String in saved:
		if not now.has(path) or now[path]!=saved[path]:
			DirAccess.make_dir_recursive_absolute(path.get_base_dir())
			var file:=FileAccess.open(path,FileAccess.WRITE)
			if file!=null:
				file.store_buffer(saved[path])
				file.close()

func _series() -> void:
	var saved: Dictionary={}
	_snapshot("user://",saved)
	await _series_run()
	await _original_quote()
	_restore("user://",saved)
	var after: Dictionary={}
	_snapshot("user://",after)
	check(after.keys()==saved.keys() and after.values()==saved.values(),"user:// is restored for the next suites")

func _series_run() -> void:
	var QA=load("res://tests/qa_class_selection.gd")
	var world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	check(QA.enter_game(world),"Main class selection")
	world.player.set_physics_process(false)
	for _i: int in range(3):await process_frame
	var record: Dictionary=world._catalog_item_from_source_id("423")
	if record.is_empty():
		check(true,"no catalog weapon 423: series run skipped")
		world.queue_free()
		return
	var name_value: String=str(record.name)
	world._grant_playtest_catalog_variant("423",2)
	var ids: Array[String]=[]
	for id: String in world.item_instances:
		if str(world.item_instances[id].get("name",""))==name_value:ids.append(id)
	check(ids.size()>=2,"two physical weapons")
	if ids.size()<2:
		world.queue_free()
		return
	var scroll: String="무기 마법 주문서"
	world.inventory[scroll]=1
	var targets: Array=[name_value+"@@@"+ids[0],name_value+"@@@"+ids[1]]
	var result: Dictionary=world.attempt_enhancement_series(scroll,targets,3)
	if str(result.stop)=="refused" and int(result.rolls)==0:
		# A world that refuses the single roll here (e.g. a protected original
		# item save with the private pack) moves nothing in the series either.
		check(int(world.inventory.get(scroll,0))==1 and not world.enhancement_series_quiet,"a refused single roll: the series rolls nothing and keeps the scroll")
		world.queue_free()
		await process_frame
		return
	check(int(result.rolls)==1 and int(world.inventory.get(scroll,0))==0,"one scroll: exactly one roll: "+str(result))
	check(str(result.stop) in ["scroll","fail","destroy"],"the series stops in place (scroll / failure / destroyed): "+str(result.stop))
	check(int(world.item_instances.get(ids[1],{}).get("level",0))==0,"the second target was never rolled")
	check(not world.enhancement_series_quiet,"the single roll presents again after the series")
	world.inventory[scroll]=30
	var again: Dictionary=world.attempt_enhancement_series(scroll,[targets[1]],2)
	var level: int=int(world.item_instances.get(ids[1],{}).get("level",-1))
	check((str(again.stop)=="" and level>=2 and int(again.reached)==1) or str(again.stop) in ["fail","destroy"],"enough scrolls: the goal is reached or the first failure stops it: "+str(again))
	check(int(again.rolls)>=1 and 30-int(world.inventory.get(scroll,0))==int(again.rolls),"one scroll per roll, the single roll's own cost")
	world.queue_free()
	await process_frame

## With the original 523 pack: actual Main at 2000x897, two physical original
## 암령의 장갑 (#2802) at +0 and +3 and the original 갑옷 마법 주문서 (각인).
func _original_quote() -> void:
	root.size=Vector2i(2000,897)
	var world: Node=load("res://Main.tscn").instantiate()
	root.add_child(world)
	preload("res://tests/qa_class_selection.gd").enter_game(world)
	for i: int in range(600):
		await process_frame
		if world.current523_aden_source_active():break
	if not world.current523_aden_source_active():
		print("ENCHANT_MULTI original quote SKIPPED: run with --source523-pack=<root>")
		world.queue_free()
		await process_frame
		return
	world.save_timer=-100000
	world.gold=10000000
	var record: Dictionary=world.patch523_equipment.record("2802").duplicate(true)
	check(not record.is_empty(),"original equipment 2802 (암령의 장갑)")
	if record.is_empty():
		world.queue_free()
		return
	record["bless_state"]="normal"
	if record.get("source_m_native_item",false):record["source_bless_raw"]=1
	world.inventory[str(record.name)]=2
	var levels: Dictionary={"91001":0,"91002":3}
	for id: String in levels:
		world.item_instances[id]={"name":record.name,"record":record.duplicate(true),"level":levels[id],"element":"","element_level":0,"bless_state":"normal","source_bless_code":1}
	world.next_item_instance_id=91003
	var scroll: String="갑옷 마법 주문서 (각인)"
	world.inventory[scroll]=40
	world._sync_item_instances()
	var targets: Array=[str(record.name)+"@@@91001",str(record.name)+"@@@91002"]
	_quote_matches_single(world,scroll,targets)
	# Each further level is the single rule at that level: quote the +3 target
	# up to +5 and compare with the single page after setting it to +4.
	var to5: Dictionary=world.enhancement_series_quote(scroll,[targets[1]],5)
	var at3: Dictionary=world.enhancement_series_quote(scroll,[targets[1]],4)
	world.item_instances["91002"].level=4
	var at4: Dictionary=world.enhancement_series_quote(scroll,[targets[1]],5)
	check(int(to5.scrolls)==int(at3.scrolls)+int(at4.scrolls) and int(to5.cost)==int(at3.cost)+int(at4.cost) and int(to5.rolls)==2,"a two-level quote is the sum of the single rule at +3 and at +4: %s = %s + %s" % [str(to5),str(at3),str(at4)])
	world.queue_free()
	await process_frame

## The 다중 강화 quote is the single roll's own rule, level by level: the
## +0 -> +1 quote of one target is the single page's own scroll count and fee.
func _quote_matches_single(world: Node, scroll: String, targets: Array) -> void:
	var kind: String=world._scroll_kind(scroll)
	var listed: Array=world._enhancement_candidates(kind,world._scroll_mode(scroll),scroll)
	var entry: Dictionary={}
	for row: Variant in listed:
		if row is Dictionary and str(row.get("target_id",""))==str(targets[0]):entry=row
	if entry.is_empty():
		check(true,"the first weapon is not a candidate here: quote check skipped")
		return
	var level: int=int(entry.level)
	var one: Dictionary=world.enhancement_series_quote(scroll,[targets[0]],level+1)
	check(int(one.scrolls)==maxi(1,int(entry.count)) and int(one.cost)==int(entry.cost) and int(one.rolls)==1,"a one-level quote is the single page's scroll count and fee: %s vs %s" % [str(one),str([entry.count,entry.cost])])
	check(bool(one.unsafe)==(level>=int(entry.safe_level)),"the one-level quote is unsafe exactly when the single page shows 비안전 구간")
	var two: Dictionary=world.enhancement_series_quote(scroll,targets,level+2)
	var other: int=0
	for row: Variant in listed:
		if row is Dictionary and str(row.get("target_id",""))==str(targets[1]):other=int(row.level)
	check(int(two.rolls)==2+maxi(0,level+2-other) or not (two.blocked as Array).is_empty(),"two targets: one quoted roll per level to the goal: "+str(two))
	check(int(two.scrolls)>=int(two.rolls) and int(two.cost)>=0,"every quoted roll needs at least one scroll")
	check(world.enhancement_series_quote(scroll,targets,0).rolls==0,"no goal: nothing quoted")
