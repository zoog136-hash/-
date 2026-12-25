extends VBoxContainer
const UI=preload("res://scripts/ui/renewal_theme.gd")
const BuildFlags=preload("res://scripts/boot/build_flags.gd")
const Texts=preload("res://scripts/ui/use_refusal_text.gd")
## UITextData_Korean: the original words of the combination screen.
const T_CONDITION=["UITextData_Korean",49144,"{0} 조합 조건"]
const T_APPLY=["UITextData_Korean",49394,"조합 적용"]
const T_APPLIED=["UITextData_Korean",49404,"조합 적용 중"]
const T_ASK=["UITextData_Korean",49324,"{0} 조합을 적용 하시겠습니까?"]
const T_DONE=["UITextData_Korean",49334,"{0} 조합 효과가 적용됩니다."]
## UIStaticTextData of the original 조합 page (CharacterInfo_EquipSlotSet_E,
## Nd_Help lines 1 and 4, and CharacterInfo_List_Combi), one line each here.
const HELP="특정 조합의 변신, 마법인형, 아이템을 보유 중일 때, 조합 조건을 만족할 수 있습니다. 카드와 장비는 소모되지 않습니다."
const CHOOSE="조건을 만족한 조합 중 하나를 선택하여 효과를 적용받을 수 있습니다."
const APPLYING="적용중"
const T_RELEASED=["UITextData_Korean",49344,"{0} 조합 효과가 해제되었습니다."]
var hud: Node
var runtime: RefCounted
var entries: ItemList
var detail: Label
var status: Label
var apply_button: Button
var release_button: Button
## The kind of each condition: one name can be both a 변신 and a 마법인형.
const KIND_NAMES={14:"변신 ",4:"마법인형 "}
## application_type:target of an effect (combinations/effects.gd STATUS, ELEMENTS).
const TARGET_NAMES={"2:6":"스턴","2:7":"홀드","2:8":"공포","3:1":"불","3:2":"물","3:3":"바람","3:4":"땅"}
var chosen: int=0
var _snapshot: Array=[]
var _refresh_elapsed: float=0
var _ownership_signature: int=0
func _process(delta: float) -> void:
	_refresh_elapsed+=delta
	if _refresh_elapsed<.5:return
	_refresh_elapsed=0
	var world: Node=hud.get_parent()
	var signature: int=hash([world.card_draw_fusion.owned,world.inventory,preload("res://scripts/loot/bag_digest.gd").of(world.item_instances),runtime.context(),runtime.progress])
	if signature!=_ownership_signature:
		_ownership_signature=signature;runtime.invalidate();refresh()
func _touch_button(label: String,callback: Callable,minimum: Vector2) -> Button:
	var button: Button=UI.button(label,callback,minimum)
	button.set_script(preload("res://scripts/growth/growth_touch_button.gd"))
	button.scroll_host=hud.workspace;button.scroll_area=get_parent() as ScrollContainer
	return button
func configure(controller: Node) -> void:
	hud=controller;runtime=hud.get_parent().combinations
	name="CombinationSelectionView";size_flags_horizontal=Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation",8)
	var help: Label=UI.label(HELP,13,UI.MUTED)
	help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;add_child(help)
	# The combinations are read from the installed pack; choosing a file by
	# hand is a developer tool.
	if BuildFlags.developer_ui():
		var install: Button=_touch_button("최신523 원본 자료 설치",_choose_source,Vector2(0,44));install.name="CombinationInstallSource";add_child(install)
	status=UI.label("",13,UI.GOLD);status.name="CombinationStatus";status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;add_child(status)
	entries=preload("res://scripts/ui/native_touch_list.gd").new();entries.name="CombinationList"
	entries.custom_minimum_size=Vector2(240,184);entries.size_flags_horizontal=Control.SIZE_EXPAND_FILL;entries.add_theme_constant_override("v_separation",28)
	entries.item_selected.connect(_select);add_child(entries)
	detail=UI.label("",13);detail.name="CombinationRequirements";detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;add_child(detail)
	var actions:=HBoxContainer.new();add_child(actions)
	apply_button=_touch_button(Texts.original(T_APPLY),_confirm_selection,Vector2(140,44));apply_button.name="CombinationApply";actions.add_child(apply_button)
	release_button=_touch_button("조합 해제",_confirm_release,Vector2(140,44));release_button.name="CombinationRelease";actions.add_child(release_button)
	refresh()
