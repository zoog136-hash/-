extends "res://tests/quickslot_register523_main_test.gd"
## RenewalHUD.confirm_action with a count (maximum > 0) or a payment row,
## while the original UI is in use, opens the original 523 scenes instead of
## the TWILIGHT dialog (renewal_confirmation.gd): the HUD's checked keypad
## UI/CommonUi/Common_Calculator.csb, then UI/CommonUi/Common_MessageBox.csb
## with the caller's title and body (source_main_quantity_review.gd).
## Pack-free: confirm_action keeps the TWILIGHT dialog (SpinBox 1..maximum,
## callback(count)) and the plain confirmation keeps its path.
## Actual Main with the private UI pack (--source523-pack):
## - each changed call site's arguments (sell, card fusion, ground drop,
##   delete, warehouse deposit/withdraw, a single-item warehouse move, shop
##   buy and mastery payment rows) opens the original keypad / box with the
##   original button strings and the caller's text; real screen taps on the
##   original buttons give the callback the same count as the TWILIGHT
##   dialog given the same input (a digit, MAX, an over-maximum entry), and
##   취소 on either step calls nothing in both;
## - refusals: without the keypad member nothing opens and nothing is called
##   (the original-only rule), a keypad of another flow is never taken over,
##   and a second request while one is open returns the open one;
## - saves: buy (the shop panel's real purchase), sell, warehouse deposit and
##   withdraw from the same saved state (transaction RNG put back) give save
##   files through the TWILIGHT dialog and through the original scenes that
##   are identical except the named TIME_FIELDS; items, counts, currency and
##   storage are identical.
## With a GL display (xvfb-run) also: the keypad and the box drawn in Main
## against the same original CSB drawn alone at the same place (whole-frame
## pixel difference, frozen frame), and the TWILIGHT dialog for reference.
## `-- --quantity-review-capture-dir=<dir>` writes those frames as PNG (they
## hold original pack pixels: keep them out of the repository).
const POPUP=preload("res://scripts/ui/original_ui/source_main_drop_popup.gd")
const TREE=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const KIT=preload("res://scripts/ui/original_ui/source_main_window_kit.gd")
const REVIEW_PACK=preload("res://scripts/ui/original_ui/source_awakening_result_pack.gd")
const LEGACY=preload("res://scripts/ui/renewal_confirmation.gd")
const QUANTITY=preload("res://scripts/ui/original_ui/source_main_quantity_review.gd")
const RELEASE_TEXT=preload("res://scripts/ui/release_text.gd")
const IDENTITY=preload("res://scripts/ui/source523_item_identity.gd")
const SUPPLY=preload("res://scripts/loot/patch523_item_inventory.gd")
const CATALOG=preload("res://scripts/shop/source523_shop_catalog.gd")
const POTION:=233
const PRODUCT:=1381
const CLOCK:=1796000000
const DELTA: float=12.0/255.0
## Save fields the world writes from the wall clock or the elapsed play time.
const TIME_FIELDS: Array[String]=["/ainhasad_state/last_regen_at","/original_monster_world/game_seconds","/source_item_regen_elapsed","/unconfirmed523/domains/jade_grail/latest_at"]
var world: Node
var hud: Node
var controller: Node
var capture_dir: String=""
var received: Array=[]

func check(condition: bool, label: String) -> bool:
	checks+=1
	if not condition:
		failures.append(label)
		printerr("QUANTITY_REVIEW_ORIGINAL_FAIL: ",label)
	return condition

func recorder() -> Callable:
	return func(count: int=1) -> void: received.append(count)

func current() -> Node:
	return hud.get_node_or_null("Root/TwilightConfirmation")

func finish_review(mounted: bool) -> void:
	var result: Dictionary={"checks":checks,"failures":failures,"mounted":mounted,"evidence":evidence}
	result=PRESENCE.partial(result,mounted,"original keypad and message box on actual Main")
	if mounted:result=PRESENCE.partial(result,DisplayServer.get_name()!="headless","GL capture against the original CSB drawn alone","a GL display (xvfb-run)")
	print("QUANTITY_REVIEW_ORIGINAL_RESULT ",JSON.stringify(result))
	if is_instance_valid(world):world.queue_free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)

## --- Pack-free: the TWILIGHT dialog is unchanged.
func pack_free_dialog() -> void:
	received.clear()
	var dialog: Control=hud.confirm_action("판매 수량","물약\n다음 화면에서 최종 판매 금액을 확인합니다","금액 확인",recorder(),5)
	check(dialog!=null and dialog.get_script()==LEGACY and dialog.quantity!=null and int(dialog.quantity.max_value)==5 and int(dialog.quantity.min_value)==1,"pack-free: the TWILIGHT dialog with SpinBox 1..5")
	if dialog==null or dialog.get_script()!=LEGACY:return
	dialog.quantity.value=3
	await frames(3)
	await tap(center(dialog.confirm_button))
	check(received==[3],"pack-free: callback(3) (%s)" % str(received))
	received.clear()
	dialog=hud.confirm_action("구매","결제 1","구매",recorder(),0,true)
	check(dialog!=null and dialog.get_script()==LEGACY and dialog.quantity==null,"pack-free: a payment row keeps the TWILIGHT dialog")
	if dialog!=null:
		await frames(3)
		await tap(center(dialog.cancel_button))
		check(received.is_empty() and current()==null,"pack-free: 취소 calls nothing")

