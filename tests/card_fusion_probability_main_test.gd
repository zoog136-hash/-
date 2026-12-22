extends "res://tests/skill_merge_probability_main_test.gd"
## 카드 합성 확률 (변신, 마법인형, 성물): the original Common_Compose popup on
## actual Main, by touch at 2000x897 (메뉴 -> 카드 -> 합성 -> 합성 확률). Every
## material grade lists exactly the cards fuse() draws from with their shares;
## the ? beside 합성 시도 보상 lists the point rewards with their own weights.
## Looking spends, rolls and saves nothing. Without the pack only the draw rule
## and the share rows run.
## -- --capture-dir=<dir> saves screenshots (never commit them).
const FUSION=preload("res://scripts/ui/original_ui/source_main_card_fusion_window.gd")
const CARDS=preload("res://scripts/card_draw_fusion.gd")
const POINTS=preload("res://scripts/cards/source_fusion_points523.gd")
const MIX: String=FUSION.P+"Nd_CardMix/"
const HELP: String=FUSION.P+"Nd_Mileage/Btn_HelpBox"
const SIDEBAR: String=FUSION.P+"Nd_Tab/ListView_Class"
## The original deck IDs and BuffCardRuleMergeView GradeIDs of the materials.
const DECKS={"변신":1,"마법인형":2,"성물":98}
const GRADE_IDS={"일반":1,"고급":2,"희귀":3,"영웅":4,"전설":5,"신화":32}

func ck(ok: bool, note: String) -> bool:
	checks+=1
	if not ok:
		failures.append(note)
		printerr("CARD_FUSION_PROBABILITY_FAIL: ",note)
	return ok

