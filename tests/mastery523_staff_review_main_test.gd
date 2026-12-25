extends "res://tests/source_inventory_controls_main_test.gd"
## Pinned Main integration using freshly isolated 523 profiles only.
const NATIVE=preload("res://tests/qa_native_grant.gd")
const STAFF=5
const RESULT=preload("res://scripts/ui/original_ui/source_mastery_point_result.gd")
var win: RefCounted
var rt: RefCounted

func result_marker() -> String:return "STAFF_REVIEW_RESULT"
func pack_part_ran(source: String) -> bool:return not source.is_empty()
func pack_part() -> String:return "staff lock, reset and purchase on installed original 523 Main"
func fallback() -> void:
	ck(RESULT.read_result("res://project.godot").is_empty(),"short file cannot present original purchase result")
func rows(member: String) -> Array:
	return win._scene.find_children("*","Node2D",true,false).filter(func(n: Node) -> bool:return n.get("source_member")==member)

func reveal(control: Control) -> bool:
	var p:=control.get_parent()
	while p!=null:
		if p is Control and p.clip_contents:
			var rect: Rect2=p.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,p.size)
			var at: Vector2=control.get_global_transform_with_canvas()*(control.size*0.5)
			if rect.has_point(at):return true
			var start:=rect.get_center()
			var delta:=Vector2(0,-rect.size.y*0.4) if at.y>rect.end.y else Vector2(-rect.size.x*0.4,0)
			for i: int in 5:
				var t:=InputEventScreenTouch.new()
				t.index=5;t.position=start;t.pressed=true;root.push_input(t,true)
				var d:=InputEventScreenDrag.new()
				d.index=5;d.position=start+delta;d.relative=delta;root.push_input(d,true)
				t=InputEventScreenTouch.new();t.index=5;t.position=start+delta;t.pressed=false;root.push_input(t,true)
				await frames()
				at=control.get_global_transform_with_canvas()*(control.size*0.5)
				if rect.has_point(at):return true
			return false
		p=p.get_parent()
	return true

func fixture() -> bool:
	var entry: Dictionary={"points":"592216256","options":[],"colors":{},"locks":{}}
	for level: int in range(1,7):
		for slot: int in [1,2]:
			for group: int in rt.core.options:
				var opt: Dictionary=rt.core.options[group][STAFF]
				if int(opt.level)!=level or int(opt.Slot)!=slot:continue
				if level==6 and slot==2 and group!=241:continue
				entry.options.append({"group_id":group})
				break
		var grade: int=int(rt.core.tables.MasteryGradeView[0].GradeID)
		entry.colors[str(level)]=[grade,grade,grade,grade]
		entry.locks[str(level)]=[false,false,false,false]
	rt.state.weapons["5"]=entry
	var material: int=int(rt.core.operations.point_purchase.material.ID)
	if not ck(not NATIVE.grant(w,material,1200).is_empty(),"actual receipted powder"):return false
	w.inventory[w.CURRENCY_DROP.DIAMOND]=2000
	w.gold=10000000
	w._update_hud()
	if not ck(rt.core.validate_state(rt.state).is_empty(),"fixture "+rt.core.validate_state(rt.state)):return false
	return ck(w._save_game(true)==OK,"fixture saved")

func exact(_archive: String) -> void:
	await QA.wait_for_aden_source(self,w)
	controller=h.original_main_ui_controller
	rt=w.weapon_mastery
	if not ck(rt.enabled and rt.core.source_mode=="original_tables","original mastery tables"):return
	if not fixture():return
	if not await tap(area(controller._menu_scene.source_nodes[37304]),"all menu"):return
	await frames()
	var tile: Control=h.workspace.find_child("MenuTile_weapon_mastery",true,false)
	if not ck(is_instance_valid(tile),"mastery tile"):return
	if not ck(await reveal(tile),"tile visible"):return
	if not await tap(tile,"mastery"):return
	await frames()
	win=controller.feature_window("weapon_mastery")
	if not ck(win!=null and win.is_open(),"original Mastery_All "+str(h.original_main_ui_status.get("weapon_mastery_window",{})).left(180)):return
	if win.selected!=STAFF:
		var weapon: Node=rows(win.WEAPON_ROW)[rt.core.levels.keys().find(STAFF)]
		var staff:=area(weapon.source_nodes[4912])
		if not ck(await reveal(staff),"staff in view") or not await tap(staff,"staff"):return
		await frames()
	if not ck(win.selected==STAFF and rows(win.OPTION_ROW).size()==6,"staff options selected"):return
	var opt: Node=rows(win.OPTION_ROW)[5]
	ck(opt.source_nodes[49520].get_meta("source_text").original_options.text=="마법 대미지" and opt.source_nodes[49180].get_meta("source_text").original_options.text=="+3","verified level six magic damage group 241")
	var lock:=area(opt.source_nodes[40036])
	if not ck(await reveal(lock),"sixth level in view") or not await tap(lock,"lock second numeric field"):return
	await frames()
	if not ck(locked(),"Lv6 magic damage value locked"):return
	if not await action("reset",10212,4,200):return
	if not await action("purchase",580,1682,400):return
	var gems: int=rt.balance(4)
	var powder: int=rt.balance(1682)
	w._load_game(true)
	ck(locked() and rt.balance(4)==gems and rt.balance(1682)==powder,"reload preserves locked value, currency and powder")