## --- Original buttons.
func popup() -> RefCounted:
	return controller.drop_confirm_popup()

func popup_control(path: String) -> Control:
	var shown: RefCounted=popup()
	if shown==null or not shown.is_open():return null
	var located: Dictionary=TREE.locate(shown._scene,shown._out,path)
	if not located.get("ok",false):return null
	var node: Node=located.player.source_nodes[located.offset]
	return node.get_meta("source_button")._input_area if node.has_meta("source_button") else null

func popup_text(path: String) -> String:
	var shown: RefCounted=popup()
	if shown==null or not shown.is_open():return ""
	var located: Dictionary=TREE.locate(shown._scene,shown._out,path)
	if not located.get("ok",false):return ""
	var node: Node=located.player.source_nodes[located.offset]
	var label: Variant=node.get_meta("source_text") if node.has_meta("source_text") else null
	if label==null and node.has_meta("source_button"):label=node.get_meta("source_button").get("_title")
	if label==null:
		for child: Node in node.find_children("*","",true,false):
			if child.has_meta("source_text"):
				label=child.get_meta("source_text")
				break
	return str(label.original_options.get("text","")) if label!=null else ""

func press(control: Control, label: String) -> bool:
	if not check(is_instance_valid(control) and control.is_visible_in_tree(),"visible original button: "+label):return false
	var point: Vector2=center(control)
	if not check(root.get_visible_rect().has_point(point),"on-screen original button: "+label):return false
	await tap(point)
	return true

## Keypad input tokens: "0".."9", "MAX", "+", "-", "BACK".
func key_path(token: String) -> String:
	match token:
		"MAX":return "Btn_Max"
		"+":return "Btn_Plus"
		"-":return "Btn_Minus"
		"BACK":return "Btn_Back"
	return "Btn_No_"+token

## The SpinBox value the TWILIGHT dialog takes for the same input.
static func legacy_value(tokens: Array, maximum: int) -> int:
	var typed: String=""
	var value: int=1
	for token: String in tokens:
		if token=="MAX":
			value=maximum
			typed=str(value)
		elif token=="+":
			value=mini(value+1,maximum)
			typed=str(value)
		elif token=="-":
			value=maxi(value-1,1)
			typed=str(value)
		else:
			typed+=token
			value=clampi(int(typed),1,maximum)
	return value

## Opens the TWILIGHT dialog exactly as the code before this change did for a
## count or payment row (confirm_action went to it while the original UI was
## in use): the HUD's original UI controller is unset for that one call.
func open_legacy(opener: Callable) -> Control:
	var kept: Node=hud.original_main_ui_controller
	hud.original_main_ui_controller=null
	opener.call()
	hud.original_main_ui_controller=kept
	var dialog: Node=current()
	return dialog as Control if dialog!=null and dialog.get_script()==LEGACY else null

func legacy_answer(dialog: Control, tokens: Array, maximum: int, accept: bool) -> bool:
	if not check(dialog!=null,"TWILIGHT reference dialog opened"):return false
	if dialog.quantity!=null:dialog.quantity.value=legacy_value(tokens,maximum)
	# The reference is driven through its own handlers (its buttons are laid
	# out a frame later); the original scenes below get real screen taps.
	if accept:dialog._accept()
	else:dialog.dismiss()
	await frames(2)
	return check(current()==null or current().get_script()!=LEGACY,"TWILIGHT reference dialog closed")

## Answers an open original quantity review: keypad tokens, then 확 인 and
## the box's 확인 (accept) or a 취소 at `cancel_at` ("keypad" / "box").
## After a failed step: nothing of it stays open for the next one.
func cleanup() -> void:
	var open: Node=current()
	if open!=null and open.has_method("dismiss"):open.dismiss()
	if controller.drop_confirm_is_open():controller.close_drop_confirm()

## The count the last original box showed (-1 before one opens).
var box_count: int=-1

static func squeeze(text: String) -> String:
	return text.replace("\n","").replace(" ","")

