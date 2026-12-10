extends VBoxContainer
const SourceItems=preload("res://scripts/ui/source523_image_assets.gd")
const SourceSkills=preload("res://scripts/ui/source523_skill_buff_images.gd")
var service
var source: Dictionary={}
var origin: String=""
var revision: int=0
var selected: int=-1
var listing: ItemList
var detail: Label
var result: Label
var label_input: LineEdit
var confirm: Button

func configure(owner, request: Dictionary) -> void:
	service=owner;source=request.duplicate(true);origin=service.world.active_map_id
	name="SymbolTravelView";size_flags_vertical=Control.SIZE_EXPAND_FILL
	result=Label.new();result.name="SymbolTravelResult";result.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;result.hide();add_child(result)
	var remember_row:=HBoxContainer.new();add_child(remember_row)
	label_input=preload("res://scripts/ui/native_touch_line_edit.gd").new();label_input.name="SymbolBookmarkName";label_input.placeholder_text="기억 장소 이름";label_input.max_length=int(service.POLICY.name_limit);label_input.size_flags_horizontal=Control.SIZE_EXPAND_FILL;remember_row.add_child(label_input)
	button("현재 위치 기억","SymbolRemember",func() -> void: show_result(service.remember(label_input.text,revision)),remember_row)
	listing=preload("res://scripts/ui/native_touch_list.gd").new();listing.name="SymbolBookmarks";listing.size_flags_vertical=Control.SIZE_EXPAND_FILL;listing.custom_minimum_size.y=90;listing.item_selected.connect(select);add_child(listing)
	detail=Label.new();detail.name="SymbolTravelDetail";detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;add_child(detail)
	confirm=button("선택한 기억 장소로 이동","SymbolTravelConfirm",commit)
	confirm.expand_icon=true
	var bottom:=HBoxContainer.new();add_child(bottom)
	button("선택한 장소 삭제","SymbolForget",func() -> void: show_result(service.forget(selected,revision)),bottom)
	# 이름 변경: the selected mark takes the name typed above.
	button("이름 변경","SymbolRename",func() -> void: show_result(service.rename(selected,label_input.text,revision)),bottom)
	button("닫기 · 소모 없음","SymbolTravelCancel",func() -> void: service.world.hud._close_workspace(),bottom)
	refresh()
	# Opened from the original window's 이름 변경: that mark, its name to edit.
	var renaming: int=int(request.get("rename_index",-1))
	if renaming>=0 and renaming<listing.item_count:
		listing.select(renaming);select(renaming)
		label_input.text=str(service.marks()[renaming].name)

func button(caption: String, id: String, action: Callable, parent: Node=null) -> Button:
	if parent==null:parent=self
	var b=preload("res://scripts/ui/native_touch_button.gd").new();b.name=id;b.text=caption;b.custom_minimum_size.y=44;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.pressed.connect(action);parent.add_child(b);return b

func refresh() -> void:
	revision=int(service.runtime.state.revision);selected=-1;listing.clear()
	for row: Dictionary in service.marks():
		var region: String=str(service.world.maps_by_id.get(str(row.map_id),{}).get("name",row.map_id))
		listing.add_item(str(row.name)+("" if row.map_id==origin else " · "+region))
	select(-1)

func select(index: int) -> void:
	selected=index
	var offer: Dictionary=service.quote(index,source,origin,revision)
	detail.text=str(offer.message);confirm.disabled=not bool(offer.ok)
	bind_source_icon()

func bind_source_icon() -> void:
	confirm.icon=null
	for key: String in ["source523_image","source523_image_provenance","source523_image_status"]:
		if confirm.has_meta(key):confirm.remove_meta(key)
	if selected<0 or selected>=listing.item_count or not SourceItems.selected():return
	var original: Dictionary={"reason":"source_travel_icon_identity_required","source_status":"source_travel_icon_identity_required","texture":null,"provenance":{},"actual_game_consumption_observed":false}
	match str(source.get("kind","")):
		"original":
			# Reuse the same existing skill record as the travel quote. Its host
			# binding identifies SpellClass; a display name never identifies art.
			var record: Dictionary=service.world.original_skills.catalog.record_for(str(source.get("id","")))
			if not record.is_empty():original=SourceSkills.describe_skill(record,"IconID")
		"scroll":
			# The selected inventory key retrieves the consumed record. Only its
			# declared source ItemClass identity can select an original image.
			var record: Dictionary=service.world._find_catalog_item_record(str(source.get("name","")))
			if SourceItems.handles_item(record):original=SourceItems.describe_item(record)
		_:return
	confirm.icon=original.get("texture") as Texture2D
	var evidence: Dictionary=original.duplicate(true);evidence.erase("texture")
	evidence["travel_source_kind"]=str(source.get("kind",""))
	confirm.set_meta("source523_image",evidence)
	confirm.set_meta("source523_image_provenance",original.get("provenance",{}).duplicate(true))
	confirm.set_meta("source523_image_status",str(original.get("source_status",original.get("reason",""))))

func show_result(outcome: Dictionary) -> void:
	result.text=str(outcome.get("message","이동을 완료하지 못했습니다"));result.show();refresh()

func commit() -> void:
	var outcome: Dictionary=await service.travel_loading(selected,source,origin,revision)
	if outcome.ok:source={};origin=service.world.active_map_id
	show_result(outcome)
