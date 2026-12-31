extends Control
const IDENTITY_ROWS = preload("res://scripts/ui/source523_item_identity.gd")
const GRADE = preload("res://scripts/loot/current523_item_grade.gd")
const RETIRED_ITEMS = preload("res://scripts/loot/retired_runtime_items523.gd")
const PERIOD = preload("res://scripts/loot/item_period_aliases523.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
## Explicit source entity selection. Opening/cancelling never debits inventory.
const DROPS = preload("res://scripts/loot/patch523_monster_drops.gd")
const IMAGES = preload("res://scripts/ui/source523_image_assets.gd")
var use_service: GDScript
var world: Node
var record: Dictionary
var choices: ItemList
var confirm: Button
var committing: bool = false
## Owned current-523 physical stack: the native stack's read-only selection
## proposal (choices already filtered to the current class, ownership request).
var pending: Dictionary = {}
var _owned_name: String = ""
var last_claim: Dictionary = {}
var _by_group: Dictionary = {}

func configure(owner: Node, item: Dictionary) -> void:
	world = owner
	record = item.duplicate(true)
	use_service = load("res://scripts/loot/patch523_item_use.gd")

func configure_owned(owner: Node, item_name: String, proposal: Dictionary) -> void:
	world = owner
	pending = proposal.duplicate(true)
	_owned_name = item_name
	var named: Variant = owner.call("_find_catalog_item_record", item_name) if owner.has_method("_find_catalog_item_record") else {}
	record = (named as Dictionary).duplicate(true) if named is Dictionary and not (named as Dictionary).is_empty() else {"name":item_name}
	use_service = load("res://scripts/loot/patch523_item_use.gd")

func _choice_rows() -> Array:
	if not pending.is_empty(): return pending.get("choices", [])
	var rows: Array = []
	for reward: Dictionary in NATIVE_FIELDS.full(record).get("source_use_spec",{}).get("rewards",[]):
		if RETIRED_ITEMS.item(reward.get("item_class_id")):continue
		if use_service.class_matches(reward.get("class_ids",[]),world.BASE508.source_class_id(world.job_class)): rows.append(reward)
	return rows

func _ready() -> void:
	name = "Patch523RewardChoice"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 100
	var shade := ColorRect.new()
	shade.color = Color(0,0,0,0.85)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-300,-220)
	panel.size = Vector2(600,440)
	add_child(panel)
	var margin := MarginContainer.new()
	for side: String in ["left","right","top","bottom"]: margin.add_theme_constant_override("margin_"+side,16)
	panel.add_child(margin)
	var content := VBoxContainer.new()
	margin.add_child(content)
	var title := Label.new()
	title.text = str(box_info().name)+(" · 그룹마다 1개 선택" if selection_group_count()>1 else " · 1개 선택")
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(title)
	var note := Label.new()
	var bag: bool = pending.get("selection_kind", "") == "source_selectable_bag"
	var source_hint: String = selection_hint()
	if pending.has("choice_title"): note.text = source_hint if selection_group_count()>1 else "영웅 변신 카드 중 1개 선택"
	else: note.text = "목록·수량·축복·강화·직업 조건: 원본 523 상자 행 · 1종 선택: 원본 아이템 설명" if bag else "목록·수량·축복·직업 조건: 원본 523\n장비 초기 강화 +0: 원본 수치 없음 · TWILIGHT 설정에서 사용/해제"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(note)
	for fixed: Dictionary in pending.get("fixed_rewards",[]):
		var item: Dictionary=DROPS.definition_id(str(PERIOD.canonical(int(fixed.item_class_id)))).get("native_record",{})
		var guaranteed := Label.new()
		guaranteed.text="확정 보상: %s ×%d" % [str(NATIVE_FIELDS.field(item,"source_display_name",item.get("name",""))),int(fixed.amount)]
		guaranteed.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		content.add_child(guaranteed)
	choices = ItemList.new()
	choices.name = "SourceRewardChoices"
	choices.custom_minimum_size.y = 260
	choices.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(choices)
	var use_source_images: bool = IMAGES.selected()
	var source_images: Dictionary = {}
	for reward: Dictionary in _choice_rows():
		var id: int = PERIOD.canonical(int(reward.item_class_id))
		var item: Dictionary = DROPS.cached_definition(str(id)).get("native_record",{})
		if item.is_empty(): item = DROPS.definition_id(str(id)).get("native_record",{})
		var blessing: String = str({1:"일반",2:"축복",3:"저주"}.get(int(reward.bless_raw),"미확인 상태"))
		var level: String = ""
		if DROPS.equipment(item) and reward.get("enchant") == null: level = " · 자체 초기 +0"
		elif reward.get("enchant") != null and int(reward.enchant) > 0: level = " · +%d" % int(reward.enchant)
		var choice_title: String = _choice_name(reward,item)
		var index: int = choices.add_item("%s ×%d · %s%s" % [choice_title,int(reward.amount),blessing,level])
		# The reward's original grade colour (ItemClass.GradeID -> ColorTable).
		var tint: Dictionary = GRADE.color_info({"source_grade_id":IDENTITY_ROWS.row(id).get("GradeID")})
		if tint.get("ok",false): choices.set_item_custom_fg_color(index, tint.color)
		if use_source_images:
			# This existing provider field is ItemClass.ID. Claim identity stays
			# the separate source_entity_id stored below, never a numeric alias.
			var original: Dictionary = describe_choice_icon(id,choice_title)
			choices.set_item_icon(index,original.get("texture") as Texture2D)
			var presentation: Dictionary = original.duplicate(true)
			presentation.erase("texture")
			source_images[index] = presentation
		choices.set_item_metadata(index,int(reward.source_entity_id))
	if use_source_images:
		choices.set_meta("source523_reward_item_images",source_images)
	var buttons := HBoxContainer.new()
	content.add_child(buttons)
	var cancel := Button.new()
	cancel.name = "CancelSourceReward"
	cancel.text = "취소 · 상자 보존"
	cancel.pressed.connect(queue_free)
	buttons.add_child(cancel)
	confirm = Button.new()
	confirm.name = "ClaimSourceReward"
	confirm.text = "선택 보상 받기"
	confirm.expand_icon = true
	confirm.disabled = true
	confirm.pressed.connect(_claim)
	buttons.add_child(confirm)
	if selection_group_count()>1:
		choices.select_mode = ItemList.SELECT_MULTI
		choices.item_clicked.connect(_click_grouped_row)
	else:
		choices.item_selected.connect(func(index: int) -> void:
			confirm.disabled = committing
			_sync_confirm_icon(index))
	# The original 523 선택 보상 window (RewardSelectBoxScene) shows the same
	# rows and claims through claim_entity; this dialog stays (hidden) as the
	# owner its callers know.
	var hud_node: Variant = world.get("hud") if is_instance_valid(world) else null
	var controller: Variant = hud_node.get("original_main_ui_controller") if is_instance_valid(hud_node) else null
	if is_instance_valid(controller) and controller.has_method("try_open_feature_window"):
		var native: Dictionary = controller.try_open_feature_window("reward_select",[self])
		if native.get("handled",false): visible = false

