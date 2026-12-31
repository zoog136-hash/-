extends VBoxContainer

# Inspected reference: official LineageM menu/UI guide and the live Light
# detail capture at https://www.inven.co.kr/board/lineagem/5056/3048 .
# Reference values are not imported into gameplay.
# Presentation only. The owning shop/skill view retains every transaction,
# selected ID, quantity limit, readiness decision and effect implementation.
const FLAGS=preload("res://scripts/boot/build_flags.gd")
const SCRUB=preload("res://scripts/ui/release_screen_scrub.gd")
const STAT_EFFECTS=preload("res://scripts/progression/stat_effects523.gd")
const UI=preload("res://scripts/ui/renewal_theme.gd")
const Surfaces=preload("res://scripts/ui/reference_surfaces.gd")
const SOURCE523=preload("res://scripts/skills/player_skills523.gd")
const DETAIL=preload("res://scripts/ui/original_ui/source_main_skill_detail.gd")
const SOURCE_IMAGES=preload("res://scripts/ui/source523_image_assets.gd")
const SKILL_IMAGES=preload("res://scripts/ui/source523_skill_buff_images.gd")
var owner_view: Node
var picture: TextureRect
var title: Label
var category: Label
var source: RichTextLabel
var scroll: ScrollContainer
var total: Label
var raw_skill_text: String=""
var info_text: String=""
var info_tab: Button
var source_tab: Button
var source_active: bool=false

func _hero() -> HBoxContainer:
	var surface:=PanelContainer.new()
	Surfaces.apply_inset(surface,7)
	add_child(surface)
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	surface.add_child(row)
	var slot:=PanelContainer.new()
	slot.mouse_filter=Control.MOUSE_FILTER_IGNORE
	slot.add_theme_stylebox_override("panel",UI.slot_recess())
	row.add_child(slot)
	picture=TextureRect.new()
	picture.name="SelectionPicture"
	picture.custom_minimum_size=Vector2(56,56)
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
	slot.add_child(picture)
	var words:=VBoxContainer.new()
	words.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(words)
	title=UI.label("",17)
	title.name="SelectionTitle"
	title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	words.add_child(title)
	category=UI.label("",12,UI.MUTED)
	category.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	words.add_child(category)
	return row

func _scroller(parent: Control) -> void:
	scroll=ScrollContainer.new()
	scroll.name="SelectionInformationScroll"
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	source.reparent(scroll)
	source.fit_content=true
	source.scroll_active=false
	source.custom_minimum_size=Vector2.ZERO
	source.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	source.add_theme_font_size_override("normal_font_size",13)
	owner_view.hud.workspace.register_scroll_drag(scroll,source)

func bind_shop(view: Node,side: VBoxContainer) -> void:
	name="ShopSelectionSheet"
	owner_view=view;source=view.detail
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	side.add_child(self);side.move_child(self,0)
	_hero();_scroller(self)
	var price:=PanelContainer.new()
	Surfaces.apply_inset(price,7)
	side.add_child(price);side.move_child(price,1)
	var line:=HBoxContainer.new();price.add_child(line)
	line.add_child(UI.label("구매 금액",13,UI.MUTED))
	total=UI.label("",16,UI.GOLD)
	total.name="ShopTotalPrice"
	total.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	total.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	line.add_child(total)
	Surfaces.action(view.purchase)

func _table(rows: Array) -> String:
	var text: String="[table=2]"
	for row: Array in rows:
		text+="[cell expand=1]%s[/cell][cell expand=1][right]%s[/right][/cell]" % [UI.safe(row[0]),UI.safe(row[1])]
	return text+"[/table]"

