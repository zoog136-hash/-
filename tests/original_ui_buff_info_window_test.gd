extends SceneTree
## The original 523 버프 정보 window (source_main_buff_info_window.gd) over the
## existing active effects. Without arguments (no original files): remaining
## time text, the world's _combined_active_buffs as the source, the HUD
## active effect row opening the window first. Real input: -- --pack=<private
## original main UI pack directory>: Inventory_Buff_Info_All mounts one row
## per effect, the 디버프 tab one row per player status timer / monster
## BuffClass debuff, the 발동 마법 tab (no worn invoke here) its notice, and
## the per-second refresh follows the live times and a changed effect set.
const WINDOW=preload("res://scripts/ui/original_ui/source_main_buff_info_window.gd")
const SOURCE_PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
const ROUTER=preload("res://scripts/ui/original_ui/source_button_router.gd")
const PASSIVE_KEY="passive:fixture"
var checks: int=0
var failures: Array[String]=[]

class FakeCatalog extends RefCounted:
	func row(_table: String, id: int) -> Dictionary:
		return {3:{"ID":3,"Name":"커스 포이즌","DescID":0,"IsGood":false},7:{"ID":7,"Name":"보호막","DescID":0,"IsGood":true}}.get(id,{})

class FakeNpcSpells extends RefCounted:
	var catalog:=FakeCatalog.new()
	var player_buffs: Dictionary={3:{"id":3,"remaining":12.0,"values":{}},7:{"id":7,"remaining":30.0,"values":{}}}

class FakePlayer extends Node:
	var stun_remaining: float=0.0
	var silence_remaining: float=0.0
	var hold_remaining: float=0.0
	var fear_remaining: float=0.0
	var poison_remaining: float=0.0
	var bleed_remaining: float=0.0

class FakeWorld extends Node:
	var buffs: Dictionary={"헤이스트":{"remaining":299.2,"speed":1.3},"민첩 강화 물약":{"remaining":4000.0,"desc":"민첩 +5 · 지속 시간 1시간\n두 번째 줄"}}
	var player:=FakePlayer.new()
	var patch523_npc_spells=null
	func _combined_active_buffs() -> Dictionary:
		return buffs.duplicate(true)

class FakeHud extends Node:
	var passives: Dictionary={}
	func passive_buff_rows() -> Dictionary:
		return passives
	func show_message(_text: String) -> void:
		pass

class BuffStripHud extends "res://scripts/ui/renewal_hud.gd":
	var calls: Array[String] = []
	var original_available: bool = true
	var passives: Dictionary = {}

	func _ready() -> void:
		buff_row = HBoxContainer.new()
		add_child(buff_row)
		set_process(false)

	func _source523_buff_image(_effect: Dictionary) -> Dictionary:
		return {"handled":false}

	func passive_buff_rows() -> Dictionary:
		return passives

	func _open_original_feature(key: String, _args: Array = []) -> bool:
		calls.append(key)
		return original_available

	func open_character() -> void:
		calls.append("character")

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:failures.append(label)

func _initialize() -> void:
	_run.call_deferred()

func _host() -> Dictionary:
	var world:=FakeWorld.new()
	var hud:=FakeHud.new()
	world.add_child(world.player)
	world.add_child(hud)
	root.add_child(world)
	return {"world":world,"hud":hud}

