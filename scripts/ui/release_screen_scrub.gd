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
## - text a panel sets after it opened: watch() filters again when nodes are
##   added under the panel or it is shown again (one pass per frame, no
##   polling); refresh() queues a pass after an in-place update. Nodes whose
##   text did not change are skipped.
## Debug and twilight_dev_ui builds are untouched. release_text.gd itself is
## not changed: it is an input of the startup bake producers.
const RELEASE = preload("res://scripts/ui/release_text.gd")
const FLAGS = preload("res://scripts/boot/build_flags.gd")
## A line naming any of these is verification text on a release screen.
const PATH_WORDS: Array[String] = ["res://", "user://", ".csb", ".json", ".zip", ".sp2", ".spr", "sha256", "SHA256", "sha8", "ZIP 설치", "팩 설치", "디버그", "개발 검증", "개발용"]
const SHOWN_META := &"_release_shown"
const WATCH_NAME := "ReleaseScreenScrubWatch"

## A " · " part saying a value is TWILIGHT's own rule ("자체 밸런스입니다",
## "자체 설정 · 노드 복원 아님") is a developer note: the part goes, the rest of
## the line stays. Elsewhere "자체 " is dropped as a word ("자체 교환비" ->
## "교환비"). PR5 of "개발화면 다 정리해" (2026-12-10).
const SELF_NOTE_WORDS: Array[String] = ["자체 밸런스", "자체 설정", "자체 규칙", "자체 판정", "자체 구현", "노드 복원"]

## One line as a release screen shows it, or "" when it is developer text.
## A notice asking the player to install original data ("원본523 ZIP을 설치해
## 주세요": the producer-held reason text of a missing pack) reads as a plain
## notice; an installer button ("… ZIP 설치") is hidden by PATH_WORDS.
const INSTALL_NOTICE := "ZIP을 설치"
const UNAVAILABLE := "자료를 사용할 수 없습니다."

## Skill summaries come from a sealed bake input (player_skills523.gd), so their
## remaining notes are read here: the date of a user decision goes, and a list
## of stat keys or names (["meleeDamage", "def"], ["양손검"]) reads as Korean
## words (2026-12-24).
const DECISION_NOTE := "\\s*\\(사용자 결정[^()]*\\)"
const KEY_LIST := "\\[(?:lb\\])?(?:&?\"[^\"\\[\\]]+\"(?:, )?)+\\]"
const KEY_NAMES := {"damageReduction":"대미지 리덕션", "reduction":"대미지 리덕션", "pveDamageReduction":"대미지 리덕션", "pvpDamageReduction":"PvP 대미지 리덕션", "pvp_damage_reduction":"PvP 대미지 리덕션", "pvpDamageReductionPct":"PvP 대미지 감소",
	"def":"방어력", "ac":"방어력", "mr":"마법 방어력", "hp":"최대 HP", "hpPct":"최대 HP", "mp":"최대 MP", "weight":"무게", "str":"STR", "dex":"DEX", "int":"INT", "con":"CON",
	"meleeHit":"근거리 명중", "source_melee_hit":"근거리 명중", "rangedHit":"원거리 명중", "source_ranged_hit":"원거리 명중", "magicHit":"마법 명중",
	"meleeDamage":"근거리 대미지", "source_melee_damage":"근거리 대미지", "rangedDamage":"원거리 대미지", "source_ranged_damage":"원거리 대미지", "pvpMeleeDamage":"PvP 근거리 대미지",
	"meleeCrit":"근거리 치명타", "rangedCrit":"원거리 치명타", "magicCrit":"마법 치명타", "dg":"근거리 회피", "source_melee_evasion":"근거리 회피", "er":"원거리 회피", "source_ranged_evasion":"원거리 회피", "pvpDg":"PvP 근거리 회피", "pvpEr":"PvP 원거리 회피",
	"attackSpeed":"공격 속도", "source_attack_speed_pct":"공격 속도", "castSpeed":"시전 속도", "speed":"이동 속도", "potionFlat":"물약 회복량", "potionPct":"물약 회복량", "source_potion_heal_decrease_raw":"물약 회복량", "source_hp_heal_decrease_raw":"HP 회복량",
	"taken":"받는 대미지", "receivedReductionPct":"받는 대미지 감소", "receivedPveReductionPct":"받는 대미지 감소", "receivedMeleeReductionPct":"근거리 대미지 감소", "source_melee_reduction_pct":"근거리 대미지 감소", "receivedRangedReductionPct":"원거리 대미지 감소", "source_ranged_reduction_pct":"원거리 대미지 감소", "source_ranged_reduction":"원거리 대미지 감소", "receivedMagicReductionPct":"마법 대미지 감소", "source_magic_reduction_pct":"마법 대미지 감소",
	"stunResistance":"스턴 내성", "holdResistance":"홀드 내성", "fearResistance":"공포 내성", "silenceResistance":"침묵 내성", "poisonResistance":"독 내성", "xpBonus":"경험치"}
