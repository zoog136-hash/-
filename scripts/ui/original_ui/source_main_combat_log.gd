extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The installed Chat_All panel displays the existing offline combat log.
## Use the original Chat tab and filter to switch the local transcript.
## No clan, whisper, server channel or posting controls are bound.
const Chrome = preload("res://scripts/ui/original_ui/source_common_chrome.gd")
const TouchText = preload("res://scripts/ui/native_touch_text.gd")
const CHAT_LIST: String = "Nd_Chat/ListView_ChatPanel"
var history: RichTextLabel
var system_only := false

func _root_member() -> String:
	return Chrome.CHAT

func configure(pack: RefCounted, owner: Node) -> Dictionary:
	if not pack.manifest.get("scenes",{}).has(Chrome.CHAT): return super.configure(pack,owner)
	if Chrome.checked_tree(pack,Chrome.CHAT,Chrome.CHAT_SHA).is_empty():
		return _fail("source_chat_scene_identity_mismatch")
	return super.configure(pack,owner)

func open(parent: Node, system: bool = false) -> Dictionary:
	system_only = system
	return open_window(parent)

func _spec() -> Dictionary:
	var result: Dictionary = {"Btn_Close":{"activate":Callable(self,"_close_requested")},
		"Nd_Chat/Nd_Notice/Label_Notice":{"role":"source_text","text":"시스템" if system_only else "전투 / 시스템 기록"},
		"Tab/Btn_Chat_On":{"activate":_filter_open},
		"Tab/Btn_Chat_Off":{"exclude":true},
		"Btn_Filter":{"activate":_filter_open}}
	for name: String in ["Inven_Base/Nd_Short","Inven_Base/Nd_Long","Tab/Btn_Macro_On","Tab/Btn_Macro_Off","Tab/Btn_Signal_On","Tab/Btn_Signal_Off","Tab/Btn_Block_On","Tab/Btn_Block_Off","Nd_Block","Nd_Signal","Nd_Macro",
		"Nd_Chat/Nd_ChatInput","Nd_Chat/Fx_Chat_NameSelect","Button_Close_Filter","Nd_BlockMenu",
		"Nd_ChatMenu","Nd_Channel_ButtonSet","Btn_Channel","Fx_Voice_Rec","Fx_Popup_RightBottom","Fx_Popup_LeftUp"]:
		result[name] = {"exclude":true}
	return result

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var location: Dictionary = _locate(root,out,CHAT_LIST)
	if not location.get("ok",false): return location
	var list_node: Node2D = location.player.source_nodes.get(location.offset)
	var clip: Control = list_node.get_node_or_null("SourceContentOrigin/SourceClipRect")
	var font: FontFile = _pack.font(Chrome.FONT)
	if clip == null or font == null: return _fail("original_chat_transcript_inputs_missing")
	var blocker := ColorRect.new()
	blocker.position = Vector2(-800,-338)
	blocker.size = Vector2(1600,676)
	blocker.color = Color(0,0,0,0.54)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(blocker)
	root.move_child(blocker,0)
	history = TouchText.new()
	history.name = "CombatLogHistory"
	history.size = clip.size
	history.scroll_active = true
	history.scroll_following = true
	history.mouse_filter = Control.MOUSE_FILTER_STOP
	history.add_theme_font_override("normal_font",font)
	history.add_theme_font_size_override("normal_font_size",16)
	clip.add_child(history)
	return {"ok":true,"original_log_panel":true}

# UI52 puts 시스템 in the channel filter, not in a separate server channel.
# Use the original All/System pairs and apply only on Confirm.
const FILTER := "UI/FloatingUi/Chat_Popup_Menu.csb"
var _filters: Node2D
var _pending_system := false
var _keys: Dictionary = {}

func _filter_open() -> Dictionary:
	if is_instance_valid(_filters): return {"ok":false}
	var spec: Dictionary = {
		"Btn_Close":{"activate":_dismiss},
		"Nd_Button/Btn_Cancel":{"activate":_dismiss},
		"Nd_Button/Btn_Confirm":{"activate":_apply},
		"Nd_Translation":{"exclude":true},"Nd_Message":{"exclude":true},
		"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true}}
	_pending_system = system_only
	for channel: String in ["All","System","Guild","Party","Alliance","World","Coalition","Hell"]:
		for state: String in ["On","Off"]:
			var path := "Nd_ChatFilter/Btn_Filter_"+channel+"_"+state
			if channel not in ["All","System"]:
				spec[path] = {"exclude":true}
				continue
			spec[path] = {"visible":((channel=="System")==system_only)==(state=="On"),
				"activate":_choose.bind(channel=="System")}
	_keys.clear()
	var built := _scene_of(FILTER,spec,_keys)
	if not built.get("ok",false): return built
	_filters = built.scene
	_scene.add_child(_filters)
	_filters.z_index = 1
	return {"ok":true}

func _choose(system: bool) -> Dictionary:
	_pending_system = system
	for channel: String in ["All","System"]:
		for state: String in ["On","Off"]:
			var path := "Nd_ChatFilter/Btn_Filter_"+channel+"_"+state
			var hit: Dictionary = _locate(_filters,_keys,path)
			if not hit.get("ok",false): return hit
			_filters.set_bound_visible(hit.offset, ((channel=="System")==system)==(state=="On"))
	return {"ok":true}

func _dismiss() -> Dictionary:
	if is_instance_valid(_filters):
		_filters.hide()
		_filters.queue_free()
	_filters = null
	_keys.clear()
	return {"ok":true}

func _apply() -> Dictionary:
	system_only = _pending_system
	_dismiss()
	_scene.set_bound_text(49856,"시스템" if system_only else "전투 / 시스템 기록")
	update_lines()
	return {"ok":true}

func update_lines() -> void:
	if not is_instance_valid(history): return
	var owner := hud()
	if not system_only:
		history.text = "\n".join(owner.log_history) if not owner.log_history.is_empty() else "아직 기록이 없습니다."
		return
	history.clear()
	var first := true
	for row: Dictionary in owner.system_loot:
		if not first: history.newline()
		first = false
		history.push_color(row.color)
		history.add_text(row.text)
		history.pop()
	if owner.system_loot.is_empty(): history.add_text("아직 기록이 없습니다.")

func close() -> void:
	_dismiss()
	history = null
	super.close()
