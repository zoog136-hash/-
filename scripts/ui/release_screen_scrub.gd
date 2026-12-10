extends RefCounted
## Release (phone) screens, PR3 of "개발화면 다 정리해" (user 2026-12-10):
## the screen-wide filter over release_text.gd's line()/body() that also
## covers what release_text.scrub() left on screen:
## - a button whose whole label is developer text (an installer, a debug
##   switch) is hidden instead of keeping its label,
## - OptionButton / PopupMenu / ItemList items, TabBar and TabContainer tab
##   titles (a developer-only tab is hidden), Window titles and LineEdit placeholders,
## - file paths, file names and hashes ("res://", ".csb", "sha256 …"), which
##   line() did not know,
## - text a panel sets after it opened: watch() re-reads the panel twice a
##   second while it is shown, and only nodes whose text changed are filtered
##   again.
## Debug and twilight_dev_ui builds are untouched. release_text.gd itself is
## not changed: it is an input of the startup bake producers.
const RELEASE = preload("res://scripts/ui/release_text.gd")
const FLAGS = preload("res://scripts/boot/build_flags.gd")
## A line naming any of these is verification text on a release screen.
const PATH_WORDS: Array[String] = ["res://", "user://", ".csb", ".json", ".zip", ".sp2", ".spr", "sha256", "SHA256", "sha8", "ZIP 설치", "팩 설치", "디버그", "개발 검증", "개발용"]
const SHOWN_META := &"_release_shown"
const WATCH_NAME := "ReleaseScreenScrubWatch"
const WATCH_SECONDS := 0.5

## One line as a release screen shows it, or "" when it is developer text.
static func line(text: String) -> String:
	var value: String = RELEASE.line(text, false)
	for word: String in PATH_WORDS:
		if value.contains(word): return ""
	return value

static func body(text: String) -> String:
	if not text.contains("\n"): return line(text)
	var kept: Array[String] = []
	for part: String in text.split("\n"):
		var shown: String = line(part)
		if not shown.is_empty() or part.strip_edges().is_empty(): kept.append(shown)
	return "\n".join(kept).strip_edges()

## Filters every text under `root`; returns how many texts changed.
static func scrub(root: Node, developer: bool = FLAGS.developer_ui()) -> int:
	if developer or root == null or not is_instance_valid(root): return 0
	var changed: int = 0
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		changed += _scrub_node(node)
		for child: Node in node.get_children(): pending.append(child)
	return changed

## Re-filters `root` while it is shown (release builds only). Idempotent.
static func watch(root: Node, developer: bool = FLAGS.developer_ui()) -> Timer:
	if developer or root == null or not is_instance_valid(root): return null
	var existing: Node = root.get_node_or_null(WATCH_NAME)
	if existing is Timer: return existing as Timer
	var timer := Timer.new()
	timer.name = WATCH_NAME
	timer.wait_time = WATCH_SECONDS
	timer.process_mode = Node.PROCESS_MODE_ALWAYS
	timer.timeout.connect(func() -> void:
		if not (root is CanvasItem) or (root as CanvasItem).is_visible_in_tree(): scrub(root, false))
	root.add_child(timer, false, Node.INTERNAL_MODE_BACK)
	timer.start()
	return timer