func original_answer(tokens: Array, maximum: int, title: String, body: String, accept: bool, cancel_at: String="box", counted: Callable=Callable()) -> bool:
	var count: int=1
	box_count=-1
	if maximum>1:
		var shown: RefCounted=popup()
		if not check(shown!=null and shown.is_open() and shown.last_result.get("member","")==POPUP.KEYPAD and shown._operation=="quantity","original Common_Calculator opens for %s (%s)" % [title,str(shown.last_result if shown!=null else {}).left(300)]):
			cleanup()
			return false
		check(current()!=null and current().get_script()==QUANTITY,"the keypad holds the modal name")
		check(popup_text("Btn_Cancel")=="취 소" and popup_text("Btn_Select/Normal/Label")=="확 인" and popup_text("Btn_Max")=="MAX","original keypad strings 취 소 / 확 인 / MAX (%s / %s / %s)" % [popup_text("Btn_Cancel"),popup_text("Btn_Select/Normal/Label"),popup_text("Btn_Max")])
		for token: String in tokens:
			if not await press(popup_control(key_path(token)),"keypad "+token):return false
		check(shown.count()==legacy_value(tokens,maximum) and popup_text("Label_Volume")==str(shown.count()),"keypad shows the same count the SpinBox takes (%d)" % shown.count())
		if not accept and cancel_at=="keypad":
			if not await press(popup_control("Btn_Cancel"),"keypad 취 소"):return false
			await frames(2)
			return check(not shown.is_open() and current()==null,"keypad 취 소 closes everything")
		count=shown.count()
		if not await press(popup_control("Btn_Select"),"keypad 확 인"):return false
	var review: Node=current()
	if not check(review!=null and review.get("_scene")!=null and review._scene.source_member==REVIEW_PACK.REVIEW,"original Common_MessageBox follows for %s (%s)" % [title,str(review)]):
		cleanup()
		return false
	var shown_title: String=IDENTITY.clean_message(title)
	check(str(review._title_label.original_options.text)==shown_title or str(review._title_label.original_options.text).begins_with(shown_title+" ("),"box title is the caller's title (%s)" % str(review._title_label.original_options.text))
	var box_text: String="\n".join(review._pages)
	if maximum>0:
		# A count step: the box names the chosen count, never the instruction to choose it.
		var expected: String=IDENTITY.clean_message(RELEASE_TEXT.body(QUANTITY.counted_body(body,counted,count)))
		check(squeeze(box_text)==squeeze(expected),"%s: the box shows the chosen count (%s | expected %s)" % [title,box_text,expected])
		check(box_text.contains(str(count)) and not box_text.contains("선택하세요") and not box_text.contains("정하세요"),"%s: the box names %d and asks for no choice (%s)" % [title,count,box_text])
		box_count=count
	else:
		var first_line: String=IDENTITY.clean_message(body).split("\n")[0].strip_edges()
		check(first_line.is_empty() or squeeze(box_text).contains(squeeze(first_line.left(8))),"box body is the caller's body")
	check(str(review._action_label.original_options.text) in ["확인","다음"],"box button is the original 확인 (%s)" % str(review._action_label.original_options.text))
	if not accept:
		await tap(center(review.cancel_button))
		return check(current()==null,"box 취소 closes it")
	# A long body pages with 다음 before 확인, as the plain confirmation does.
	for page: int in range(8):
		var open: Node=current()
		if open==null:break
		await tap(center(open.confirm_button))
	return check(current()==null,"box 확인 closes it")