func locked() -> bool:
	var entry: Dictionary=rt.core.record(rt.state,5)
	return entry.locks.get("6",[])==[false,false,false,true] and entry.options.any(func(o: Dictionary)->bool:return int(o.group_id)==241)

func action(kind: String, offset: int, currency: int, cost: int) -> bool:
	var quote: Dictionary=rt.quote(kind,STAFF)
	if not ck(quote.ok and int(quote.charge.Cost)==cost and int(quote.charge.CurrencyID)==currency,"original charge "+kind+" "+str(quote.get("reason",""))):return false
	var before: Dictionary=rt.state.duplicate(true)
	var points:=int(rt.core.record(rt.state,5).points)
	var other: int=1682 if currency==4 else 4
	var other_funds: int=rt.balance(other)
	var funds: int=rt.balance(currency)
	var disk:=hash_file()
	var bag_before: Dictionary=w.inventory.duplicate(true)
	var rng_before: int=rt.reset_rng.state
	for choice: String in ["cancel","reject","accept"]:
		if not await tap(area(win._scene.source_nodes[offset]),kind+" "+choice):return false
		await frames()
		var dialog: Node=h.get_node_or_null("Root/TwilightConfirmation")
		if not ck(dialog!=null,"review "+kind):return false
		ck(dialog.get("_scene")!=null and dialog._scene.source_member=="UI/CommonUi/Common_MessageBox.csb","existing original common review")
		if choice=="reject":w.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary) -> Error:return ERR_CANT_CREATE
		var button: Control=dialog.cancel_button if choice=="cancel" else dialog.confirm_button
		if not await tap(button,"review "+choice):return false
		w.equipment_collections.test_save_writer=Callable()
		await frames()
		if choice!="accept":
			ck(not h.has_node("Root/TwilightConfirmation"),"cancel/refusal never shows a receipt")
			ck(disk==hash_file() and before==rt.state and bag_before==w.inventory and rt.reset_rng.state==rng_before,kind+" unchanged "+choice)
		else:
			ck(rt.balance(currency)==funds-cost and rt.balance(other)==other_funds and locked() and disk!=hash_file(),kind+" charge once, lock kept")
			if kind=="purchase":
				var delta:=int(rt.core.record(rt.state,5).points)-points
				ck(delta==250000,"actual original point increment")
				if not await receipt(delta):return false
			else:
				ck(not h.has_node("Root/TwilightConfirmation"),"reset is not a purchase")
				ck(win._roll!=null and win.close_probability() and win.is_open(),"the committed reset plays its roulette, which can be ended")
				w._load_game(true)
				ck(locked() and rt.balance(4)==funds-cost,"locked value and single charge restored after reset")
				if not win.is_open():return await reopen()
	return true

func reopen() -> bool:
	h.open_weapon_mastery()
	await frames()
	win=controller.feature_window("weapon_mastery")
	if not ck(win!=null and win.is_open(),"reopen original mastery"):return false
	if win.selected!=STAFF:
		var weapon: Node=rows(win.WEAPON_ROW)[rt.core.levels.keys().find(STAFF)]
		if not await tap(area(weapon.source_nodes[4912]),"reselect staff"):return false
		await frames()
	return ck(win.selected==STAFF,"staff after reload")

func receipt(delta: int) -> bool:
	var popup: Node=h.get_node_or_null("Root/TwilightConfirmation")
	if not ck(popup is RESULT,"committed point gain has authored result"):return false
	var scene: Node2D=popup._scene
	var nodes: Dictionary=scene.source_nodes
	ck(scene.source_member==RESULT.MEMBER and not nodes.has(26256),"editor maximum is never presented")
	ck(nodes[RESULT.TITLE].get_meta("source_text").original_options.text==rt.weapon_name(5),"staff name on original result")
	ck(nodes[RESULT.RESULT].get_meta("source_text").original_options.text=="숙련치 %s 획득!" % win._number(delta),"actual gain on original result")
	ck(nodes[RESULT.PROMPT].is_visible_in_tree() and nodes[RESULT.PROMPT].get_meta("source_rgba")[3]==255,"lit touch prompt")
	var disk:=hash_file()
	var before: Dictionary=rt.state.duplicate(true)
	if not await tap(area(nodes[RESULT.CLOSE]),"original result close"):return false
	await frames()
	return ck(not h.has_node("Root/TwilightConfirmation") and win.is_open() and disk==hash_file() and before==rt.state,"result closes without executing purchase again")
