extends RefCounted
## Actual existing Ainhasad owner -> original count and information entry.
## Stage comes from AinhasadService, including its orb override.
const WALLET="UI/Main/Hud_PayLayout.csb"
const WALLET_SHA="74289dc69d7c3a53d9f48206f16d8ff0b9b30ce13b8b69153165663d844f61bf"
const MEMBER="UI/Main/Hud_BlessPoint.csb"
const SHA256="97c33507483cdb6517a9d6b671ffad92b757a62e79c3269b590316722dafd2a1"
const SLOT="UI/Main/Hud_EinSlot.csb"
const SLOT_SHA="8b8e324d39da49f2ff9d2fc23dfd3e7953eccd2dea8b2caec57b18b0be0df168"
const PROJECT=184
const SLOT_PROJECT=9056
const BUTTON=9336
const AMOUNT=792
const INFO: Array[int]=[8312,7924,6656,6324,5992,4560,4232]
## The tooltip's 드래곤의 보호 rows (Text_List_Buff_On / _Off): the existing
## 드래곤의 용옥 timer (ainhasad_service dragon_orb_remaining).
const BUFF_ON=3148
const BUFF_OFF=2788
const BUFF: Array[int]=[BUFF_ON,BUFF_OFF]
## The title mark and lines, and the two level rules the game applies: 60레벨
## 이상부터 축복 소모량 감소 (world level_reduction_percent) and 아이템 사용시,
## 추가 충전 보너스 (charge_multiplier_percent, first row level 85). 아데나 획득
## 보너스, 자동 충전 기준 설정 and the list's 충 전 have no rule here, so they
## stay out (드래곤의 용옥 #124662 has no use rule either).
const CHARGE_BONUS=3516
const DETAIL: Array[int]=[7040,2404,2024,5292,4932,CHARGE_BONUS]
const CHARGE_NEEDS_LEVEL="85lv 도달 필요"

class BlessingInput extends RefCounted:
	var host: WeakRef
	func activate() -> Dictionary:
		var hud: Object=host.get_ref() if host!=null else null
		if not is_instance_valid(hud) or not hud.has_method("_toggle_ain_window"):return {"ok":false,"code":"source_blessing_existing_information_owner_required"}
		var button: Variant=hud.get("v20_leaf_button")
		if not button is BaseButton or not is_instance_valid(button) or button.disabled:return {"ok":false,"code":"source_blessing_existing_entry_disabled"}
		hud.call("_toggle_ain_window")
		return {"ok":true,"dispatched":true,"method":"existing HUD._toggle_ain_window","game_state_written":false}

static func source_state(hud: Object) -> Dictionary:
	if not is_instance_valid(hud) or not hud.has_method("_toggle_ain_window"):return {"ok":false,"code":"source_blessing_existing_information_owner_required"}
	var state: Variant=hud.get("v20_ain_state")
	var button: Variant=hud.get("v20_leaf_button")
	var panel: Variant=hud.get("v20_ain_panel")
	if not state is Dictionary or typeof(state.get("blessing"))!=TYPE_INT or state.blessing<0:return {"ok":false,"code":"source_blessing_actual_integer_required"}
	if not button is BaseButton or not is_instance_valid(button) or not panel is Control or not is_instance_valid(panel):return {"ok":false,"code":"source_blessing_existing_information_control_required"}
	var shown: Variant=hud.get("v20_ain_open")
	var info: Dictionary={}
	var exp_rate: Variant=state.get("exp_rate")
	var adena_rate: Variant=state.get("adena_rate")
	if typeof(exp_rate) in [TYPE_INT,TYPE_FLOAT] and typeof(adena_rate) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(exp_rate)) and is_finite(float(adena_rate)) and exp_rate>=0 and adena_rate>=0:
		# This is the existing hud_v20.set_ain_state display conversion. Rates
		# come from the owner; no source preview700% or drop/EXP rule is used.
		info={"exp_text":"%d%%" % int(float(exp_rate)*100.0),"adena_text":"%d%%" % int(float(adena_rate)*100.0)}
		var orb: int=maxi(0,int(state.get("dragon_orb_remaining",0))) if typeof(state.get("dragon_orb_remaining")) in [TYPE_INT,TYPE_FLOAT] else 0
		info["buff_on"]=orb>0
		info["buff_text"]=buff_text(orb)
		var bonus: int=int(state.get("item_charge_bonus_pct",0))
		info["bonus_text"]="%d%%" % bonus if bonus>0 else CHARGE_NEEDS_LEVEL
	return {"ok":true,"amount":state.blessing,"stage":int(state.get("stage",-1)),"disabled":button.disabled,"info":info,"info_visible":bool(shown if shown is bool else panel.visible) and not info.is_empty()}

