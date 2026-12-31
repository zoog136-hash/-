extends SceneTree
## No control measures a text the game's own font lacks while the world is built:
## that loads the system's whole Korean, emoji or symbol font, for the run. Also
## the card lists: the world's rows are its own, over the checked rows' values.
const BASE508 = preload("res://scripts/lineagem_base508.gd")
const FONT := "res://assets/fonts/NotoSansKR.ttf"
var checks: int = 0
var failures: Array[String] = []
var missing: Dictionary = {}
var engine_font: Dictionary = {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SYSTEM_FONT_MEMORY_FAIL: ", label)

func _initialize() -> void: run.call_deferred()

func text_of(node: Node) -> String:
	if node is RichTextLabel: return (node as RichTextLabel).get_parsed_text()
	return str(node.get("text")) if node is Label or node is Button or node is LineEdit else ""

func look(node: Node) -> void:
	var text: String = text_of(node)
	if text.is_empty(): return
	var font: Font = (node as Control).get_theme_font("normal_font" if node is RichTextLabel else "font")
	if font == null: return
	for index: int in text.length():
		var code: int = text.unicode_at(index)
		if code <= 32 or font.has_char(code): continue
		if font is FontFile and not (font as FontFile).allow_system_fallback: continue
		missing["U+%X" % code] = str(node.get_path()) if node.is_inside_tree() else str(node.name)

func walk(node: Node) -> void:
	look(node)
	if node is Label and not node.is_inside_tree():
		var font: Font = (node as Label).get_theme_font("font")
		if not (font is FontVariation and (font as FontVariation).base_font != null and (font as FontVariation).base_font.resource_path == FONT) and font.resource_path != FONT:
			engine_font[str(node.name)] = font.get_font_name()
	for child: Node in node.get_children(true): walk(child)

func run() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	check(ThemeDB.fallback_font is FontVariation and (ThemeDB.fallback_font as FontVariation).base_font.resource_path == FONT, "the Korean font is the default when the scene is made")
	walk(world)
	check(engine_font.is_empty(), "no label of the scene starts with the engine's font: %s" % [engine_font])
	node_added.connect(func(node: Node) -> void: look.call_deferred(node))
	root.add_child(world)
	for turn: int in 10: await process_frame
	walk(world)
	check(missing.is_empty(), "nothing shaped needs a system font: %s" % [missing])
	cards(world)
	world.queue_free()
	await process_frame
	print("SYSTEM_FONT_MEMORY_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)

func cards(_world: Node) -> void:
	var verified: Dictionary = BASE508.cards()
	var applied: Dictionary = BASE508.apply_catalog({"무기": []})
	var again: Dictionary = BASE508.apply_catalog({})
	for category: String in ["변신", "마법인형", "성물"]:
		var rows: Array = verified.get("catalog", {}).get(category, [])
		check(applied.get(category) == rows and applied[category].size() == rows.size(), category + ": the same rows")
		for index: int in rows.size():
			if is_same(applied[category][index], rows[index]) or is_same(applied[category][index], again[category][index]):
				check(false, category + ": each world's row is its own")
				break
		if rows.is_empty(): continue
		var row: Dictionary = applied[category][0]
		row["count"] = 77
		check(not (rows[0] as Dictionary).has("count") and not (again[category][0] as Dictionary).has("count"), category + ": a value written to it stays there")
	print("CARD_ROWS ", applied["변신"].size())
