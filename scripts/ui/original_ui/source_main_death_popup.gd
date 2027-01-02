extends RefCounted
## The original 523 사망 패널티 popup (DeathPenalty_Popup_Recovery, its Restart
## page) shown after a saved death. It only presents what scripts/death/
## runtime.gd recorded for the death and calls its resurrect(); every rule,
## loss and save stays there.
##
## Original evidence: UIStaticTextData DEATHPENALTY_POPUP_RECOVERY\* names the
## nodes (Btn_Restart_Center 재시작, Desc 경험치 손실, ItemInfo 아이템 손실,
## Text_Info 24시간 보관, Text_Info_Exception 세이프티 존, Notice 복구 슬롯);
## UIText 43432 "손실 방어 {0:.1f}%", 43442 "추가 손실 {0:.1f}%", 11002/11012/11022 the slot notices;
## ConstantData 11091 DeathPenaltyPopupShowDelay (ms) the delay after death.
## Fx_Defense(_Loop) is the experience row's Text_Before -> Text_After change
## for a reduced loss, Fx_Loss(_Loop) for a raised one.
##
## TWILIGHT 해석 (no original rule supplied):
## - Text_Before is the loss before the killer's 죽음 (in an older record:
##   before the former reduction), Text_After the recorded loss, each
##   "-N (x.x%)" of the level's requirement as in the original sample; without
##   a change only the recorded loss is shown.
## - Panel_Effct (승리 전달 메시지) holds the killer's message, his emoticon on
##   both sides and his effect (ai_users/pvp_messages.gd). The effect scenes are
##   mounted from the main UI pack: the phone's complete pack lacks their atlas.
##   Without a message, or for any other death, the panel stays out.
## - Opponent (공격한 대상) is shown for a PvP death by an AI user only; 부활 요청, 부활(N), 관전, 확인 and the
##   지구라트 notice have no TWILIGHT system and stay hidden.
## - A lost item takes DP_Slot01 without an Fx layer (Fx_Item_Loss is the
##   original 추가 손실 mark, Fx_Item_Defense 손실 방어; TWILIGHT records neither).
##   Unused slots are hidden.
## - The slot notice appears when two or fewer recovery slots of a kind
##   remain, with (used/capacity) as the recovery window's own count.
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const NativeIcons=preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const CommonSource=preload("res://scripts/resources/current523_definition_rows.gd")
const COMPLETE=preload("res://scripts/ui/original_ui/source_complete_ui_scope.gd")
## Byte ranges of the installed complete pack (the main UI pack does not
## carry these members), rebuilt with tools/ui/build_scene_scope_index.py.
const INDEX="res://data/ui/current523_death_penalty_popup_index.json"
const ROOT="UI/FloatingUi/DeathPenalty_Popup_Recovery.csb"
const SLOT="UI/FloatingUi/DeathPenalty_Slot.csb"
const COMMON_SLOT="UI/CommonUi/Common_Slot.csb"
const PVP_SOURCE=preload("res://scripts/ai_users/pvp_message_source523.gd")
const EFFECTS=preload("res://scripts/ai_users/pvp_message_settings.gd").EFFECTS
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const EXIT_TASKS=preload("res://scripts/boot/exit_task_drain.gd")
const PREWARM=preload("res://scripts/ui/original_ui/source_window_prewarm.gd")
const Kit=preload("res://scripts/ui/original_ui/source_main_window_kit.gd")
const PANEL="Restart/Panel_Effct/"
## Panel_On/Icon_Emotion_1 and _2 of ROOT.
const EMOTICON_NODES: Array=[27816,27516]
const MEMBER_SCOPES={COMMON_SLOT:[15728,15316,15012]}
const REQUIRED: Array[String]=[ROOT,SLOT,COMMON_SLOT]
const SLOTS: Array[String]=["DP_Slot01","DP_Slot02","DP_Slot03","DP_Slot04","DP_Slot05","DP_Slot06"]
const SLOT_FX: Array[String]=["Fx_Item_Defense_Layout","Fx_Item_Loss_Layout","Fx_Item_Break_Layout","Fx_Item_Keep_Layout"]
const DELAY_CONSTANT_ID: int=11091
const NOTICE_REMAINING: int=2
const TEXT_DEFENSE="손실 방어 %.1f%%"
const TEXT_LOSS="추가 손실 %.1f%%"
const TEXT_EXP_NOTICE="경험치 복구 슬롯이 얼마 남지 않았습니다."
const TEXT_ITEM_NOTICE="아이템 복구 슬롯이 얼마 남지 않았습니다."
const TEXT_SLOT_NOTICE="복구 슬롯 부족시 오래 보관된 아이템부터 삭제됩니다."
signal restarted
var _pack: RefCounted
var _tree: RefCounted
var _hud: WeakRef
var _service: Object
var _design_size: Vector2
var _scene: Node2D
var _tooltip: bool=false
var _entry_id: String=""
var last_result: Dictionary={}
var last_action: Dictionary={}
static var _scope_pack: RefCounted
static var _opened: bool=false

