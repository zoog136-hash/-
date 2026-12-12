extends SceneTree
## Name cards styled before the original UI pack mounted (font_B not yet
## readable) kept the fallback theme font (NotoSansKR wght 500): on the
## 523.1728 phone the player's, NPCs' and floor items' names sat off the
## original stack. Every card styled by source_name_card joins its group and
## the HUD hands them the original font when the pack mounts (refont).
##   godot --headless --path <repo> --script res://tests/name_card_refont_test.gd
const NAME_CARD = preload("res://scripts/ui/original_ui/source_name_card.gd")
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("NAME_CARD_REFONT_FAIL: " + label)

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var early := Label.new(); early.name = "EarlyPlayerName"
	var job := Label.new(); job.name = "EarlyJob"
	var plain := Label.new(); plain.name = "NotACard"
	for label: Label in [early, job, plain]: root.add_child(label)
	NAME_CARD.style(early, null, Color.WHITE)
	NAME_CARD.style(job, null, Color.WHITE)
	check(early.is_in_group(NAME_CARD.GROUP) and job.is_in_group(NAME_CARD.GROUP) and not plain.is_in_group(NAME_CARD.GROUP), "styled cards join the name card group")
	check(not early.has_theme_font_override("font"), "a card styled before the pack keeps the fallback font")
	var font := FontFile.new()
	var styled := Label.new(); root.add_child(styled)
	NAME_CARD.style(styled, font, Color.WHITE)
	check(NAME_CARD.refont(get_root().get_tree(), font) == 2, "refont changes only the two fallback cards")
	check(early.get_theme_font("font") == font and job.get_theme_font("font") == font and styled.get_theme_font("font") == font, "every card now draws with the original font")
	check(not plain.has_theme_font_override("font"), "labels that are not name cards are untouched")
	check(NAME_CARD.refont(get_root().get_tree(), font) == 0 and NAME_CARD.refont(get_root().get_tree(), null) == 0, "a second pass and a missing font change nothing")
	var hud: String = FileAccess.get_file_as_string("res://scripts/ui/renewal_hud.gd")
	var mount: int = hud.find("if monster is TwilightMonster: monster.apply_original_name_font()")
	check(mount > 0 and hud.find("source_name_card.gd\").refont(get_tree(), original_world_name_font())", mount) > mount, "the HUD refonts every name card when the original UI mounts")
	print("NAME_CARD_REFONT_RESULT " + JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