func run() -> void:
	rule_checks()
	if not DEF.not_installed():
		snapshot_user("user://")
		for full: String in user_files:
			if full.get_file().begins_with("twilight_v20_save"):DirAccess.remove_absolute(full)
		await main_flow()
		if is_instance_valid(w):
			await release_world()
		restore_user("user://")
	print("CARD_FUSION_PROBABILITY_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},ran,"합성 확률 of the card fusion window on actual Main")))
	quit(0 if failures.is_empty() else 1)

## Every way to the character list closes the window first (메뉴, 설정). After
## that and without this test's own references nothing holds the window, its
## popup or the pack's pictures.
func release_world() -> void:
	var left: Dictionary={}
	if window!=null:
		left={"window":weakref(window),"popup":weakref(window._probability_popup),"controller":weakref(hud.original_main_ui_controller)}
		hud._close_workspace()
		await process_frame
	window=null
	hud=null
	w.queue_free()
	for frame: int in 2:await process_frame
	for name: String in left:ck(left[name].get_ref()==null,"the %s is gone with the World" % name)

func popup() -> RefCounted:
	return window._probability_popup

func list_path() -> String:
	return POPUP.LIST if popup().half==POPUP.INFO else POPUP.TRY_LIST

## The listed cards are the draw: seeded fusions give the card of that list which
## the two documented rolls (success, then one equal pick) point at. `rules` is
## this test's own instance; its duplicates are spent.
func draws_from_list(rules: RefCounted, category: String, grade: String, count: int, where: String) -> Dictionary:
	var before: int=rules.rng.state
	var target: Dictionary=FUSION.fusion_target(rules,category,grade)
	ck(rules.rng.state==before,"reading the target rolls nothing")
	if grade=="유일":
		ck(target.is_empty(),"유일 has no fusion")
		return target
	var cards: Array=target.cards
	var rows: Array=POPUP.card_shares(cards)
	ck(not rows.is_empty() and rows.size()==cards.size() and absf(total(rows)-100.0)<0.0000001,"%s %s %s: the shares of a success sum to 100%%" % [where,category,grade])
	var materials: Array=rules.pools[category][grade].filter(func(card: Dictionary) -> bool:return not rules.source_merge_blocked.has(category+":"+str(card.id)))
	if not ck(not materials.is_empty(),"%s %s %s: a material" % [where,category,grade]):return target
	var material: String=str(materials[0].id)
	rules.owned[category][material]=true
	rules.spare[category][material]=count*4
	var probe:=RandomNumberGenerator.new()
	var same: bool=true
	var wins: Dictionary={}
	for value: int in count:
		probe.seed=value
		rules.rng.seed=value
		var success: bool=probe.randi_range(0,9999)<int(target.chance)
		var pool: Array=cards if success else rules.pools[category][grade]
		var picked: String=str(pool[probe.randi_range(0,pool.size()-1)].id)
		var done: Dictionary=rules.fuse(category,grade)
		if not done.get("ok",false):
			same=false
			break
		same=same and done.success==success and done.result.id==picked and rules.rng.state==probe.state
		if success:wins[picked]=true
	ck(same and not wins.is_empty(),"%s %s %s: %d seeded fusions are two rolls into the listed cards" % [where,category,grade,count])
	return target

func rule_checks() -> void:
	var catalog: Dictionary={}
	for category: String in CARDS.CATEGORIES:
		catalog[category]=[]
		for grade: String in CARDS.GRADES:
			for i: int in 3+CARDS.GRADES.find(grade):catalog[category].append({"name":"%s %s %d" % [category,grade,i],"grade":grade,"sourceId":"%s%d" % [grade,i],"source_merge_out_disabled":i==1})
			catalog[category].append({"name":"대기","grade":grade,"sourceId":grade+"p","source_draw_pool_pending":true})
	var rules:=CARDS.new()
	rules.configure(catalog)
	for category: String in CARDS.CATEGORIES:
		for grade: String in CARDS.GRADES:
			var target: Dictionary=draws_from_list(rules,category,grade,60,"rule")
			if grade!="유일":ck(target.grade==CARDS.FUSION_NEXT[grade] and target.chance==CARDS.FUSION_WEIGHTS[grade] and target.cards.size()==3+CARDS.GRADES.find(target.grade),"%s %s: every drawable %s card, the cards barred as material too, no pending one" % [category,grade,target.grade])
	ck(FUSION.fusion_target(rules,"스킬","고급").is_empty() and FUSION.fusion_target(rules,"변신","없음").is_empty() and FUSION.fusion_target(null,"변신","고급").is_empty(),"unknown category and grade")
	var weighted: Array=POPUP.weighted_shares([{"record":{"name":"가","source_card_id":85},"chance":58000},{"record":{"name":"나"},"chance":942000}],POINTS.WEIGHT)
	ck(is_equal_approx(weighted[0].percent,5.8) and is_equal_approx(weighted[1].percent,94.2) and weighted[0].card_id==85,"the reward rows keep their own weights")
	ck(POPUP.chance_value(35.0)=="35" and POPUP.chance_value(100.0)=="100" and POPUP.chance_value(66.7)=="66.7","the chance as the sentence writes it")

func grade_button(value: String) -> Control:
	var list: Dictionary=window._list(window._scene,window._out,SIDEBAR)
	var rows: Array=list.content.get_children()
	# The last grades lie below the authored view.
	window._scroll_to(str(list.key),-9999.0 if FUSION.SIDEBAR.find(value)>4 else 0.0)
	for node: Node in rows[FUSION.SIDEBAR.find(value)].find_children("*","Node2D",true,false):
		if not node.has_meta("source_button"):continue
		var area: Control=node.get_meta("source_button")._input_area
		if is_instance_valid(area) and area.is_visible_in_tree():return area
	return null

func pick_grade(value: String) -> bool:
	var area: Control=grade_button(value)
	if not ck(area!=null,"grade row "+value):return false
	await process_frame
	await touch(centre(area))
	return ck(window.grade==value and window.filter_grade==value,"touching the grade row selects "+value)

func state() -> Dictionary:
	var cards: RefCounted=w.card_draw_fusion
	return {"cards":cards.export_state(),"rng":cards.rng.state,"gold":w.gold,"inventory":w.inventory.duplicate(true),"registered":window._registered.duplicate(),"save":FileAccess.get_sha256(w.save_path())}

func main_flow() -> void:
	root.size=Vector2i(2000,897)
	w=load("res://Main.tscn").instantiate()
	root.add_child(w)
	w.save_timer=-100000
	if not ck(QA.enter_game(w,"마법사"),"actual mage Main"):return
	await process_frame
	quiet_field()
	hud=w.hud
	# The 메뉴 tile of the category, then the window's own 합성 tab.
	hud.toggle_menu()
	for frame: int in 3:await process_frame
	var tile: Control=hud.workspace.find_child("MenuTile_변신",true,false)
	if not ck(is_instance_valid(tile) and tile.is_visible_in_tree(),"the 변신 menu tile"):return
	hud.menu_scroll_view.ensure_control_visible(tile)
	await process_frame
	await touch(centre(tile))
	await process_frame
	hud.open_card_fusion("변신")
	window=hud.original_main_ui_controller.feature_window("card_fusion")
	if not ck(window!=null and window.is_open(),"the original card fusion window"):return
	ran=true
	# The game's own cards, in an instance of their own.
	var real:=CARDS.new()
	real.configure(w.catalog_db)
	for category: String in CARDS.CATEGORIES:
		for grade: String in CARDS.GRADES:
			var target: Dictionary=draws_from_list(real,category,grade,400,"real")
			ck(target.get("cards",[]).map(func(card: Dictionary) -> String:return card.id)==FUSION.fusion_target(w.card_draw_fusion,category,grade).get("cards",[]).map(func(card: Dictionary) -> String:return card.id),"%s %s: the running game lists the same cards" % [category,grade])
	var before: Dictionary=state()
	for category: String in CARDS.CATEGORIES:
		if category!="변신":hud.open_card_fusion(category)
		await process_frame
		if not ck(window.is_open() and window.category==category,"the fusion window of "+category):return
		for index: int in CARDS.GRADES.size():await check_card_grade(category,CARDS.GRADES[index],index)
		await check_rewards(category)
	ck(state()==before,"looking at every category and grade spends, rolls and saves nothing")
	await leaks()
	ck(state()==before,"ten more looks change nothing")
	await parent_changes()
	await sentences()
	await fusion_still_works()

func check_card_grade(category: String, value: String, index: int) -> void:
	var name: String=category+" "+value
	if not await pick_grade(value):return
	hud.message_label.text=""
	var started: int=Time.get_ticks_usec()
	if not await press(window,MIX+"Btn_Probability"):return
	if value=="유일":
		var refusal: String=str(DEF.row("UITextData_Korean",49708).Description)
		ck(not popup_open() and shown()==refusal and refusal=="해당 등급은 합성할 수 없습니다.","유일 answers with the client's sentence: "+shown())
		return
	if not ck(popup_open() and popup().half==POPUP.INFO,name+": 합성 확률 opens the original popup"):return
	evidence["open_frames_ms_"+name]=snappedf((Time.get_ticks_usec()-started)/1000.0,0.1)
	evidence["nodes_"+name]=popup()._scene.find_children("*","",true,false).size()
	var merge: Array=DEF.rows("BuffCardRuleMergeView").filter(func(row: Dictionary) -> bool:return row.BuffCardDeckID==DECKS[category] and row.GradeID==GRADE_IDS[value])
	var sentence: String=str(DEF.row("UITextData_Korean",49984).Description).replace("{0}",str(CARDS.FUSION_WEIGHTS[value]/100))
	ck(bound_text(POPUP.CHANCE)==sentence and merge.size()==1 and int(merge[0].SuccessProbability)==CARDS.FUSION_WEIGHTS[value]*100,name+": the game's own chance, also the original rule's: "+bound_text(POPUP.CHANCE))
	ck(shown()=="",name+": no message line beside the popup")
	ck(gauges_shown()==0,name+": no point gauge under the red notice")
	ck(not popup()._locate(popup()._scene,popup()._out,"Nd_TryInfo/Label_Title").get("ok",false) and bound_text("Nd_Info/Label_Title")==DEF.row("UITextData_Korean",53924).Description,name+": one half at a time")
	var pool: Array=FUSION.fusion_target(w.card_draw_fusion,category,value).cards
	ck(popup().rows.map(func(row: Dictionary) -> int:return row.card_id)==pool.map(func(card: Dictionary) -> int:return int(card.record.get("source_card_id",0))),"%s: the rows are the %d cards fuse() draws from" % [name,pool.size()])
	ck(absf(total(popup().rows)-100.0)<0.0000001 and popup().rows.all(func(row: Dictionary) -> bool:return is_equal_approx(row.percent,100.0/pool.size())),name+": equal shares, 100% together")
	evidence["cards_"+name]=pool.size()
	var first: Array=list_rows()
	ck(text(label(first[0],"Label_Class"))=="[%s]" % value and text(label(first[0],"Label"))==DEF.row("UITextData_Korean",54064).Description and first[0].find_child("Panel_TryInfo",true,false)==null,name+": the title row")
	ck(first.size()==mini(13,pool.size()+1),"%s: only the rows in view are mounted: %d of %d" % [name,first.size(),pool.size()+1])
	await capture("info_%s_%d" % [category,index])
	await scroll_all(name)
	await capture("info_end_%s_%d" % [category,index])
	await block_and_close(name,index%2==0)

## Drags through the whole list by touch and reads every row that came by.
func scroll_all(name: String) -> void:
	var view: Dictionary=popup()._scrolls[list_key()]
	var lines: Array=view.rows
	var seen: Dictionary={}
	# The list follows the finger one to one, both ways.
	if float(view.min)<=-200.0:
		var scale: float=((view.content as Node2D).get_parent() as Node2D).get_global_transform_with_canvas().get_scale().y
		for step: Array in [[-60.0,-60.0],[-120.0,-180.0],[45.0,-135.0],[135.0,0.0]]:
			await drag(step[0]*scale)
			ck(absf(float(view.value)-step[1])<0.5,"%s: a finger move of %s puts the list at %s: %s" % [name,step[0],step[1],view.value])
	for step: int in 60:
		for i: int in view.mounted:
			if seen.has(i):continue
			var row: Node=view.mounted[i]
			if lines[i].has("grade_name"):
				seen[i]=text(label(row,"Label_Class"))=="[%s]" % lines[i].grade_name
				continue
			var card: Node=label(row,"Label")
			var tint: Array=GRADE_FX.name_rgb(lines[i])
			seen[i]=text(card)==lines[i].name and text(label(row,"Label_Probability"))=="%.5f%%" % lines[i].percent and tint.size()==3 and card.get_meta("source_rgba").slice(0,3).map(func(v: Variant) -> int:return int(v))==tint
		if is_equal_approx(view.value,view.min):break
		await drag(-280.0)
	ck(is_equal_approx(view.value,view.min) and seen.size()==lines.size() and not seen.values().has(false),"%s: dragged to the last row; every name, share and grade colour is its card's: %d of %d" % [name,seen.size(),lines.size()])
	ck(view.mounted.size()<=20,"%s: rows out of view are freed: %d" % [name,view.mounted.size()])
	# The last row ends on the list's lower edge, the rows follow without a gap.
	var last: Node2D=view.mounted.get(lines.size()-1)
	if ck(last!=null,name+": the last row is mounted") and float(view.min)<0.0:
		var bottom: float=last.position.y+float(view.value)+float(view.extent.y)*0.5
		ck(absf(bottom)<1.0,"%s: the last row ends at the lower edge: %.2f" % [name,bottom])

func block_and_close(name: String, by_button: bool) -> void:
	var held: Array=[window.category,window.grade,window.filter_grade,window._registered.duplicate(),window._scene]
	var points: Array[Vector2]=[Vector2(6,6),Vector2(1990,890)]
	for suffix: String in ["Nd_TopMenu/Btn_Close","Nd_Change_Tab/Btn_Collection_Off",MIX+"Btn_Auto",MIX+"Btn_Merge",MIX+"Btn_Probability",MIX+"Nd_TabMenu/Btn_Fixed_Off",HELP]:
		var area: Control=area_of(window,suffix)
		if ck(is_instance_valid(area),"the window behind has "+suffix):points.append(centre(area))
	# The popup's own 385 x 538 panel covers some of those controls.
	var panel:=Rect2(-192.5,-274.0,385.0,538.0)
	var scene: Node2D=popup()._scene
	points=points.filter(func(point: Vector2) -> bool:return not panel.has_point(scene.get_global_transform_with_canvas().affine_inverse()*point))
	ck(points.size()>=6,name+": points beside the popup: %d" % points.size())
	for point: Vector2 in points:await touch(point)
	ck(window.is_open() and popup_open() and popup()._scene==scene and held==[window.category,window.grade,window.filter_grade,window._registered,window._scene] and shown()=="",name+": no touch reaches the window behind "+shown())
	if by_button:await press(popup(),"Btn_Cancel")
	else:await back_key()
	ck(not popup_open() and window.is_open() and window.grade==held[1] and hud.active_section=="card_fusion",name+": only the popup closes")
	ck(gauges_shown()==3,name+": the point gauges are back")

func gauges_shown() -> int:
	var count: int=0
	for index: int in 4:
		var located: Dictionary=window._locate(window._scene,window._out,FUSION.P+"Nd_Mileage/Nd_Gauge_0%d" % (index+1))
		if located.get("ok",false) and (located.player.source_nodes.get(located.offset) as CanvasItem).is_visible_in_tree():count+=1
	return count

## The ? beside 합성 시도 보상: one title per reward the game pays, its cards and
## weights those of claim_source_fusion_reward's draw.
func check_rewards(category: String) -> void:
	hud.message_label.text=""
	var started: int=Time.get_ticks_usec()
	if not await press(window,HELP):return
	evidence["open_frames_ms_reward_"+category]=snappedf((Time.get_ticks_usec()-started)/1000.0,0.1)
	if not ck(popup_open() and popup().half==POPUP.TRY and shown()=="",category+": the reward half opens without a message"):return
	ck(bound_text("Nd_TryInfo/Label_Title")=="합성 시도 보상 확률" and bound_text("Nd_TryInfo/Panel_Detail/Label")=="합성 시도 보상 확률 상세" and not popup()._locate(popup()._scene,popup()._out,POPUP.CHANCE).get("ok",false),category+": the authored titles, no success sentence")
	var sections: Array=popup().sections
	if not ck(sections.size()==3,category+": the three original point grades"):return
	for i: int in 3:
		var grade: String=CARDS.ORIGINAL_POINT_GRADES[i]
		var reward: Dictionary=POINTS.reward(w,category,grade)
		var rows: Array=sections[i].rows
		ck(sections[i].grade_name==CARDS.FUSION_NEXT[grade] and rows.size()==reward.draw.size() and absf(total(rows)-100.0)<0.0000001,"%s %s: %d reward cards of the next grade sum to 100%%" % [category,grade,rows.size()])
		var at: int=0
		var same: bool=true
		for k: int in rows.size():
			var weight: int=roundi(rows[k].percent*10000.0)
			same=same and POINTS.choose(reward.draw,at).source_id==rows[k].card_id and POINTS.choose(reward.draw,at+weight-1).source_id==rows[k].card_id
			at+=weight
		ck(same and at==POINTS.WEIGHT,"%s %s: each share is the claim's own interval" % [category,grade])
		evidence["reward_cards_%s_%s" % [category,grade]]=rows.size()
	var title: Node=list_rows()[0]
	ck(text(label(title,"Label"))==DEF.row("UITextData_Korean",54074).Description and title.find_child("Panel",true,false)==null,category+": the reward title row")
	await capture("reward_"+category)
	await scroll_all(category+" 보상")
	await capture("reward_end_"+category)
	await block_and_close(category+" 보상",category!="성물")

func leaks() -> void:
	window._select_filter("고급")
	var counts: Array=[]
	var ms: Array=[]
	for cycle: int in 11:
		var started: int=Time.get_ticks_usec()
		if cycle%3==2:window._help()
		else:window._probability()
		ms.append(snappedf((Time.get_ticks_usec()-started)/1000.0,0.1))
		if not ck(popup_open(),"cycle %d opens" % cycle):return
		await process_frame
		await drag(-280.0)
		if cycle%2==0:await press(popup(),"Btn_Cancel")
		else:await back_key()
		for frame: int in 2:await process_frame
		ck(not popup_open() and window.is_open(),"cycle %d closes" % cycle)
		# The window behind draws its background particles on its own.
		counts.append([window._parent.get_ref().find_children("*","",true,false).size()-window._scene.find_children("*","",true,false).size(),int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))])
	ck(counts[10]==counts[0],"ten open / close cycles leave no node: "+str(counts))
	evidence["reopen_ms"]=ms