## The popup's members from the installed complete pack; null without it.
static func pack() -> RefCounted:
	if not _opened:
		_opened=true
		_scope_pack=COMPLETE.adopt(_finish_read()) if _read_task>=0 else COMPLETE.open_selected(INDEX)
		if _scope_pack!=null:
			var external: Dictionary=_scope_pack.manifest.get("externally_bound_texture_nodes",{}).duplicate()
			external[ROOT]=external.get(ROOT,[])+EMOTICON_NODES
			_scope_pack.manifest["externally_bound_texture_nodes"]=external
	return _scope_pack

## Reading and checking the popup's part of the complete pack took most of the
## frame of the session's first death (PC 46 of 75 ms, more while its files are
## not in the file cache). A worker does it during the original delay. False:
## nothing to read ahead (already open, or no complete pack).
static var _read_task: int=-1
static var _read: Dictionary={}
static func read_ahead() -> bool:
	if _opened:return false
	if _read_task<0:
		if not COMPLETE.selected():return false
		_read={}
		_read_task=WorkerThreadPool.add_task(_read_scope.bind(_read),false,"Original death popup")
		if _read_task<0:return false
		EXIT_TASKS.track(_read_task)
	return true

static func _read_scope(into: Dictionary) -> void:
	into["scope"]=COMPLETE.read_selected(INDEX)

static func reading() -> bool:
	return _read_task>=0 and not WorkerThreadPool.is_task_completed(_read_task)

static func _finish_read() -> Dictionary:
	EXIT_TASKS.untrack(_read_task)
	WorkerThreadPool.wait_for_task_completion(_read_task)
	_read_task=-1
	var scope: Dictionary=_read.get("scope",{})
	_read={}
	return scope

## Reads and cuts the popup's pictures on a worker and uploads them a few
## milliseconds a frame during the original delay (2 s): the frame that opens
## the popup decoded all of them (PC 0.36 s). An earlier open finds what is ready.
## An AI user's kill also shows his message effect, from the main pack.
## `wanted` is true while this death still waits for its popup; false (revived,
## opened, shown again) ends it.
static func prepare(service: Object, wanted: Callable) -> void:
	_preparation+=1
	var own: int=_preparation
	_preparing=true
	PREWARM.warm(pack(),REQUIRED,PREWARM.MAX_BYTES,wanted)
	await _prepare_message(service,wanted)
	if own==_preparation:_preparing=false

static var _preparation: int=0
static var _preparing: bool=false
static func preparing() -> bool:
	return _preparing

static func _prepared(wanted: Callable) -> bool:
	var tree: SceneTree=Engine.get_main_loop()
	while PREWARM.running() and PREWARM.is_wanted(wanted):await tree.process_frame
	return PREWARM.is_wanted(wanted)

static func _prepare_message(service: Object, wanted: Callable) -> void:
	# One preparation runs at a time: the message's follows the popup's own.
	if not await _prepared(wanted):return
	var entry: Dictionary=service._entry(str(service.state.dead_id))
	if not bool(entry.get("pvp",false)):return
	var said: Dictionary=_killer_message(service.world,str(entry.get("pvp_killer","")))
	var main: RefCounted=_main_pack(service.world.hud)
	if said.is_empty() or main==null or not main.manifest.get("scenes",{}).has(_effect_member(said)):return
	PREWARM.warm(main,[_effect_member(said)] as Array[String],PREWARM.MAX_BYTES,wanted)
	await _prepared(wanted)

## The popup is open: it holds its pictures itself. Without one, what was
## prepared for it goes.
static func settle(opened: bool) -> void:
	if opened:PREWARM.keep_due()
	else:PREWARM.release_due()

