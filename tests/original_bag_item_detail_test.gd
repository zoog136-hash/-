extends SceneTree
## The selected bag item's information is the original bag tooltip
## (ToolTipScene Inventory_ToolTip_Layout = UI/ToolTip/ToolTip_HudType_Right.csb)
## when the UI pack admits it whole (user list 2026-11-26 #12: "아이템 상세
## UI 원본 아님"). Other callers (reward windows) keep ToolTip_CommonType, and
## a pack that scopes only the bag tooltip's name header keeps CommonType too.
## Always: the pack builder packs HudType_Right whole (minus the absent
## ToolTip_Popup_Info) before ToolTipScene, the bag/CommonType selection and
## the original node spec (name, values, 안전강화, 획득처, Btn_Close,
## unconnected side buttons out) through a capture tree.
## With TWILIGHT_SOURCE_UI (a pack built from this checkout): the real tooltip
## opens with its original info list rows, buttons and close.
##   godot --headless --path <repo> --script res://tests/original_bag_item_detail_test.gd
const TOOLTIP = preload("res://scripts/ui/original_ui/source_main_item_tooltip.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const PACK = preload("res://scripts/ui/original_ui/source_pack.gd")
const TREE = preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const OPTIONS = preload("res://scripts/ui/original_ui/source_item_option_rows.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("ORIGINAL_BAG_ITEM_DETAIL_FAIL: " + label)

func _initialize() -> void:
	builder_scope()
	routing_sources()
	capture_spec()
	_finish.call_deferred()

func _finish() -> void:
	real_pack()
	print("ORIGINAL_BAG_ITEM_DETAIL_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, evidence.get("real") is Dictionary, "real original bag tooltip from the installed UI pack")))
	quit(0 if failures.is_empty() else 1)

func builder_scope() -> void:
	# The Core stage copies only the game tree; a full checkout checks the builder.
	if not FileAccess.file_exists("res://tools/ui/build_client523_main_ui_pack.py"):
		evidence["builder"] = "builder not staged: checked on a full checkout"
		return
	var text: String = FileAccess.get_file_as_string("res://tools/ui/build_client523_main_ui_pack.py")
	check(text.contains("EARLY_WHOLE_SCOPES = [\n    (\"UI/ToolTip/ToolTip_HudType_Right.csb\", [688]),\n]"), "the builder packs the whole bag tooltip minus the absent ToolTip_Popup_Info")
	check(not text.contains("(\"UI/ToolTip/ToolTip_HudType_Right.csb\", [37228"), "the old name/lock-only node scope is gone")
	var early: int = text.find("for member, excluded in EARLY_WHOLE_SCOPES:\n        builder.node_scene")
	var nodes: int = text.find("for member, offsets in NODE_SCOPES:\n        builder.node_scene")
	check(early > 0 and nodes > early, "the bag tooltip is scoped before ToolTipScene mounts it")

func routing_sources() -> void:
	var hud: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_hud.gd")
	check(hud.contains("_item_tooltip.open(_coordinates,reference,title,item_class_id,grade_id,record,actions,_hud.get_ref(),_is_bag_selection(reference))"), "the HUD marks the bag's own selection")
	check(hud.contains("return inventory_is_open() and bag is Object and is_instance_valid(bag) and not reference.is_empty() and str(bag.get(\"selected_item\"))==reference"), "only the open bag's selected entry is a bag item")
	var text: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_item_tooltip.gd")
	check(not text.contains("Image.create") and not text.contains("draw_rect"), "no picture is drawn")
	check(TOOLTIP.DETAIL_MEMBER == "UI/ToolTip/ToolTip_HudType_Right.csb" and TOOLTIP.DETAIL_POSITION == Vector2(1008.0, -345.0), "the ToolTipScene Inventory_ToolTip_Layout member at its authored position")

class CaptureTree extends RefCounted:
	var spec: Dictionary
	var member: String
	func scene_of(shown: String, bindings: Dictionary, _out: Dictionary) -> Dictionary:
		spec = bindings
		member = shown
		return {"ok":false,"code":"capture_original_tooltip_spec"}

func capture_spec() -> void:
	var popup = TOOLTIP.new()
	var parent := Node2D.new()
	var capture := CaptureTree.new()
	popup._tree = capture
	var action := func() -> Dictionary: return {"ok":true}
	# A pack without the whole bag tooltip: CommonType even for the bag.
	popup._detail_available = false
	popup.open(parent, "held@@@1", "장검", 702, 0, {"small_damage":8,"large_damage":12}, {"acquisition":action}, null, true)
	check(capture.member == TOOLTIP.MEMBER, "a header-only pack keeps the common popup")
	check(capture.spec.get("Nd_Btn",{}).get("exclude",false), "the common popup has no registration without a bag action")
	popup.open(parent, "held@@@1", "장검", 702, 0, {}, {"registration":action}, null, true)
	check(capture.member == TOOLTIP.MEMBER and capture.spec.get("Nd_Btn/Registration_On/Button",{}).get("activate") == action, "the original common registration button binds the real bag action")
	check(capture.spec.get("Nd_Btn/Registration_Off",{}).get("exclude",false) and capture.spec.get("Nd_Btn/ItemDrop_On",{}).get("exclude",false), "unrelated common button states remain excluded")
	popup._detail_available = true
	popup.open(parent, "m523:item:702", "장검", 702, 0, {}, {"acquisition":action})
	check(capture.member == TOOLTIP.MEMBER, "a reward/other caller keeps the common popup")
	popup.open(parent, "held@@@1", "장검", 702, 0, {"small_damage":8,"large_damage":12}, {"acquisition":action,"delete":action}, null, true)
	var spec: Dictionary = capture.spec
	check(capture.member == TOOLTIP.DETAIL_MEMBER, "the selected bag item opens the original bag tooltip")
	check(spec.get("Title/Label",{}).get("text") == "장검", "original Title/Label carries the name")
	# With the original definitions the rows are the original tooltip option
	# lines (UIBonusTypeView); without them, the record's own values.
	var original_rows: Array = OPTIONS.rows(702)
	var first: Array = original_rows[0] if not original_rows.is_empty() else ["대미지", "8 / 12"]
	if not original_rows.is_empty():
		check(original_rows == [["작은 대상 대미지","8"],["큰 대상 대미지","12"]], "장검 #702 original option lines: " + str(original_rows))
		# 가이아의 격노 #461: every option its tooltip shows, in the original order
		# (DescPriority 1..4, then ItemBonus order; WeaponType, enchant
		# groups and ItemInvokeReplacementID have IsShowOnToolTip false).
		var gaia: Array = OPTIONS.rows(461)
		evidence["gaia_rows"] = gaia
		check(gaia == [["작은 대상 대미지","6"],["큰 대상 대미지","7"],["무기 명중","+22"],["추가 대미지","+33"],["DEX","+5"],["대미지 리덕션","+2"],["무기 손상 방지",""],["양손 무기",""],["관통 효과",""],["원거리 대미지 리덕션 무시","+12"],["원거리 회피력 무시","+5"],["스턴 적중","+10%"]], "#461 original option lines and order: " + str(gaia))
		# AC uses its "-" value prefix; resistance targets name the line.
		check(OPTIONS.rows(531) == [["물리 방어력(AC)","-12"],["HP 회복(틱)","+4"],["대미지 리덕션","+5"],["독 내성","+100%"],["땅 속성 저항","+50%"]], "#531 armor lines: " + str(OPTIONS.rows(531)))
		# A negative value keeps its own sign (#253 무기 명중 -3, not "+-3").
		check(OPTIONS.rows(253).has(["무기 명중","-3"]) and OPTIONS.rows(590) == [["물리 방어력(AC)","-1"],["원거리 명중","+2"]], "negative value sign and 원거리 명중: " + str(OPTIONS.rows(253)))
	# An equipment limited to some classes names them first (the authored
	# sample row "클래스 / 요정/환술사"), its values follow.
	var classes: Array = TOOLTIP.class_rows(702)
	check(original_rows.is_empty() or (classes.size() == 1 and classes[0][0] == "클래스" and str(classes[0][1]).begins_with("기사/요정/")), "장검 #702 class names: " + str(classes))
	if not classes.is_empty(): first = classes[0]
	check(spec.get("ListView_BasicInfo/Panel_set/Text_Title",{}).get("text") == first[0] and spec.get("ListView_BasicInfo/Panel_set/Text_Desc",{}).get("text") == first[1], "first ListView_BasicInfo row carries the item's values: " + str(first))
	check(spec.get("ToolTip_Button/ItemDrop_On/Button",{}).get("activate") == action, "획득처 runs the bag's acquisition action")
	# ItemInfo/Text_1 (authored sample "무기 (활)") is the category line: the
	# original ItemCategory/WeaponType names when the definitions are present.
	var category: String = TOOLTIP.category_text(702, {"source_weapon_type_id":1})
	evidence["category"] = category
	if category.is_empty():
		check(spec.get("ItemInfo/Text_1",{}).get("visible",true) == false, "no original definitions: the category line stays hidden")
	else:
		check(category == "무기 (한손검)" and spec.get("ItemInfo/Text_1",{}).get("text") == TOOLTIP.category_text(702), "the category line carries the original category: " + category)
	for group: String in ["Business","Warehouse","Probability","Detail"]:
		check(spec.get("Icon_Set/"+group+"_On",{}).get("exclude",false) and not spec.has("Icon_Set/"+group+"_On/Btn_Icon"), "irrelevant icon button remains out: " + group)
	var delete_face: Dictionary=spec.get("Icon_Set/Del_On/Btn_Icon",{})
	check(delete_face.get("activate")==action and delete_face.get("enabled_variants_only",false), "eligible item uses its authored delete face without the unsupported disabled texture")
	popup.open(parent, "held@@@1", "장검", 702, 0, {}, {"safe_level":6}, null, true)
	check(capture.member == TOOLTIP.DETAIL_MEMBER and capture.spec.get("Icon_Set/Enchant_On/Text_Enchant",{}).get("text") == "+6", "안전강화 +6 label on the bag tooltip")
	for group: String in ["Business","Del","Warehouse","Probability","Detail"]:
		check(capture.spec.get("Icon_Set/"+group+"_On",{}).get("exclude",false), "with 안전강화 shown, icon button stays out: " + group)
	popup.open(parent, "held@@@3", "상자", 133023, 0, {}, {"probability":action,"acquisition":action}, null, true)
	check(capture.member == TOOLTIP.MEMBER and capture.spec.get("Icon_Set/Probability_On/Btn_Icon",{}).get("activate") == action, "a box with disclosed probability keeps the common popup and its 확률정보")
	popup.open(parent, "held@@@1", "장검", 702, 0, {"small_damage":8,"large_damage":12}, {"acquisition":action,"delete":action}, null, true)
	check((spec.get("Btn_Close",{}).get("activate") as Callable).is_valid(), "the original Btn_Close closes it")
	for name: String in ["ToolTip_Button/Compare_On","ToolTip_Button/Repair_On","ToolTip_Button/Solution_On","ToolTip_Button/Business_On","ToolTip_Button/Registration_On","ItemInfo/ListView_SetBuff","ItemInfo/Nd_Lock","ItemInfo/Nd_Unlock","Icon_Set/Warehouse_On"]:
		check(spec.get(name,{}).get("exclude",false), "unconnected original control is out: " + name)
	check(not spec.has("ND_ItemList/Slot/Sp_IconSample") and not spec.has("Nd_Btn"), "no CommonType-only node names in the bag tooltip spec")
	popup.open(parent, "held@@@2", "물약", 233, 0, {}, {}, null, true)
	check(capture.spec.get("ToolTip_Button/ItemDrop_On",{}).get("exclude",false), "no acquisition action: 획득처 is out")
	# Every held bag item: 퀵슬롯 등록 on the unused 비 교 face (user 2026-12-06).
	popup.open(parent, "held@@@2", "물약", 233, 0, {}, {"quickslot":action}, null, true)
	var quick: Dictionary = capture.spec
	check(quick.get("ToolTip_Button/Compare_On",{}).get("visible",false) and quick.get("ToolTip_Button/Compare_On/Button",{}).get("activate") == action
		and quick.get("ToolTip_Button/Compare_On/Label",{}).get("text") == "퀵슬롯" and quick.get("ToolTip_Button/Compare_On/Icon",{}).get("exclude",false),
		"a held item's detail shows 퀵슬롯 on the free original button face")
	parent.free()

func real_pack() -> void:
	var root_path: String = OS.get_environment("TWILIGHT_SOURCE_UI")
	var sha: String = OS.get_environment("TWILIGHT_SOURCE_UI_SHA256")
	if root_path.is_empty() or sha.is_empty():
		evidence["real"] = "original UI pack not installed: real bag tooltip skipped"
		return
	var pack = PACK.new()
	var opened: Dictionary = pack.open(root_path, sha)
	if not opened.get("ok", false):
		evidence["real"] = "UI pack did not open: " + str(opened.get("error", ""))
		return
	if not TOOLTIP.detail_supported(pack):
		evidence["real"] = "UI pack scopes only the bag tooltip header (older pack): common popup kept"
		return
	var popup = TOOLTIP.new()
	check(popup.configure(pack).get("bag_detail", false), "the popup admits the whole bag tooltip")
	var parent := Node2D.new()
	get_root().add_child(parent)
	var action := func() -> Dictionary: return {"ok":true}
	var result: Dictionary = popup.open(parent, "held@@@1", "장검", 702, 0, {"small_damage":8,"large_damage":12,"hit":2}, {"acquisition":action}, null, true)
	evidence["real"] = {"ok":result.get("ok"),"member":result.get("member"),"rows":result.get("rows",[]).size(),"extra":result.get("extra_rows"),"problem":result.get("rows_problem","")}
	check(result.get("ok", false) and popup.is_open() and result.get("member") == TOOLTIP.DETAIL_MEMBER, "the original bag tooltip opens")
	check(int(result.get("extra_rows", 0)) == result.get("rows", []).size() - 1, "every value row is an original Panel_set row")
	for path: String in ["Title/Label","ItemInfo/ListView_BasicInfo","ToolTip_Button/ItemDrop_On/Button","Btn_Close","Inven_Base/Bg"]:
		var located: Dictionary = TREE.locate(popup._scene, popup._out, path)
		check(located.get("ok", false) and (located.player.source_nodes[located.offset] as Node2D).is_visible_in_tree(), "original node shown: " + path)
	for path: String in ["ToolTip_Button/Compare_On","ToolTip_Button/Repair_On","ToolTip_Button/BasicInfo","ItemInfo/ListView_SetBuff"]:
		check(not TREE.locate(popup._scene, popup._out, path).get("ok", false), "unconnected original node not mounted: " + path)
	var close_button: Dictionary = TREE.locate(popup._scene, popup._out, "Btn_Close")
	var native: Node = close_button.player.source_nodes[close_button.offset] if close_button.get("ok", false) else null
	var button: Object = native.get_meta("source_button") if is_instance_valid(native) and native.has_meta("source_button") else null
	check(button != null and (button.get("_activation") as Callable).is_valid(), "Btn_Close is bound")
	if button != null: (button.get("_activation") as Callable).call()
	check(not popup.is_open(), "Btn_Close closes the bag tooltip")
	# Long original stat names (font_B 14 wider than the authored 60 px
	# Text_Title) no longer draw over their values (phone 2026-12-11).
	var long: Dictionary = popup.open(parent,"held@@@4","가이아의 격노",461,0,{"small_damage":6,"large_damage":7,"hit":22,"additionalDamage":33,"dexFlat":5,"damage_reduction":2},{"acquisition":action},null,true)
	var column: Dictionary = long.get("value_column",{})
	evidence["value_column"] = column
	# The class names (a third entry) keep the authored place beside "클래스".
	var named: int = long.get("rows",[]).filter(func(row: Array) -> bool: return not str(row[0]).is_empty() and row.size() < 3).size()
	check(long.get("member") == TOOLTIP.DETAIL_MEMBER and int(column.get("rows",0)) == named and named >= 5 and float(column.get("shift",0.0)) >= float(column.get("widest",0.0)) - 60.0 and float(column.get("shift",0.0)) > 0.0, "the value column moves past the widest name: " + str(column))
	var value_x: Array = []
	for index: int in popup._row_parts.size():
		var title: Node2D = popup._row_label(popup._row_parts[index],"ListView_BasicInfo/Panel_set/Text_Title")
		var value: Node2D = popup._row_label(popup._row_parts[index],"ListView_BasicInfo/Panel_set/Text_Desc")
		if title == null or value == null or long.rows[index].size() > 2: continue
		var name: String = str(long.rows[index][0])
		var right: float = title.get_global_transform_with_canvas().origin.x + popup.METRICS.width(title.original_font,name,int(title.original_options.fontSize))
		check(value.get_global_transform_with_canvas().origin.x >= right, "value starts after its name: " + name)
		value_x.append(snappedf(value.get_global_transform_with_canvas().origin.x,0.01))
	check(value_x.size() == named and value_x.all(func(x: float) -> bool: return x == value_x[0]), "all values share one column: " + str(value_x))
	# The common popup (reward/other callers, Text_Title 92 wide) keeps its
	# values clear of long names too.
	var common: Dictionary = popup.open(parent,"m523:item:461","가이아의 격노",461,0,{"small_damage":6,"large_damage":7,"hit":22,"additionalDamage":33,"dexFlat":5,"damage_reduction":2},{"acquisition":action})
	evidence["common_column"] = common.get("value_column",{})
	check(common.get("member") == TOOLTIP.MEMBER and float(common.get("value_column",{}).get("title_width",0.0)) == 92.0, "the common popup measures its own 92 px name column: " + str(common.get("value_column",{})))
	for index: int in popup._row_parts.size():
		var title: Node2D = popup._row_label(popup._row_parts[index],"ListView_BasicInfo/Panel_set/Text_Title")
		var value: Node2D = popup._row_label(popup._row_parts[index],"ListView_BasicInfo/Panel_set/Text_Desc")
		if title == null or value == null or str(common.rows[index][0]).is_empty(): continue
		var right: float = title.get_global_transform_with_canvas().origin.x + popup.METRICS.width(title.original_font,str(common.rows[index][0]),int(title.original_options.fontSize))
		check(value.get_global_transform_with_canvas().origin.x >= right, "common popup value starts after its name: " + str(common.rows[index][0]))
	var equipment: Dictionary = popup.open(parent,"held@@@2","장검",702,0,{},{"enhance":action,"dissolve":action,"registration":action},null,true)
	check(equipment.get("member")==TOOLTIP.DETAIL_MEMBER,"all three equipment actions use the original bag detail")
	if equipment.get("member")==TOOLTIP.DETAIL_MEMBER:
		for path: String in ["Enchant_On","Solution_On","Registration_On"]:
			var located: Dictionary=TREE.locate(popup._scene,popup._out,"ToolTip_Button/"+path+"/Button")
			var control: Node=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
			var button_owner: Node=control.get_meta("source_button") if is_instance_valid(control) and control.has_meta("source_button") else null
			check(is_instance_valid(button_owner) and button_owner.get("_activation")==action,"authored equipment action is bound: "+path)
		var count: Dictionary=TREE.locate(popup._scene,popup._out,"ToolTip_Button/Registration_On/Label_Num")
		check(count.get("ok",false) and not count.player.source_nodes[count.offset].visible,"the editor's sample registration count is hidden")
	var box: Dictionary = popup.open(parent, "held@@@3", "상자", 315982, 0, {}, {"probability":action,"acquisition":action,"lock":action}, null, true)
	check(box.get("member") == TOOLTIP.DETAIL_MEMBER, "a pack with all actions opens the right-hand box detail: " + str(box))
	if box.get("member") == TOOLTIP.DETAIL_MEMBER:
		for path: String in ["Icon_Set/Probability_On/Btn_Icon", "ToolTip_Button/ItemDrop_On/Button", "ItemInfo/Nd_Unlock/Btn_Lock"]:
			var located: Dictionary = TREE.locate(popup._scene, popup._out, path)
			var control: Variant = located.player.source_nodes[located.offset] if located.get("ok",false) else null
			check(is_instance_valid(control) and control.is_visible_in_tree() and control.has_meta("source_button"), "original action visible and bound: " + path)
			if is_instance_valid(control) and control.has_meta("source_button"):
				var hit: Control = control.get_meta("source_button").get("_input_area")
				var point: Vector2 = hit.get_global_transform_with_canvas() * (hit.size * .5)
				check(popup.blocks_point(point) and hit.mouse_filter!=Control.MOUSE_FILTER_IGNORE, "action center accepts input within the tooltip: " + path)
	popup.close()
	parent.free()