static func _choice_name(reward: Dictionary,item: Dictionary) -> String:
	var exact: String=str(reward.get("source_choice_label",reward.get("exact_choice_card",{}).get("source_choice_label","")))
	return exact if not exact.is_empty() else str(NATIVE_FIELDS.field(item,"source_display_name",item.get("name","")))

## A box may use a TestItem solely as an authored, display-only option.
## Resolve the same original bytes for both selectors without issuing an item.
static func describe_choice_icon(item_id: int, title: String = "") -> Dictionary:
	var info: Dictionary = IMAGES.describe_item_class(item_id,title)
	if info.get("reason") != "source_test_item_excluded": return info
	var icon: Dictionary = IMAGES.resolve_consumer("ItemClass",item_id,"IconID")
	if icon.get("ok",false) and icon.get("texture") is Texture2D:
		info.status = "choice_preview_original"
		info.reason = ""
		info.provenance = icon.get("provenance",{})
		info.path = str(info.provenance.get("path",""))
		info.texture = icon.texture
		info.original_bytes_unchanged = true
	return info

func _sync_confirm_icon(index: int) -> void:
	confirm.icon = null
	if confirm.has_meta("source523_reward_item_image"): confirm.remove_meta("source523_reward_item_image")
	if not IMAGES.selected() or index < 0 or index >= choices.item_count: return
	var source_images: Dictionary = choices.get_meta("source523_reward_item_images",{})
	if not source_images.has(index): return
	confirm.icon = choices.get_item_icon(index)
	var evidence: Dictionary = source_images[index].duplicate(true)
	evidence.erase("texture")
	confirm.set_meta("source523_reward_item_image",evidence)

func selection_group_count() -> int:
	return pending.get("selection_groups", []).size()

func selection_hint() -> String:
	if selection_group_count()>1:
		var names: PackedStringArray=[]
		for group: Dictionary in pending.selection_groups:
			names.append(str(group.label).trim_prefix("선택 보상(").trim_suffix(")"))
		return "%s · 각각 1개" % " / ".join(names)
	if pending.has("choice_title") and pending.get("fixed_rewards",[]).size()==1:
		var fixed: Dictionary=pending.fixed_rewards[0]
		var item: Dictionary=DROPS.definition_id(str(PERIOD.canonical(int(fixed.item_class_id)))).get("native_record",{})
		return "확정 보상 · %s ×%d" % [NATIVE_FIELDS.field(item,"source_display_name",item.get("name","")),int(fixed.amount)]
	return ""

# A second tap in the same lane changes its choice. The other lane stays.
func pick_grouped_entity(entity_id: int) -> void:
	for row: Dictionary in pending.get("choices", []):
		if row.get("source_entity_id")==entity_id:
			_by_group[int(row.source_choice_group)]=entity_id
			return

