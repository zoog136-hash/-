extends "res://tests/original_ui_skills_books_complete_main_test.gd"
## Installed UI52 and a disposable user directory. No rolled spells or paid operations.
func run() -> void:
	if OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists("user://twilight_v20_save.json"):
		quit(2)
		return
	if check(not SOURCE.not_installed(),"installed source523 required"):
		root.size=Vector2i(2048,919)
		w=load("res://Main.tscn").instantiate()
		root.add_child(w)
		current_scene=w
		w.save_timer=-100000
		hud=w.hud
		if check(QA.enter_game(w,"기사"),"single character entry"):
			await frames(12)
			w.set_process(false)
			w.field_population.set_process(false)
			w.player.set_physics_process(false)
			w._clear_monsters()
			await exercise()
			check(checks>=33,"full installed UI exercise ran")
		w.queue_free()
		await frames(3)
	print("AWAKENING_INVOKE_LABEL_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func fingerprint() -> Array:
	return [FileAccess.get_sha256(w.save_path()),w.gold,w.skill_awakening.export_state().duplicate(true),
		w.card_draw_fusion.export_state().duplicate(true),w.rng.state,w.skill_awakening.selection_rng.state,w.card_draw_fusion.rng.state]

func exercise() -> void:
	var runtime: RefCounted=w.skill_awakening
	var core: RefCounted=runtime.core
	var id: String=""
	var spell: int=0
	for key: String in core.cards:
		var card: Dictionary=core.cards[key]
		if card.category!="변신" or int(card.source_card.GradeID)!=3 or not core.eligibility(key).ok:continue
		for row: Dictionary in core.candidates(key):
			var raw: Dictionary=row.source_spell
			if not core.fixed_damage_profile(row.spell_id).is_empty() and int(raw.TargettingTypeID)==2 and int(raw.TargetAreaRadius)==0:
				id=key
				spell=row.spell_id
				break
		if not id.is_empty():break
	if not check(not id.is_empty(),"eligible 523 rare transformation with supported spell"):return
	w.card_draw_fusion.owned["변신"][id]=true
	w.card_draw_fusion.spare["변신"][id]=2
	w.gold=100000000
	for level: int in [0,1,2,20]:
		var xp: int=int(core.profile(id,maxi(level,1)).experience_row.CumExp)-1
		if level==0:runtime.progress.cards.erase(id)
		else:runtime.progress.cards[id]={"spell_id":spell,"level":level,"experience":str(xp)}
		if not check(w._save_game(true)==OK,"save level "+str(level)):return
		var before:=fingerprint()
		hud.open_card_skill_awakening("변신",id)
		await frames(3)
		var page: RefCounted=hud.original_main_ui_controller.feature_window("card_awakening")
		if not check(page!=null and page.is_open(),"original awakening window"):return
		if not check(await tap_node(kit_node(page,page._tab_bar()+"/Btn_Exp_Off")) and page.tab=="exp","touch experience tab"):return
		var path: String=page.XL+"Label_Skill_Percent"
		var label: Node=kit_node(page,path)
		if level==0:
			check(not visible_node(label),"no saved skill hides the source placeholder")
		else:
			var expected: String={1:"발동 확률 1.0%",2:"발동 확률 1.1%",20:"발동 확률 7.0%"}[level]
			check(visible_node(label) and kit_text(page,path)==expected,"saved level "+str(level)+" "+kit_text(page,path))
			if level==1:
				check(await tap_node(kit_node(page,page.XC+"Btn_Use_All")) and page.material==id,"select a spare")
				check(kit_text(page,page.XL+"Panel_Exp_After/Label_Level")!="Lv.01","preview crosses a level")
				check(kit_text(page,path)==expected,"preview leaves current chance unchanged")
				check(await tap_node(kit_node(page,page.XL+"Btn_Production")),"review")
				var review: Node=hud.get_node_or_null("Root/TwilightConfirmation")
				if not check(is_instance_valid(review),"confirmation opens"):return
				await tap_node_control(review.cancel_button)
				check(kit_text(page,path)==expected,"cancel retains current chance")
		check(await tap_node(kit_node(page,"Btn_Close")) and not page.is_open(),"close")
		check(before==fingerprint(),"read and cancel preserve file, progression, cards, gold and RNG")
	# An incomplete source profile must not leave the previous rate visible.
	var key: String=core._invoke_key(1,3,20)
	var original: Dictionary=core.invokes[key]
	var saved:=fingerprint()
	core.invokes.erase(key)
	hud.open_card_skill_awakening("변신",id)
	await frames(3)
	var partial: RefCounted=hud.original_main_ui_controller.feature_window("card_awakening")
	if check(partial!=null and partial.is_open(),"open without this level's source row"):
		check(await tap_node(kit_node(partial,partial._tab_bar()+"/Btn_Exp_Off")) and partial.tab=="exp","open unsupported level")
		check(not visible_node(kit_node(partial,partial.XL+"Label_Skill_Percent")),"unsupported profile stays hidden")
		partial.close()
	core.invokes[key]=original
	check(saved==fingerprint(),"missing profile does not mutate the character")