func show_shop(item_name: String,record: Dictionary,quantity: int,price: int,owned: int,wallet: int) -> void:
	if SOURCE_IMAGES.handles_item(record):
		UI.apply_item_visual(picture,record,item_name,owner_view.hud.item_image_index.get("아이템",{}),"detail")
	else:
		UI.clear_item_visual(picture)
		picture.texture=UI.item_icon(record,item_name,owner_view.hud.item_image_index.get("아이템",{}))
	title.text=item_name
	title.add_theme_color_override("font_color",UI.grade(str(record.get("grade","일반"))))
	category.text=str(owner_view.selected[2])+" · 보유 "+UI.number_text(owned)+"개"
	var description: String=str(record.get("desc",record.get("description","")))
	source.text=UI.safe(description)+("\n\n" if not description.is_empty() else "")
	source.text+="[b]"+UI.safe(item_name)+" · 구매 정보[/b]\n"+_table([["판매 단가",UI.money_text(price)+" 아데나"],["선택 수량",UI.number_text(quantity)+"개"],["합계",UI.money_text(maxi(0,price)*quantity)+" 아데나"],["보유 아데나",UI.money_text(wallet)]])
	total.text=UI.money_text(price*quantity)+" 아데나" if price>0 else "구매 불가"

func clear_shop() -> void:
	UI.clear_item_visual(picture)
	picture.texture=null;title.text="상품을 선택하세요";category.text=""
	total.text="—"
	scroll.scroll_vertical=0

func bind_skill(view: Node,old_scroll: ScrollContainer,side: VBoxContainer) -> Control:
	name="SkillSelectionSheet"
	owner_view=view;source=view.detail
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	old_scroll.get_parent().add_child(self)
	var hero: HBoxContainer=_hero()
	view.preview_button.reparent(hero)
	view.preview_button.text="미리보기"
	view.preview_button.custom_minimum_size=Vector2(72,32)
	view.preview_button.add_theme_font_size_override("font_size",12)
	var controls:=VBoxContainer.new()
	hero.add_child(controls)
	view.preview_button.reparent(controls)
	var toggle: Button=UI.button("습득 · 출처",func() -> void:_switch_skill_tab(not source_active),Vector2(84,32))
	toggle.add_theme_font_size_override("font_size",12)
	toggle.toggle_mode=true
	controls.add_child(toggle)
	info_tab=toggle;source_tab=toggle
	var controller: Node=view.hud.original_main_ui_controller
	if is_instance_valid(controller) and controller.original_skill_detail_available():
		var native_detail: Button=UI.button("원본 상세",func() -> void:
			if not view.selected.is_empty() and not controller.show_original_skill_detail(view.selected):
				view.hud.show_message("원본 스킬 상세를 열 수 없습니다"),Vector2(84,32))
		native_detail.add_theme_font_size_override("font_size",12)
		controls.add_child(native_detail)
	picture.custom_minimum_size=Vector2(40,40)
	view.preview_button.custom_minimum_size=Vector2(84,32)
	old_scroll.reparent(self)
	scroll=old_scroll
	(side.get_child(0) as Control).hide()
	var surface: Control=hero.get_parent()
	surface.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	surface.reparent(side);side.move_child(surface,0)
	view.hud.workspace.register_scroll_drag(scroll,surface)
	for button: Button in [source_tab,view.preview_button]:view.hud.workspace.register_scroll_drag(scroll,button)
	source.fit_content=true;source.scroll_active=false;source.custom_minimum_size=Vector2.ZERO
	view.hud.workspace.register_scroll_drag(scroll,source)
	view.cooldown.reparent(self)
	var actions: Control=view.learn_button.get_parent()
	actions.reparent(self)
	view.summon_controls.reparent(self)
	visibility_changed.connect(_fit_skill_chrome)
	resized.connect(_fit_skill_chrome)
	call_deferred("_fit_skill_chrome")
	return self

func _fit_skill_chrome() -> void:
	if not is_instance_valid(owner_view) or not is_instance_valid(owner_view.search):return
	var compact_detail: bool=is_visible_in_tree() and owner_view.size.x<660
	var filters: Control=owner_view.find_child("SkillFiltersToggle",true,false)
	filters.visible=not compact_detail or owner_view.search.get_parent().visible
	var scope: Control=owner_view.find_child("SkillReferenceTabs",true,false)
	if scope!=null:scope.visible=not compact_detail and not owner_view.focus_only
	for child: Node in owner_view.get_children():
		if child is Label and child.text.begins_with("Lv."):child.visible=not compact_detail

