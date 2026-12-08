extends RefCounted
## Runtime probe for mounted original 523 windows (user 2026-12-07: static
## name matching proved unreliable). Walks the live node tree under `root`
## and lists, for the visible original nodes (meta original_ui_source):
## - inert_buttons: an enabled original Button with no bound activation
##   (drawn, tappable-looking, does nothing);
## - placeholder_texts: an original Text still showing authored placeholder
##   copy (999 / 00 / (00/100) / 버프텍스트 / 호칭은여덟글자요 / Text Label ...).
## Usage: var report: Dictionary = PROBE.probe(root, ["UI/FloatingUi/..."]).
## `scenes` limits the probe to those members (empty: every original node).

const PLACEHOLDER_WORDS: Array[String] = ["텍스트", "글자", "Text Label", "내용", "test", "제목입니다", "17.01.26", "2018."]

static func probe(root: Node, scenes: Array = []) -> Dictionary:
	var inert: Array = []
	var placeholders: Array = []
	var seen: Array = [0]
	_walk(root, scenes, inert, placeholders, seen)
	return {"inert_buttons": inert, "placeholder_texts": placeholders, "visible_nodes": seen[0]}

static func _walk(node: Node, scenes: Array, inert: Array, placeholders: Array, seen: Array) -> void:
	if node is CanvasItem and not (node as CanvasItem).is_visible_in_tree(): return
	if node.has_meta("original_ui_source"):
		var meta: Dictionary = node.get_meta("original_ui_source")
		var scene: String = str(meta.get("scene", ""))
		if scenes.is_empty() or scenes.has(scene):
			seen[0] += 1
			var where: String = "%s@%d" % [scene.get_file(), int(meta.get("node_offset", -1))]
			if node.has_meta("source_button"):
				var button: Variant = node.get_meta("source_button")
				var callback: Variant = button.get("_activation") if button != null else null
				var bound: bool = callback is Callable and (callback as Callable).is_valid()
				if not bound and str(button.get("current_state")) != "disabled": inert.append(where + " " + str(node.name))
			if node.has_meta("source_text"):
				var label: Variant = node.get_meta("source_text")
				var options: Variant = label.get("original_options") if label != null else null
				var text: String = str(options.get("text", "")) if options is Dictionary else ""
				if is_placeholder(text): placeholders.append(where + " " + str(node.name) + " '" + text + "'")
	for child: Node in node.get_children(): _walk(child, scenes, inert, placeholders, seen)

static func is_placeholder(text: String) -> bool:
	var trimmed: String = text.strip_edges()
	if trimmed.is_empty(): return false
	for word: String in PLACEHOLDER_WORDS:
		if trimmed.contains(word): return true
	# Authored dummy numbers: one run of the same 0 / 5 / 8 / 9 digit, at
	# least two long, thousands commas allowed (00, 555, 888회, 9,999,999).
	# Runs split by anything else are real values ("0.0%", "1,000").
	var plain: String = trimmed.replace(",", "")
	var run: String = ""
	var found: Array[String] = []
	for index: int in plain.length():
		var character: String = plain[index]
		if character >= "0" and character <= "9": run += character
		else:
			if not run.is_empty(): found.append(run)
			run = ""
	if not run.is_empty(): found.append(run)
	if found.size() == 1 and found[0].length() >= 2 and found[0][0] in ["0", "5", "8", "9"] and found[0] == found[0][0].repeat(found[0].length()): return true
	return trimmed.contains("(00/") or trimmed.contains("88/88")
