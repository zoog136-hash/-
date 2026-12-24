extends RefCounted
## Sale rules saved before dropped 523 items could be sold by them: asks the
## player once, with what they would sell now, before those items sell too. Sold
## items cannot be bought back. Only the sale of those items waits for the
## answer; hunting, the schedule and depositing never do. The question and
## its words are a TWILIGHT choice, shown in the game's usual message box.
const UI = preload("res://scripts/ui/renewal_theme.gd")
const IDENTITY = preload("res://scripts/ui/source523_item_identity.gd")
const MAP_LOADING = preload("res://scripts/boot/dungeon_loading.gd")
const SCROLL_BOX = preload("res://scripts/ui/auto_inventory_confirmation.gd")
const TITLE: String = "자동 판매 확인"
const ACCEPT: String = "판매 시작"
const REVIEW: String = "목록 보기"

## A merchant who buys, the automatic settings or the schedule was opened.
static func window_opened(hud: Node) -> void:
	var world: Node = hud.get_parent()
	if waiting(world) and not fighting(world): ask(hud)

static func waiting(world: Node) -> bool:
	var service: Variant = world.get("inventory_automation") if is_instance_valid(world) else null
	return service != null and not service.sale_confirmed()

## In town, standing still with no window open: once for each character while
## the game runs. True when the question was shown.
static func ask_in_town(world: Node) -> bool:
	var hud: Node = world.get("hud")
	if not is_instance_valid(hud) or not hud.has_method("original_review") or world.get("field_map") == null or not is_instance_valid(world.get("player")): return false
	if world.get("_boot_overlay_active") == true or world.get("returning_to_character_lobby") == true or hud.get("class_picker_initial") == true: return false
	if MAP_LOADING.busy(world): return false
	if int(world.hp) <= 0 or not world.field_map.is_safe(world.player.global_position) or fighting(world): return false
	if not world.player.click_path.is_empty() or world.player.velocity.length_squared() > 1.0 or _covered(hud): return false
	return ask(hud) != null

## AUTO or a schedule trip is running, or a monster is after the player.
static func fighting(world: Node) -> bool:
	if world.player.auto_enabled or world.inventory_automation.maintenance.schedule_settings().phase != "idle": return true
	for monster: Node in world.monsters_root.get_children(): if float(monster.get("aggro_remaining") if monster.get("aggro_remaining") != null else 0.0) > 0.0: return true
	return false

static func _covered(hud: Node) -> bool:
	if hud.workspace.visible or is_instance_valid(hud.companion_window) and hud.companion_window.visible: return true
	if is_instance_valid(hud.original_main_ui_controller) and hud.original_main_ui_controller.any_window_open(): return true
	return hud.blocks_world_input(hud.get_viewport().get_visible_rect().get_center())

static func ask(hud: Node) -> Control:
	var root: Node = hud.get_node("Root")
	for child: Node in root.get_children(): if child.name == "TwilightConfirmation" and not child.is_queued_for_deletion(): return null
	var service: RefCounted = hud.get_parent().inventory_automation
	var question: Dictionary = service.sale_question()
	if not question.get("ok",false): return null
	var accept := func(_count: int) -> void:
		var saved: Dictionary = service.confirm_sale(question.rules)
		hud.show_message("자동 판매를 시작합니다" if saved.ok else str(saved.reason))
		_refresh(hud)
	var dialog: Control = hud.original_review(TITLE,_body(question),accept)
	if dialog == null:
		dialog = SCROLL_BOX.new()
		root.add_child(dialog)
		dialog.configure(TITLE,_body(question),ACCEPT,accept)
	dialog.relabel(ACCEPT,REVIEW,func() -> void: hud.open_inventory_automation_settings("sell",false))
	return dialog

static func _refresh(hud: Node) -> void:
	if is_instance_valid(hud.transaction_view) and hud.active_section == "inventory_automation": hud.transaction_view._refresh()

## The whole sum comes first; the message box pages a long list.
static func _body(question: Dictionary) -> String:
	var lines: Array[String] = ["이제 사냥에서 얻은 아이템도 자동으로 판매됩니다.","판매한 아이템은 되찾을 수 없습니다.","지금 판매할 아이템 · 합계 %s 아데나" % UI.number_text(int(question.payment))]
	for row: Dictionary in question.rows:
		var line: String = "%s 가방 %s개" % [IDENTITY.plain_text(str(row.name)),UI.number_text(int(row.held))]
		if int(row.quantity) > 0: line += " 중 %s개 · %s 아데나" % [UI.number_text(int(row.quantity)),UI.number_text(int(row.payment))]
		else: line += " · 지금은 판매 안 함"
		lines.append(line)
	return "\n".join(lines)