## --- The call sites whose confirm_action this change routes.
func call_sites(item: String) -> Array:
	var fusion: String="변신 영웅 중복 카드 2장을 소모하시겠습니까? 최초 획득 1장은 보존됩니다. 실패하면 같은 등급 카드 1장을 획득합니다.\n합성 횟수를 선택하세요 (최대 %d회 · 1회당 %d장)." % [3,2]
	return [
		{"site":"renewal_sell.gd:201 sell","title":"판매 수량","body":item+"\n다음 화면에서 최종 판매 금액을 확인합니다","action":"금액 확인","maximum":4,"counted":func(count: int) -> String: return QUANTITY.count_line(item,count)+"\n다음 화면에서 최종 판매 금액을 확인합니다"},
		{"site":"renewal_hud.gd card fusion","title":"카드 합성","body":fusion,"action":"합성","maximum":3,"counted":func(count: int) -> String: return "%s %s 합성 %d회 · 중복 카드 총 %d장\n%s" % ["변신","영웅",count,count*2,"최초 획득 1장은 보존됩니다. 실패하면 같은 등급 카드 1장을 획득합니다."]},
		{"site":"renewal_hud.gd confirm_ground_drop","title":"바닥에 내려놓기","body":"%s을(를) 바닥에 내려놓으시겠습니까?\n보유 %d개 중 내려놓을 수량을 정하세요." % [item,4],"action":"내려놓기","maximum":4,"counted":func(count: int) -> String: return "%s을(를) 바닥에 내려놓으시겠습니까?\n%s" % [item,QUANTITY.count_line(item,count)]},
		{"site":"renewal_hud.gd confirm_inventory_delete","title":"아이템 영구 삭제","body":"%s을(를) 영구 삭제하시겠습니까? 삭제한 아이템은 되돌릴 수 없습니다." % item,"action":"삭제","maximum":4,"counted":func(count: int) -> String: return "%s을(를) 영구 삭제하시겠습니까? 삭제한 아이템은 되돌릴 수 없습니다.\n%s" % [item,QUANTITY.count_line(item,count)]},
		{"site":"renewal_warehouse.gd:242 deposit","title":"창고 보관","body":item+"\n보관할 수량을 선택하세요","action":"보관","maximum":4,"counted":func(count: int) -> String: return QUANTITY.count_line(item,count)},
		{"site":"renewal_warehouse.gd:242 withdraw","title":"창고 찾기","body":item+"\n찾을 수량을 선택하세요","action":"찾기","maximum":99,"counted":func(count: int) -> String: return QUANTITY.count_line(item,count)},
		{"site":"renewal_warehouse.gd:242 single item","title":"창고 보관","body":item+"\n보관할 수량을 선택하세요","action":"보관","maximum":1,"counted":func(count: int) -> String: return QUANTITY.count_line(item,count)},
		{"site":"source523_shop_panel.gd:433 buy","title":"원본 상점 · 구매","body":"%s ×%d회\n차감: %s ×%s\n\n구매 재화를 차감하고 보관함 주문으로 저장합니다." % [item,1,"다이아","120"],"action":"구매","maximum":0,"payment":true},
		{"site":"mastery_view.gd:137 payment","title":"무기 숙련 초기화","body":"다이아 100\n잠기지 않은 종류·수치 슬롯의 색상과 수치를 원본 확률로 재결정합니다.","action":"실행","maximum":0,"payment":true},
	]

func site_parity(site: Dictionary) -> void:
	var maximum: int=int(site.maximum)
	var payment: bool=site.get("payment",false)
	var counted: Callable=site.get("counted",Callable())
	var scenarios: Array=[[["3"],true,"box"],[["MAX"],true,"box"],[["9","9","9"],true,"box"],[["2","+","-","+"],true,"box"],[["4"],false,"keypad"],[["2"],false,"box"]] if maximum>1 else [[[],true,"box"],[[],false,"box"]]
	var rows: Array=[]
	for scenario: Array in scenarios:
		var tokens: Array=scenario[0]
		var accept: bool=scenario[1]
		var cancel_at: String=scenario[2]
		received.clear()
		var legacy: Control=open_legacy(func() -> void: hud.confirm_action(site.title,site.body,site.action,recorder(),maximum,payment,counted))
		if not await legacy_answer(legacy,tokens,maximum,accept):return
		await frames(2)
		var before: Array=received.duplicate()
		received.clear()
		var opened: Control=hud.confirm_action(site.title,site.body,site.action,recorder(),maximum,payment,counted)
		if not check(opened!=null,"%s: confirm_action opens the original scenes (%s / %s)" % [site.site,str(hud.message_label.text),str(current())]):
			cleanup()
			return
		if not await original_answer(tokens,maximum,site.title,site.body,accept,cancel_at,counted):return
		await frames(2)
		if accept and maximum>0:check(received==[box_count],"%s %s: the callback gets the count the box showed (%d / %s)" % [site.site,str(tokens),box_count,str(received)])
		check(received==before,"%s %s accept=%s: the callback gets %s as with the TWILIGHT dialog (%s)" % [site.site,str(tokens),str(accept),str(before),str(received)])
		rows.append({"tokens":tokens,"accept":accept,"legacy":before,"original":received.duplicate(),"box_count":box_count})
	evidence["site "+site.site]=rows

func refusals(item: String) -> void:
	# Without the keypad member (an older UI add-on) nothing opens.
	received.clear()
	var scenes: Dictionary=controller._pack.manifest.scenes
	var keypad: Variant=scenes.get(POPUP.KEYPAD)
	var kept_popup: RefCounted=controller._drop_popup
	controller._drop_popup=null
	scenes.erase(POPUP.KEYPAD)
	var refused: Control=hud.confirm_action("창고 보관",item,"보관",recorder(),4)
	scenes[POPUP.KEYPAD]=keypad
	controller._drop_popup=kept_popup
	await frames(2)
	check(refused==null and current()==null and received.is_empty() and str(hud.message_label.text).contains("열 수 없습니다"),"missing keypad: refused with the original-window message, nothing called (%s)" % str(hud.message_label.text))
	# A keypad of another flow is never taken over.
	var other: Array=[]
	controller.try_open_quantity(5,func(count: int) -> void: other.append(count))
	refused=hud.confirm_action("창고 보관",item,"보관",recorder(),4)
	check(refused==null and popup().is_open() and popup()._on_confirm.is_valid(),"an open keypad of another flow is kept")
	controller.close_drop_confirm()
	await frames(2)
	check(other.is_empty() and received.is_empty(),"nothing called by the refusal")
	# A second request while one is open returns the open one.
	var first: Control=hud.confirm_action("창고 보관",item,"보관",recorder(),4)
	var second: Control=hud.confirm_action("창고 보관",item,"보관",recorder(),4)
	check(first!=null and first==second,"a second request returns the open confirmation")
	if first!=null:first.dismiss()
	await frames(2)
	check(current()==null and not popup().is_open() and received.is_empty(),"dismiss closes the keypad and calls nothing")
	# Esc on the keypad cancels, as on the TWILIGHT dialog.
	first=hud.confirm_action("창고 보관",item,"보관",recorder(),4)
	var key:=InputEventKey.new()
	key.keycode=KEY_ESCAPE
	key.pressed=true
	root.push_input(key)
	await frames(2)
	check(current()==null and not popup().is_open() and received.is_empty(),"Esc closes the keypad and calls nothing")

