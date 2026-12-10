extends RefCounted
## The actual quest window a player uses, whichever is bound. With the
## original UI pack the HUD opens the original Quest_All window
## (source_main_quest_window.gd, renewal_hud.open_quests); without it the text
## list (quest_view). Both accept through the same World claim.

## The open window after renewal_hud.open_quests(): {"kind": "original" |
## "text", "window": ...}, or {} when neither opened.
static func opened(world: Node) -> Dictionary:
	var hud: Node = world.hud
	var controller: Variant = hud.get("original_main_ui_controller")
	if is_instance_valid(controller) and controller.has_method("quest_window_is_open") and controller.quest_window_is_open():
		return {"kind": "original", "window": controller.get("_quest_window")}
	if is_instance_valid(hud.get("quest_view")):
		return {"kind": "text", "window": hud.quest_view}
	return {}

## The rows the original window lists on `category`'s tab (its own model).
static func original_rows(window: RefCounted, category: String) -> Array[Dictionary]:
	window._select_category(category)
	return window._rows()

## Presses [수락] of `target` in the open original window, as a player
## would: the row on the target's own tab is selected and its receive button's
## bound action (_receive) runs. Returns "" or the reason it could not.
static func press_original(world: Node, target: String) -> String:
	var shown: Dictionary = opened(world)
	if shown.get("kind", "") != "original": return "the original quest window is not open"
	var window: RefCounted = shown.window
	var quest: Dictionary = world.quest_service.index.get(target, {})
	var listed: bool = false
	original_rows(window, str(quest.get("category", "main")))
	# A player opens the quest's QuestLevel chapter with its chapter button.
	var chapter: int = window._quest_chapter(int(quest.get("source_id", 0)))
	if chapter > 0: window._select_chapter(chapter)
	for row: Dictionary in window._rows():
		if str(row.get("id", "")) == target and bool(row.get("available", false)): listed = true
	if not listed: return "%s is not an acceptable row of its tab" % target
	window._select_quest(target)
	window._receive(target)
	return ""