func refresh() -> void:
	_snapshot=runtime.snapshot();entries.clear()
	status.text=CHOOSE
	if not runtime.problem.is_empty():status.text=runtime.problem if BuildFlags.developer_ui() else Texts.IDENTITY.unavailable()
	if runtime.save_blocked:status.text="조합 기록을 확인할 수 없어 지금은 바꿀 수 없습니다."
	var selected_index: int=-1
	for row: Dictionary in _snapshot:
		var text: String=str(row.name)+(" · "+APPLYING if row.active else " · 적용 대기 (조건 부족)" if row.selected else " · 적용 가능" if row.status.ok else " · 조건 부족")
		var index: int=entries.add_item(text);entries.set_item_metadata(index,int(row.id))
		if int(row.id)==chosen:selected_index=index
	if selected_index<0 and not _snapshot.is_empty():selected_index=0
	if selected_index>=0:entries.select(selected_index);_select(selected_index)
	else:detail.text="원본 자료 설치 후 조합 목록을 확인할 수 있습니다." if BuildFlags.developer_ui() else "";apply_button.disabled=true
	release_button.disabled=int(runtime.progress.selected_id)==0 or runtime.save_blocked
func _select(index: int) -> void:
	if index<0 or index>=_snapshot.size():return
	var row: Dictionary=_snapshot[index];chosen=int(row.id)
	var lines: PackedStringArray=[Texts.original(T_CONDITION).replace("{0}",str(row.name))]
	for slot_index: int in range(row.slots.size()):
		var slot: Dictionary=row.slots[slot_index];var state: Dictionary=row.status.get("slots",[])[slot_index] if row.status.has("slots") else {}
		var alternatives: PackedStringArray=[]
		for req: Dictionary in slot.candidates:alternatives.append(str(KIND_NAMES.get(int(req.kind),""))+str(req.name)+(" +"+str(int(req.min_enchant))+" 이상" if int(req.kind)==24 else " 영구 보유"))
		lines.append(("[보유] " if bool(state.get("ok",false)) else "[부족] ")+" 또는 ".join(alternatives))
	lines.append("효과")
	for effect: Dictionary in row.effects:
		var label: String=str(effect.label)+" +"+String.num(float(effect.value),2).trim_suffix(".0")
		if effect.unit in ["Percentage","ValuePercent"]:label+="%"
		var target_name: String=str(TARGET_NAMES.get("%d:%d" % [int(effect.get("application_type",0)),int(effect.target)],"")) if int(effect.target)>0 else ""
		if not target_name.is_empty():label=target_name+" "+label
		lines.append(label)
	if not row.status.ok:lines.append(str(row.status.get("reason",row.status.get("error","조건이 부족합니다."))))
	var fee: int=int(runtime.policy.get("selection_fee_adena",0))
	if fee>0:lines.append("비용: "+UI.number_text(fee)+" 아데나")
	detail.text="\n".join(lines)
	apply_button.text=Texts.original(T_APPLIED if bool(row.active) else T_APPLY)
	apply_button.disabled=not bool(row.status.ok) or bool(row.selected) or runtime.save_blocked
func _confirm_selection() -> void:_confirm(chosen)
func _confirm_release() -> void:_confirm(0)
func _confirm(id: int) -> void:
	var quote: Dictionary=runtime.quote(id)
	if not quote.ok:status.text=str(quote.error);return
	var shown: String=str(runtime.rows.get(id if id!=0 else int(runtime.progress.selected_id),{}).get("name",""))
	var label: String="조합 해제" if id==0 else Texts.original(T_APPLY)
	var question: String=("%s 조합을 해제 하시겠습니까?" % shown) if id==0 else Texts.original(T_ASK).replace("{0}",shown)
	var dialog: Control=hud.confirm_source_action(label,question+("\n비용: "+UI.number_text(int(quote.fee))+" 아데나" if int(quote.fee)>0 else ""),"해제" if id==0 else "적용",func(_count: int) -> void:
		var result: Dictionary=runtime.request_selection(id,int(quote.revision),str(Time.get_ticks_usec())+":"+str(int(quote.revision)),quote.signature)
		if not is_instance_valid(self):return
		refresh();status.text=Texts.original(T_RELEASED if id==0 else T_DONE).replace("{0}",shown) if result.ok else str(result.error)
		if hud.has_method("show_message"):hud.show_message(status.text))
	if dialog==null:return
	# The source box owns its two input rectangles. Only legacy Buttons
	# need a native touch adapter in installations without an original UI.
	for button: Control in [dialog.confirm_button,dialog.cancel_button]:
		if button is Button:button.set_script(preload("res://scripts/ui/native_touch_button.gd"))
func _choose_source() -> void:
	var chooser:=FileDialog.new();chooser.name="CombinationSourceChooser";chooser.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	chooser.access=FileDialog.ACCESS_FILESYSTEM;chooser.filters=PackedStringArray(["*.zip ; 최신523 Content 원본"])
	add_child(chooser);chooser.file_selected.connect(func(path: String) -> void:
		var result: Dictionary=runtime.install_source(path);refresh()
		if not result.ok:status.text=str(result.error)
		chooser.queue_free())
	chooser.canceled.connect(chooser.queue_free);chooser.popup_centered_ratio(.8)