func _run() -> void:
	var item_text: String = WINDOW._effect_description({"move_speed":12.5,"hp_flat":100,"remaining":45,"duration":90})
	check(item_text.contains("이동 속도 +12.5%") and item_text.contains("최대 HP +100") and not item_text.contains("45"), "the buff names exact live item values and excludes timers")
	var skill_text: String = WINDOW._effect_description({"skill_id":"real","skill_stats":{"referenceArmor":-3,"meleeHit":5},"speed":1.3})
	check(skill_text.contains("AC -3") and skill_text.contains("근거리 명중 +5") and skill_text.contains("이동 속도 +30%"), "live skill values include their correct units and signed AC")
	check(WINDOW._effect_description({"skill_id":"real","skill_stats":{"def":2.0},"desc":"방어력을 강화한다.  "})=="AC -2\n방어력을 강화한다.", "실드's defence is an AC value over the original words")
	check(WINDOW._effect_description({"npc_values":{"MagicResist":-5}}).contains("MR -5"), "monster buffs show applied stats")
	check(not WINDOW._effect_description({"hp_flat":50},false).contains("+50"), "an unmatched equipment condition is not represented as applied")
	check(WINDOW.remaining_text(299.2)=="05:00" and WINDOW.remaining_text(4000.0)=="1:06:40" and WINDOW.remaining_text(-3.0)=="00:00","remaining time text")
	var host: Dictionary=_host()
	var window=WINDOW.new()
	window._hud=weakref(host.hud)
	check(window._buffs().keys()==["헤이스트","민첩 강화 물약"],"the existing combined active effects")
	check(window.rows_of("debuff").is_empty() and window.rows_of("spell").is_empty(),"no debuff / invoke: empty lists")
	host.world.player.stun_remaining=2.5
	host.world.player.poison_remaining=8.0
	host.world.patch523_npc_spells=FakeNpcSpells.new()
	var debuffs: Dictionary=window.rows_of("debuff")
	check(debuffs.keys()==["스턴","중독","커스 포이즌"] and is_equal_approx(float(debuffs["커스 포이즌"].remaining),12.0) and int(debuffs["커스 포이즌"].buff_id)==3,"the player status timers and the monster BuffClass debuffs: "+str(debuffs.keys()))
	check(window._buffs().has("보호막") and not debuffs.has("보호막"),"a good monster BuffClass effect joins the buff list")
	var source: String=FileAccess.get_file_as_string("res://scripts/ui/original_ui/source_main_buff_info_window.gd")
	check(source.contains("EquipmentCombat.active(owner,kind)") and source.contains("\"attack_source_spell\",\"attack_fixed_damage\",\"attack_weapon_scale\",\"defence_flat_reduction\",\"defence_fixed_counter\""),"발동 마법 lists every invoke kind the combat runtime rolls")
	host.world.player.stun_remaining=0.0
	host.world.player.poison_remaining=0.0
	host.world.patch523_npc_spells=null
	var strip: Node = load("res://scenes/ui/HUD.tscn").instantiate()
	strip.set_script(BuffStripHud)
	host.world.add_child(strip)
	strip._publish_active_buffs(host.world.buffs)
	var effect: Button = strip.buff_row.get_child(0) as Button
	if effect != null: effect.pressed.emit()
	check(strip.calls == ["buff_info"], "the live effect button opens the original window first")
	strip.calls.clear()
	strip.original_available = false
	if effect != null: effect.pressed.emit()
	check(strip.calls == ["buff_info", "character"], "the live effect button uses the character fallback when the original screen is unavailable")
	strip.passives[PASSIVE_KEY]={"display_name":"리덕션 아머","passive":true}
	strip._publish_active_buffs(host.world.buffs)
	var passive: Dictionary=strip._buff_views[PASSIVE_KEY]
	check(passive.remaining.text.is_empty() and passive.button.tooltip_text=="리덕션 아머 · 패시브","the HUD passive has a name and no countdown")
	host.world.buffs["헤이스트"].remaining=32.0
	strip._publish_active_buffs(host.world.buffs)
	check(strip._buff_views[PASSIVE_KEY].button==passive.button,"a timed update reuses the permanent icon")
	strip.passives.clear()
	strip._publish_active_buffs(host.world.buffs)
	check(not strip._buff_views.has(PASSIVE_KEY) and host.world.buffs.size()==2,"passives do not alter active effects")
	var pack_dir: String=""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--pack="):pack_dir=value.trim_prefix("--pack=")
	if not pack_dir.is_empty():await _real_pack(pack_dir)
	host.world.queue_free()
	await process_frame
	print("ORIGINAL_UI_BUFF_INFO_WINDOW_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"real_input_checked":not pack_dir.is_empty()}))
	quit(0 if failures.is_empty() else 1)

func _real_pack(pack_dir: String) -> void:
	var receipt: Variant=JSON.parse_string(FileAccess.get_file_as_string(pack_dir.path_join("receipt.json")))
	check(receipt is Dictionary,"pack receipt readable")
	if not receipt is Dictionary:return
	var pack=SOURCE_PACK.new()
	var loaded: Dictionary=pack.open(pack_dir,str(receipt.manifest_sha256))
	check(loaded.get("ok",false),"pack opens: "+str(loaded))
	if not loaded.get("ok",false):return
	var host: Dictionary=_host()
	var parent:=Node2D.new()
	root.add_child(parent)
	var window=WINDOW.new()
	check(window.configure(pack,host.hud).get("ok",false),"window configures")
	var opened: Dictionary=window.open(parent)
	check(opened.get("handled",false) and int(opened.filled.rows)==2,"Inventory_Buff_Info_All mounts one row per effect: "+str(opened).left(300))
	host.world.buffs["헤이스트"].remaining=61.0
	window._tick()
	var time: Dictionary=window._times[0]
	var node: Node2D=time.player.source_nodes.get(int(time.offset))
	check(node!=null and time.player.set_bound_text(int(time.offset),"x").get("ok",false),"the remaining time text is a live source text")
	var before: Node2D=window._scene
	host.world.buffs.erase("민첩 강화 물약")
	window._tick()
	check(window._scene!=before and int(window.last_result.filled.rows)==1,"a changed effect set rebuilds the list")
	host.hud.passives[PASSIVE_KEY]={"passive":true,"display_name":"리덕션 아머","desc":"받는 피해 감소\n지속적으로 적용됩니다."}
	window._tick()
	check(int(window.last_result.filled.rows)==2 and window._times.size()==1,"a learned passive is listed without a timer")
	before=window._scene
	var buff_list: Dictionary=window._list(window._scene,window._out,"Nd_Tab_Buff/ListView_Buff")
	if buff_list.get("ok",false):
		var row_out: Dictionary={}
		window._bind(WINDOW.ROW,"",[],{},row_out)
		_tap_button(window._locate(buff_list.content.get_child(-1),row_out,"Panel/Btn_Normal"))
	check(window._selected==PASSIVE_KEY,"the passive row can be selected with a touch")
	check(_tap_button(window._locate(window._scene,window._out,"Btn_ToolTip")) and window._detail_open,"original 상세보기 touch opens the authored buff tooltip")
	var title: Dictionary=window._locate(window._scene,window._out,window._tooltip_path()+"/Title/Label")
	var title_node: Node2D=title.player.source_nodes.get(title.offset) if title.get("ok",false) else null
	check(title_node!=null and title_node.get_meta("source_text").original_options.text=="리덕션 아머","the tooltip uses the selected passive's name")
	host.hud.passives[PASSIVE_KEY].merge({"skill_id":"fixture","skill_stats":{"referenceArmor":-3}})
	window._show_details()
	var body: Dictionary=window._locate(window._scene,window._out,window._tooltip_path()+"/"+WINDOW.DETAIL_LIST+"/Panel_set/Text_Desc")
	var body_node: Node2D=body.player.source_nodes.get(body.offset) if body.get("ok",false) else null
	check(body_node!=null and str(body_node.get_meta("source_text").original_options.text).contains("AC -3"), "the original detail displays the actual modifier and sign")
	var remaining: Dictionary=window._locate(window._scene,window._out,window._tooltip_path()+"/ItemInfo/Text_Time")
	check(remaining.get("ok",false) and not remaining.player.source_nodes[remaining.offset].visible,"the original detail leaves the passive timer hidden")
	check(_tap_button(window._locate(window._scene,window._out,window._tooltip_path()+"/Btn_Close")) and not window._detail_open and window._scene==before,"closing the detail keeps the existing list")
	for i: int in 11: host.world.buffs["효과 %d" % i]={"remaining":float(i+10)}
	var last_passive: String="passive:overflow"
	host.hud.passives[last_passive]={"passive":true,"display_name":"스킬 내성"}
	window._tick()
	check(int(window.last_result.filled.rows)==14 and window._times.size()==12,"the original list shows twelve timed effects and two untimed passives past the HUD limit")
	buff_list=window._list(window._scene,window._out,"Nd_Tab_Buff/ListView_Buff")
	var scroll: Dictionary=window._scrolls.get(buff_list.get("key",""),{})
	check(float(scroll.get("min",0.0))<0.0,"overflowing the original list creates a scroll range")
	if not scroll.is_empty():
		window._scroll_to(buff_list.key,float(scroll.min))
		var row_out: Dictionary={}
		window._bind(WINDOW.ROW,"",[],{},row_out)
		_tap_button(window._locate(buff_list.content.get_child(-1),row_out,"Panel/Btn_Normal"))
	check(window._selected==last_passive and _tap_button(window._locate(window._scene,window._out,"Btn_ToolTip")) and window._detail_open,"the last passive past the HUD limit opens the original details")
	title=window._locate(window._scene,window._out,window._tooltip_path()+"/Title/Label")
	title_node=title.player.source_nodes.get(title.offset) if title.get("ok",false) else null
	check(title_node!=null and title_node.get_meta("source_text").original_options.text=="스킬 내성","overflow details show the selected passive")
	window._hide_details()
	host.hud.passives.clear()
	for i: int in 11: host.world.buffs.erase("효과 %d" % i)
	window._tick()
	var shown: Dictionary=window._tab("spell")
	check(shown.get("handled",false) and int(shown.filled.rows)==0,"발동 마법 without a worn invoke mounts empty with its notice")
	check(window._tab("debuff").get("handled",false) and int(window.last_result.filled.rows)==0,"디버프 with none mounts empty with its notice")
	host.world.player.bleed_remaining=5.0
	host.world.patch523_npc_spells=FakeNpcSpells.new()
	window._tick()
	check(int(window.last_result.filled.rows)==2 and window._times.size()==2,"a new debuff rebuilds the 디버프 list with live times: "+str(window.last_result).left(200))
	host.world.player.bleed_remaining=0.0
	host.world.patch523_npc_spells=null
	host.world.buffs.clear()
	var empty: Dictionary=window._tab("buff")
	check(empty.get("handled",false) and int(empty.filled.rows)==0,"no effect: the 버프 notice")
	window.close()
	await process_frame
	parent.queue_free()
	host.world.queue_free()

func _tap_button(located: Dictionary) -> bool:
	if not located.get("ok",false):return false
	var node: Node2D=located.player.source_nodes.get(located.offset)
	if node==null or not node.has_meta("source_button"):return false
	var button: Node=node.get_meta("source_button")
	var area: Control=button.get("_input_area")
	if area==null:return false
	var at: Vector2=area.get_global_rect().get_center()
	var router=ROUTER.new()
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.position=at
		event.pressed=pressed
		router.route(event,at,[button])
	return true