static func _scrub_node(node: Node) -> int:
	var changed: int = 0
	if node is Label or node is RichTextLabel:
		changed += _scrub_text(node, "text", true)
	elif node is OptionButton:
		changed += _scrub_items_popup((node as OptionButton).get_popup())
		var option := node as OptionButton
		if option.selected >= 0 and option.text != option.get_item_text(option.selected):
			option.text = option.get_item_text(option.selected)
	elif node is MenuButton:
		changed += _scrub_text(node, "text", false)
		changed += _scrub_items_popup((node as MenuButton).get_popup())
	elif node is Button:
		var label: String = (node as Button).text
		if not label.is_empty() and str(node.get_meta(SHOWN_META, "")) != label:
			var shown: String = line(label)
			if shown.is_empty():
				# The whole label is developer text: the button is a developer
				# tool. No memo: it is hidden again if a refresh shows it.
				if (node as Button).visible:
					(node as Button).visible = false
					changed += 1
			else:
				if shown != label:
					(node as Button).text = shown
					changed += 1
				node.set_meta(SHOWN_META, shown)
	elif node is LineEdit:
		var hint: String = (node as LineEdit).placeholder_text
		if not hint.is_empty():
			var shown_hint: String = line(hint)
			if shown_hint != hint: (node as LineEdit).placeholder_text = shown_hint; changed += 1
	elif node is ItemList:
		var list := node as ItemList
		var seen: PackedStringArray = []
		for index: int in list.item_count: seen.append(list.get_item_text(index) + "\t" + list.get_item_tooltip(index))
		var signature: String = "\n".join(seen)
		if str(list.get_meta(SHOWN_META, "")) == signature: return changed
		for index: int in list.item_count:
			var item: String = list.get_item_text(index)
			var shown_item: String = body(item)
			if shown_item != item: list.set_item_text(index, shown_item); changed += 1
			var tip: String = list.get_item_tooltip(index)
			if not tip.is_empty():
				var shown_tip: String = body(tip)
				if shown_tip != tip: list.set_item_tooltip(index, shown_tip); changed += 1
		seen.clear()
		for index: int in list.item_count: seen.append(list.get_item_text(index) + "\t" + list.get_item_tooltip(index))
		list.set_meta(SHOWN_META, "\n".join(seen))
	elif node is PopupMenu:
		changed += _scrub_items_popup(node as PopupMenu)
	elif node is TabBar:
		var bar := node as TabBar
		for index: int in bar.tab_count:
			var title: String = bar.get_tab_title(index)
			var shown_title: String = line(title)
			if shown_title == title or (shown_title.is_empty() and bar.is_tab_hidden(index)): continue
			if shown_title.is_empty(): bar.set_tab_hidden(index, true)
			else: bar.set_tab_title(index, shown_title)
			changed += 1
	elif node is TabContainer:
		var tabs := node as TabContainer
		for index: int in tabs.get_tab_count():
			var tab_title: String = tabs.get_tab_title(index)
			var shown_tab: String = line(tab_title)
			if shown_tab == tab_title or (shown_tab.is_empty() and tabs.is_tab_hidden(index)): continue
			if shown_tab.is_empty(): tabs.set_tab_hidden(index, true)
			else: tabs.set_tab_title(index, shown_tab)
			changed += 1
	if node is Window:
		var window_title: String = (node as Window).title
		if not window_title.is_empty():
			var shown_window: String = line(window_title)
			if shown_window != window_title: (node as Window).title = shown_window; changed += 1
	if node is Control and not (node as Control).tooltip_text.is_empty():
		var tooltip: String = (node as Control).tooltip_text
		var shown_tooltip: String = body(tooltip)
		if shown_tooltip != tooltip: (node as Control).tooltip_text = shown_tooltip; changed += 1
	return changed

## Labels: hidden when every line is developer text.
static func _scrub_text(node: Node, property: String, hide_empty: bool) -> int:
	var text: String = str(node.get(property))
	if text.is_empty() or str(node.get_meta(SHOWN_META, "")) == text: return 0
	var shown: String = body(text)
	var changed: int = 0
	if shown != text:
		node.set(property, shown)
		if shown.is_empty() and hide_empty and node is CanvasItem: (node as CanvasItem).visible = false
		changed = 1
	node.set_meta(SHOWN_META, shown)
	return changed

## Menu and option items: a developer-only item cannot be picked (disabled,
## shown as "-"; item indexes stay as the panel numbered them).
static func _scrub_items_popup(popup: PopupMenu) -> int:
	if popup == null: return 0
	var changed: int = 0
	for index: int in popup.item_count:
		var item: String = popup.get_item_text(index)
		if item.is_empty(): continue
		var shown: String = line(item)
		if shown == item: continue
		if shown.is_empty():
			popup.set_item_disabled(index, true)
			popup.set_item_text(index, "-")
		else:
			popup.set_item_text(index, shown)
		changed += 1
	return changed