## "드래곤의 보호 버프 적용 중 (20일)" as the client's row reads; under a day
## in hours.
static func buff_text(seconds: int) -> String:
	if seconds<=0:return "드래곤의 보호 버프 없음"
	var days: int=int(seconds/86400)
	return "드래곤의 보호 버프 적용 중 (%s)" % ("%d일" % days if days>0 else "%d시간" % maxi(1,int(seconds/3600)))

## Resolve only the numbered stages of the pinned original slot. Do this
## once per mount. Older partial packs may contain only the frame + count.
static func _read_icons(node: Dictionary, icons: Dictionary, allowed: Variant) -> void:
	var offset: int=int(node.get("_offset",-1))
	if node.get("classname") in ["Sprite","ImageView"] and offset>=0 and (not allowed is Array or allowed.has(offset)):
		var options: Dictionary=node.get("options",{})
		var widget: Dictionary=options.get("widgetOptions",options.get("nodeOptions",options))
		var name: String=str(widget.get("name",""))
		for stage: int in 5:
			if name=="Sp_Icon_"+str(stage):icons[stage]=offset
	for child: Dictionary in node.get("children",[]):_read_icons(child,icons,allowed)

static func stage_icons(pack: RefCounted) -> Dictionary:
	if not pack.has_method("scene") or pack.manifest.get("files",{}).get(SLOT,{}).get("sha256")!=SLOT_SHA:return {}
	var icons: Dictionary={}
	_read_icons(pack.scene(SLOT).get("nodeTree",{}),icons,pack.manifest.get("node_scopes",{}).get(SLOT))
	return icons if icons.size()==5 else {}