func show_skill() -> void:
	var selected: Dictionary=owner_view.selected
	if selected.is_empty():
		SKILL_IMAGES.clear(picture)
		picture.texture=null;title.text="선택한 스킬 없음";category.text=""
		info_text=source.text;raw_skill_text=source.text
		_show_skill_tab();return
	raw_skill_text=source.text
	var identity: String=str(selected.get("id",selected.get("name","")))
	picture.texture=null
	var source_image: Dictionary=SKILL_IMAGES.describe_skill(selected)
	if source_image.handled:
		SKILL_IMAGES.apply(picture,source_image,"skill_detail")
	else:
		SKILL_IMAGES.clear(picture)
		for index: int in range(owner_view.filtered.size()):
			var record: Dictionary=owner_view.filtered[index]
			if index<owner_view.cards.item_count and str(record.get("id",record.get("name","")))==identity:
				picture.texture=owner_view.cards.get_item_icon(index)
				break
	title.text=str(selected.get("name",""))
	title.add_theme_color_override("font_color",UI.grade(str(selected.get("grade","일반"))))
	category.text=str(selected.get("class",""))+" · "+str(selected.get("grade","일반"))+" · "+("패시브" if owner_view.RULES.shown_passive(selected) else "액티브")
	info_text=raw_skill_text
	var original: bool=selected.get("origin","") in ["LINEAGEM_20250617","LINEAGEM_CURRENT_LOCAL_20261029","OFFICIAL_REFERENCE_20261029"]
	var blocked: bool=bool(selected.get("runtime_blocked",false))
	var learned: bool=false
	if original and not blocked:
		var world: Node=owner_view.hud.get_parent()
		var skill: Dictionary=world.original_skills.catalog.resolve(selected)
		var toggle: bool = str(skill.get("mode","")) in ["source_toggle","toggle_proc"]
		category.text=str(selected.get("class",""))+" · "+str(selected.get("grade","일반"))+" · "+("패시브" if str(skill.get("activation","active"))=="passive" else "ON/OFF" if toggle else "액티브")
		learned=world.original_skills.catalog.owned(selected)
		category.text+=" · "+("습득 완료" if learned else "미습득")
		var rows: Array=[]
		if not owner_view.RULES.is_passive(skill):
			rows=[["소모 MP / HP","%d / %d" % [STAT_EFFECTS.reduced_mp(int(SOURCE523._number(skill.get("mp"))),STAT_EFFECTS.mp_percent(world)),int(SOURCE523._number(skill.get("hp")))]],["재사용","%.1f초" % (SOURCE523._number(skill.get("cooldown"))*world.original_skills.reuse_factor(skill))],["지속시간",SOURCE523.duration_text(skill)]]
			if skill.has("attack_change523"):
				var shots: Dictionary=skill.attack_change523
				rows=[["단일 발사 MP","%d" % STAT_EFFECTS.skill_mp(world,shots.off)],["단일 발사 재사용","%.1f초" % (float(shots.off.cooldown)*world._skill_cooldown_factor())],["연속 발사 MP","%d" % STAT_EFFECTS.skill_mp(world,shots.on)],["사거리","%d칸" % int(shots.off.range_cells)]]
			if str(skill.get("progression523",{}).get("kind",""))=="repeat":
				var firing: Dictionary=world.original_skills.progression.repeat_skill(selected)
				if not firing.is_empty():
					rows=[["반복 발사 MP / HP","%d / %d" % [STAT_EFFECTS.skill_mp(world,firing),int(firing.hp)]],["발사 재료",SOURCE523.material_text(firing)],["발사 수 / 간격","%d회 / %.2f초(%s)" % [int(firing.hits),float(firing.cooldown),"원본 CastDelay" if bool(firing.source523_repeat_cadence.apply_cast_delay) else str(firing.source523_repeat_cadence.basis)]],["ON/OFF 전환 소모","0 / 0"]]
			if not str(skill.get("source523_block_reason", "")).is_empty():
				rows[0] = ["523 원문 MP / HP","%d / %d" % [int(skill.source523.mp_cost_raw),int(skill.source523.hp_cost_raw)]]
		if skill.get("reference_approx523", false):
			var costs: Dictionary = skill.get("proc_items", {}) if toggle else skill.get("items", {})
			var material: Array[String] = []
			for item: String in costs: material.append("%s ×%d" % [item,int(costs[item])])
			if not material.is_empty(): rows.append(["발동 재료" if toggle else "시전 재료"," · ".join(material)])
		rows.append(["사용 무기","제한 없음" if skill.get("weapons",[]).is_empty() else " · ".join(skill.weapons)])
		if skill.has("source523"):
			rows.append(["523 대상",SOURCE523.target_text(skill.source523)])
			if not skill.source523.applied.is_empty(): rows.append(["시전 재료",SOURCE523.material_text(skill)])
			if skill.source523.applied.has("mana"): rows.append(["MP 회복","%d · 기본 단계" % int(skill.mana)])
		info_text=_table(rows)+"\n\n[b]효과[/b]\n"+UI.safe(DETAIL.plain_summary(skill,str(skill.get("runtime_desc",selected.get("desc","")))))+"\n\n"+("습득 완료" if learned else UI.safe(world.original_skills.catalog.reason(selected)))
		if skill.has("recovery523"):category.text="원본 + TWILIGHT 설정 · "+category.text
		if skill.has("progression523"):category.text="원본 실행 + TWILIGHT 설정 · "+category.text
		owner_view.quick_button.text="퀵슬롯 · 수동 전환" if toggle else "퀵슬롯 · 자동"
		if bool(selected.get("local_design",false)) and not selected.has("estimated523"):info_text=raw_skill_text
		else: info_text+=SOURCE523.detail_text(skill)
		if not str(skill.get("source523_block_reason", "")).is_empty():
			category.text+=" · 523 사용 보류"
			info_text="[color=#dfb168]"+UI.safe(skill.source523_block_reason)+"[/color]\n\n"+info_text
	if selected.has("estimated523") or selected.get("reference_approx523", false): category.text="TWILIGHT 추정 · "+category.text
	if blocked:category.text+=" · 실행 보류"
	elif not bool(selected.get("local_design",false)):
		var service: TwilightOriginalSkillService = owner_view.hud.get_parent().original_skills
		var runtime: Dictionary = service.catalog.resolve(selected)
		if owner_view.RULES.shown_passive(runtime): owner_view.use_button.text = "패시브 · 자동 적용"
		elif runtime.get("mode") in ["source_toggle","toggle_proc"]:
			var enabled: bool = service.progression.is_on(selected) if runtime.mode == "source_toggle" else service.original_procs.is_on(str(runtime.id))
			owner_view.use_button.text = "OFF · 비활성화" if enabled else "스킬 사용" if runtime.has("attack_change523") else "ON · 활성화"
		else: owner_view.use_button.text = "스킬 사용"
	owner_view.learn_button.visible=original and not learned and not blocked
	owner_view.book_button.visible=original and not learned and not blocked
	owner_view.use_button.visible=blocked or not original or learned
	owner_view.quick_button.visible=blocked or not original or learned
	_show_skill_tab()

