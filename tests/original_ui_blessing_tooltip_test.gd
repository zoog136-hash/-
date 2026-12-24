extends SceneTree
## The original 아인하사드의 축복 tooltip (Hud_BlessPoint Nd_Tooltip) shows the
## existing 드래곤의 용옥 timer in its own 드래곤의 보호 rows
## (Text_List_Buff_On / Text_List_Buff_Off), beside the 경험치 / 아데나 rates.
## Synthetic (no original files): the contract names the original offsets,
## the on row carries the remaining days and the off row the client's words.
const BLESSING = preload("res://scripts/ui/original_ui/source_main_blessing_bindings.gd")
var checks: int = 0
var failures: Array[String] = []

class FakePack extends RefCounted:
	var manifest: Dictionary = {"files":{
		BLESSING.WALLET:{"sha256":BLESSING.WALLET_SHA},
		BLESSING.MEMBER:{"sha256":BLESSING.SHA256},
		BLESSING.SLOT:{"sha256":BLESSING.SLOT_SHA}},"node_scopes":{}}

	func scene(_member: String) -> Dictionary:
		var nodes: Array=[]
		for stage: int in 5:
			nodes.append({"_offset":100+stage,"classname":"Sprite","options":{"nodeOptions":{"name":"Sp_Icon_"+str(stage)}}})
		return {"nodeTree":{"children":nodes}}

class FakeHud extends Node:
	var v20_ain_state: Dictionary = {}
	var v20_leaf_button: Button
	var v20_ain_panel: Control
	var v20_ain_open: Variant = null
	func _toggle_ain_window() -> void: v20_ain_panel.visible = not v20_ain_panel.visible

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ORIGINAL_UI_BLESSING_TOOLTIP_FAIL: ", label)

func _initialize() -> void:
	check(BLESSING.buff_text(0) == "드래곤의 보호 버프 없음", "no timer reads the client's off row")
	check(BLESSING.buff_text(20 * 86400 + 5) == "드래곤의 보호 버프 적용 중 (20일)", "days as the client's row reads")
	check(BLESSING.buff_text(7200) == "드래곤의 보호 버프 적용 중 (2시간)", "under a day in hours")
	var hud := FakeHud.new()
	hud.v20_leaf_button = Button.new(); hud.add_child(hud.v20_leaf_button)
	hud.v20_ain_panel = Control.new(); hud.add_child(hud.v20_ain_panel)
	hud.v20_ain_panel.visible = true
	hud.v20_ain_state = {"blessing":1200,"exp_rate":4.0,"adena_rate":1.5,"dragon_orb_remaining":3 * 86400}
	root.add_child(hud)
	var built: Dictionary = BLESSING.build(FakePack.new(), hud)
	check(built.get("ok", false), "the blessing contract builds: " + str(built).left(200))
	if built.get("ok", false):
		var inner: Dictionary = built.bindings[BLESSING.PROJECT]
		var scope: Array = inner.source_node_offsets
		check(scope.has(BLESSING.BUFF_ON) and scope.has(BLESSING.BUFF_OFF), "the 드래곤의 보호 rows are in the tooltip scope")
		var on: Dictionary = inner.bindings.get(BLESSING.BUFF_ON, {})
		var off: Dictionary = inner.bindings.get(BLESSING.BUFF_OFF, {})
		check(on.get("role") == "source_text" and on.get("text") == "드래곤의 보호 버프 적용 중 (3일)" and on.get("visible") == true and off.get("visible") == false, "an active 용옥 shows the on row with its days")
		check(str(inner.bindings[4560].text) == "400%" and str(inner.bindings[4232].text) == "150%", "the rates stay the existing HUD conversion")
		var rows: Array = [5292, 4932, BLESSING.CHARGE_BONUS]
		check(rows.all(func(offset: int) -> bool: return scope.has(offset)), "the 60레벨 and 추가 충전 rows are in the tooltip")
		check(str(inner.bindings[BLESSING.CHARGE_BONUS].text) == "85lv 도달 필요", "without a bonus the row keeps the original words")
		check(not scope.has(5652) and not scope.has(288), "아데나 획득 보너스 and the auto-recharge bar have no rule here")
	hud.v20_ain_state["item_charge_bonus_pct"] = 200
	check(BLESSING.source_state(hud).info.bonus_text == "200%", "from level 85 the row shows the bonus the charge items get")
	# The balloon follows the leaf's own open flag, not the fallback panel.
	hud.v20_ain_panel.visible = false
	hud.v20_ain_open = true
	check(BLESSING.source_state(hud).info_visible == true, "the balloon opens while the fallback panel stays hidden")
	hud.v20_ain_open = false
	check(BLESSING.source_state(hud).info_visible == false, "and closes with it")
	hud.v20_ain_state = {"blessing":1200,"exp_rate":4.0,"adena_rate":1.5,"dragon_orb_remaining":0}
	var idle: Dictionary = BLESSING.build(FakePack.new(), hud)
	if idle.get("ok", false):
		var rows: Dictionary = idle.bindings[BLESSING.PROJECT].bindings
		check(rows[BLESSING.BUFF_ON].visible == false and rows[BLESSING.BUFF_OFF].visible == true, "no 용옥 shows the off row")
	var pack := FakePack.new()
	for stage: int in [2,0,1,3,4,2]:
		hud.v20_ain_state.stage = stage
		hud.v20_ain_state.blessing = 0 if stage<=1 else 1200
		var contract: Dictionary = BLESSING.build(pack,hud)
		var slot: Dictionary = contract.bindings[BLESSING.PROJECT].bindings[BLESSING.SLOT_PROJECT]
		check(contract.icons.size()==5 and slot.bindings[BLESSING.AMOUNT].text==str(hud.v20_ain_state.blessing),"count and five authored stages on mount")
		for index: int in 5:
			check(slot.bindings.get(100+index,{}).get("visible")== (stage==index),"only the owner stage is visible, including orb at zero")
	pack.manifest.node_scopes[BLESSING.SLOT]=[3496,BLESSING.AMOUNT]
	var partial: Dictionary = BLESSING.build(pack,hud)
	check(partial.ok and partial.icons.is_empty(),"older count-only scopes stay valid")
	hud.queue_free()
	print("ORIGINAL_UI_BLESSING_TOOLTIP_RESULT " + JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