## A refresh, a covering result and a close of the window take the popup along.
func parent_changes() -> void:
	window._probability()
	ck(popup_open(),"open before the refresh")
	hud.original_main_ui_controller.refresh_feature_window("card_fusion")
	ck(not popup_open() and window.is_open() and gauges_shown()==3,"a refresh of the window closes the popup")
	window._probability()
	hud._close_workspace()
	await process_frame
	ck(not popup_open() and not window.is_open(),"closing the workspace closes the popup too")

## The window's own sentences are the client's rows, by touch: no material yet,
## nothing to register, and too few left of the registered cards.
func sentences() -> void:
	var cards: RefCounted=w.card_draw_fusion
	hud.open_card_fusion("변신")
	for frame: int in 2:await process_frame
	if not await pick_grade("고급"):return
	var tip: Dictionary=window._locate(window._scene,window._out,MIX+"Label_Tip")
	var tip_text: String=text(tip.player.source_nodes[tip.offset]) if tip.get("ok",false) else "(missing)"
	ck(tip_text=="오른쪽 카드를 선택해 주세요.","the tip without cards: "+tip_text)
	hud.message_label.text=""
	await press(window,MIX+"Btn_Merge")
	ck(shown()=="카드 등록 시 합성을 할 수 있습니다." and hud.get_node_or_null("Root/TwilightConfirmation")==null,"합 성 without a registered card: "+shown())
	hud.message_label.text=""
	await press(window,MIX+"Btn_Auto")
	ck(shown()=="자동 등록할 카드가 없습니다." and shown()==str(DEF.row("UITextData_Korean",21243).Description),"자동 등록 without a duplicate: "+shown())
	var material: String=str(cards.pools["변신"]["고급"].filter(func(card: Dictionary) -> bool:return FUSION._eligible(card.record))[0].id)
	cards.owned["변신"][material]=true
	cards.spare["변신"][material]=4
	w._update_hud()
	await press(window,MIX+"Btn_Auto")
	if not ck(window._registered.size()==4,"four duplicates registered"):return
	cards.spare["변신"][material]=3
	w._update_hud()
	hud.original_main_ui_controller.refresh_feature_window("card_fusion")
	await process_frame
	ck(window._registered.size()==3,"the registration follows the cards left: %d" % window._registered.size())
	hud.message_label.text=""
	await press(window,MIX+"Btn_Merge")
	ck(shown()=="합성에 필요한 재료가 부족합니다." and shown()==str(DEF.row("UIErrorTextData_Korean",30078).Description) and hud.get_node_or_null("Root/TwilightConfirmation")==null and cards.spare["변신"][material]==3,"합 성 with a card gone since: "+shown())
	cards.spare["변신"].erase(material)
	hud._close_workspace()
	await process_frame