## --- Saves: the same action through both dialogs from the same saved state.
func bytes() -> PackedByteArray:
	return FileAccess.get_file_as_bytes(world.save_path())

func restore(saved: PackedByteArray) -> void:
	var file:=FileAccess.open(world.save_path(),FileAccess.WRITE)
	file.store_buffer(saved)
	file.close()
	world._load_game(true)
	await frames(3)

## One run of the action from `saved`: the save restored and reloaded, the
## transaction RNG put back to the saved stream (frames between the reload
## and the tap may draw from it), the dialog answered, the save written.
func run_once(saved: PackedByteArray, opener: Callable, legacy: bool, tokens: Array, maximum: int, title: String, body: String, counted: Callable=Callable()) -> PackedByteArray:
	await restore(saved)
	var stream: Dictionary=JSON.parse_string(saved.get_string_from_utf8()).get("patch523_transaction_rng",{})
	if not stream.is_empty():
		world.rng.seed=int(stream.seed)
		world.rng.state=int(stream.state)
	if legacy:
		if not await legacy_answer(open_legacy(opener),tokens,maximum,true):return PackedByteArray()
	else:
		opener.call()
		if not await original_answer(tokens,maximum,title,body,true,"box",counted):return PackedByteArray()
	await frames(4)
	world._save_game(true)
	return bytes()

## The saves through both dialogs are identical except TIME_FIELDS (the
## wall clock and the elapsed play time the world writes on every save; two
## runs through the TWILIGHT dialog alone differ there too: the control run,
## kept as evidence). Any other difference fails.
func compare(label: String, saved: PackedByteArray, opener: Callable, tokens: Array, maximum: int, title: String, body: String, counted: Callable=Callable()) -> void:
	var through_legacy: PackedByteArray=await run_once(saved,opener,true,tokens,maximum,title,body,counted)
	var through_original: PackedByteArray=await run_once(saved,opener,false,tokens,maximum,title,body,counted)
	var control: PackedByteArray=await run_once(saved,opener,true,tokens,maximum,title,body,counted)
	if not check(not through_legacy.is_empty() and not through_original.is_empty() and not control.is_empty(),"%s: all three runs saved" % label):return
	# A split stack gets a new physical ID from Crypto random bytes
	# (current523_native_stack.gd), different on every run: the original run's
	# new IDs are renamed to the TWILIGHT run's, matched by their content.
	var renamed: Dictionary=new_id_map(saved,through_legacy,through_original)
	if not renamed.is_empty():
		var text: String=through_original.get_string_from_utf8()
		for id: String in renamed:text=text.replace(id,str(renamed[id]))
		through_original=text.to_utf8_buffer()
	var parse: Callable=func(data: PackedByteArray) -> Variant: return JSON.parse_string(data.get_string_from_utf8())
	var noise: Array=diff_paths(parse.call(through_legacy),parse.call(control),"",[],false)
	var differs: Array=diff_paths(parse.call(through_legacy),parse.call(through_original),"",[],false)
	var outside: Array=differs.filter(func(path: String) -> bool: return not path in TIME_FIELDS)
	var row: Dictionary={"changed_by_action":through_legacy!=saved,"byte_identical":through_legacy==through_original,
		"legacy_sha256":_sha(through_legacy),"original_sha256":_sha(through_original),"control_sha256":_sha(control),"bytes":through_original.size(),
		"differs_at":differs,"control_differs_at":noise,"differs_outside_time_fields":outside,"random_new_ids_matched":renamed.size()}
	evidence["save "+label]=row
	check(through_legacy!=saved,"%s: the action changed the save" % label)
	check(outside.is_empty(),"%s: the saves through both dialogs are identical except the named time fields (%s)" % [label,str(row)])
	# Items, counts, currency and storage match exactly.
	var legacy_save: Dictionary=parse.call(through_legacy)
	var original_save: Dictionary=parse.call(through_original)
	for key: String in ["inventory","item_instances","next_item_instance_id","gold","warehouse","source_shop"]:
		check(legacy_save.get(key)==original_save.get(key),"%s: %s is identical" % [label,key])