## The main pack's fonts are the same pinned files, already read and drawn with:
## its own copy cost the opening frame a read, a hash and every glyph again.
static func _share_fonts(pack: RefCounted, main: RefCounted) -> void:
	if main==null or main==pack or not main.get("_fonts") is Dictionary:return
	var files: Dictionary=pack.manifest.get("files",{})
	for member: String in files:
		if member.ends_with(".ttf") and str(main.manifest.get("files",{}).get(member,{}).get("sha256",""))!=str(files[member].get("sha256","-")):return
	pack._fonts=main._fonts

static func _main_pack(hud: Object) -> RefCounted:
	var controller: Variant=hud.get("original_main_ui_controller") if hud!=null else null
	return controller.get("_pack") if is_instance_valid(controller) else null

static func _effect_name(said: Dictionary) -> String:
	return EFFECTS[clampi(int(said.effect),1,EFFECTS.size())-1]

static func _effect_member(said: Dictionary) -> String:
	return "UI/Effect/Effect_Source/%s.csb" % _effect_name(said)

func configure(pack: RefCounted, hud: Node, design_size: Vector2) -> Dictionary:
	if pack==null:return {"ok":false,"handled":false,"code":"source_death_popup_scope_unavailable"}
	for member: String in REQUIRED:
		if not pack.manifest.get("scenes",{}).has(member):return {"ok":false,"handled":false,"code":"source_death_popup_member_missing","member":member}
	_pack=pack
	_tree=NamedTree.new(pack,MEMBER_SCOPES)
	_hud=weakref(hud)
	_design_size=design_size
	_share_fonts(pack,_main_pack(hud))
	return {"ok":true,"configured":true}

## DeathPenaltyPopupShowDelay in seconds; -1 when the original row is absent.
static func show_delay() -> float:
	var row: Dictionary=CommonSource.row("ConstantData",DELAY_CONSTANT_ID)
	if row.get("Name")!="DeathPenaltyPopupShowDelay" or not str(row.get("Value","")).is_valid_int():return -1.0
	return float(int(row.Value))/1000.0

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

func scene() -> Node2D:
	return _scene if is_open() else null

func open(parent: Node, service: Object) -> Dictionary:
	if not is_instance_valid(parent) or service==null:return _fail("source_death_popup_host_unavailable")
	var dead_id: String=str(service.state.get("dead_id",""))
	if dead_id.is_empty():return _fail("source_death_popup_not_dead")
	_service=service
	_entry_id=dead_id
	_tooltip=false
	return _stage(parent)

func close() -> void:
	var previous: Node2D=_scene
	_scene=null
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

## --- Model ------------------------------------------------------------------

## What the popup shows for the death entry (also read by checks).
func model() -> Dictionary:
	var entry: Dictionary=_service._entry(_entry_id)
	var world: Object=_service.world
	var lost: int=int(entry.get("exp",0))
	var stats: Dictionary=entry.get("death_stat_policy",{}) if entry.get("death_stat_policy") is Dictionary else {}
	var reduction: float=float(stats.get("exp_reduction",0.0))
	var base: int=int(entry.get("exp_base",lost))
	var need: int=maxi(1,int(world.exp_need))
	var extra: float=float(stats.get("exp_extra",0.0))
	var raised: bool=extra>0.0 and lost>base
	var reduced: bool=reduction>0.0 and base>lost
	var notices: Array[String]=[]
	for kind: String in ["item","exp"]:
		var capacity: int=int(_service.slot_capacity(kind))
		var used: int=(_service.active_losses(kind) as Array).size()
		if capacity-used<=NOTICE_REMAINING:notices.append("%s (%d/%d)" % [TEXT_ITEM_NOTICE if kind=="item" else TEXT_EXP_NOTICE,used,capacity])
	if not notices.is_empty():notices.append(TEXT_SLOT_NOTICE)
	var item: Dictionary=entry.get("item",{}) if entry.get("item") is Dictionary else {}
	return {
		"id":_entry_id,
		"exp_lost":lost,"exp_base":base,"reduction":reduction,"reduced":reduced,"extra":extra,"raised":raised,
		"text_before":_loss_text(base if reduced or raised else lost,need),"text_after":_loss_text(lost,need),
		"defense_text":TEXT_DEFENSE % reduction,"extra_text":TEXT_LOSS % extra,
		"pvp":bool(entry.get("pvp",false)),"killer":str(entry.get("pvp_killer","")),"killer_clan":_clan_name(world,str(entry.get("pvp_killer_clan",""))),
		"message":_killer_message(world,str(entry.get("pvp_killer",""))) if bool(entry.get("pvp",false)) else {},
		"exempt":bool(entry.get("exempt",false)),
		"item":item,"item_name":str(item.get("physical",{}).get("name","")).get_slice(" · 원본#",0) if not item.is_empty() else "",
		"notice":"\n".join(notices),
	}

