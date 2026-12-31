extends RefCounted
## Bounded timing annotations on the existing slow-frame record. Read
## at_us against diagnostics.draw_callbacks.probe_usec, not wall time.
## Button callbacks can contain entire window builds. Never add spans.
const Hitch = preload("res://scripts/boot/frame_hitch_log.gd")
const KEEP_PER_KIND := 4
const WINDOWS := [
	"attendance", "awakening_result", "box_probability", "buff_info", "card_awakening", "card_change",
	"card_collection", "card_dispatch", "card_fusion", "card_gacha", "change", "clan",
	"craft_result", "currency", "death", "doll_explore", "domination_stone", "dungeon",
	"emblem", "enchant_result", "enchant", "forge", "fusion_result", "gacha_craft_result",
	"gacha_craft", "gender", "guardian_enchant", "guardian_find", "guardian", "half_elixir", "holy_altar",
	"item_book", "mastery", "memory", "monsterbook", "mystery_card", "oman_tower",
	"option_awakening", "option", "orim_skill", "pass", "post", "production",
	"pvp_book", "quest", "quick_change", "quick_summon", "ranking", "refine", "reward_select",
	"schedule", "shop", "siege", "skill_card", "skill", "stat_detail", "stat",
	"storage", "store", "symbol", "teleport", "title", "totem",
	"trade", "trial_dungeon",
]
const ACTIONS := {
	"_retry":"retry", "open_all":"open_all", "open_card":"card", "_next":"next",
	"_go_to_fusion":"fusion", "_close_requested":"close", "close":"close",
	"_confirm":"confirm", "_cancel":"cancel", "_buy_requested":"buy",
	"_special_pressed":"special", "_sell_requested":"sell",
}

static func _screen(owner: Object) -> String:
	if not is_instance_valid(owner): return "other"
	var script: Script = owner.get_script() as Script
	if script == null: return "other"
	var base := script.resource_path.get_file().get_basename()
	if not base.begins_with("source_main_") or not base.ends_with("_window"): return "other"
	var screen := base.trim_prefix("source_main_").trim_suffix("_window")
	return screen if screen in WINDOWS else "other"

## Reserve the position before entering a callback. A nested action must
## not replace or reorder its caller. Counts beyond the bound cost one int.
static func _begin(kind: String, owner: Object, action: String) -> String:
	if not Hitch.enabled or Hitch._last_frame <= 0 or OS.get_thread_caller_id() != OS.get_main_thread_id(): return ""
	var key := "ui.trace." + kind
	Hitch.count_untrailed(key)
	var position: int = Hitch._counters[key]
	if position > KEEP_PER_KIND: return ""
	var prefix := "%s.%d.%s.%s." % [key, position, _screen(owner), action]
	Hitch.count_untrailed(prefix + "at_us", Hitch.now() - Hitch._last_frame)
	return prefix

static func button(callback: Callable) -> String:
	if not callback.is_valid(): return ""
	return _begin("button", callback.get_object(), ACTIONS.get(callback.get_method(), "other"))

static func window(owner: Object, replacing: bool) -> String:
	return _begin("window", owner, "replace" if replacing else "open")

static func finish(prefix: String) -> void:
	if prefix.is_empty() or not Hitch._counters.has(prefix + "at_us"): return
	var begin: int = Hitch._counters[prefix + "at_us"]
	var spent: int = maxi(0, Hitch.now() - Hitch._last_frame - begin)
	Hitch.count_untrailed(prefix + "duration_us", spent)
	_add_total(prefix, spent)

## "window.shop.open" / "button.shop.buy" -> [times, usec, longest usec] of the
## run. The slow-frame rows keep only the worst frames, so the 523.2064 report
## said how long windows took to build but not which windows.
const REPORT_ROWS: int = 24
static var _totals: Dictionary = {}
## The last window opened or rebuilt, for the memory record; read with take_window.
static var _last_window: String = ""

static func take_window() -> String:
	var name: String = _last_window
	_last_window = ""
	return name

static func _add_total(prefix: String, spent: int) -> void:
	# ui.trace.<kind>.<position>.<screen>.<action>.
	var parts: PackedStringArray = prefix.split(".", false)
	if parts.size() != 6: return
	if parts[2] == "window": _last_window = parts[4]
	var row: Array = _totals.get_or_add("%s.%s.%s" % [parts[2], parts[4], parts[5]], [0, 0, 0])
	row[0] += 1
	row[1] += spent
	row[2] = maxi(row[2], spent)

## [[name, times, total ms, longest ms]] with the largest totals first.
static func summary() -> Array:
	var rows: Array = []
	for name: String in _totals: rows.append([name, _totals[name][0], _totals[name][1] / 1000, _totals[name][2] / 1000])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2] or (a[2] == b[2] and a[0] < b[0]))
	return rows.slice(0, REPORT_ROWS)

## The window just built: its node count, distinct textures and their
## RGBA8-equivalent size (ui.trace.window.<n>.<screen>.<action>.nodes /
## textures / texture_kb). Only for the bounded, already-kept window traces;
## the walk reads the built tree and changes nothing.
static func contents(prefix: String, scene: Node) -> void:
	if prefix.is_empty() or not is_instance_valid(scene) or not Hitch._counters.has(prefix + "at_us"): return
	var nodes: int = 0
	var seen: Dictionary = {}
	var texels: int = 0
	var stack: Array[Node] = [scene]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		nodes += 1
		var texture: Texture2D = null
		if node is Sprite2D: texture = (node as Sprite2D).texture
		elif node is TextureRect: texture = (node as TextureRect).texture
		elif node is NinePatchRect: texture = (node as NinePatchRect).texture
		if texture != null and not seen.has(texture.get_instance_id()):
			seen[texture.get_instance_id()] = true
			texels += texture.get_width() * texture.get_height()
		stack.append_array(node.get_children())
	Hitch.count_untrailed(prefix + "nodes", nodes)
	Hitch.count_untrailed(prefix + "textures", seen.size())
	Hitch.count_untrailed(prefix + "texture_kb", texels * 4 / 1024)