## Paths (up to 64) where two parsed saves differ (with both values when
## `values`).
static func diff_paths(a: Variant, b: Variant, path: String, found: Array=[], values: bool=true) -> Array:
	if found.size()>=64:return found
	if a is Dictionary and b is Dictionary:
		var keys: Dictionary={}
		for key: Variant in a:keys[key]=true
		for key: Variant in b:keys[key]=true
		for key: Variant in keys:diff_paths(a.get(key),b.get(key),path+"/"+str(key),found,values)
	elif a is Array and b is Array and a.size()==b.size():
		for index: int in a.size():diff_paths(a[index],b[index],path+"/"+str(index),found,values)
	elif a!=b:
		found.append("%s: %s | %s" % [path,JSON.stringify(a).left(120),JSON.stringify(b).left(120)] if values else path)
	return found

## Physical IDs that `after` holds and `before` does not (bag and warehouse).
static func new_ids(before: Dictionary, after: Dictionary) -> Array:
	var found: Array=[]
	for path: Array in [["item_instances"],["warehouse","instances"]]:
		var old_rows: Variant=before.get(path[0],{}) if path.size()==1 else before.get(path[0],{}).get(path[1],{})
		var new_rows: Variant=after.get(path[0],{}) if path.size()==1 else after.get(path[0],{}).get(path[1],{})
		if not new_rows is Dictionary:continue
		for id: String in new_rows:
			# The row may name its own ID (receipts): compared without it.
			if not (old_rows is Dictionary and old_rows.has(id)):found.append([id,JSON.stringify(new_rows[id],"",true).replace(id,"<new>")])
	return found

## {original new ID: TWILIGHT-run new ID}, paired by identical content.
static func new_id_map(saved: PackedByteArray, legacy: PackedByteArray, original: PackedByteArray) -> Dictionary:
	var start: Variant=JSON.parse_string(saved.get_string_from_utf8())
	var a: Variant=JSON.parse_string(legacy.get_string_from_utf8())
	var b: Variant=JSON.parse_string(original.get_string_from_utf8())
	if not (start is Dictionary and a is Dictionary and b is Dictionary):return {}
	var mine: Array=new_ids(start,a)
	var theirs: Array=new_ids(start,b)
	var result: Dictionary={}
	for row: Array in theirs:
		for other: Array in mine:
			if other[1]==row[1] and not result.values().has(other[0]):
				if row[0]!=other[0]:result[row[0]]=other[0]
				break
	if result.size()<theirs.size():print("QUANTITY_REVIEW_NEW_IDS ",JSON.stringify({"twilight":mine,"original":theirs}).left(4000))
	return result

static func _sha(data: PackedByteArray) -> String:
	var context:=HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(data)
	return context.finish().hex_encode()

func instance_of(source: Dictionary) -> String:
	for candidate: String in source:
		if int(source[candidate].get("record",{}).get("source_item_class_id",0))==POTION:return candidate
	return ""