static func _killer_message(world: Object, killer: String) -> Dictionary:
	var users: Variant=world.get("ai_users")
	var messages: Variant=(users as Object).get("messages") if users is Object else null
	return messages.killer_message(killer) if messages is Object and not killer.is_empty() else {}

## The record keeps the clan's id; the popup shows its name.
static func _clan_name(world: Object, clan_id: String) -> String:
	var users: Variant=world.get("ai_users")
	if clan_id.is_empty() or users==null or not (users as Object).has_method("clan_display"):return clan_id
	var clan: Dictionary=users.clan_display(clan_id)
	return str(clan.get("name","")) if not clan.is_empty() else clan_id

static func _loss_text(amount: int, need: int) -> String:
	return "-%d (%.1f%%)" % [amount,100.0*float(amount)/float(need)]

## --- Stage ------------------------------------------------------------------

func _stage(parent: Node) -> Dictionary:
	var part: int=FRAME_HITCH.now()
	var m: Dictionary=model()
	part=FRAME_HITCH.detail_next("death.popup_model",part)
	var spec: Dictionary={
		# The system line: no TWILIGHT owner.
		"Nd_SystemMessage":{"exclude":true},
		"Fx_Popup_LeftUp":{"exclude":true},
		"Fx_Popup_RightBottom":{"exclude":true},
		"Opponent":{"visible":m.pvp},
		"Opponent/Text_Name":{"role":"source_text","text":m.killer},
		"Opponent/Text_ClanName":{"role":"source_text","text":m.killer_clan,"visible":not str(m.killer_clan).is_empty()},
		"Opponent/Icn_Mark_Dummy":{"visible":false},
		"Desc/Text_Before/Text_Result":{"role":"source_text","text":m.text_before},
		"Desc/Text_After/Text_Result":{"role":"source_text","text":m.text_after},
		"Desc/Text_After":{"visible":m.reduced or m.raised},
		"Desc/Txt_Loss":{"role":"source_text","text":m.extra_text,"visible":m.raised},
		"Desc/Txt_Defrnse":{"role":"source_text","text":m.defense_text,"visible":m.reduced},
		"Btn_Restart_Center":{"visible":true,"activate":Callable(self,"_restart")},
		"Btn_Restart":{"visible":false},
		"Btn_Request":{"visible":false},
		"Btn_Revival_Center":{"visible":false},
		"Btn_Observer_Center":{"visible":false},
		"Btn_Confirm_Center":{"visible":false},
		"Text_Info":{"visible":not m.exempt},
		"Text_Info_Exception":{"visible":m.exempt},
		"Text_Info_Ziggurat":{"visible":false},
		"Restart/Notice":{"visible":not str(m.notice).is_empty()},
		"Restart/Notice/Text":{"role":"source_text","text":m.notice},
		"Btn_HelpBox":{"activate":Callable(self,"_toggle_tooltip")},
		"Nd_Tooltip":{"visible":_tooltip},
		"Nd_Tooltip/Btn_Top":{"activate":Callable(self,"_close_tooltip")},
	}
	var said: Dictionary=m.message
	if said.is_empty():spec["Restart/Panel_Effct"]={"exclude":true}
	else:
		for effect: String in EFFECTS:spec[PANEL+effect+"_Layout"]={"exclude":true}
		spec[PANEL+"Panel_On/Label_Message"]={"role":"source_text","text":said.text}
		for side: int in [1,2]:spec[PANEL+"Panel_On/Icon_Emotion_%d" % side]={"role":"source_asset_slot","visible":false}
	var has_item: bool=not (m.item as Dictionary).is_empty()
	for index: int in range(SLOTS.size()):
		var slot: String=SLOTS[index]
		var used: bool=index==0 and has_item
		spec["ItemInfo/"+slot]={"visible":used} if used else {"exclude":true}
		for fx: String in SLOT_FX:spec[slot+"/"+fx]={"exclude":true}
		if used:spec[slot+"/Common_Slot_Layout/Sp_IconSample"]={"role":"source_asset_slot","visible":false}
	var out: Dictionary={}
	var built: Dictionary=_tree.scene_of(ROOT,spec,out)
	part=FRAME_HITCH.detail_next("death.popup_tree",part)
	if not built.get("ok",false):
		last_result=built
		return built
	var next: Node2D=built.scene
	next.name="SourceDeathPenaltyPopup"
	var picture: bool=false
	if has_item:
		var source_id: String=str(m.item.get("source_id",""))
		if source_id.is_valid_int():picture=_slot_picture(next,out,"DP_Slot01/Common_Slot_Layout/Sp_IconSample",int(source_id),str(m.item_name))
	part=FRAME_HITCH.now()
	var shown: Dictionary=_show_message(next,out,said)
	part=FRAME_HITCH.detail_next("death.popup_message",part)
	var played: String=""
	if m.reduced or m.raised:
		var clip: String="Fx_Loss" if m.raised else "Fx_Defense"
		var started: Dictionary=next.play(clip,false)
		if started.get("ok",false):
			played=clip
			next.clip_finished.connect(func(_clip: String) -> void:
				if is_instance_valid(next):next.play(clip+"_Loop",true),CONNECT_ONE_SHOT)
	# A transparent modal area under the popup keeps taps off the field and HUD.
	var blocker:=Control.new()
	blocker.name="DeathPenaltyModalArea"
	blocker.position=Vector2(-_design_size.x,-_design_size.y)
	blocker.size=_design_size*2.0
	blocker.mouse_filter=Control.MOUSE_FILTER_STOP
	next.add_child(blocker)
	next.move_child(blocker,0)
	# Created by code in the original (no FloatingUiScene layout): the
	# popup's origin is its centre, placed at the design centre.
	next.position=Vector2(_design_size.x*0.5,-_design_size.y*0.5)
	next.z_index=180
	var previous: Node2D=_scene
	parent.add_child(next)
	FRAME_HITCH.detail("death.popup_attach",part)
	_scene=next
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	last_result={"ok":true,"handled":true,"member":ROOT,"model":m,"picture":picture,"clip":played,"message":shown,"tooltip":_tooltip,"out":out}
	return last_result

