extends SceneTree
## Card names in their original grade colour on every card window (user
## 2026-12-11 "카드들 이름 등급별 색으로 전부 통일해, 누락된 곳 많아").
## The rule is the one the gacha/fusion result cells and the exchange use:
## BuffCard / ItemClass GradeID -> Grade.ColorID -> ColorTable
## (scripts/loot/current523_item_grade.gd), through
## source_main_card_grade_fx.gd name_spec / name_rgb for original UI nodes.
## Always: every card-name site binds through that rule (source contracts) and
## sprite_scene can recolour a bound name after build (set_bound_color).
## With the original definitions: the colours are the ColorTable values.
##   godot --headless --path <repo> --script res://tests/card_name_grade_colors_test.gd
const GradeFx = preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const GRADE = preload("res://scripts/loot/current523_item_grade.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

## file -> the exact colouring lines each card-name site must keep.
const SITES: Dictionary = {
	"res://scripts/ui/original_ui/source_main_card_change_window.gd": [
		"\"Panel/Label_Card\":GradeFx.name_spec(card,str(card.name)),",
		"spec[\"Nd_Confirm/Label_Card\"]=GradeFx.name_spec(card,str(card.name))",
		"\"Panel_List/Label_CardName\":GradeFx.name_spec(",
		"spec[CELL+\"/Text_Card_Name\"]=GradeFx.name_spec(after,"],
	"res://scripts/ui/original_ui/source_main_change_window.gd": [
		"int(info_nodes.name):GradeFx.name_spec(selected,",
		"_info.set_bound_color(int(nodes.name),GradeFx.name_rgb(record))"],
	"res://scripts/ui/original_ui/source_main_skill_card_window.gd": [
		"spec[i+\"Nd_Title/Label_Skill\"]=GradeFx.name_spec(card,",
		"spec[i+\"Nd_Info/Label_Class_Value\"]=GradeFx.name_spec(card,grade_text(",
		"spec[s+\"Label_Title\"]=GradeFx.name_spec(card,",
		"spec[\"Nd_Skill/Nd_Info/Nd_Title/Label\"]=GradeFx.name_spec(card,",
		"\"Text_Card_Name\":GradeFx.name_spec({\"grade_id\":_fusion_result.get(\"target_grade_id\")} if success else {},caption,_fusion_opened)",
		"if binding.has(\"color\"):player.set_bound_color(offset,binding.color)"],
	"res://scripts/ui/original_ui/source_main_awakening_result_window.gd": ["\"Nd_Card/Label_Skill\":GradeFx.name_spec(_card, _target_name)"],
	"res://scripts/ui/original_ui/source_main_option_awakening_window.gd": [
		"LEVEL+\"Label_Title\":GradeFx.name_spec(_snapshot.target_record,",
		"_missing_portrait_name(scene,out,str(row.record.get(\"name\",\"\")),GradeFx.name_rgb(row.record))"],
	"res://scripts/ui/original_ui/source_main_doll_explore_window.gd": ["spec[\"Nd_Card/Text_Card_Name\"]=GradeFx.name_spec(entry.get(\"record\",{})"],
	"res://scripts/ui/original_ui/source_main_card_dispatch_window.gd": ["spec[panel+\"Label_Name\"+suffix]=GradeFx.name_spec(rows[index].get(\"record\",{})"],
	"res://scripts/ui/original_ui/source_main_box_probability_window.gd": ["\"Panel/Label_ItemName\":GradeFx.name_spec({\"source_grade_id\":IDENTITY.row(int(row.item_class_id)).get(\"GradeID\")}"],
	"res://scripts/ui/original_ui/source_main_reward_select_window.gd": [
		"spec[P+\"Nd_Amount/Label_Num\"]=GradeFx.name_spec(_grade_of(_rows[chosen]) if picked else {}",
		"_labels[0][0].set_bound_color(_labels[0][1],GradeFx.name_rgb(_grade_of(_rows[chosen])))"],
	"res://scripts/ui/original_ui/source_main_card_gacha_window.gd": ["GradeFx.name_spec("],
	"res://scripts/ui/original_ui/source_main_fusion_result_window.gd": ["GradeFx.name_spec("],
	"res://scripts/ui/patch523_reward_choice.gd": ["choices.set_item_custom_fg_color(index, tint.color)"],
	"res://scripts/ui/option_awakening_reveal.gd": ["card_label.add_theme_color_override(\"font_color\", GRADE.color(record, UI.TEXT))"],
	"res://scripts/ui/card_reveal_card.gd": ["grade_heading = UI.label(grade,28,UI.grade(grade))"],
	"res://scripts/ui/halphas_star_enchant_view.gd": ["GRADE.color(item.get(\"record\",item),UI.TEXT)"],
	"res://scripts/expedition/source_view.gd": ["card_picker.set_item_custom_fg_color(index, tint.color)"],
	"res://scripts/ui/renewal_hud.gd": ["[color=#%s]%s[/color][/b][/font_size]"],
}

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("CARD_NAME_GRADE_COLORS_FAIL: " + label)

func _initialize() -> void:
	contracts()
	recolour()
	var installed: bool = not SOURCE.not_installed()
	if installed: table_colours()
	print("CARD_NAME_GRADE_COLORS_RESULT " + JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence}, installed, "original ColorTable values of card grades")))
	quit(0 if failures.is_empty() else 1)