## Registered cards stay, and the fusion gives the listed card it rolls.
func fusion_still_works() -> void:
	var cards: RefCounted=w.card_draw_fusion
	for category: String in CARDS.CATEGORIES:
		var pool: Array=FUSION.fusion_target(cards,category,"고급").cards
		var material: Dictionary=cards.pools[category]["고급"].filter(func(card: Dictionary) -> bool:return FUSION._eligible(card.record))[0]
		cards.owned[category][material.id]=true
		cards.spare[category][material.id]=4
		w._update_hud()
		hud.open_card_fusion(category)
		for frame: int in 2:await process_frame
		if not await pick_grade("고급"):return
		if not await press(window,MIX+"Btn_Auto"):return
		if not ck(window._registered.size()==4,category+": four duplicates registered"):return
		await press(window,MIX+"Btn_Probability")
		ck(popup_open(),category+": the popup opens over registered cards")
		var listed: Array=popup().rows.map(func(row: Dictionary) -> int:return row.card_id)
		await press(popup(),"Btn_Cancel")
		ck(window._registered.size()==4 and cards.spare[category][material.id]==4,category+": the registered cards stay")
		var wanted: int=pool.size()-1
		for value: int in range(1,200000):
			cards.rng.seed=value
			var start: int=cards.rng.state
			var hit: bool=cards.rng.randi_range(0,9999)<CARDS.FUSION_WEIGHTS["고급"] and cards.rng.randi_range(0,pool.size()-1)==wanted
			cards.rng.state=start
			if hit:break
		var before: int=cards.total_count(category,pool[wanted].id)
		await press(window,MIX+"Btn_Merge")
		ck(hud.get_node_or_null("Root/TwilightConfirmation")!=null,category+": 합 성 still asks")
		await answer(true)
		ck(cards.total_count(category,pool[wanted].id)==before+1 and listed[wanted]==int(pool[wanted].record.source_card_id) and int(cards.spare[category].get(material.id,0))==0,category+": the fusion gives the last listed card and spends four")
		for frame: int in 3:await process_frame
		var reveal: RefCounted=hud.original_main_ui_controller.feature_window("fusion_result")
		if not ck(reveal!=null and reveal.is_open() and not popup_open(),category+": the result covers the window"):return
		await press(reveal,"Nd_TopMenu/Btn_Close")
		ck(not reveal.is_open() and window.is_open(),category+": back on the fusion window")
