extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 캐릭터 선택 (UI/CharacterSelect/CharacterLayout.csb, the
## first layout of UI/CharacterSelectScene.csb) over the account lobby's own
## roster: the store, its 13 slots and every save rule stay in
## character_lobby.gd; this only draws the original screen and reports taps.
## - ListView: one CharacterSelect_List_Slot per character (선택 상태는
##   Nd_Select), then one empty "캐릭터 생성" slot while a slot is free.
## - ButtonStart (입장 하기) enters, a tap on a row selects.
## - Not part of this game and hidden: 삭제 (no deletion in the account
##   store), 이전 (nothing before the lobby), 태고의 옥새 slot locks, guest
##   login and the daily creation counter.
## - Each slot's round icon is its class: Atlas_Icon Icn_<Class.Name>_Off, and
##   Icn_<Class.Name> on the selected slot (the authored rows carry the
##   spellblade and knight ones as samples).
const ROOT := "UI/CharacterSelect/CharacterLayout.csb"
const ROW := "UI/CharacterSelect/CharacterSelect_List_Slot.csb"
const SCENE := "UI/CharacterSelectScene.csb"
const HIDDEN := ["ButtonDelete", "ButtonBack", "Btn_Fix", "Btn_Action", "Nd_StampIcon", "Nd_Guest",
	"Text_Number", "Text_Number_Full", "Text_Number_SlotFull"]
const EXCLUDED := ["Nd_Character_Back", "Nd_Character_Front", "Common_SystemMessage"]
const ICON := "icn_Dknight_off_3"
const ICON_SELECTED := "Nd_Select/icn_Dknight_5_Effect"
## The two growing copies are authored transparent outside the Fx_Open clip.
const ROW_ICONS := [ICON, "icn_Dknight_5_0", "icn_Dknight_5", "icn_Dknight_5_Effect"]
const ICON_ATLAS := "UI_Resource/Atlas_Icon.plist"
const BLEND = preload("res://scripts/ui/original_ui/source_blend.gd")
const BOOT_LOG = preload("res://scripts/boot/boot_progress_log.gd")
const ROW_MARKS := ["Nd_SlotFull", "Nd_Fix", "Nd_Star_01", "Nd_Star_02", "Nd_Star_03", "Nd_Star_04"]
const SLOTS := 13

var characters: Array = []
var selected_id: String = ""
var job_name: Callable = Callable()
## class id -> the original Class row's Name ("" when unknown).
var class_name_of: Callable = Callable()
var icons_shown: bool = false
var _placed: Dictionary = {}
var _filled: Dictionary = {}
var on_select: Callable = Callable()
var on_create: Callable = Callable()
var on_enter: Callable = Callable()
var can_create: bool = true

func required_members() -> Array[String]:
	return [SCENE, ROOT, ROW]

func _root_member() -> String:
	return ROOT

## CharacterSelectScene places its layouts at the design origin.
func _root_position() -> Vector2:
	return Vector2.ZERO

func _spec() -> Dictionary:
	var spec: Dictionary = {}
	for name: String in EXCLUDED: spec[name] = {"exclude": true}
	for name: String in HIDDEN: spec[name] = {"visible": false}
	spec["ButtonStart"] = {"activate": Callable(self, "_enter_requested")}
	var entry: Dictionary = _selected_entry()
	spec["ButtonStart"]["visible"] = not entry.is_empty()
	# TWILIGHT 해석: the pack gives 성향 no form of its own (the authored text is only
	# a filler), so it is the signed number the HUD shows, in the panel's own colour.
	var details := {"TextBirth": str(entry.get("created", "")).left(10), "TextAc": str(entry.get("last_played", "")).left(10),
		"TextKarma": str(int(entry.alignment)) if entry.has("alignment") else "", "TextPledge": str(entry.get("clan", ""))}
	for key: String in details:
		var value: String = details[key]
		spec[key] = {"role": "source_text", "text": value if not value.is_empty() else "-"}
	spec["BG_Dark_NameLine"] = {"visible": not entry.is_empty()}
	return spec

func _selected_entry() -> Dictionary:
	for entry: Dictionary in characters:
		if str(entry.get("id", "")) == selected_id: return entry
	return {}

func _row_spec(entry: Dictionary) -> Dictionary:
	var spec: Dictionary = {}
	for name: String in ROW_ICONS + ROW_MARKS: spec[name] = {"visible": false}
	spec["Nd_Lock"] = {"visible": false}
	if entry.is_empty():
		spec["Panel/Btn_Off"] = {"activate": Callable(self, "_create_requested")}
		spec["Btn_Off/Text_1"] = {"role": "source_text", "text": "캐릭터 생성"}
		for name: String in ["Btn_Off/Text_1_0", "Btn_Off/Text_1_0_0", "Btn_Off/Text_1_0_0_0"]: spec[name] = {"visible": false}
		spec["Nd_Select"] = {"visible": false}
		return spec
	var id: String = str(entry.get("id", ""))
	var selected: bool = id == selected_id
	var name: String = str(entry.get("name", ""))
	var job: String = str(job_name.call(int(entry.get("class_id", 0)))) if job_name.is_valid() else ""
	var level: String = "%02d" % int(entry.get("level", 1))
	spec["Panel/Btn_Off"] = {"activate": Callable(self, "_select_requested").bind(id)}
	for state: String in ["Btn_Off", "Nd_Select"]:
		spec[state + "/Text_1"] = {"role": "source_text", "text": name}
		spec[state + "/Text_1_0"] = {"role": "source_text", "text": job}
		spec[state + "/Text_1_0_0_0"] = {"role": "source_text", "text": level}
	spec["Nd_Select"] = {"visible": selected}
	# The selected slot shows Nd_Select; the plain slot's texts stay under it.
	for text: String in ["Btn_Off/Text_1", "Btn_Off/Text_1_0", "Btn_Off/Text_1_0_0", "Btn_Off/Text_1_0_0_0", "Btn_Off/Sp_Fx_Name"]:
		if spec.has(text): spec[text]["visible"] = not selected
		else: spec[text] = {"visible": not selected}
	return spec

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var rows: Array = []
	for entry: Dictionary in characters: rows.append({"member": ROW, "spec": _row_spec(entry)})
	if can_create and characters.size() < SLOTS: rows.append({"member": ROW, "spec": _row_spec({})})
	var placed: Dictionary = _fill_list(root, out, "ListView", rows)
	if not placed.get("ok", false): return placed
	_filled = {"ok": true, "rows": rows.size(), "class_icons": 0}
	_placed = placed
	if icons_shown: show_class_icons()
	return _filled

## The icons of the open rows. The skin asks for them a frame after the lobby
## first shows, so its first frame is not held up; later rows get them at once.
func show_class_icons() -> void:
	icons_shown = true
	var icons: int = 0
	for index: int in characters.size():
		if is_instance_valid(_placed.scenes[index]) and _show_class_icon(_placed.scenes[index], _placed.outs[index], characters[index]): icons += 1
	_filled["class_icons"] = icons

## Puts the character's own class icon on its slot; a class without one keeps
## the slot empty and leaves a log line.
func _show_class_icon(row: Node2D, out: Dictionary, entry: Dictionary) -> bool:
	var selected: bool = str(entry.get("id", "")) == selected_id
	var class_id: int = int(entry.get("class_id", 0))
	var original: String = str(class_name_of.call(class_id)) if class_name_of.is_valid() else ""
	var frame: String = "Icn_%s%s.png" % [original, "" if selected else "_Off"]
	var texture: Texture2D = _pack.texture({"path": frame, "plistFile": ICON_ATLAS, "resourceType": 1}, true) if not original.is_empty() else null
	var located: Dictionary = _locate(row, out, ICON_SELECTED if selected else ICON)
	var node: Variant = located.player.source_nodes.get(located.offset) if located.get("ok", false) else null
	if texture == null or not node is Node2D or not node.has_meta("source_sprite"):
		BOOT_LOG.mark("lobby_class_icon_missing", {"class": class_id, "icon": frame})
		return false
	var sprite: Sprite2D = node.get_meta("source_sprite")
	var anchor: Array = node.get_meta("source_anchor")
	sprite.texture = texture
	sprite.material = BLEND.material(texture, str(node.get_meta("source_blend")))
	sprite.position.y = -texture.get_height()
	(node.get_meta("source_origin") as Node2D).position = Vector2(-float(anchor[0]) * texture.get_width(), float(anchor[1]) * texture.get_height())
	return bool(located.player.set_bound_visible(located.offset, true).get("ok", false))

func _select_requested(id: String) -> Dictionary:
	if _dragged(): return {"ok": true, "ignored_after_drag": true}
	if on_select.is_valid(): on_select.call(id)
	return {"ok": true, "handled": true, "selected": id}

func _create_requested() -> Dictionary:
	if _dragged(): return {"ok": true, "ignored_after_drag": true}
	if on_create.is_valid(): on_create.call()
	return {"ok": true, "handled": true, "create": true}

func _enter_requested() -> Dictionary:
	if on_enter.is_valid(): on_enter.call()
	return {"ok": true, "handled": true, "enter": selected_id}