func saves() -> void:
	var potion: Dictionary=world.source_item_definition(POTION).get("native_record",{})
	if not check(not potion.is_empty(),"original potion definition"):return
	if world._catalog_item_from_source_id(str(potion.sourceId)).is_empty():
		world.catalog_db["아이템"].append(potion)
		world._index_catalog_item_sources()
	if not check(SUPPLY.commit(world,[{"item_class_id":POTION,"amount":6,"bless_raw":1,"enchant":0}],{"kind":"quantity_review_test"}),"six original potions owned"):return
	var uid: String=instance_of(world.item_instances)
	if not check(not uid.is_empty(),"the potion stock exists"):return
	var item: String=str(world.item_instances[uid].name)
	world.inventory["다이아"]=1000
	world.source_shop.bind_source(CATALOG.session())
	world.source_shop.test_clock=func() -> int: return CLOCK
	world._update_hud()
	# The world's own frame loops (AI, regeneration) draw from the transaction
	# RNG and move the clock between the taps; stop them for the comparison
	# (the HUD and the original UI keep processing input).
	world.set_process(false)
	world.set_physics_process(false)
	world.player.set_physics_process(false)
	world._save_game(true)
	var start: PackedByteArray=bytes()
	# Warehouse deposit (renewal_warehouse.gd:242's transfer callable).
	var line: Callable=func(count: int) -> String: return QUANTITY.count_line(item,count)
	var deposit: Callable=func() -> void: hud.confirm_action("창고 보관",item+"\n보관할 수량을 선택하세요","보관",func(amount: int) -> void: hud.warehouse_transfer_requested.emit(item,amount,"deposit",uid),4,false,line)
	await compare("warehouse deposit",start,deposit,["3"],4,"창고 보관",item+"\n보관할 수량을 선택하세요",line)
	# Withdraw from the state with three deposited.
	await restore(start)
	hud.warehouse_transfer_requested.emit(item,3,"deposit",uid)
	await frames(3)
	world._save_game(true)
	var deposited: PackedByteArray=bytes()
	var stored: String=instance_of(world.warehouse.instances)
	if check(not stored.is_empty(),"three potions are in the warehouse"):
		var withdraw: Callable=func() -> void: hud.confirm_action("창고 찾기",item+"\n찾을 수량을 선택하세요","찾기",func(amount: int) -> void: hud.warehouse_transfer_requested.emit(item,amount,"withdraw",stored),3,false,line)
		await compare("warehouse withdraw",deposited,withdraw,["MAX"],3,"창고 찾기",item+"\n찾을 수량을 선택하세요",line)
	# Sell (renewal_sell.gd:201's count goes to the world sale).
	var sale_line: Callable=func(count: int) -> String: return QUANTITY.count_line(item,count)+"\n다음 화면에서 최종 판매 금액을 확인합니다"
	var sell: Callable=func() -> void: hud.confirm_action("판매 수량",item+"\n다음 화면에서 최종 판매 금액을 확인합니다","금액 확인",func(count: int) -> void: hud.shop_sell_requested.emit(item,count,uid),6,false,sale_line)
	await compare("sell",start,sell,["2"],6,"판매 수량",item+"\n다음 화면에서 최종 판매 금액을 확인합니다",sale_line)
	# Buy: the shop panel's own purchase (source523_shop_panel.gd _act).
	await restore(start)
	world.source_shop.test_clock=func() -> int: return CLOCK
	hud.open_shop()
	await frames(3)
	var panel: Node=hud.shop_view.get("source523_panel") if is_instance_valid(hud.shop_view) else null
	if not check(panel!=null,"the shop's purchase panel exists"):return
	panel.all_definitions.button_pressed=true
	panel.search.text=str(PRODUCT)
	panel._filter()
	for index: int in range(panel.listing.item_count):
		if int(panel.listing.get_item_metadata(index))==PRODUCT:panel._select(index)
	await frames(2)
	if not check(not panel.purchase.disabled,"product %d can be bought" % PRODUCT):return
	world._save_game(true)
	var shop_start: PackedByteArray=bytes()
	var buy: Callable=func() -> void:
		panel.mode.select(0)
		panel._build_entries()
		panel.all_definitions.button_pressed=true
		panel.search.text=str(PRODUCT)
		panel._filter()
		for index: int in range(panel.listing.item_count):
			if int(panel.listing.get_item_metadata(index))==PRODUCT:panel._select(index)
		panel._act()
	await compare("buy",shop_start,buy,[],0,"원본 상점 · 구매","")
	hud._close_workspace()
	world.set_process(true)
	world.set_physics_process(true)
	world.player.set_physics_process(true)
	await frames(3)

## --- GL: the keypad and box in Main against the CSB alone.
func shot() -> Image:
	await RenderingServer.frame_post_draw
	var image: Image=root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image

static func differ(a: Image, b: Image) -> Dictionary:
	var changed: int=0
	var box:=Rect2i()
	for y: int in range(a.get_height()):
		for x: int in range(a.get_width()):
			var p: Color=a.get_pixel(x,y)
			var q: Color=b.get_pixel(x,y)
			if absf(p.r-q.r)>DELTA or absf(p.g-q.g)>DELTA or absf(p.b-q.b)>DELTA:
				changed+=1
				box=Rect2i(x,y,1,1) if box.size==Vector2i.ZERO else box.expand(Vector2i(x,y))
	return {"changed":changed,"total":a.get_width()*a.get_height(),"bbox":[box.position.x,box.position.y,box.size.x+1 if changed>0 else 0,box.size.y+1 if changed>0 else 0]}

func save_png(image: Image, name: String) -> void:
	if capture_dir.is_empty():return
	DirAccess.make_dir_recursive_absolute(capture_dir)
	image.save_png(capture_dir.path_join(name+".png"))

func freeze(on: bool) -> void:
	for node: Node in [world,hud]:
		node.process_mode=Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	paused=on

