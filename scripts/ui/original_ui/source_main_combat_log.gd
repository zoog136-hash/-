extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The installed Chat_All panel displays the existing offline combat log.
## Use the original Chat tab and filter to switch the local transcript.
## No clan, whisper, server channel or posting controls are bound.
## The window sits where FloatingUiScene places Chat_All, without a dim
## layer. The transcript is drawn as rows of the original ListView_ChatPanel.
## The pack has no row scene for chat text (the client makes those rows in
## code), so a row takes the font and size of the panel's own Label_Notice.
const Chrome = preload("res://scripts/ui/original_ui/source_common_chrome.gd")
const SourceText = preload("res://scripts/ui/original_ui/source_text.gd")
const TextWrap = preload("res://scripts/ui/original_ui/source_text_wrap.gd")
const Metrics = preload("res://scripts/ui/original_ui/source_font_metrics.gd")
const Definitions = preload("res://scripts/resources/current523_definition_rows.gd")
const CHAT_LIST: String = "Nd_Chat/ListView_ChatPanel"
const NOTICE_TEXT := 49856
## ColorTable ChatColor_System: every record here is a system message.
const SYSTEM_COLOR := 282
## FloatingUiScene Chat_All_Layout and Chat_Popup_Menu_Layout (Cocos y up).
const LAYOUT := Vector2(191.3,-345.0)
const FILTER_LAYOUT := Vector2(600.0,-337.5)
const FILTER_SCALE := 0.9
var system_only := false
var _font: FontFile
var _row_options: Dictionary = {}
var _row_height := 0.0
var _list_size := Vector2.ZERO
var _list_key := ""
## One [text, colour] per drawn line; a long record takes several lines.
var _lines: Array = []
var _wrapped: Dictionary = {}
## Only the visible lines have a node; scrolling reuses them.
var _pool: Array[Node2D] = []

func _root_position() -> Vector2:
	return LAYOUT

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
		# The original notice is the chat restriction countdown: none here.
		"Nd_Chat/Nd_Notice":{"visible":false},
		"Tab/Btn_Chat_On":{"activate":_filter_open},
		"Tab/Btn_Chat_Off":{"exclude":true},
		"Btn_Filter":{"activate":_filter_open}}
	for name: String in ["Inven_Base/Nd_Long","Tab/Btn_Macro_On","Tab/Btn_Macro_Off","Tab/Btn_Signal_On","Tab/Btn_Signal_Off","Tab/Btn_Block_On","Tab/Btn_Block_Off","Nd_Block","Nd_Signal","Nd_Macro",
		"Nd_Chat/Nd_ChatInput","Nd_Chat/Fx_Chat_NameSelect","Button_Close_Filter","Nd_BlockMenu",
		"Nd_ChatMenu","Nd_Channel_ButtonSet","Btn_Channel","Fx_Voice_Rec","Fx_Popup_RightBottom","Fx_Popup_LeftUp"]:
		result[name] = {"exclude":true}
	return result

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var list: Dictionary = _list(root,out,CHAT_LIST)
	if not list.get("ok",false): return list
	_font = _pack.font(Chrome.FONT)
	var notice: Dictionary = Scene._node_at_offset(_read_stage_tree(Chrome.CHAT),NOTICE_TEXT)
	if _font == null or notice.is_empty(): return _fail("original_chat_transcript_inputs_missing")
	_row_options = notice.options.duplicate(true)
	_row_options.text = ""
	_row_options.hAlignment = 0
	_row_height = Metrics.line_height(_font,int(_row_options.fontSize))
	_list_size = list.size
	_list_key = list.key
	_lines.clear()
	_wrapped.clear()
	_pool.clear()
	for i: int in ceili(_list_size.y/_row_height)+1:
		var row := SourceText.new()
		var ready: Dictionary = row.configure(_font,_row_options,Vector2(_list_size.x,_row_height))
		if not ready.get("ok",false):
			row.free()
			return ready
		list.content.add_child(row)
		_pool.append(row)
	_scrolls[_list_key] = {"content":list.content,"min":0.0,"value":0.0}
	update_lines()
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
	_filters.position = FILTER_LAYOUT-LAYOUT
	_filters.scale *= FILTER_SCALE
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
	update_lines(true)
	return {"ok":true}

## Shows the hud's current records. The list follows the newest line unless
## the player has scrolled back (`to_end` ignores that, for a filter change).
func update_lines(to_end: bool = false) -> void:
	var view: Dictionary = _scrolls.get(_list_key,{})
	if view.is_empty() or not is_instance_valid(view.content): return
	var owner: Object = hud()
	var following: bool = to_end or float(view.value) <= float(view.min)+1.0
	var plain := Color(str(Definitions.row("ColorTable",SYSTEM_COLOR).get("Value","ffffff")))
	var previous: Dictionary = _wrapped
	_wrapped = {}
	_lines.clear()
	if system_only:
		for row: Dictionary in owner.system_loot: _add_record(str(row.text),row.color,previous)
	else:
		for text: String in owner.log_history: _add_record(text,plain,previous)
	view.min = minf(0.0,_list_size.y-_row_height*_lines.size())
	_scroll_to(_list_key,float(view.min) if following else float(view.value))

func _add_record(text: String, tint: Color, previous: Dictionary) -> void:
	var wrapped: Variant = _wrapped.get(text,previous.get(text))
	if wrapped == null:
		var shown := ""
		for character: String in SourceText.shown_text(text):
			if character.strip_edges().is_empty() or _font.has_char(character.unicode_at(0)): shown += character
		var result: Dictionary = TextWrap.flow_lines(_font,shown,int(_row_options.fontSize),_list_size.x)
		wrapped = result.lines if result.get("ok",false) else shown.split("\n",true)
	_wrapped[text] = wrapped
	for line: String in wrapped: _lines.append([line,tint])

func _scrolled(key: String) -> void:
	if key != _list_key: return
	# Line i's box is one row high, counted down from the top of the list.
	var first: int = maxi(0,floori(-float(_scrolls[key].value)/_row_height))
	for i: int in range(first,first+_pool.size()):
		var row: Node2D = _pool[i%_pool.size()]
		row.visible = i < _lines.size()
		if not row.visible: continue
		row.position.y = _row_height*float(i+1)-_list_size.y
		row.modulate = _lines[i][1]
		row.set_source_text(_lines[i][0])

## The published lines and how far the list is scrolled from its top.
func transcript() -> String:
	var texts := PackedStringArray()
	for line: Array in _lines: texts.append(line[0])
	return "\n".join(texts)

func scroll_offset() -> float:
	return -float(_scrolls.get(_list_key,{}).get("value",0.0))

func close() -> void:
	_dismiss()
	_lines.clear()
	_wrapped.clear()
	_pool.clear()
	super.close()
