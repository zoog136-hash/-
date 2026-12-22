extends RefCounted
## Read-only presentation of the existing game's gold/diamond balances.
## The original currency icons, text geometry and parent hierarchy are kept.
const MEMBER="UI/Main/Hud_PayLayout.csb"
const SHA256="74289dc69d7c3a53d9f48206f16d8ff0b9b30ce13b8b69153165663d844f61bf"
const SOURCE_OFFSETS: Array[int]=[6244,5808,5264,4880]
const GOLD_TEXT=4880
const JEWEL_TEXT=5808
## Btn_Info (the whole wallet strip) with its Normal arrow icon; its select
## flash (Nd_Fx_Select), Enable state and Sp_New badge stay out.
const INFO_BUTTON=692
const INFO_OFFSETS: Array[int]=[692,1276,1700]
const CURRENCY_INFO_MEMBER="UI/FloatingUi/Gem_All.csb"
## Adena/diamond balances read in 만 units, as the original amount texts
## (shortened from 1억 up: hud_amount).
const AMOUNT=preload("res://scripts/ui/korean_amount.gd")

## `info` (the 재화 정보 window) makes Btn_Info a button; without it the
## wallet stays read-only as before.
static func build(pack: RefCounted, gold: int, balances: Dictionary, info: Callable=Callable()) -> Dictionary:
	if pack==null or pack.manifest.get("files",{}).get(MEMBER,{}).get("sha256","")!=SHA256:return _fail("source_main_wallet_identity_mismatch")
	if typeof(balances.get("다이아"))!=TYPE_INT:return _fail("source_main_wallet_existing_diamond_balance_required")
	var offsets: Array[int]=SOURCE_OFFSETS.duplicate()
	var bindings: Dictionary={GOLD_TEXT:{"role":"source_text","text":hud_amount(gold)},JEWEL_TEXT:{"role":"source_text","text":hud_amount(int(balances["다이아"]))}}
	var unresolved: Array[String]=["original_autoslot_and_blesspoint_services","additional_game_currency_display_roles"]
	if info.is_valid():
		offsets.append_array(INFO_OFFSETS)
		bindings[INFO_BUTTON]={"role":"button","activate":info}
	else:unresolved.push_front("original_info_button_action")
	return {"ok":true,"member":MEMBER,"sha256":SHA256,"source_node_offsets":offsets,"bindings":bindings,"partial_source_scene":true,"complete_screen_contract":false,"unresolved_fields":unresolved}

static func refresh(scene: Node2D, gold: int, balances: Dictionary, gold_changed: bool=true, diamonds_changed: bool=true) -> Dictionary:
	if not is_instance_valid(scene) or scene.get("source_member")!=MEMBER:return _fail("source_main_wallet_scene_mismatch")
	if typeof(balances.get("다이아"))!=TYPE_INT:return _fail("source_main_wallet_existing_diamond_balance_required")
	if gold_changed:
		var result: Dictionary=scene.set_bound_text(GOLD_TEXT,hud_amount(gold))
		if not result.get("ok",false):return result
	if diamonds_changed:
		var result: Dictionary=scene.set_bound_text(JEWEL_TEXT,hud_amount(int(balances["다이아"])))
		if not result.get("ok",false):return result
	return {"ok":true,"gold":gold,"diamonds":balances["다이아"],"game_state_written":false,"complete_screen_contract":false}

## The HUD wallet's short form (user decision 2026-12-22; not taken from the
## original, which has no rule for amounts this long): from 1억 up the units
## below 만 are dropped, always rounded down, so "29억9999만9000" reads
## "29억9999만", 30억 reads "30억" and 1억1만 stays "1억1만". Below 1억 the
## exact 만 form is kept. Only Text_Money / Text_Jewel use it; the bag, shop,
## storage and every other window keep the full amount, and nothing stored changes.
static func hud_amount(value: int) -> String:
	var rest: int=absi(value)
	if rest<AMOUNT.EOK:return AMOUNT.full(value)
	return ("-" if value<0 else "")+AMOUNT.full(rest-rest%AMOUNT.MAN)

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"code":code}
