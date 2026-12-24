extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 523 캐릭터 생성 (UI/CharacterSelect/CharacterCreateLayout.csb,
## the second layout of UI/CharacterSelectScene.csb). The class catalog,
## name rules and the save stay in character_lobby.gd; this draws the
## original screen and reports taps.
## - CB_<class>: the 13 original class check boxes, one per catalog class.
## - CharacterCGraph: the chosen class's name, its original initial stats
##   (Class table InitStat*) and the gender boxes it allows. The five bars
##   show STR/DEX/INT/CON/WIS against the highest value of any class; the
##   difficulty bars have no data in this game and are hidden.
## - Btn_Start (확 인) creates with the name typed in the lobby's own text
##   field (NativeTouchLineEdit: the phone keyboard path), Btn_Back returns.
const ROOT := "UI/CharacterSelect/CharacterCreateLayout.csb"
const GRAPH := "UI/CharacterSelect/CharacterCGraph.csb"
## Original check box -> catalog class id. The box carries the original Class
## row's Name (5 "berserker" 투사, 7 "warrior" 광전사).
const CLASS_BOXES := {"CB_prince": 8, "CB_knight": 1, "CB_elf": 2, "CB_berserker": 5, "CB_magician": 3,
	"CB_gunner": 34, "CB_darkelf": 4, "CB_darkknight": 52, "CB_saintpaladin": 81, "CB_warrior": 7,
	"CB_godthunder": 111, "CB_reaper": 94, "CB_spellblade": 142}
## StatBar_<n> -> stat (their original labels: 근거리/원거리/마법 대미지, 체력, 마나).
const BARS := ["str", "dex", "int", "con", "wis"]
const HIDDEN := ["Btn_Action", "Nd_Guest", "StatBar_Difficulty_1", "StatBar_Difficulty_2", "StatBar_Difficulty_3", "Text_5"]
const EXCLUDED := ["Nd_Character_Back", "Nd_Character_Front"]

var classes: Array = []
var selected_class: int = 0
var selected_gender: int = 0
var ready_to_create: bool = false
var on_class: Callable = Callable()
var on_gender: Callable = Callable()
var on_create: Callable = Callable()
var on_back: Callable = Callable()

func required_members() -> Array[String]:
	return [ROOT, GRAPH]

func _root_member() -> String:
	return ROOT

func _root_position() -> Vector2:
	return Vector2.ZERO

func _class_row(id: int) -> Dictionary:
	for row: Dictionary in classes:
		if int(row.get("id", 0)) == id: return row
	return {}

func _spec() -> Dictionary:
	var spec: Dictionary = {}
	for name: String in EXCLUDED: spec[name] = {"exclude": true}
	for name: String in HIDDEN: spec[name] = {"visible": false}
	for box: String in CLASS_BOXES:
		var id: int = int(CLASS_BOXES[box])
		var offered: bool = not _class_row(id).is_empty()
		spec[box] = {"role": "checkbox", "selected": id == selected_class, "visible": offered,
			"activate": Callable(self, "_class_requested").bind(id)}
		spec["ND_TouchB_" + box.trim_prefix("CB_")] = {"exclude": true}
	var row: Dictionary = _class_row(selected_class)
	spec["CharacterCGraph"] = {"visible": not row.is_empty()}
	spec["Text_Win_Title"] = {"role": "source_text", "text": str(row.get("name", ""))}
	var stats: Dictionary = row.get("stats", {})
	var explain: String = ""
	if not row.is_empty():
		explain = "STR %d · DEX %d · CON %d · INT %d · WIS %d · CHA %d" % [int(stats.get("str", 0)), int(stats.get("dex", 0)),
			int(stats.get("con", 0)), int(stats.get("int", 0)), int(stats.get("wis", 0)), int(stats.get("cha", 0))]
	spec["Text_Explain"] = {"role": "source_text", "text": explain}
	for index: int in BARS.size():
		spec["StatBar_%d" % index] = {"percent": _percent(str(BARS[index]), int(stats.get(BARS[index], 0)))}
	var genders: Array = row.get("genders", [])
	spec["CB_Sex_Man"] = {"role": "checkbox", "selected": selected_gender == 1, "visible": 1 in genders, "activate": Callable(self, "_gender_requested").bind(1)}
	spec["CB_Sex_Woman"] = {"role": "checkbox", "selected": selected_gender == 2, "visible": 2 in genders, "activate": Callable(self, "_gender_requested").bind(2)}
	spec["Btn_Start"] = {"activate": Callable(self, "_create_requested"), "visible": ready_to_create}
	spec["Btn_Back"] = {"activate": Callable(self, "_back_requested")}
	return spec

## A stat against the highest initial value of any class (0-100).
func _percent(stat: String, value: int) -> float:
	var top: int = 0
	for row: Dictionary in classes: top = maxi(top, int(row.get("stats", {}).get(stat, 0)))
	return 0.0 if top <= 0 else clampf(100.0 * float(value) / float(top), 0.0, 100.0)

## The client fades these in from code (authored alpha 0, the class boxes
## also at scale 0.001); the mounted screen shows them at that end state.
const REVEALED := ["Title", "CharacterCGraph"]

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	for name: String in REVEALED + CLASS_BOXES.keys():
		var located: Dictionary = _locate(root, out, name)
		if not located.get("ok", false): continue
		var node: Variant = located.player.source_nodes.get(located.offset)
		if not node is Node2D: continue
		_reveal(located.player, node as Node2D)
		if CLASS_BOXES.has(name):
			(node as Node2D).scale = Vector2.ONE
			node.set_meta("source_scale", [1.0, 1.0])
	return {"ok": true}

## Full authored opacity through the renderer's own colour cascade.
static func _reveal(player: Node2D, node: Node2D) -> void:
	var rgba: Array = (node.get_meta("source_rgba", [255, 255, 255, 255]) as Array).duplicate()
	rgba[3] = 255
	node.set_meta("source_rgba", rgba)
	var inherited: Color = Color.WHITE
	var ancestor: Node = node.get_parent()
	while ancestor != null:
		if ancestor.has_meta("source_display_color"):
			inherited = ancestor.get_meta("source_display_color")
			break
		ancestor = ancestor.get_parent()
	player._sync_source_display(node, inherited, true)

func _class_requested(_selected: bool, id: int) -> Dictionary:
	if on_class.is_valid(): on_class.call(id)
	return {"ok": true, "handled": true, "class": id}

func _gender_requested(_selected: bool, gender: int) -> Dictionary:
	if on_gender.is_valid(): on_gender.call(gender)
	return {"ok": true, "handled": true, "gender": gender}

func _create_requested() -> Dictionary:
	if on_create.is_valid(): on_create.call()
	return {"ok": true, "handled": true, "create": true}

func _back_requested() -> Dictionary:
	if on_back.is_valid(): on_back.call()
	return {"ok": true, "handled": true, "back": true}