static func build(pack: RefCounted, hud: Object, with_icons: bool=true) -> Dictionary:
	for spec: Array in [[WALLET,WALLET_SHA,[PROJECT]],[MEMBER,SHA256,[BUTTON,SLOT_PROJECT]],[SLOT,SLOT_SHA,[3496,AMOUNT]]]:
		if pack==null or pack.manifest.get("files",{}).get(spec[0],{}).get("sha256")!=spec[1]:return {"ok":false,"code":"source_blessing_original_identity_unavailable","member":spec[0]}
		var allowed: Variant=pack.manifest.get("node_scopes",{}).get(spec[0])
		for offset: int in spec[2]:
			if allowed is Array and not allowed.has(offset):return {"ok":false,"code":"source_blessing_original_scope_unavailable","member":spec[0],"offset":offset}
	var state: Dictionary=source_state(hud)
	if not state.get("ok",false):return state
	var input=BlessingInput.new()
	input.host=weakref(hud)
	# The lambda below holds `input`; a Callable(input, ...) would not.
	var scope: Array[int]=[BUTTON,SLOT_PROJECT]
	var bindings: Dictionary={BUTTON:{"role":"button","activate":func() -> Dictionary: return input.activate(),"displaystate":not state.disabled},SLOT_PROJECT:{"role":"project","source_node_offsets":[3496,AMOUNT],"bindings":{AMOUNT:{"role":"source_text","text":str(state.amount)}}}}
	var icons: Dictionary=stage_icons(pack) if with_icons else {}
	for stage: int in icons:
		var offset: int=icons[stage]
		bindings[SLOT_PROJECT].source_node_offsets.append(offset)
		bindings[SLOT_PROJECT].bindings[offset]={"visible":stage==state.stage}
	var info_in_scope: bool=true
	var allowed: Variant=pack.manifest.get("node_scopes",{}).get(MEMBER)
	if allowed is Array:
		for offset: int in INFO:
			if not allowed.has(offset):info_in_scope=false
	if info_in_scope:
		scope.append_array(INFO)
		bindings[172]={"visible":state.info_visible}
		for offset: int in [6656,6324,5992]:bindings[offset]={"role":"static_source_text"}
		bindings[4560]={"role":"source_text","text":str(state.info.get("exp_text",""))}
		bindings[4232]={"role":"source_text","text":str(state.info.get("adena_text",""))}
		var buff_in_scope: bool=true
		if allowed is Array:
			for offset: int in BUFF:
				if not allowed.has(offset):buff_in_scope=false
		if buff_in_scope and state.info.has("buff_text"):
			scope.append_array(BUFF)
			bindings[BUFF_ON]={"role":"source_text","text":str(state.info.buff_text),"visible":bool(state.info.buff_on)}
			bindings[BUFF_OFF]={"role":"source_text","text":str(state.info.buff_text),"visible":not bool(state.info.buff_on)}
		if not allowed is Array or DETAIL.all(func(offset: int) -> bool: return allowed.has(offset)):
			scope.append_array(DETAIL)
			for offset: int in [5292,4932]:bindings[offset]={"role":"static_source_text"}
			bindings[CHARGE_BONUS]={"role":"source_text","text":str(state.info.get("bonus_text",""))}
	return {"ok":true,"state":state,"icons":icons,"info_in_scope":info_in_scope,"source_node_offsets":[PROJECT],"bindings":{PROJECT:{"role":"project","source_node_offsets":scope,"bindings":bindings}},"partial_source_scene":true,"complete_screen_contract":false}

static func refresh(scene: Node2D, state: Dictionary, info_in_scope: bool, icons: Dictionary={}, previous_stage: int=-1) -> Dictionary:
	var slot: Dictionary=scene.project_player([PROJECT,SLOT_PROJECT])
	var parent: Dictionary=scene.project_player([PROJECT])
	if not slot.get("ok",false):return slot
	if not parent.get("ok",false):return parent
	var result: Dictionary=slot.player.set_bound_text(AMOUNT,str(state.amount))
	if not result.get("ok",false):return result
	if previous_stage!=state.stage:
		for stage: int in icons:
			result=slot.player.set_bound_visible(icons[stage],stage==state.stage)
			if not result.get("ok",false):return result
	var node: Variant=parent.player.source_nodes.get(BUTTON)
	var button: Variant=(node.get_meta("source_button") if node.has_meta("source_button") else null) if is_instance_valid(node) else null
	if not is_instance_valid(button):return {"ok":false,"code":"source_blessing_original_button_unavailable"}
	if (button.get("current_state")=="disabled")!=state.disabled:
		result=parent.player.set_bound_displaystate(BUTTON,not state.disabled)
		if not result.get("ok",false):return result
	if info_in_scope:
		for pair: Array in [[4560,"exp_text"],[4232,"adena_text"]]:
			result=parent.player.set_bound_text(pair[0],str(state.info.get(pair[1],"")))
			if not result.get("ok",false):return result
		if state.info.has("buff_text") and parent.player.source_nodes.has(BUFF_ON) and parent.player.source_nodes.has(BUFF_OFF):
			for pair: Array in [[BUFF_ON,true],[BUFF_OFF,false]]:
				result=parent.player.set_bound_text(pair[0],str(state.info.buff_text))
				if not result.get("ok",false):return result
				result=parent.player.set_bound_visible(pair[0],bool(state.info.buff_on)==pair[1])
				if not result.get("ok",false):return result
		if state.info.has("bonus_text") and parent.player.source_nodes.has(CHARGE_BONUS):
			result=parent.player.set_bound_text(CHARGE_BONUS,str(state.info.bonus_text))
			if not result.get("ok",false):return result
		result=parent.player.set_bound_visible(172,state.info_visible)
	return result