## {"emoticons": how many of the two, "effect": bool}.
func _show_message(root: Node2D, out: Dictionary, said: Dictionary) -> Dictionary:
	if said.is_empty():return {}
	var shown: Dictionary={"emoticons":0,"effect":false}
	var files: Array=(said.emoticon as Dictionary).get("files",[])
	for side: int in [1,2]:
		var located: Dictionary=NamedTree.locate(root,out,PANEL+"Panel_On/Icon_Emotion_%d" % side)
		if files.is_empty() or not located.get("ok",false):continue
		if Kit._show_picture(located.player,located.offset,PVP_SOURCE.picture(files[0])):shown.emoticons+=1
	var main: RefCounted=_main_pack(_hud.get_ref())
	var effect: String=_effect_name(said)
	var member: String=_effect_member(said)
	var place: Dictionary=NamedTree.locate(root,out,PANEL+"Panel_On/Nd_Effect")
	if main==null or not main.manifest.get("scenes",{}).has(member) or not place.get("ok",false):return shown
	var kit:=Kit.new()
	kit._pack=main
	var built: Dictionary=kit._scene_of(member,{},{})
	if not built.get("ok",false):return shown
	place.player.source_nodes[place.offset].add_child(built.scene)
	shown.effect=built.scene.play(effect+"_Loop",true).get("ok",false)
	return shown

func _slot_picture(root: Node2D, out: Dictionary, suffix: String, item_class_id: int, title: String) -> bool:
	var located: Dictionary=NamedTree.locate(root,out,suffix)
	if not located.get("ok",false):return false
	var info: Dictionary=SourceImages.describe_item_class(item_class_id,title)
	return NativeIcons.show_item(located.player,located.offset,info,_hud.get_ref())

## --- Actions -----------------------------------------------------------------

func _restart() -> Dictionary:
	var response: Dictionary=_service.resurrect()
	last_action=response
	var hud: Object=_hud.get_ref() if _hud!=null else null
	if hud!=null and hud.has_method("show_message"):hud.call("show_message",str(response.get("message","")))
	if response.get("ok",false):
		close()
		restarted.emit()
	return response

func _toggle_tooltip() -> Dictionary:
	_tooltip=not _tooltip
	var parent: Node=_scene.get_parent() if is_open() else null
	return _stage(parent) if parent!=null else {"ok":false}

func _close_tooltip() -> Dictionary:
	if not _tooltip:return {"ok":true}
	return _toggle_tooltip()

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}