func _switch_skill_tab(show_source: bool) -> void:
	if owner_view.hud.workspace.was_scroll_dragged(scroll):return
	source_active=show_source
	_show_skill_tab()

func _show_skill_tab() -> void:
	source_tab.set_pressed_no_signal(source_active)
	source_tab.text="사용 정보" if source_active else "습득 · 출처"
	source.text=raw_skill_text if source_active else info_text
	if not owner_view.selected.is_empty():
		var catalog: TwilightOriginalSkillCatalog = owner_view.hud.get_parent().original_skills.catalog
		var resolved: Dictionary = catalog.resolve(owner_view.selected)
		var meta: Dictionary = resolved.get("relic_spell_effect", {})
		if bool(meta.get("estimate_declared", false)) and not category.text.contains("TWILIGHT 추정"): category.text += " · TWILIGHT 추정"
		var relic_text: String = catalog.RELIC_LEVELS.EFFECTS.detail_text(resolved, source_active)
		if not relic_text.is_empty(): source.text += "\n\n" + UI.safe(relic_text)
	# Release and playtest builds: how a value was decided (TWILIGHT 추정 / 근사 /
	# 설정, 523 원본) is verification text, not the player's (2026-11-29).
	if not FLAGS.developer_ui():
		category.text=SCRUB.line(category.text)
		source.text=SCRUB.body(source.text)
		# The owner's detail text and button tooltips (스킬북 가격, 재료 가격).
		preload("res://scripts/ui/release_screen_scrub.gd").scrub(owner_view,false)
	scroll.scroll_vertical=0