## Table names left in those summaries (2026-12-25): [what to look for, pattern].
## LightRadius, SpellCost and the two range columns say nothing to a player; the
## number after CastDelay is the seconds and stays.
const TABLE_NOTES := [["LightRadius", " · LightRadius \\d+"], ["SpellCost", "^자기 대상 비용: SpellCost.*$"], ["IsAttackRange", " · 거리는 칸\\(CastRange / IsAttackRange\\)"], ["CastDelay", "CastDelay (?=\\d)"], ["연사로 교체", "효과\\d+의 (?=\\d연사)"]]
static var _table_notes: Dictionary = {}
static var _decision: RegEx = null
static var _key_list: RegEx = null

static func _skill_words(text: String) -> String:
	if text.begins_with("이전 명칭: []") or text.begins_with("이전 명칭: [lb]]") or text.begins_with("토글 ON/발동 비용 시점은"): return ""
	if text.begins_with("무기: []") or text.begins_with("무기: [lb]]"): return "무기: 제한 없음"
	if text.contains("사용자 결정"):
		if _decision == null: _decision = RegEx.create_from_string(DECISION_NOTE)
		text = _decision.sub(text, "", true).replace("PC 전용 대상 → 몬스터에 적용", "몬스터에게 적용")
	for note: Array in TABLE_NOTES:
		if not text.contains(note[0]): continue
		if not _table_notes.has(note[0]): _table_notes[note[0]] = RegEx.create_from_string(note[1])
		text = _table_notes[note[0]].sub(text, "", true)
	if text.contains("[\"") or text.contains("[&\"") or text.contains("[lb]"):
		if _key_list == null: _key_list = RegEx.create_from_string(KEY_LIST)
		for found: RegExMatch in _key_list.search_all(text):
			var names: Array[String] = []
			var quoted: PackedStringArray = found.get_string().split("\"")
			for index: int in range(1, quoted.size(), 2):
				# A Korean entry is a name already (["양손검", "창"]); an unknown key says nothing.
				var name: String = str(KEY_NAMES.get(quoted[index], quoted[index] if quoted[index].unicode_at(0) >= 0xAC00 else ""))
				if not name.is_empty() and not names.has(name): names.append(name)
			text = text.replace(found.get_string(), ", ".join(names) if not names.is_empty() else "효과")
	return text

static func line(text: String) -> String:
	var value: String = _skill_words(RELEASE.line(text, false))
	if value.contains(INSTALL_NOTICE): return UNAVAILABLE
	# "자체값" (a TWILIGHT value the player typed) is the player's own input.
	value = value.replace("자체값", "입력값")
	for word: String in PATH_WORDS:
		if value.contains(word): return ""
	if value.contains("자체") or value.contains("노드 복원"):
		var kept: Array[String] = []
		for part: String in value.split(" · "):
			var note: bool = false
			for word: String in SELF_NOTE_WORDS:
				if part.contains(word): note = true
			if not note: kept.append(part.replace("자체 ", "").strip_edges())
		value = " · ".join(kept).strip_edges()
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

## Re-filters `root` when its content changes (release builds only):
## a node added anywhere under it (a panel rebuilding its rows) or the panel
## being shown again queues one pass on the next frame; several changes in a
## frame share that pass. No polling (지연 최소화, 2026-12-10 review).
## A panel that only rewrites the text of existing nodes calls refresh(root)
## after its update. Idempotent: returns the watcher node.
static func watch(root: Node, developer: bool = FLAGS.developer_ui()) -> Node:
	if developer or root == null or not is_instance_valid(root): return null
	var existing: Node = root.get_node_or_null(WATCH_NAME)
	if existing != null: return existing
	var watcher := Node.new()
	watcher.name = WATCH_NAME
	watcher.set_meta(&"pending", false)
	root.add_child(watcher, false, Node.INTERNAL_MODE_BACK)
	var queue := func() -> void: refresh(root, false)
	var tree: SceneTree = root.get_tree()
	var added := func(node: Node) -> void:
		if is_instance_valid(root) and node != watcher and root.is_ancestor_of(node): queue.call()
	tree.node_added.connect(added)
	# The tree-wide signal is let go with the panel.
	watcher.tree_exiting.connect(func() -> void:
		if tree.node_added.is_connected(added): tree.node_added.disconnect(added))
	if root is CanvasItem:
		(root as CanvasItem).visibility_changed.connect(func() -> void:
			if (root as CanvasItem).is_visible_in_tree(): queue.call())
	return watcher

## Queues one filter pass over `root` on the next frame (release builds only).
static func refresh(root: Node, developer: bool = FLAGS.developer_ui()) -> void:
	if developer or root == null or not is_instance_valid(root): return
	var watcher: Node = root.get_node_or_null(WATCH_NAME)
	if watcher != null:
		if bool(watcher.get_meta(&"pending", false)): return
		watcher.set_meta(&"pending", true)
	(func() -> void:
		if not is_instance_valid(root): return
		if watcher != null and is_instance_valid(watcher): watcher.set_meta(&"pending", false)
		scrub(root, false)).call_deferred()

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