func layout() -> void:
	var item: String="체력 회복제"
	# The refusal step's message would lie over the frames.
	hud._clear_message()
	await frames(30)
	# One live frame (not frozen) to compare the frozen ones against.
	save_png(await shot(),"00_field_live")
	freeze(true)
	await frames(2)
	var empty: Image=await shot()
	save_png(empty,"00_field")
	freeze(false)
	# Before: the TWILIGHT dialog.
	var line: Callable=func(count: int) -> String: return QUANTITY.count_line(item,count)
	var legacy: Control=open_legacy(func() -> void: hud.confirm_action("창고 보관",item+"\n보관할 수량을 선택하세요","보관",recorder(),4,false,line))
	freeze(true)
	await frames(2)
	var before: Image=await shot()
	save_png(before,"01_before_twilight_dialog")
	freeze(false)
	if legacy!=null:legacy.dismiss()
	await frames(2)
	# After: the original keypad, then the original box.
	hud.confirm_action("창고 보관",item+"\n보관할 수량을 선택하세요","보관",recorder(),4,false,line)
	await frames(4)
	await press(popup_control("Btn_No_3"),"keypad 3")
	freeze(true)
	await frames(2)
	var keypad: Image=await shot()
	save_png(keypad,"02_after_original_keypad")
	# The same CSB alone at the same place (authored texts, same exclusions).
	var shown: RefCounted=popup()
	var out: Dictionary={}
	var alone: Dictionary=shown._tree.scene_of(POPUP.KEYPAD,{"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true}},out)
	var keypad_row: Dictionary={}
	if check(alone.get("ok",false),"Common_Calculator builds alone"):
		var scene: Node2D=alone.scene
		scene.position=shown._scene.position
		scene.z_index=shown._scene.z_index
		shown._scene.visible=false
		shown._scene.get_parent().add_child(scene)
		await process_frame
		var solo: Image=await shot()
		save_png(solo,"03_original_keypad_csb_alone")
		keypad_row=differ(keypad,solo)
		keypad_row["field_vs_main"]=differ(empty,keypad).changed
		scene.queue_free()
		shown._scene.visible=true
	evidence["gl keypad: Main vs CSB alone"]=keypad_row
	freeze(false)
	await press(popup_control("Btn_Select"),"keypad 확 인")
	await frames(4)
	var review: Node=current()
	freeze(true)
	await frames(2)
	var box: Image=await shot()
	save_png(box,"04_after_original_box")
	var box_row: Dictionary={}
	if check(review!=null and review.get("_scene")!=null,"the box is open for the capture"):
		var kit:=KIT.new()
		kit._pack=controller._awakening_review_pack
		var offsets: Dictionary={}
		var built: Dictionary=kit._scene_of(REVIEW_PACK.REVIEW,{},offsets)
		if check(built.get("ok",false),"Common_MessageBox builds alone"):
			var scene: Node2D=built.scene
			scene.scale=review._scene.scale
			scene.position=review._scene.position
			review._scene.visible=false
			review.add_child(scene)
			await process_frame
			var solo: Image=await shot()
			save_png(solo,"05_original_box_csb_alone")
			box_row=differ(box,solo)
			box_row["field_vs_main"]=differ(empty,box).changed
			scene.queue_free()
			review._scene.visible=true
	evidence["gl box: Main vs CSB alone"]=box_row
	evidence["gl before vs after keypad"]=differ(before,keypad).changed
	freeze(false)
	if review!=null:review.dismiss()
	await frames(2)
	# Only the texts the caller and the count set differ from the authored CSB.
	check(int(keypad_row.get("changed",-1))>=0 and int(keypad_row.get("changed",0))<int(keypad_row.get("field_vs_main",0)),"keypad: Main differs from the CSB alone in fewer pixels than the keypad covers (%s)" % str(keypad_row))
	check(int(box_row.get("changed",-1))>=0 and int(box_row.get("changed",0))<int(box_row.get("field_vs_main",0)),"box: Main differs from the CSB alone in fewer pixels than the box covers (%s)" % str(box_row))

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--quantity-review-capture-dir="):capture_dir=arg.trim_prefix("--quantity-review-capture-dir=")
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	if not check(QA.enter_game(world),"actual Main entry"):
		await finish_review(false)
		return
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	world.field_population.set_process(false)
	hud=world.hud
	controller=hud.get("original_main_ui_controller")
	var mounted: bool=is_instance_valid(controller) and controller.has_method("try_open_quantity") and controller.get("_pack")!=null
	if not mounted:
		await pack_free_dialog()
		await finish_review(false)
		return
	# The original keypad and box must be configured on this pack.
	received.clear()
	var probe: Control=hud.confirm_action("창고 보관","물약","보관",recorder(),2)
	if not check(probe!=null and probe.get_script()==QUANTITY,"the original quantity review opens (%s)" % str(hud.message_label.text)):
		await finish_review(true)
		return
	probe.dismiss()
	await frames(2)
	for site: Dictionary in call_sites("체력 회복제"):
		await site_parity(site)
	await refusals("체력 회복제")
	# The frames are taken before the save part: its reloads with the world's
	# own loops stopped leave the field's map chunks unstreamed (flat grey).
	if DisplayServer.get_name()!="headless":await layout()
	await saves()
	await finish_review(true)
