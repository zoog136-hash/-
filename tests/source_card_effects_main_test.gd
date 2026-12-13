extends "res://tests/source_card_keypad_main_test.gd"
## Run with the same installed UI and isolated single-character fixture.
func exercise(hud: Node, category: String) -> void:
	if not await press_source(hud,"_collection_requested"):return
	var view: RefCounted = hud.original_main_ui_controller.feature_window("card_collection")
	if not check(view!=null and view.is_open() and view.category==category,category+" collection"):return
	var before: int = view._filtered_rows.size()
	if not check(before>1,category+" rows available"):return
	for cancel in [true,false]:
		if not await press_source(view._scene,"_effect_filter"):return
		var picker=view._picker
		if not check(picker!=null and picker.is_open(),category+" original effect popup "+str(view.last_result).left(160)):return
		check(picker.choices.size()>2 and picker.choices.size()==picker.draft.size(),category+" initially all")
		if not await press_source(picker._scene,"_all"):return
		check(picker.draft.is_empty() and view._filtered_rows.size()==before,"nothing applied")
		for i in 2:
			var row=picker._scrolls[picker.LIST].mounted[i]
			if not await press_source(row,"_toggle"):return
			check(picker.draft.size()==i+1,"toggle one effect")
		var expected=picker.draft.keys()
		if cancel:
			await press_source(picker._scene,"_save")
			# Btn_Close spans the background. The list covers its center.
			var area=picker._scene.source_nodes[15468].get_meta("source_button")._input_area
			var point=Vector2(70.0,200.0)
			if not check(Rect2(Vector2.ZERO,area.size).has_point(area.get_global_transform_with_canvas().affine_inverse()*point),"inside close area "+str(point)):return
			await tap(point)
			check(not picker.is_open() and view.is_open() and view.effect_keys.is_empty() and view._filtered_rows.size()==before,"discard")
		else:
			await press_source(picker._scene,"_all")
			await press_source(picker._scene,"_load_saved")
			check(picker.draft.keys()==expected,"restore category selection")
			await press_source(picker._scene,"_confirm")
			check(not picker.is_open() and view.effect_keys==expected,"committed")
			var matches: Array=[]
			for row: Dictionary in view._rows:
				for effect: Dictionary in view._runtime().displayed_effects(row,true):
					if view.SourceUI.effect_identity(effect) in expected:
						matches.append(row.id)
						break
			check(matches.size()>0 and matches.size()<before and matches==view._filtered_rows.map(func(row):return row.id),"exact union")
			await press_source(view._scene,"_reset")
			check(view.effect_keys.is_empty() and view._filtered_rows.size()==before,"clear all")
	if "--collection-progress" in OS.get_cmdline_user_args():
		if not check(view.bookmarks().is_empty(),category+" starts without favorites"):return
		for index: int in [1,2,3,4,0]:
			if not await press_source(view._scene,"_cycle_state"):return
			check(view.state==index and view.effect_keys.is_empty(),category+" progress after effect reset "+str(index))
			if index==4:check(view._filtered_rows.is_empty(),category+" no favorites means no rows")
		check(view._filtered_rows.size()==before,category+" cycle restores the full book")
	await press_source(view._scene,"_close_requested")
	check(not view.is_open() and view._picker==null,"release filter")