func selected_group_entities() -> Array:
	return _by_group.values()

func _click_grouped_row(index: int, _point: Vector2, button: int) -> void:
	if button!=MOUSE_BUTTON_LEFT or committing:return
	pick_grouped_entity(int(choices.get_item_metadata(index)))
	var selected: Array=selected_group_entities()
	choices.deselect_all()
	for i: int in range(choices.item_count):
		if int(choices.get_item_metadata(i)) in selected:choices.select(i,false)
	confirm.disabled=selected.size()!=selection_group_count()
	_sync_confirm_icon(index)

func _claim() -> void:
	if selection_group_count()>1:
		claim_grouped_entities()
	elif not committing and choices.get_selected_items().size()==1:
		claim_entity(int(choices.get_item_metadata(choices.get_selected_items()[0])))

## The choices for the original 523 선택 보상 window
## (source_main_reward_select_window): {entity_id, item_class_id, name,
## amount, blessing, enchant} per row, in the list's order.
func original_rows() -> Array:
	var rows: Array = []
	for reward: Dictionary in _choice_rows():
		var id: int = PERIOD.canonical(int(reward.item_class_id))
		var item: Dictionary = DROPS.cached_definition(str(id)).get("native_record",{})
		if item.is_empty(): item = DROPS.definition_id(str(id)).get("native_record",{})
		rows.append({"entity_id":int(reward.source_entity_id),"item_class_id":id,"name":_choice_name(reward,item),
			"amount":int(reward.amount),"blessing":int(reward.get("bless_raw",0)),"enchant":int(reward.enchant) if reward.get("enchant") != null else 0})
	return rows

## The box's own name and ItemClassID (the original window's box slot).
func box_info() -> Dictionary:
	var original: Dictionary = pending.get("original_item",{}) if pending.get("original_item") is Dictionary else {}
	var id: Variant = original.get("ID", original.get("source_item_class_id", record.get("source_item_class_id", 0)))
	var title: String=str(pending.get("choice_title",NATIVE_FIELDS.field(record,"source_display_name",record.get("name",""))))
	return {"name":title,"item_class_id":int(id) if typeof(id) in [TYPE_INT,TYPE_FLOAT] else 0}

## How many boxes the original window's quantity buttons may open at once.
func maximum_openings() -> int:
	return maxi(1,int(pending.get("quantity_offer",{}).get("maximum",1)))

## How many of this box the player owns: also for a box that opens one at a
## time (its own debit, period or several groups), which has no quantity offer.
func owned_boxes() -> int:
	if pending.has("quantity_offer"): return maxi(1,int(pending.quantity_offer.get("remaining",1)))
	var key: String = _owned_name if not _owned_name.is_empty() else str(record.get("name",""))
	return maxi(1,int(world.inventory.get(key,1))) if is_instance_valid(world) and world.get("inventory") is Dictionary else 1

## Claims the reward `entity_id` (the list's own claim); true when the box
## was used and this dialog closes. `count`: boxes the original window chose;
## 0 asks for the count of a stack.
func claim_entity(entity_id: int, count: int=0) -> bool:
	return _commit_choice(entity_id,count)

func claim_grouped_entities() -> bool:
	var selection: Array=selected_group_entities()
	return selection_group_count()>1 and selection.size()==selection_group_count() and _commit_choice(selection)

func _commit_choice(selection: Variant, count: int=0) -> bool:
	if committing: return false
	committing = true
	if confirm != null: confirm.disabled = true
	if not pending.is_empty():
		if pending.has("quantity_offer") and selection is int:
			var resume:=preload("res://scripts/loot/box_open_quantity.gd").prompt_selected.bind(weakref(world),pending,selection,count)
			tree_exited.connect(resume,CONNECT_DEFERRED|CONNECT_ONE_SHOT)
			queue_free()
			return true
		last_claim = world.consumable_service.claim_owned_original_selection(pending.get("original_item",{}),preload("res://scripts/loot/box_open_quantity.gd").current_request(world,pending.get("ownership_request",{})),selection)
		world.hud.show_message(str(last_claim.get("message",last_claim.get("reason","원본 선택 보상 연결 대기"))))
		if last_claim.get("ok",false) and last_claim.get("saved",false) and last_claim.get("consumed")==1:
			queue_free()
			return true
		committing = false
		if confirm != null: confirm.disabled = false
		return false
	if use_service.claim_selection(world,record,int(selection)):
		queue_free()
		return true
	committing = false
	if confirm != null: confirm.disabled = false
	return false

func _exit_tree() -> void:
	if is_instance_valid(world) and is_instance_valid(world.hud) and world.hud.has_meta("patch523_reward_choice") and world.hud.get_meta("patch523_reward_choice") == self:
		world.hud.remove_meta("patch523_reward_choice")