func contracts() -> void:
	for path: String in SITES:
		var text: String = FileAccess.get_file_as_string(path)
		for line: String in SITES[path]:
			check(text.contains(line), "%s colours its card name: %s" % [path.get_file(), line])
	var scene: String = FileAccess.get_file_as_string("res://scripts/ui/original_ui/sprite_scene.gd")
	check(scene.contains("func set_bound_color(source_offset: int, rgb: Array) -> Dictionary:"), "sprite_scene can recolour a bound name after build")

## set_bound_color keeps the alpha, restores the authored colour on [] and
## refuses a node that is not a bound source_text.
func recolour() -> void:
	var player = preload("res://scripts/ui/original_ui/sprite_scene.gd").new()
	var node := Node2D.new()
	node.set_meta("source_rgba", [127, 127, 127, 200])
	player.source_nodes[7] = node
	player._bindings[7] = {"role":"source_text"}
	player.add_child(node)
	check(player.set_bound_color(7, [255, 0, 0]).get("ok", false) and node.get_meta("source_rgba") == [255, 0, 0, 200], "a bound name takes the grade colour and keeps its alpha")
	check(player.set_bound_color(7, []).get("ok", false) and node.get_meta("source_rgba") == [127, 127, 127, 200], "an empty colour restores the authored one")
	player._bindings[7] = {"role":"button"}
	check(not player.set_bound_color(7, [1, 2, 3]).get("ok", false), "only bound source_text nodes are recoloured")
	player.free()

func table_colours() -> void:
	var seen: Dictionary = {}
	for grade_id: int in [1, 2, 3, 4, 5, 32]:
		var info: Dictionary = GRADE.color_info({"source_grade_id":grade_id})
		if not info.get("ok", false): continue
		var rgb: Array = GradeFx.name_rgb({"source_grade_id":grade_id})
		var tint: Color = info.color
		seen[str(grade_id)] = info.hex
		check(rgb == [int(round(tint.r*255.0)), int(round(tint.g*255.0)), int(round(tint.b*255.0))], "grade %d name colour is ColorTable %s" % [grade_id, info.hex])
		# Skill cards carry BuffCard.GradeID as grade_id; card change entries
		# carry it in their record.
		check(GradeFx.name_rgb({"grade_id":grade_id}) == rgb and GradeFx.name_rgb({"name":"x","grade":"","record":{"source_grade_id":grade_id}}) == rgb, "grade %d resolves from grade_id and a nested record" % grade_id)
		check(GradeFx.name_spec({"source_grade_id":grade_id}, "이름").get("color") == rgb, "name_spec carries grade %d colour" % grade_id)
	evidence["colours"] = seen
	check(seen.size() >= 4, "the original grade rows resolve colours: " + str(seen))
	check(GradeFx.name_rgb({}).is_empty() and not GradeFx.name_spec({}, "이름").has("color"), "no grade: the authored colour stays")
