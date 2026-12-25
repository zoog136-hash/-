extends "res://scripts/ui/original_ui/source_main_change_page.gd"
const FeatureReview=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
## The original 523 변신 파견 window: Change_WinTotal with its
## Change_DispatchView page for the 변신 deck (MagicDollExpeditionSpot
## BuffCardDeckID 1). Every rule, cost, roll and save stays in the existing
## expedition runtime (world.expedition_local prepare / start / resurrect /
## claim, scripts/expedition/local_runtime.gd); this window only shows it.
##
## - Left: the owned 변신 cards (world.expedition_owned_cards, deck 1) as
##   Change_Card_A_<grade> with their own pictures; a tap toggles the card in
##   the dispatch party. Cards of a running job carry the original
##   Change_Card_A_Dispatch state (파견 중 / 파견 완료 / 사망).
## - Map: the original Change_Dispatch_Btn spot buttons at their SpotAsset
##   coordinates on Sp_WorldMap (the 2026-11-14 list grid was for a page
##   without its map picture; it stays only for a pack without that map).
## - A spot without a job opens the original Change_Popup_Dispatch_Set
##   (party slots, time, buffs, synergy, cost, 불러오기, 파견 시작 -> existing
##   confirmation -> runtime.start); a spot with a job opens
##   Change_Popup_Dispatch_Info (HP, time, 부활 / 파견 중단 / 확 인).
## Nd_Option: 오늘 파견 횟수 (the runtime's daily count against the original
## ExpeditionDailyLimit), 일괄 재파견 (settle every completed / dead job and
## start it again with the same cards: runtime.claim + runtime.start under
## one existing confirmation), 보관함 사용 (always on: settlements go to the
## expedition storage; a tap says so) and the reset button (the count resets
## at 05:00; a tap says so). The page notices name the real constants.
## The info popup's lists: 습득 경험치 (each card's share of the run's
## experience, split as the runtime's claim splits it, as a part of the card's
## skill awakening level; 0% for a card without an awakened skill), 발견
## 아이템 (the run's loot as Common_Slot cells, a tap opens the item
## information) and 파견 로그 (Change_List_Explore_Log rows of the run's
## events, the last event for 변신 runs).
const GradeFx=preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
const P="Change_DispatchView/Nd_Dispatch/"
const SPOT_BUTTON="UI/Change/Change_Dispatch_Btn.csb"
const CARD_STATE="UI/Change/Change_Card_A_Dispatch.csb"
const SET_POPUP="UI/Change/Change_Popup_Dispatch_Set.csb"
const INFO_POPUP="UI/Change/Change_Popup_Dispatch_Info.csb"
const EXPLORE_LOG_ROW="UI/Change/Change_List_Explore_Log.csb"
const LOG_INDEX="res://data/ui/current523_doll_explore_log_index.json"
const LOG_SHA="6a8640fae4c2271e93dbe9aa6fb6ad479d09316af354966bedf6bd4da7cab83b"
const LOG_PATH="Nd_Info/Nd_Log/ListView_Log"
const COMPLETE=preload("res://scripts/ui/original_ui/source_complete_ui_scope.gd")
const NAMED_TREE=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const SOURCE_ROWS=preload("res://scripts/resources/current523_definition_rows.gd")
const MODEL=preload("res://scripts/expedition/estimated_simulation.gd")
const SLOT="UI/CommonUi/Common_Slot.csb"
const SLOT_EXCLUDED: Array[String]=["Nd_Grace","Nd_Properties","Nd_Properties_Smelt","Nd_Lock","Nd_Wrong","Sp_Select","Sp_Center","Sp_Left_Top","Sp_Left_Middle","Sp_Right_Top","Sp_Left_Bottom","Label_Center","Sp_Random","Sp_Choice","Sp_Infinity","Sp_Check","Img_Enchant","Sp_Pause","Btn_Probability","Btn_Detail","Nd_Collected"]
const ItemImages=preload("res://scripts/ui/source523_image_assets.gd")
const ExpeditionLocal=preload("res://scripts/expedition/local_runtime.gd")
const DECK: int=1
## The MagicDollExpedition deck this window shows (2 in the 인형 탐험 subclass).
var deck: int=DECK
## Over the page's own lists (z 0..3) and under the help box, the item
## information and the message line (160 / 165 / 180; the window is at 150).
const POPUP_Z: int=4
## The 준비 / 진행 popups cover the page's map panel, so the card list beside
## them stays in reach (original pictures: HelpBox_Change_Dispatch page 3,
## HelpBox_Change_Pray pages 3 and 5).
const POPUP_CENTER=Vector2(251.0,21.5)
## Change_Card_A_Dispatch's root panel centre (its 124x142 panel matches the
## card prefab's, whose centre is the card origin).
const CARD_STATE_CENTER=Vector2(64.0,76.0)
const SPOT_COLUMNS: int=3
const WORLD_MAP="UI/MapImg/WorldMap.png"
const MAP_SHA="91d674323b9fa8ff911f6167ee1f2ed2f9bbe343ee8f624a7d89cfbd32a451bb"
const REWARD_SLOT="UI/Change/Change_List_Explore_Slot.csb"
const SYNERGY_POPUP="UI/Change/Change_Popup_Synergy.csb"
const SYNERGY_ROW="UI/Change/Change_List_Synergy.csb"
const BUFF_ROW="UI/Change/Change_List_Explore_Buff.csb"
const SET_SLOTS: Array[String]=["Panel_","Panel__0","Panel__1","Panel__1_0"]
const BUFF_PANELS: Array[String]=["Panel","Panel_0","Panel_1"]
const INFO_SLOTS: Array[String]=["Nd_Card01","Nd_Card02","Nd_Card03","Nd_Card04"]
const GRADE_NAMES={1:"일반",2:"고급",3:"희귀",4:"영웅",5:"전설",32:"신화",52:"유일"}
var _log_tree: RefCounted
var party: Array[String]=[]
var buffs: Array[int]=[]
## prepare() of the popup being built, and the last party's spot conditions.
var _prepared: Dictionary={}
var _inspected: Array=[]
## The 시너지 효과 리스트 over the 준비 popup, and its marked row.
var _synergy_open: bool=false
var _synergy_id: int=0
## The settled run the 보상 popup shows.
var _settled: Dictionary={}
## "" (no popup), "set", "info", "result" or "storage"; spot of the popup.
var popup: String=""
var popup_spot: int=0

func required_members() -> Array[String]:
	var members: Array[String]=[WIN_TOTAL,GRADE_ROW,CARD_SET,SPOT_BUTTON,CARD_STATE,SET_POPUP,INFO_POPUP,SLOT]
	for member: String in GRADE_MEMBERS.values():members.append(member)
	return members

func _page() -> String:
	return "Change_DispatchView"

## The page's node path prefix (overridden by the 인형 탐험 window).
func _p() -> String:
	return P

## The spot button scene of the page.
func _spot_member() -> String:
	return SPOT_BUTTON

func _tab() -> String:
	return "dispatch"

func open(parent: Node) -> Dictionary:
	category="변신"
	var catalogue: Object=_catalogue()
	if _runtime()==null or catalogue==null or not catalogue.ready():return _fail("source_card_dispatch_catalogue_unavailable")
	_reset_popup()
	return open_window(parent)

func close() -> void:
	_complete={}
	super.close()

func _reset_popup() -> void:
	popup=""
	_synergy_open=false
	_settled={}
	_inspected=[]

func _runtime() -> Object:
	var owner: Object=world()
	return owner.get("expedition_local") if owner!=null else null

func _catalogue() -> Object:
	var owner: Object=world()
	return owner.call("get_expedition_catalog") if owner!=null and owner.has_method("get_expedition_catalog") else null

func _spots() -> Array:
	var result: Array=[]
	for spot: Dictionary in _catalogue().spots():
		if int(spot.get("BuffCardDeckID",0))==deck:result.append(spot)
	return result

func _spot(id: int) -> Dictionary:
	return _catalogue().record("MagicDollExpeditionSpot",id)

## The newest job of each spot (running, dead or completed until claimed).
func _jobs() -> Dictionary:
	var result: Dictionary={}
	for job: Dictionary in _runtime().jobs_view():
		if int(job.get("deck_id",0))==deck:result[int(job.spot_id)]=job
	return result

## Owned deck-1 cards: {identity: {card, record}} (record is the catalog card
## for the picture), in the existing order.
func _owned_cards() -> Array:
	var records: Dictionary={}
	var owner: Object=hud()
	for record: Variant in owner.get("catalog_data").get(category,[]):
		if record is Dictionary:records[Cards.card_id(record)]=record
	var result: Array=[]
	for card: Dictionary in world().call("expedition_owned_cards"):
		var source: Dictionary=_catalogue().record("BuffCard",int(card.source_id))
		if int(source.get("BuffCardDeckID",0))!=deck:continue
		result.append({"card":card,"record":records.get(str(card.identity),{}),"source":source})
	return result

## identity -> job status for the cards of a running job.
func _busy_cards() -> Dictionary:
	var result: Dictionary={}
	for job: Dictionary in _jobs().values():
		for identity: Variant in job.get("member_ids",[job.get("identity","")]):result[str(identity)]=job
	return result

func _prepare() -> Dictionary:
	if popup_spot==0 or party.is_empty():return {"ok":false,"error":"파견할 카드를 선택하세요"}
	return _runtime().prepare(popup_spot,party.duplicate(),buffs.duplicate())

func _spec() -> Dictionary:
	var spec: Dictionary=_frame_spec()
	spec[_cards_path()+"Nd_Notice"]={"visible":_owned_cards().is_empty()}
	var option: String=_option_path()
	# 보관함 사용: TWILIGHT always settles into the expedition storage, so the
	# original check box shows its ON state and a tap explains that.
	spec[option+"Nd_Storage/Nd_Use/Btn_Off"]={"visible":false,"activate":Callable(self,"_storage_use")}
	spec[option+"Nd_Storage/Nd_Use/Btn_On"]={"visible":true,"activate":Callable(self,"_storage_use")}
	spec[option+"Nd_Storage/Btn_Storage"]={"activate":Callable(self,"_storage")}
	spec[option+"Nd_Storage/Sp_New"]={"visible":not _runtime().state.get("storage",{}).is_empty()}
	var used: int=_runtime().attempts_used(str(deck))
	var limit: int=daily_limit()
	var full: bool=limit>0 and used>=limit
	var count_text: String="오늘 %s 횟수: %d/%d" % [_verb(),used,limit]
	spec[option+"Nd_Retry/Nd_Count/Label"]={"role":"source_text","text":count_text,"visible":not full}
	spec[option+"Nd_Retry/Nd_Count/Label_Max"]={"role":"source_text","text":count_text,"visible":full}
	spec[option+"Nd_Retry/Btn_Batch"]={"activate":Callable(self,"_batch_retry")}
	spec[option+"Nd_Retry/Btn_Batch/Label"]={"role":"source_text","text":"일괄 재"+_verb()}
	spec[option+"Nd_Reset/Btn_reset"]={"activate":Callable(self,"_reset_notice")}
	var unit: String=_unit()
	var first: String=_first_notice()
	var notices: String=_notice_path()
	spec[notices+"Text_Notice"]={"role":"source_text","text":first % concurrent_limit()}
	spec[notices+"Text_Notice_2"]={"role":"source_text","text":"◈ %s 가능 횟수는 매일 오전 05시에 초기화됩니다." % _verb()}
	spec[notices+"Text_Notice_3"]={"role":"source_text","text":"◈ 일괄 재%s은 사망 및 완료 상태의 %s 일괄 %s하는 기능입니다." % [_verb(),preload("res://scripts/ui/source523_item_identity.gd").particles(unit+"(을)(를)",unit),_verb()]}
	spec[notices+"Btn_Help"]={"activate":Callable(self,"_help")}
	return spec

## 파견 / 탐험 / 수집 (the page's own verb).
func _verb() -> String:
	return {1:"파견",2:"탐험",98:"수집"}.get(deck,"탐험")

## The page's card word (변신 카드 / 마법인형 / 성물).
func _unit() -> String:
	return {1:"변신 카드",2:"마법인형",98:"성물"}.get(deck,"마법인형")

## The page title (변신 파견 / 마법인형 탐험 / 성물 수집).
func _title() -> String:
	return {1:"변신 파견",2:"마법인형 탐험",98:"성물 수집"}.get(deck,"")

func _first_notice() -> String:
	if deck==DECK:return "◈ 성마다 네 개의 변신으로 용병단을 구성하여, 최대 %d개의 성에 동시 파견이 가능합니다."
	if deck==98:return "◈ 제단 당 하나의 성물만 수집이 가능하며, 최대 %d개의 제단에서 동시에 수집을 할 수 있습니다."
	return "◈ 스팟 당 하나의 마법인형만 탐험 가능하며, 최대 %d개의 스팟을 동시에 탐험할 수 있습니다."

## The page's card list node (Nd_CardList) and Nd_Option paths.
func _cards_path() -> String:
	return _p()+"Nd_CardList/"

## The node holding Text_Notice* and Btn_Help.
func _notice_path() -> String:
	return _p()

func _map_path() -> String:
	return _p()+"Nd_Map/Panel_Map"

func _option_path() -> String:
	return _p()+"Nd_Map/Nd_Option/"

func _deck_prefix() -> String:
	return {1:"Polymorph",2:"MagicDoll",98:"HolyStuff"}.get(deck,"")

## The original <deck>ExpeditionDailyLimit constant (15 in 523).
func daily_limit() -> int:
	return int(_runtime()._constant(_catalogue(),_deck_prefix()+"ExpeditionDailyLimit"))

## The original <deck>ExpeditionMaxCount constant (5 in 523).
func concurrent_limit() -> int:
	return int(_runtime()._constant(_catalogue(),_deck_prefix()+"ExpeditionMaxCount"))

## Jobs of this deck that 일괄 재파견 / 재탐험 settles and restarts: completed
## (full reward) and dead (stopped: the existing abort settlement).
func retry_jobs() -> Array:
	var result: Array=[]
	for job: Dictionary in _jobs().values():
		if str(job.get("status","")) in ["completed","dead"]:result.append(job)
	result.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:return int(a.id)<int(b.id))
	return result

## 일괄 재파견 / 재탐험: every completed or dead job of the deck is settled
## (runtime.claim, abort for a dead one) and started again at the same spot
## with the same cards and buffs (runtime.start: its own cost, daily count
## and rules). One existing confirmation covers the whole batch.
func _batch_retry() -> Dictionary:
	var jobs: Array=retry_jobs()
	var who: String="파견단" if deck==DECK else _unit()
	if jobs.is_empty():
		_message("일괄 재%s할 사망 또는 완료 상태의 %s이 없습니다" % [_verb(),who])
		return {"ok":false,"code":"card_dispatch_batch_empty"}
	var left: int=daily_limit()-_runtime().attempts_used(str(deck))
	var cost: int=0
	for job: Dictionary in jobs:cost+=int(_spot(int(job.spot_id)).get("ExpeditionCost",0))
	var runtime: Object=_runtime()
	var verb: String=_verb()
	var body: String="사망·완료 상태 %d곳을 정산한 뒤 같은 카드로 다시 %s합니다.\n입장 아데나 %s (선택 버프 별도) · 오늘 남은 %s 횟수 %d회\n사망한 %s의 아이템·경험치는 일부만 수령합니다." % [jobs.size(),verb,_number(cost),verb,maxi(0,left),who]
	FeatureReview.request(hud(),"일괄 재"+verb,body,"일괄 재"+verb,func(_count: int=1) -> void:
		var report: Dictionary=_run_batch(runtime,jobs)
		_message(str(report.message))
		if is_open():_stage())
	return {"ok":true,"existing_confirmation":true,"jobs":jobs.size()}

func _run_batch(runtime: Object, jobs: Array) -> Dictionary:
	var restarted: int=0
	var settled: int=0
	var problem: String=""
	for job: Dictionary in jobs:
		var dead: bool=str(job.get("status",""))=="dead"
		var members: Array=job.get("member_ids",[job.get("identity","")]).duplicate()
		var chosen: Array=job.get("buff_ids",[]).duplicate()
		var claimed: Dictionary=runtime.claim(int(job.id),dead)
		if not claimed.get("ok",false):
			problem=str(claimed.get("error",""))
			continue
		settled+=1
		var started: Dictionary=runtime.start(int(job.spot_id),members,chosen)
		# A buff the player can no longer pay for: the same party without it.
		if not started.get("ok",false) and not chosen.is_empty():started=runtime.start(int(job.spot_id),members,[])
		if started.get("ok",false):restarted+=1
		elif problem.is_empty():problem=str(started.get("error",""))
	var message: String="일괄 재%s · 정산 %d곳 · 재%s %d곳" % [_verb(),settled,_verb(),restarted]
	if not problem.is_empty():message+=" · "+problem
	return {"ok":restarted>0,"settled":settled,"restarted":restarted,"message":message}

## 보관함 사용 (TWILIGHT keeps every settlement in the expedition storage).
func _storage_use() -> Dictionary:
	_message("%s 보상은 항상 보관함에 보관됩니다 · 보관함 버튼에서 받을 수 있습니다" % _verb())
	return {"ok":true,"storage_always":true}

## Nd_Reset: the daily count resets by itself at 05:00 (no paid reset offline).
func _reset_notice() -> Dictionary:
	var used: int=_runtime().attempts_used(str(deck))
	_message("%s 가능 횟수는 매일 오전 05시에 자동 초기화됩니다 · 오늘 %d/%d회 사용" % [_verb(),used,daily_limit()])
	return {"ok":true,"used":used,"limit":daily_limit()}

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	var busy: Dictionary=_busy_cards()
	var owned: Array=_owned_cards()
	var cards: Array=[]
	for entry: Dictionary in owned:
		if entry.record.is_empty():continue
		var identity: String=str(entry.card.identity)
		var row: Dictionary=_card_row(entry.record,party.has(identity),Callable(self,"_card_pressed").bind(identity))
		if row.is_empty():continue
		row["job"]=busy.get(identity,{})
		cards.append(row)
	var grid: Dictionary=_optional(_fill_card_grid(root,out,_cards_path()+"ListView",cards,Callable(self,"_decorate_card")))
	if not grid.get("ok",false):return grid
	var pictures: int=int(grid.get("pictures",0))
	var states: int=cards.filter(func(card: Dictionary) -> bool:return not card.job.is_empty()).size()
	var spots: Dictionary=_place_spots(root,out)
	if not spots.get("ok",false):return spots
	var shown_popup: Dictionary={}
	if popup=="set":shown_popup=_open_set(root)
	elif popup=="info":shown_popup=_open_info(root)
	elif popup=="storage":shown_popup=_open_storage(root)
	elif popup=="result":shown_popup=_open_result(root)
	if not shown_popup.is_empty() and not shown_popup.get("ok",false):return shown_popup
	return {"ok":true,"cards":cards.size(),"pictures":pictures,"card_states":states,"spots":int(spots.spots),"party":party.size(),"popup":popup,"popup_spot":popup_spot,"popup_fill":shown_popup}

## The picture and the job state of a list card (the rows a scroll builds too).
func _decorate_card(scene: Node2D, out: Dictionary, card: Dictionary) -> bool:
	if not card.job.is_empty():_card_state(scene,card.job)
	return _card_picture(scene,out,card.record)

## Change_Card_A_Dispatch over a card of a job (its root panel on the card's).
func _card_state(card: Node2D, job: Dictionary) -> Dictionary:
	var status: String=str(job.get("status",""))
	var shown: String={"running":"Nd_Dispatch","completed":"Nd_Complete","dead":"Nd_Death"}.get(status,"Nd_Dispatch")
	var name: String=str(_spot(int(job.spot_id)).get("Name",""))
	var spec: Dictionary={"Panel_Explore/Btn_Bg":{"visible":false}}
	for node: String in ["Nd_Dispatch","Nd_Complete","Nd_Death","Nd_Rest","Nd_Call","Nd_Clan"]:
		spec["Panel_Explore/"+node]={"visible":node==shown}
	spec[shown+"/Label_Spot"]={"role":"source_text","text":name}
	if shown!="Nd_Complete":spec[shown+"/Label_Time"]={"role":"source_text","text":_clock(int(job.get("remaining",0)))}
	var built: Dictionary=_scene_of(CARD_STATE,spec,{})
	if not built.get("ok",false):return built
	built.scene.position=Vector2(-CARD_STATE_CENTER.x,CARD_STATE_CENTER.y)
	card.add_child(built.scene)
	return {"ok":true}

## The deck's spot buttons at their SpotAsset coordinates on the world map.
func _place_spots(root: Node2D, out: Dictionary) -> Dictionary:
	if _pack.manifest.get("files",{}).get(WORLD_MAP,{}).get("sha256")!=MAP_SHA:
		return _grid_spots(root,out)
	var path: String=_map_path()
	var panel: Dictionary=_locate(root,out,path)
	var image: Dictionary=_locate(root,out,path+"/Sp_WorldMap")
	if not panel.get("ok",false) or not image.get("ok",false):return _grid_spots(root,out)
	var panel_node: Node2D=panel.player.source_nodes.get(panel.offset)
	var map_node: Node2D=image.player.source_nodes.get(image.offset)
	if panel_node==null or map_node==null:return _grid_spots(root,out)
	var host: Node2D=panel_node.get_node_or_null("SourceContentOrigin/SourceClipRect/SourceClippedOrigin")
	var sprite: Sprite2D=map_node.get_meta("source_sprite") if map_node.has_meta("source_sprite") else null
	if host==null or sprite==null or sprite.texture==null or sprite.flip_h or sprite.flip_v:
		return _grid_spots(root,out)
	var extent: Vector2=sprite.texture.get_size()
	var window: Vector2=_node_size(out,path)
	var bounds:=Rect2(Vector2(0,-window.y),window)
	var assets: Dictionary={}
	for asset: Dictionary in _catalogue().rows("MagicDollExpeditionSpotAsset"):
		assets[int(asset.SpotID)]=asset
	var spots: Array=_spots()
	var positions: Dictionary={}
	for spot: Dictionary in spots:
		var id: int=int(spot.ID)
		var asset: Dictionary=assets.get(id,{})
		if not asset.has_all(["CoordinateX","CoordinateY","ZOrder"]):return _grid_spots(root,out)
		# SpotAsset is in WorldMap.png image pixels, from its top left. The
		# Sprite2D already carries the authored anchor, position and scale.
		var pixel:=Vector2(float(asset.CoordinateX),float(asset.CoordinateY))
		var position: Vector2=host.to_local(sprite.to_global(pixel))
		if not Rect2(Vector2.ZERO,extent).has_point(pixel) or not bounds.has_point(position):
			return _grid_spots(root,out)
		positions[id]=position
	var jobs: Dictionary=_jobs()
	for spot: Dictionary in spots:
		var id: int=int(spot.ID)
		var built: Dictionary=_scene_of(_spot_member(),_spot_spec(spot,jobs.get(id,{})),{})
		if not built.get("ok",false):return built
		built.scene.position=positions[id]
		built.scene.z_index=int(assets[id].ZOrder)
		host.add_child(built.scene)
	return {"ok":true,"spots":spots.size()}

## The spots as a list grid in Panel_Map: a pack without the page's map.
func _grid_spots(root: Node2D, out: Dictionary) -> Dictionary:
	var located: Dictionary=_locate(root,out,_map_path())
	if not located.get("ok",false):return {"ok":true,"spots":0,"missing":"Panel_Map"}
	var panel: Node=located.player.source_nodes.get(located.offset)
	var host: Node=panel.find_child("SourceClippedOrigin",true,false) if is_instance_valid(panel) else null
	if host==null:return {"ok":true,"spots":0,"missing":"Panel_Map/SourceClippedOrigin"}
	var size: Vector2=_node_size(out,_map_path())
	var geometry: Dictionary=_row_geometry(_spot_member())
	var cell: Vector2=geometry.size
	var spots: Array=_spots()
	var rows: int=ceili(float(spots.size())/float(SPOT_COLUMNS))
	var gap: Vector2=Vector2((size.x-cell.x*SPOT_COLUMNS)/float(SPOT_COLUMNS+1),(size.y-cell.y*rows)/float(rows+1))
	var jobs: Dictionary=_jobs()
	for index: int in range(spots.size()):
		var spot: Dictionary=spots[index]
		var built: Dictionary=_scene_of(_spot_member(),_spot_spec(spot,jobs.get(int(spot.ID),{})),{})
		if not built.get("ok",false):return built
		var column: int=index%SPOT_COLUMNS
		var row: int=index/SPOT_COLUMNS
		var bottom_left:=Vector2(gap.x+float(column)*(cell.x+gap.x),size.y-float(row+1)*(cell.y+gap.y))
		_place(host,built.scene,geometry,bottom_left)
	return {"ok":true,"spots":spots.size()}

func _spot_spec(spot: Dictionary, job: Dictionary) -> Dictionary:
	var status: String=str(job.get("status",""))
	var shown: String={"running":"Btn_Dispatch","completed":"Btn_Complete","dead":"Btn_Death"}.get(status,"Btn_Castle")
	var name: String=str(spot.get("Name",""))
	var tap: Callable=Callable(self,"_spot_pressed").bind(int(spot.ID))
	var spec: Dictionary={}
	for button: String in ["Btn_Castle","Btn_Dispatch","Btn_Complete","Btn_Death","Btn_Non"]:
		spec["Panel_Castle/"+button]={"visible":button==shown,"activate":tap}
	spec["Btn_Castle/Label"]={"role":"source_text","text":name}
	for button: String in ["Btn_Dispatch","Btn_Complete","Btn_Death"]:
		spec[button+"/Nd_Title/Label_Spot"]={"role":"source_text","text":name}
	return spec

## --- Set popup ----------------------------------------------------------------

func _set_spec() -> Dictionary:
	var spot: Dictionary=_spot(popup_spot)
	var prepared: Dictionary=_prepare()
	_prepared=prepared
	var spec: Dictionary={"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true},"Fx_Btn_Dispatch":{"visible":false}}
	spec["Bg/Text_Title"]={"role":"source_text","text":str(spot.get("Name",""))}
	spec["Btn_Close"]={"activate":Callable(self,"_close_popup")}
	spec["Btn_Back"]={"activate":Callable(self,"_auto_party")}
	spec["Nd_Info/Btn_Probability"]={"activate":Callable(self,"_rules")}
	spec["Btn_SynergyList"]={"activate":Callable(self,"_synergies")}
	spec["Nd_Info/Nd_Time/Label_Time"]={"role":"source_text","text":"%d시간" % (int(spot.get("TimeLimitSecond",0))/3600)}
	spec["Nd_Card/Label_Notice"]={"visible":false}
	spec["Nd_Card/Label_0"]={"role":"source_text","text":"용병단 정보"}
	spec["Nd_Info/Nd_Buff/Label"]={"role":"source_text","text":"용병단 버프 구매"}
	var lookup: Dictionary={}
	for entry: Dictionary in _owned_cards():lookup[str(entry.card.identity)]=entry
	for index: int in range(SET_SLOTS.size()):
		var slot: String="ListView_1/"+SET_SLOTS[index]+"/"
		var filled: bool=index<party.size() and lookup.has(party[index])
		spec[slot+"Nd_Text"]={"visible":filled}
		if filled:
			var source: Dictionary=lookup[party[index]].source
			spec[slot+"Nd_Text/Text_Class_Value"]={"role":"source_text","text":str(GRADE_NAMES.get(int(source.get("GradeID",0)),""))}
			spec[slot+"Nd_Text/Text_HP_Value"]={"role":"source_text","text":_card_hp(lookup[party[index]].card)}
	# A full party keeps its own facts while something else (아데나, 다이아,
	# the daily count) still holds the start back.
	var troop: Dictionary=_inspection().get("party",{})
	var representative: Dictionary=troop.get("representative",{})
	var rep_source: Dictionary=_catalogue().record("BuffCard",int(representative.get("source_id",0))) if not representative.is_empty() else {}
	spec["Nd_Card/Nd_Info"]={"visible":not troop.is_empty()}
	spec["Nd_Card/Nd_Info/Text_Class_Value"]={"role":"source_text","text":str(GRADE_NAMES.get(int(rep_source.get("GradeID",0)),""))}
	spec["Nd_Card/Nd_Info/Text_HP_Value"]={"role":"source_text","text":str(int(prepared.get("profile",{}).get("hp",0))) if prepared.get("ok",false) else "-"}
	var options: Array=_runtime().buff_options(deck)
	for index: int in range(BUFF_PANELS.size()):
		var panel: String="Nd_Buff/ListView/"+BUFF_PANELS[index]
		if index>=options.size():
			spec[panel]={"visible":false}
			continue
		var option: Dictionary=options[index]
		var id: int=int(option.buff.ID)
		var on: bool=buffs.has(id)
		var supported: bool=bool(option.get("supported",false))
		spec[panel+"/Text_Price"]={"role":"source_text","text":_number(int(option.buff.Cost))}
		for picture: String in ["Sp_IconSample","Sp_Icon_Money"]:spec[panel+"/"+picture]={"role":"source_asset_slot","visible":false}
		# A disabled-look button still takes a tap: an unsupported buff says so.
		spec[panel+"/Btn_Normal"]={"visible":not on,"activate":Callable(self,"_buff_pressed").bind(id) if supported else Callable(self,"_buff_unsupported"),"displaystate":supported}
		spec[panel+"/Btn_Pressed"]={"visible":on,"activate":Callable(self,"_buff_pressed").bind(id)}
	var synergies: Array=troop.get("synergy_ids",[])
	spec["Nd_SynergyInfo/Nd_On"]={"visible":not synergies.is_empty()}
	spec["Nd_SynergyInfo/Nd_Off"]={"visible":synergies.is_empty()}
	if not synergies.is_empty():spec["Nd_SynergyInfo/Nd_On/Text_Dsc"]={"role":"source_text","text":_synergy_effects(synergies)}
	var cost: int=int(prepared.get("cost",int(spot.get("ExpeditionCost",0))))
	var ready: bool=prepared.get("ok",false)
	spec["Btn_Dispatch"]={"activate":Callable(self,"_start"),"displaystate":ready}
	spec["Btn_Dispatch/Normal"]={"visible":ready}
	spec["Btn_Dispatch/Disabled"]={"visible":not ready}
	spec["Btn_Dispatch/Text_Price"]={"role":"source_text","text":_number(cost)}
	return spec

func _open_set(root: Node2D) -> Dictionary:
	var out: Dictionary={}
	var built: Dictionary=_scene_of(SET_POPUP,_set_spec(),out)
	if not built.get("ok",false):return built
	var lookup: Dictionary={}
	for entry: Dictionary in _owned_cards():lookup[str(entry.card.identity)]=entry
	var pictures: int=0
	for index: int in range(mini(party.size(),SET_SLOTS.size())):
		if not lookup.has(party[index]):continue
		if _slot_card(built.scene,out,"ListView_1/"+SET_SLOTS[index]+"/Nd_Card_Set/Card",lookup[party[index]].record):pictures+=1
	var options: Array=_runtime().buff_options(deck)
	for index: int in range(mini(options.size(),BUFF_PANELS.size())):
		_buff_pictures(built.scene,out,"Nd_Buff/ListView/"+BUFF_PANELS[index]+"/",options[index].buff)
	var rewards: int=_fill_rewards(built.scene,out)
	_mount_popup(root,built.scene,POPUP_CENTER)
	var synergy: Dictionary=_open_synergy(root) if _synergy_open else {"ok":true}
	if not synergy.get("ok",false):return synergy
	return {"ok":true,"popup":"set","slots":mini(party.size(),SET_SLOTS.size()),"pictures":pictures,"rewards":rewards,"synergies":int(synergy.get("rows",0)),"ready":_prepared.get("ok",false)}

## What the 준비 / 진행 popup lies over takes no presses through it.
func _cover_map(root: Node2D) -> void:
	for suffix: String in [_map_path(),_notice_path()+"Btn_Help",_option_path()+"Nd_Reset/Btn_reset"]:
		var located: Dictionary=_locate(root,_out,suffix)
		if located.get("ok",false):_cover(located.player.source_nodes[located.offset])

func _mount_popup(root: Node2D, scene: Node2D, center: Vector2=Vector2.ZERO) -> void:
	if center==POPUP_CENTER:_cover_map(root)
	scene.position=center
	scene.z_index=POPUP_Z
	root.add_child(scene)

## The controls under `root` take no presses (the page is rebuilt when the
## popup over them closes).
func _cover(root: Node2D) -> void:
	for area: Control in root.find_children("*","Control",true,false):area.mouse_filter=Control.MOUSE_FILTER_IGNORE

## A card's own expedition HP at its awakening level ("-": not awakened).
func _card_hp(card: Dictionary) -> String:
	var profile: Dictionary=world().skill_awakening.core.profile(str(card.identity),int(card.skill_awaken_level))
	return "-" if profile.is_empty() else str(int(profile.hp))

## The chosen party's reward group, representative and synergies at the open
## spot ({} until the party meets the spot's conditions).
func _inspection() -> Dictionary:
	if popup_spot==0 or party.size()!=int(_spot(popup_spot).get("CardCount",0)):return {}
	var key: Array=[popup_spot,party.duplicate()]
	if _inspected.is_empty() or _inspected[0]!=key:
		var found: Dictionary=_prepared.inspection if _prepared.get("ok",false) else _runtime().inspect_for_start(popup_spot,party.duplicate())
		_inspected=[key,found if found.get("static_conditions_met",false) else {}]
	return _inspected[1]

## 획득 가능 아이템 (the event rewards the run can draw, the special ones with
## their star first) and 완료 보상 of the chosen party's group.
func reward_rows() -> Dictionary:
	var found: Dictionary=_inspection()
	var special: Array=[]
	var common: Array=[]
	var seen: Dictionary={}
	for row: Dictionary in found.get("event_rewards",[]):
		var view: Dictionary=_reward_view(int(row.RewardID))
		if view.is_empty() or int(row.Probability)<=0 or seen.has(view.class_id):continue
		seen[view.class_id]=true
		view["special"]=bool(row.IsSpecial)
		(special if view.special else common).append(view)
	var done: Array=[]
	for entry: Dictionary in found.get("completion",[]):
		var view: Dictionary=_reward_view(int(entry.view.RewardID))
		if not view.is_empty():done.append(view)
	return {"items":special+common,"completion":done}

func _reward_view(reward_id: int) -> Dictionary:
	var reward: Dictionary=_catalogue().record("Reward",reward_id)
	if int(reward.get("RewardTypeID",0))!=2:return {}
	# The withdrawal gives the kept item of a substitute: show that one.
	var id: int=preload("res://scripts/loot/patch523_item_inventory.gd").kept_id(int(reward.RewardClassID))
	var title: String=ExpeditionLocal.reward_name(id)
	return {} if title.is_empty() else {"class_id":id,"amount":int(reward.get("Amount",1)),"title":title}

func _fill_rewards(scene: Node2D, out: Dictionary) -> int:
	# 불러오기's mirrored light lies inside the button in the original pictures
	# (HelpBox_Change_Dispatch 3, HelpBox_Change_Pray 3), not over the rewards.
	var light: Dictionary=_locate(scene,out,"Btn_Back/Img_Light")
	if light.get("ok",false):light.player.source_nodes[light.offset].position.y+=24.0
	var rewards: Dictionary=reward_rows()
	return _fill_cells(scene,out,"Nd_Info/Nd_Item/ListView",rewards.items,true)+_fill_cells(scene,out,"Nd_Info/Nd_Reward/ListView",rewards.completion,true)

## The buff's own icon and the picture of the currency it costs.
func _buff_pictures(scene: Node2D, out: Dictionary, path: String, buff: Dictionary) -> void:
	_asset_picture(scene,out,path+"Sp_IconSample",int(SOURCE_ROWS.row("Icon",int(buff.IconID)).get("AssetID",0)))
	_asset_picture(scene,out,path+"Sp_Icon_Money",int(SOURCE_ROWS.row("Currency",int(buff.CostCurrencyID)).get("AssetID",0)))

func _asset_picture(scene: Node2D, out: Dictionary, suffix: String, asset: int) -> bool:
	var located: Dictionary=_locate(scene,out,suffix)
	return asset>0 and located.get("ok",false) and _show_picture(located.player,located.offset,ItemImages.resolve_asset(asset))

## A party card's own Change_Card_A_<grade> over an original empty card slot.
func _slot_card(scene: Node2D, out: Dictionary, slot_suffix: String, record: Dictionary) -> bool:
	if record.is_empty():return false
	var located: Dictionary=_locate(scene,out,slot_suffix)
	if not located.get("ok",false):return false
	var slot: Node=located.player.source_nodes.get(located.offset)
	if not slot is Node2D:return false
	var row: Dictionary=_card_row(record,false,Callable(self,"_ignore_card"))
	if row.is_empty():return false
	var card_out: Dictionary={}
	var built: Dictionary=_scene_of(str(row.member),row.spec,card_out)
	if not built.get("ok",false):return false
	(slot as Node2D).add_child(built.scene)
	return _card_picture(built.scene,card_out,record)

func _ignore_card(_checked: bool) -> Dictionary:
	return {"ok":true}

## --- Info popup ---------------------------------------------------------------

func _info_spec(job: Dictionary) -> Dictionary:
	var spot: Dictionary=_spot(popup_spot)
	var status: String=str(job.get("status",""))
	var sim: Dictionary=job.get("sim",{})
	var limit: int=int(spot.get("ResurrectionLimit",3))
	var revives: int=int(sim.get("resurrections",0))
	var spec: Dictionary={"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true}}
	spec["Bg/Text_Title"]={"role":"source_text","text":str(spot.get("Name",""))}
	spec["Btn_Close"]={"activate":Callable(self,"_close_popup")}
	var dead: bool=status=="dead"
	var done: bool=status=="completed"
	var can_revive: bool=dead and revives<limit
	spec["Btn_Resurrection"]={"visible":dead,"activate":Callable(self,"_job_action").bind("revive"),"displaystate":can_revive}
	spec["Btn_Resurrection/Normal"]={"visible":can_revive}
	spec["Btn_Resurrection/Disabled"]={"visible":not can_revive}
	for state: String in ["Normal","Disabled"]:spec["Btn_Resurrection/%s/Label" % state]={"role":"source_text","text":"부활 (%d/%d)" % [revives,limit]}
	spec["Btn_Stop"]={"visible":not done,"activate":Callable(self,"_job_action").bind("abort")}
	spec["Btn_Confirm"]={"visible":done,"activate":Callable(self,"_job_action").bind("claim")}
	var members: Array=job.get("member_ids",[job.get("identity","")])
	for index: int in range(INFO_SLOTS.size()):
		spec["Nd_Card/"+INFO_SLOTS[index]]={"visible":index<members.size()}
		spec["Nd_Card/"+INFO_SLOTS[index]+"/Nd_Death"]={"visible":dead}
	var hp: int=int(sim.get("hp",0))
	var max_hp: int=maxi(1,int(sim.get("max_hp",1)))
	spec["Nd_Card/Nd_HpMp/Bar_HP"]={"role":"source_percent","percent":clampf(100.0*float(hp)/float(max_hp),0.0,100.0)}
	spec["Nd_Card/Nd_HpMp/Text_HP"]={"role":"source_text","text":"%d / %d" % [hp,max_hp]}
	var duration: int=maxi(1,int(job.get("duration",1)))
	var remaining: int=clampi(int(job.get("remaining",0)),0,duration)
	spec["Nd_Info/Nd_Time/Bar_Time"]={"role":"source_percent","percent":100.0*float(duration-remaining)/float(duration)}
	spec["Nd_Info/Nd_Time/Label_Time"]={"role":"source_text","text":_clock(remaining)}
	spec["Nd_Info/Nd_Log/Label"]={"role":"source_text","text":"파견 로그"}
	var rows: Array=exp_rows(job)
	for index: int in range(4):
		var panel: String="Nd_Info/Nd_Exp/ListView/"+("Panel" if index<2 else "Panel_0")+"/"
		var suffix: String="" if index%2==0 else "_0"
		var shown: bool=index<rows.size()
		if index%2==0:spec["Nd_Info/Nd_Exp/ListView/"+("Panel" if index<2 else "Panel_0")]={"visible":shown}
		spec[panel+"Img_Dot"+suffix]={"visible":shown}
		spec[panel+"Label_Name"+suffix]=GradeFx.name_spec(rows[index].get("record",{}) if shown else {},str(rows[index].name) if shown else "",shown)
		spec[panel+"Label_Value"+suffix]={"role":"source_text","text":"%.4f%%" % float(rows[index].percent) if shown else "","visible":shown}
	return spec

## Each member's share of the run's experience (the claim's split) as a part
## of its skill awakening level: [{name, percent}].
func exp_rows(job: Dictionary) -> Array:
	var owner: Object=world()
	var awakening: Variant=owner.get("skill_awakening") if owner!=null else null
	var lookup: Dictionary={}
	for entry: Dictionary in _owned_cards():lookup[str(entry.card.identity)]=entry
	var recipients: Array=job.get("member_ids",[job.get("identity","")]).duplicate()
	recipients.sort()
	var sim: Dictionary=job.get("sim",{})
	var xp: int=int(str(sim.get("exp","0")))
	var split: bool=recipients.size()>1 and sim.get("policy",{}).get("dispatch_experience","split_total")=="split_total"
	var rows: Array=[]
	for index: int in range(recipients.size()):
		var identity: String=str(recipients[index])
		@warning_ignore("integer_division")
		var gain: int=(xp/recipients.size()+(1 if index<xp%recipients.size() else 0)) if split else xp
		var percent: float=0.0
		if awakening!=null:
			var entry: Dictionary=awakening.progress.get("cards",{}).get(identity,{})
			var card: Dictionary=awakening.core.cards.get(identity,{})
			var level: int=int(entry.get("level",0))
			if level>=1 and level<20 and not card.is_empty():
				var deck_id: int=int(card.source_card.BuffCardDeckID)
				var low: int=int(awakening.core.experiences.get("%d:%d" % [deck_id,level-1],{}).get("CumExp",0))
				var high: int=int(awakening.core.experiences.get("%d:%d" % [deck_id,level],{}).get("CumExp",0))
				if high>low:percent=100.0*float(gain)/float(high-low)
		rows.append({"identity":identity,"name":str(lookup.get(identity,{}).get("record",{}).get("name",identity)),"record":lookup.get(identity,{}).get("record",{}),"gain":gain,"percent":percent})
	return rows

## The run's loot so far: [{class_id, amount, title}].
func loot_rows(job: Dictionary) -> Array:
	var rows: Array=[]
	var loot: Variant=job.get("sim",{}).get("loot",{})
	if not loot is Dictionary:return rows
	for key: Variant in loot:
		var parts: PackedStringArray=str(key).split(":")
		var id: int=int(parts[0]) if parts.size()>0 else 0
		if id<=0 or int(loot[key])<=0:continue
		# A kept substitute (expedition local_runtime.kept_id) is withdrawn as
		# the kept item: show that one.
		id=preload("res://scripts/loot/patch523_item_inventory.gd").kept_id(id)
		rows.append({"class_id":id,"amount":int(loot[key]),"title":ExpeditionLocal.reward_name(id)})
	return rows

func _loot_pressed(class_id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	return preload("res://scripts/ui/original_ui/source_reward_item_info.gd").toggle(hud(),class_id,ExpeditionLocal.reward_name(class_id))

## 발견 아이템: Common_Slot cells in the popup's item ListView.
func _fill_loot(scene: Node2D, out: Dictionary, job: Dictionary) -> int:
	return _fill_cells(scene,out,"Nd_Info/Nd_Item/ListView",loot_rows(job))

## Item cells in the horizontal list at `suffix`; `reward` cells are the
## original Change_List_Explore_Slot (a star on the special rewards).
func _fill_cells(scene: Node2D, out: Dictionary, suffix: String, views: Array, reward: bool=false) -> int:
	var member: String=REWARD_SLOT if reward and _use(REWARD_SLOT) else SLOT
	var rows: Array=[]
	for view: Dictionary in views:
		var spec: Dictionary={"Sp_IconSample":{"role":"source_asset_slot","visible":false},
			"Text_Amount":{"role":"source_text","text":_number(int(view.amount)),"visible":int(view.amount)>1},
			"Btn":{"activate":Callable(self,"_loot_pressed").bind(int(view.class_id))}}
		for name: String in SLOT_EXCLUDED:spec[name]={"exclude":true}
		if member==REWARD_SLOT:
			spec["Nd_Get_Lately"]={"exclude":true}
			spec["Nd_Special"]={"visible":view.get("special",false)}
		rows.append({"member":member,"spec":spec})
	var placed: Dictionary=_fill_list(scene,out,suffix,rows,NAN,true)
	if not placed.get("ok",false):return 0
	for index: int in range(rows.size()):
		var icon: Dictionary=_locate(placed.scenes[index],placed.outs[index],"Sp_IconSample")
		if icon.get("ok",false):_show_item_icon(icon.player,icon.offset,ItemImages.describe_granted_item(int(views[index].class_id),str(views[index].title)))
	return rows.size()

## The buffs bought for the run (Img_Disabled over one that was not).
func _fill_bought(scene: Node2D, out: Dictionary, job: Dictionary) -> void:
	var rows: Array=[]
	var options: Array=_runtime().buff_options(deck)
	var bought: Array=job.get("buff_ids",[]).map(func(id: Variant) -> int:return int(id))
	for option: Dictionary in options:
		rows.append({"member":BUFF_ROW,"spec":{"Panel/Sp_IconSample":{"role":"source_asset_slot","visible":false},
			"Panel/Img_Disabled":{"visible":not bought.has(int(option.buff.ID))},"Panel/Button":{"activate":Callable(self,"_buff_note").bind(int(option.buff.DescID))}}})
	var placed: Dictionary=_fill_list(scene,out,"Nd_Card/Nd_Buff/ListView",rows,NAN,true)
	if not placed.get("ok",false):return
	for index: int in range(rows.size()):
		_asset_picture(placed.scenes[index],placed.outs[index],"Panel/Sp_IconSample",int(SOURCE_ROWS.row("Icon",int(options[index].buff.IconID)).get("AssetID",0)))

## What the buff does, in its original words.
func _buff_note(desc_id: int) -> Dictionary:
	_message(str(SOURCE_ROWS.row("DescData_Korean",desc_id).get("Description","")))
	return {"ok":true}

## 탐험 / 파견 로그: Change_List_Explore_Log rows, newest first.
func _fill_explore_log(scene: Node2D, out: Dictionary, sim: Dictionary) -> int:
	var list: Dictionary=_list(scene,out,LOG_PATH)
	if not list.get("ok",false):return 0
	if _log_tree==null:
		var pack: RefCounted=_pack
		if pack.manifest.get("files",{}).get(EXPLORE_LOG_ROW,{}).get("sha256")!=LOG_SHA or not pack.manifest.get("scenes",{}).has(EXPLORE_LOG_ROW):
			pack=COMPLETE.open_selected(LOG_INDEX)
		if pack==null:return 0
		_log_tree=NAMED_TREE.new(pack)
	var rows: Variant=sim.get("doll_log",[])
	if not rows is Array or rows.is_empty() or rows.size()>MODEL.DOLL_LOG_ROWS:
		var last: Variant=sim.get("last_event","")
		rows=[{"label":last,"elapsed":0 if int(sim.get("events",0))==0 else -1}]
	var exact: bool=SOURCE_ROWS.identity().get("source_sha256","")==SOURCE_ROWS.SOURCE_SHA
	var reads: Dictionary={}
	var width: float=float(_log_tree.row_panel(EXPLORE_LOG_ROW,reads).size[0])
	var count: int=0
	for index: int in range(rows.size()-1,-1,-1):
		var entry: Variant=rows[index]
		if not entry is Dictionary:continue
		var label: Variant=entry.get("label","")
		if not label is String or label.is_empty() or label.length()>48:continue
		var id: Variant=entry.get("event_id",0)
		if exact and (id is int or id is float) and id>0 and id<10000000:
			var event: Dictionary=_catalogue().record("MagicDollExpeditionEventView",int(id))
			var desc_id: int=int(event.get("DescID",0))
			if desc_id>0:
				var source_text: String=str(SOURCE_ROWS.row("DescData_Korean",desc_id).get("Description",""))
				if not source_text.is_empty():
					var result: int=label.find(" · ")
					label=source_text+label.substr(result) if result>=0 else source_text
		var change: Variant=entry.get("hp_change",0)
		if (change is int or change is float) and absf(float(change))<=10000000 and int(change)!=0:
			label+=" · HP %+d" % int(change)
		var elapsed: Variant=entry.get("elapsed",-1)
		var clock: String=""
		if (elapsed is int or elapsed is float) and elapsed>=0 and elapsed<=int(sim.get("elapsed",0)):
			var seconds: int=int(elapsed)
			clock="%s:%02d" % [_clock(seconds),seconds%60]
		var row_out: Dictionary={}
		var built: Dictionary=_log_tree.scene_of(EXPLORE_LOG_ROW,{
			"Panel_set/Text_Info":{"role":"source_text","text":label},
			"Panel_set/Text_Time":{"role":"source_text","text":clock}},row_out,reads)
		if not built.get("ok",false):break
		_log_tree.add_row(list.content,EXPLORE_LOG_ROW,built.scene,count,list.size,0.0,reads)
		# The authored row is wider than this popup's list. Keep each text
		# against its corresponding visible edge without scaling the font.
		var inset: float=maxf(0.0,width-(list.size as Vector2).x)*0.5
		built.scene.position.x+=inset
		var time: Dictionary=_locate(built.scene,row_out,"Panel_set/Text_Time")
		if time.get("ok",false):time.player.source_nodes[time.offset].position.x-=2.0*inset
		count+=1
	return count



func _open_info(root: Node2D) -> Dictionary:
	var job: Dictionary=_jobs().get(popup_spot,{})
	if job.is_empty():
		popup=""
		return {"ok":true,"popup":"","closed_without_job":true}
	var out: Dictionary={}
	var built: Dictionary=_scene_of(INFO_POPUP,_info_spec(job),out)
	if not built.get("ok",false):return built
	var lookup: Dictionary={}
	for entry: Dictionary in _owned_cards():lookup[str(entry.card.identity)]=entry
	var members: Array=job.get("member_ids",[job.get("identity","")])
	var pictures: int=0
	for index: int in range(mini(members.size(),INFO_SLOTS.size())):
		var entry: Dictionary=lookup.get(str(members[index]),{})
		if not entry.is_empty() and _slot_card(built.scene,out,"Nd_Card/"+INFO_SLOTS[index]+"/Card",entry.record):pictures+=1
	var items: int=_fill_loot(built.scene,out,job)
	var log_count: int=_fill_explore_log(built.scene,out,job.get("sim",{}))
	_fill_bought(built.scene,out,job)
	_mount_popup(root,built.scene,POPUP_CENTER)
	return {"ok":true,"popup":"info","status":str(job.get("status","")),"members":members.size(),"pictures":pictures,"items":items,"log_rows":log_count}

## --- Actions --------------------------------------------------------------------

func _card_pressed(_checked: bool, identity: String) -> Dictionary:
	if _dragged():return _stage()
	if party.has(identity):party.erase(identity)
	elif _runtime().reserved(identity):_message("이미 파견 중인 카드입니다")
	else:
		var limit: int=int(_spot(popup_spot).get("CardCount",4)) if popup_spot!=0 else 4
		if party.size()>=limit:_message("파견단은 %d장까지 선택할 수 있습니다" % limit)
		else:party.append(identity)
	return _stage()

func _spot_pressed(spot_id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	popup_spot=spot_id
	_reset_popup()
	popup="info" if _jobs().has(spot_id) else "set"
	return _stage()

func _close_popup() -> Dictionary:
	_reset_popup()
	return _stage()

func _buff_unsupported() -> Dictionary:
	_message("이 파견 버프는 지원하지 않습니다")
	return {"ok":false,"code":"card_dispatch_buff_unsupported"}

func _buff_pressed(id: int) -> Dictionary:
	if buffs.has(id):buffs.erase(id)
	else:
		buffs.append(id)
		_buff_note(int(_catalogue().record("MagicDollExpeditionBuff",id).get("DescID",0)))
	return _stage()

## 불러오기: the strongest free cards up to the spot's card count.
func _auto_party() -> Dictionary:
	var limit: int=int(_spot(popup_spot).get("CardCount",4))
	var free: Array=[]
	for entry: Dictionary in _owned_cards():
		if not _runtime().reserved(str(entry.card.identity)):free.append(entry)
	free.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:return int(a.source.get("GradeID",0))>int(b.source.get("GradeID",0)))
	party.clear()
	for index: int in range(mini(limit,free.size())):party.append(str(free[index].card.identity))
	if party.is_empty():_message("파견할 수 있는 변신 카드가 없습니다")
	return _stage()

## The luck buff and the 파견 부활 are paid from the expedition's own 로컬다이아,
## bought with 아데나 by an explicit exchange (docs/EXPEDITION523_RUNTIME.md).
## This window has no button for it: a shortage asks for exactly that exchange.
func _offer_exchange(needed: int) -> Dictionary:
	var runtime: Object=_runtime()
	var amount: int=needed-int(runtime.diamond_balance())
	var price: int=amount*int(runtime.rules_view().local_diamond_adena_price)
	FeatureReview.request(hud(),"%s 다이아 교환" % _verb(),"%s 다이아 %d개가 부족합니다 (보유 %d, 필요 %d).\n아데나 %s → %s 다이아 %d개로 교환합니다.\n가방의 다이아와는 다른 %s 전용 재화입니다." % [_verb(),amount,int(runtime.diamond_balance()),needed,_number(price),_verb(),amount,_verb()],"교환",func(_count: int=1) -> void:
		var result: Dictionary=runtime.exchange_diamonds(amount)
		_message("%s 다이아 %d개를 교환했습니다. 다시 눌러 주세요." % [_verb(),amount] if result.get("ok",false) else str(result.get("error","")))
		if is_open():_stage())
	return {"ok":true,"existing_confirmation":true,"exchange":amount}

func _start() -> Dictionary:
	var prepared: Dictionary=_prepare()
	if not prepared.get("ok",false):
		if prepared.has("diamonds_needed"):return _offer_exchange(int(prepared.diamonds_needed))
		_message(str(prepared.get("error","파견할 수 없습니다")))
		return {"ok":false,"code":"card_dispatch_not_ready"}
	var spot_id: int=popup_spot
	var members: Array=party.duplicate()
	var chosen: Array=buffs.duplicate()
	var runtime: Object=_runtime()
	var spot: Dictionary=_spot(spot_id)
	FeatureReview.request(hud(),"변신 파견","%s · %d시간\n아데나 %s 소모 (입장 %s + 버프 %s)%s" % [str(spot.get("Name","")),int(spot.get("TimeLimitSecond",0))/3600,_number(int(prepared.cost)),_number(int(prepared.entry_cost)),_number(int(prepared.cost)-int(prepared.entry_cost)),(" + 파견 다이아 %d" % int(prepared.buffs.diamonds)) if int(prepared.buffs.diamonds)>0 else ""],"파견 시작",func(_count: int=1) -> void:
		var result: Dictionary=runtime.start(spot_id,members,chosen)
		_message(str(result.get("message",result.get("error",""))))
		if result.get("ok",false):
			party.clear()
			buffs.clear()
			_reset_popup()
		if is_open():_stage())
	return {"ok":true,"existing_confirmation":true,"spot":spot_id,"party":members.size()}

func _job_action(action: String) -> Dictionary:
	var job: Dictionary=_jobs().get(popup_spot,{})
	if job.is_empty():return _close_popup()
	var runtime: Object=_runtime()
	var id: int=int(job.id)
	var subject: String=_title()
	var stop: String=_verb()+" 중단"
	var body: String="완주 보상과 카드 경험치를 1회 수령합니다."
	if action=="revive":
		var offer: Dictionary=runtime.resurrection_preview(id)
		if offer.has("diamonds_needed"):return _offer_exchange(int(offer.diamonds_needed))
		if not offer.get("ok",false):
			_message(str(offer.get("error","부활 조건을 충족하지 않습니다")))
			return offer
		var charge: String="파견 다이아 %d" % int(offer.diamonds) if offer.dispatch else "아데나 %s" % _number(int(offer.adena))
		body="%s 소모 · HP %s / %s로 부활합니다." % [charge,_number(int(offer.hp)),_number(int(offer.max_hp))]
	elif action=="abort":
		var view: Dictionary=runtime.settlement_view(id)
		if not view.get("ok",false):
			_message(str(view.get("error","정산을 확인할 수 없습니다")))
			return view
		body=str(SOURCE_ROWS.row("UITextData_Korean",int(STOP_TEXTS.get(deck,0))).get("Description","")).replace("\r","").replace("{0}",str(_spot(popup_spot).get("Name","")))
		body+="\n(%s%% 수령 · 완료 보상 없음)" % _plain(float(view.job.sim.policy.abort_recovery_permyriad)/100.0)
	FeatureReview.request(hud(),subject,body,{"claim":"확 인","revive":"부활","abort":stop}.get(action,action),func(_count: int=1) -> void:
		var settled: Dictionary={} if action=="revive" else settlement_rows(runtime.settlement_view(id),action=="abort")
		var result: Dictionary=runtime.resurrect(id) if action=="revive" else runtime.claim(id,action=="abort")
		if result.get("ok",false) and action!="revive":
			_reset_popup()
			if is_open() and not settled.is_empty() and _use(RESULT_POPUPS.get(deck,"")):
				popup="result"
				_settled=settled
		if popup!="result":_message(str(result.get("message",result.get("error",""))))
		if is_open():_stage())
	return {"ok":true,"existing_confirmation":true,"action":action,"job":id}

## What claim() of this settlement hands over: the run with its recovered
## experience and items, and its completion reward ([] for a stopped run).
func settlement_rows(view: Dictionary, stopped: bool) -> Dictionary:
	if not view.get("ok",false):return {}
	var job: Dictionary=view.job.duplicate(true)
	var factor: int=int(job.sim.policy.abort_recovery_permyriad) if stopped else 10000
	@warning_ignore("integer_division")
	job.sim.exp=str(int(job.sim.exp)*factor/10000)
	for key: String in job.sim.loot.keys():
		@warning_ignore("integer_division")
		job.sim.loot[key]=int(job.sim.loot[key])*factor/10000
	return {"job":job,"stopped":stopped,"exp":exp_rows(job),"items":loot_rows(job),"completion":[_reward_view(int(view.reward.ID))].filter(func(row: Dictionary) -> bool:return not stopped and not row.is_empty())}

## --- 보상 popup -----------------------------------------------------------------

func _open_result(root: Node2D) -> Dictionary:
	var member: String=RESULT_POPUPS[deck]
	if not _use(member):return {"ok":true,"popup":"","missing":member}
	var name: String=str(_spot(int(_settled.job.spot_id)).get("Name",""))
	var spec: Dictionary={"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true},
		"Bg/Text_Title":{"role":"source_text","text":("%s %s 보상" if deck==DECK or _settled.stopped else "%s %s 완료!") % [name,_verb()]},
		"Nd_Reward/Label":{"role":"source_text","text":"%s 완료 보상" % _verb()},
		"Nd_Explore_Item/Button":{"activate":Callable(self,"_close_popup")},
		"Nd_Explore_Item/Btn_Again":{"activate":Callable(self,"_again")},
		"Btn_Again/Normal/Label":{"role":"source_text","text":"재"+_verb()},
		"Notice/Label_Message":{"role":"source_text","text":"※ 재%s 시, 직전 %s에서 아데나 및 다이아 버프를 구매한 경우 자동 차감됩니다." % [_verb(),_verb()]}}
	var gained: Array=_settled.exp
	if deck==DECK:
		for index: int in range(4):
			var panel: String="Nd_Exp/ListView/"+("Panel" if index<2 else "Panel_1")+"/"
			var suffix: String="" if index%2==0 else "_0"
			var shown: bool=index<gained.size()
			spec[panel+"Img_Dot"+suffix]={"visible":shown}
			spec[panel+"Label_Name01"+suffix]=GradeFx.name_spec(gained[index].record if shown else {},str(gained[index].name) if shown else "",shown)
			spec[panel+"Label_Value01"+suffix]={"role":"source_text","text":"%.4f%%" % float(gained[index].percent) if shown else "","visible":shown}
	else:
		spec["Nd_Exp/Label_Value"]={"role":"source_text","text":"%.2f%%" % (float(gained[0].percent) if not gained.is_empty() else 0.0)}
	var out: Dictionary={}
	var built: Dictionary=_scene_of(member,spec,out)
	if not built.get("ok",false):return built
	var items: int=_fill_cells(built.scene,out,"Nd_Item/ListView",_settled.items)
	var done: int=_fill_cells(built.scene,out,"Nd_Reward/ListView",_settled.completion)
	_cover(root)
	_mount_popup(root,built.scene)
	return {"ok":true,"popup":"result","items":items,"completion":done}

## 재파견: the same cards and buffs at the same spot, through the start
## confirmation and its own cost and conditions.
func _again() -> Dictionary:
	var chosen: Array=[party.duplicate(),buffs.duplicate()]
	var job: Dictionary=_settled.job
	popup_spot=int(job.spot_id)
	party.assign(job.get("member_ids",[job.identity]))
	buffs.assign(job.get("buff_ids",[]))
	var started: Dictionary=_start()
	party.assign(chosen[0])
	buffs.assign(chosen[1])
	return started

## Both original collection tabs share the same local rewards.
const STORAGE_POPUP="UI/Change/Change_Popup_Storage.csb"
const STORAGE_ROW="UI/Change/Change_List_Storage_Set.csb"
const RESULT_POPUPS={1:"UI/Change/Change_Popup_Dispatch_Item.csb",2:"UI/Change/Change_Popup_Explore_Item.csb",98:"UI/Change/Change_Popup_Pray_Item.csb"}
## "{0}에서의 파견을 중단 하시겠습니까? …" per deck (UITextData_Korean).
const STOP_TEXTS={1:58594,2:42832,98:53692}
# Installed A2 has the decoded CSBs but not the loose files. As for
# Store_Cart, pin the entire decoded records including their source SHA.
# Each is read when the control that shows it is first used.
const COMPLETE_SPANS={
	STORAGE_POPUP:[15357271,39382,"07badaec2cb643ee6b85f1255ff1700e270b504255de0e4f273f98ce82ba62e3"],
	STORAGE_ROW:[12604662,2742,"c867b662b623acf412ca123bfd9a6b33340e9d7525b1a4f44150f8345021fe49"],
	"UI/Change/Change_Popup_Dispatch_Item.csb":[13449233,75125,"75f2ce1969bfb81bd858e4232fbc9bbd098d25e4d50a65fb6a24ae7fb28d08a3"],
	"UI/Change/Change_Popup_Explore_Item.csb":[13856743,55669,"6b833ec0c3337e5ad8f27a8c0ba4d1e5c09d3eb32dda3531244b71097bb0e5f0"],
	"UI/Change/Change_Popup_Pray_Item.csb":[15176667,55662,"648a26c874176565611c46988039b80e5f9a6b6edb7a5218c17c9c0cde6d4ee6"],
	"UI/Change/Change_Popup_Pray_Set.csb":[15232368,124865,"2fd6394ed206ccc77b8e13f6590b67dfe08c46c2d142d3a13f2ed402d8aa5cf2"],
	"UI/Change/Change_Popup_Pray_Info.csb":[14101696,97257,"e418de7811fcf7c5aa07957760f60a84a724761cf11c2b131e2378dba8070add"],
	"UI/Change/Fx_Change_Popup_Pray_Set.csb":[14790115,386512,"91f018d125f462f1013aeea52232e67661134887afece22f3d059a9d5917697c"],
	"UI/Change/Change_Pray_Btn.csb":[15629692,128324,"f192545ebf1bc7d1d568f4de7491ac6d056a207d042494f626eae208794ca147"],
	"UI/Change/Change_Card_A_Pray.csb":[10483765,60502,"b37a7642738e4c0a4994411ff8e642842964403551ff51504b57afe03ea4ad9c"],
	SYNERGY_POPUP:[15396691,32893,"5ff15edf9f82be6cee925be85db56e3c62e2c401a9c96f2fb197a9cb349a56aa"],
	SYNERGY_ROW:[12607441,47926,"6aecbbf813e7f30b4725c44c43d9cd5aecb5a6cd69c743126ea7ae25b04b5388"],
	REWARD_SLOT:[12545157,42281,"3bfc703c263fbf41b7315cf4d41ee7159b1d5b146e07fa09387735908324aa87"],
	"UI/Change/Change_List_Explore_SlotBtn.csb":[12587483,17138,"1e4bf3d0149c2a5166d371b7c5787b296949cbcb232ca5e92ef6100e855eddf1"]}
## Their Sprites that take an original picture (source_pack CODE_EXTERNAL_TEXTURE_NODES).
const COMPLETE_SLOTS={"UI/Change/Change_List_Explore_SlotBtn.csb":[4104,3296]}
## member -> its decoded record ({}: this installation has none), until the
## window closes.
var _complete:Dictionary={}
var _storage_snapshot:Dictionary
var _storage_order:Array

static func complete_record(path:String,member:String)->Dictionary:
	var span:Array=COMPLETE_SPANS.get(member,[])
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null or span.is_empty() or file.get_length()<span[0]+span[1]:return {}
	file.seek(span[0])
	var payload:=file.get_buffer(span[1])
	if COMPLETE.Pack._sha256(payload)!=span[2]:return {}
	var record:Variant=JSON.parse_string(payload.get_string_from_utf8())
	return record if record is Dictionary and record.get("nodeTree") is Dictionary else {}

## Makes `member` of the installed complete UI readable in this build.
func _use(member:String)->bool:
	if not _complete.has(member):
		var selection:String=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
		_complete[member]={} if selection.is_empty() else complete_record(selection.get_base_dir().path_join("complete_pack/original_ui.json"),member)
	if _complete[member].is_empty():return false
	if _stage_trees is Dictionary:_stage_trees["scene|"+str(_pack.get_instance_id())+"|"+member]=_complete[member]
	if COMPLETE_SLOTS.has(member):_pack.manifest.get_or_add("externally_bound_texture_nodes",{})[member]=COMPLETE_SLOTS[member]
	return true

func _scene_of(member:String,spec:Dictionary,out:Dictionary,list_key:String="")->Dictionary:
	if not COMPLETE_SPANS.has(member):return super._scene_of(member,spec,out,list_key)
	var bound:=_bind(member,"",[],spec,out,list_key)
	var scene:=Scene.new()
	var result:Dictionary=scene.configure_nodes(_pack,member,bound.scope,bound.bindings,"",_stage_trees)
	if not result.ok:
		scene.free()
		return result
	return {"ok":true,"scene":scene}

func _storage()->Dictionary:
	if deck not in [DECK,2,98]:return _route("open_expedition")
	if popup!="":return {"ok":true}
	if _use(STORAGE_POPUP) and _use(STORAGE_ROW):
		popup="storage"
		var shown:=_stage()
		if shown.get("ok",false):return shown
		popup=""
	return _route("open_expedition")

# Keep the local single-box review available from the dispatcher's
# original item cell. Resolve only that cell, never every box on open.
# The shared acquisition button still transfers items without opening any.
func _dispatch_item(key: String) -> Dictionary:
	if _dragged() or popup!="storage" or deck!=DECK or not _storage_snapshot.has(key):return {"ok":false}
	var id:=int(key.get_slice(":",0))
	var runtime: Object=_runtime()
	var amount:=int(_storage_snapshot[key])
	var before:=_storage_snapshot.duplicate()
	var order:=_storage_order.duplicate()
	var page:=_scene
	var box: bool=not _catalogue().completion_box_candidates(id).is_empty()
	var name_text:=str(_catalogue().record("ItemClass",id).get("Name",""))
	var body:=name_text+"\n"
	if box:
		body+="상자 1개를 소모해 원본 가중치로 %d회 추첨합니다. 개봉 횟수는 TWILIGHT 자체 규칙입니다." % int(runtime.rules_view().completion_box_draws)
	else:
		body+="선택한 보상 %d개를 인벤토리로 옮깁니다." % amount
	FeatureReview.request(hud(),"파견 보상",body,"상자 열기" if box else "수령",func(_count: int=1) -> void:
		if not is_open() or popup!="storage" or _scene!=page:return
		if runtime.state.storage!=before or runtime.state.get("storage_order",[])!=order:
			_message("보관함 상태가 변경되었습니다. 다시 선택하세요.")
			_stage()
			return
		var result: Dictionary=runtime.open_box(key) if box else runtime.withdraw(key,amount)
		_message(str(result.get("message",result.get("error",""))))
		_stage())
	return {"ok":true,"review":key}

func _take_storage()->Dictionary:
	if popup!="storage" or _storage_snapshot.is_empty():return {"ok":false}
	var outcome:Dictionary=_runtime().withdraw_all(_storage_snapshot,_storage_order)
	_message(str(outcome.get("message",outcome.get("error",""))))
	if outcome.ok:return _close_popup()
	return _stage()

func _open_storage(root:Node2D)->Dictionary:
	for member:String in [STORAGE_POPUP,STORAGE_ROW]:_use(member)
	var rt:Object=_runtime()
	_storage_snapshot=rt.state.storage.duplicate()
	_storage_order=rt.state.get("storage_order",[]).duplicate()
	var rows:Array=rt.storage_view(false)
	var empty:=rows.is_empty()
	var out:Dictionary={}
	var spec:Dictionary={
		"Nd_Number/Text_Number":{"role":"source_text","text":"%d/75"%rows.size()},
		"Label_Notice":{"visible":empty},
		"Btn_OK":{"activate":Callable(self,"_take_storage"),"displaystate":not empty},
		"Btn_OK/Normal":{"visible":not empty},"Btn_OK/Disabled":{"visible":empty},
		"Btn_Cancel":{"activate":Callable(self,"_close_popup")}}
	var built:=_scene_of(STORAGE_POPUP,spec,out)
	if not built.get("ok",false):return built
	var scene:Node2D=built.scene
	_cover(root)
	_mount_popup(root,scene)
	var list:=_list(scene,out,"Nd_Info/ListView")
	if not list.ok:return list
	var slot:Dictionary=_row_geometry(SLOT)
	var gap:float=float(_read_stage_tree(STORAGE_ROW).children[0].options.get("itemMargin",0))
	var columns:=maxi(1,floori((float(list.size.x)+gap)/(float(slot.size.x)+gap)))
	var bands:Array=[]
	for first in range(0,rows.size(),columns):bands.append({"member":STORAGE_ROW})
	var placed:=_fill_list(scene,out,"Nd_Info/ListView",bands)
	if not placed.ok:return placed
	var pictures:=0
	for index in bands.size():
		var cells:Array=[]
		var first:int=index*columns
		for pos in range(first,mini(first+columns,rows.size())):
			var entry:Dictionary=rows[pos]
			# The item the withdrawal gives (a kept substitute shows its own id).
			var id:=int(entry.get("item_class_id",int(str(entry.key).get_slice(":",0))))
			var cell:Dictionary={"Sp_IconSample":{"role":"source_asset_slot","visible":false},
				"Text_Amount":{"role":"source_text","text":_number(int(entry.amount)),"visible":int(entry.amount)>1},
				"Btn":{"activate":Callable(self,"_dispatch_item").bind(str(entry.key)) if deck==DECK else Callable(self,"_loot_pressed").bind(id),"route_feature_slot":true}}
			for part:String in SLOT_EXCLUDED:cell[part]={"exclude":true}
			cells.append({"member":SLOT,"spec":cell})
		var filled:=_fill_list(placed.scenes[index],placed.outs[index],"ListView",cells,gap,true)
		if not filled.ok:return filled
		for pos in cells.size():
			var entry:Dictionary=rows[first+pos]
			var icon:=_locate(filled.scenes[pos],filled.outs[pos],"Sp_IconSample")
			if icon.ok and _show_item_icon(icon.player,icon.offset,ItemImages.describe_granted_item(int(entry.get("item_class_id",int(str(entry.key).get_slice(":",0)))),str(entry.item.get("Name","")))):pictures+=1
	return {"ok":true,"popup":"storage","items":rows.size(),"pictures":pictures}

func _help() -> Dictionary:
	return {"ok":true,"original_help":_open_help(HelpBox.DISPATCH).get("handled",false)}

func _rules() -> Dictionary:
	var rules: Dictionary=_runtime().rules_view()
	_message("이벤트 간격 %s분 · 중단 시 아이템·경험치 %s%% 수령" % [_plain(float(rules.get("event_interval_seconds",0))/60.0),_plain(float(rules.get("abort_recovery_permyriad",0))/100.0)])
	return {"ok":true}

## --- 시너지 효과 리스트 ---------------------------------------------------------

## The synergies of the open server conditions: [{id, name, effect, cards}].
func synergy_rows() -> Array:
	var rows: Array=[]
	for entry: Dictionary in _catalogue().synergy_evidence():
		if int(entry.synergy.ServerLimitsetID)!=0:continue
		var cards: Array=[]
		for member: Dictionary in entry.members:
			if int(member.ServerLimitsetID)==0:cards.append(int(member.BuffCardID))
		var effects: PackedStringArray=[]
		for link: Dictionary in entry.effects:effects.append(_effect_text(link))
		rows.append({"id":int(entry.synergy.ID),"name":str(SOURCE_ROWS.row("DescData_Korean",int(entry.synergy.DescID)).get("Description","")),"effect":", ".join(effects),"cards":cards})
	return rows

## The buff's own sentence with its value (UIUnit 3 counts in 1/10000).
func _effect_text(link: Dictionary) -> String:
	var value: float=float(link.effect.get("Value",0))
	if int(_catalogue().record("MagicDollExpeditionBonusType",int(link.effect.get("MagicDollExpeditionBonusTypeID",0))).get("UnitID",0))==3:value/=10000.0
	return str(SOURCE_ROWS.row("DescData_Korean",int(link.buff.get("DescID",0))).get("Description","")).replace("{0}",_plain(value))

func _synergy_effects(ids: Array) -> String:
	var texts: PackedStringArray=[]
	for row: Dictionary in synergy_rows():
		if ids.has(row.id):texts.append(str(row.effect))
	return ", ".join(texts)

func _synergies() -> Dictionary:
	if not _use(SYNERGY_POPUP) or not _use(SYNERGY_ROW):
		_message(", ".join(synergy_rows().map(func(row: Dictionary) -> String:return "%s (%s)" % [row.name,row.effect])))
		return {"ok":true}
	_synergy_open=true
	var active: Array=_inspection().get("party",{}).get("synergy_ids",[])
	_synergy_id=int(active[0]) if not active.is_empty() else 0
	return _stage()

## The free cards of a synergy, for the open spot's party.
func _synergy_party(id: int) -> Array[String]:
	var chosen: Array[String]=[]
	var count: int=int(_spot(popup_spot).get("CardCount",4))
	var level: int=int(_runtime()._constant(_catalogue(),"PolymorphDispatchLevel"))
	for row: Dictionary in synergy_rows():
		if row.id!=id:continue
		for entry: Dictionary in _owned_cards():
			var identity: String=str(entry.card.identity)
			if chosen.size()<count and row.cards.has(int(entry.card.source_id)) and int(entry.card.skill_awaken_level)>=level and _runtime().assignment_problem([identity]).is_empty():chosen.append(identity)
	return chosen if chosen.size()==count else ([] as Array[String])

func _open_synergy(root: Node2D) -> Dictionary:
	if not _use(SYNERGY_POPUP) or not _use(SYNERGY_ROW):return {"ok":true,"rows":0}
	var active: Array=_inspection().get("party",{}).get("synergy_ids",[])
	var rows: Array=synergy_rows()
	var first: Array=rows.filter(func(row: Dictionary) -> bool:return active.has(row.id))
	rows=first+rows.filter(func(row: Dictionary) -> bool:return not active.has(row.id))
	var ready: bool=not _synergy_party(_synergy_id).is_empty()
	var out: Dictionary={}
	var built: Dictionary=_scene_of(SYNERGY_POPUP,{"Fx_Popup_LeftUp":{"exclude":true},"Fx_Popup_RightBottom":{"exclude":true},
		"Btn_Close":{"activate":Callable(self,"_close_synergy")},
		"Btn_Apply":{"activate":Callable(self,"_apply_synergy"),"displaystate":ready},
		"Btn_Apply/Normal":{"visible":ready},"Btn_Apply/Disabled":{"visible":not ready}},out)
	if not built.get("ok",false):return built
	var geometry: Dictionary=_row_geometry(SYNERGY_ROW)
	var listed: Dictionary=_virtual_list(built.scene,out,"ListView_Collection",rows,geometry.size,Callable(self,"_synergy_row").bind(active,_owned_cards()))
	if not listed.get("ok",false):
		built.scene.free()
		return listed
	_cover(root)
	_mount_popup(root,built.scene)
	# Over the 준비 popup and its card slots (z 0..3).
	built.scene.z_index=POPUP_Z*2
	return {"ok":true,"rows":rows.size()}

func _synergy_row(row: Dictionary, key: String, active: Array, owned: Array) -> Dictionary:
	var on: bool=active.has(row.id)
	var out: Dictionary={}
	var built: Dictionary=_scene_of(SYNERGY_ROW,{"Fx_Apply":{"exclude":true},
		"Panel_Synergy_Collection/Bg_Apply":{"visible":on},
		"ListView_Title/Label_Title":{"role":"source_text","text":str(row.name)},
		"ListView_Title/Image_Apply":{"visible":on},
		"ListView_Option/Label_Option":{"role":"source_text","text":str(row.effect)},
		"Panel_Synergy_Collection/Btn_On":{"visible":row.id==_synergy_id,"activate":Callable(self,"_mark_synergy").bind(0)},
		"Panel_Synergy_Collection/Btn_Off":{"visible":row.id!=_synergy_id,"activate":Callable(self,"_mark_synergy").bind(row.id)}},out,key)
	if not built.get("ok",false):return built
	var have: Dictionary={}
	for entry: Dictionary in owned:have[int(entry.card.source_id)]=true
	# The higher grade first (HelpBox_Change_Dispatch page 4).
	var records: Array=hud().get("catalog_data").get(category,[]).filter(func(record: Variant) -> bool:
		return record is Dictionary and int(record.get("source_deck_id",0))==deck and row.cards.has(int(record.get("source_card_id",0))) and GRADE_MEMBERS.has(str(record.get("grade",""))))
	records.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:return SIDEBAR.find(str(a.grade))<SIDEBAR.find(str(b.grade)))
	var cards: Array=records.map(func(record: Dictionary) -> Dictionary:return _card_row(record,false,Callable(self,"_ignore_card")))
	var pictures: int=0
	# A vertical drag that starts on a card scrolls the synergy list.
	built.scene.set_meta(ROW_LIST_META,key)
	var placed: Dictionary=_fill_list(built.scene,out,"CardListView",cards,NAN,true)
	for index: int in range((placed.get("scenes",[]) as Array).size()):
		if _card_picture(placed.scenes[index],placed.outs[index],records[index]):pictures+=1
		# As in the collection window: a card the player does not have.
		if not have.has(int(records[index].source_card_id)):placed.scenes[index].modulate=preload("res://scripts/ui/catalog_card_ownership.gd").UNOWNED_ICON_TINT
	return {"ok":true,"scene":built.scene,"origin":_row_geometry(SYNERGY_ROW).origin,"pictures":pictures}

func _mark_synergy(id: int) -> Dictionary:
	if _dragged():return {"ok":true,"ignored_after_drag":true}
	_synergy_id=id
	return _stage()

func _apply_synergy() -> Dictionary:
	var chosen: Array[String]=_synergy_party(_synergy_id)
	if chosen.is_empty():
		_message("시너지를 고르세요" if _synergy_id==0 else "파견할 수 있는 시너지 카드가 부족합니다")
		return {"ok":false}
	party=chosen
	return _close_synergy()

func _close_synergy() -> Dictionary:
	_synergy_open=false
	return _stage()

## 30.0 -> "30", 0.5 -> "0.5".
static func _plain(value: float) -> String:
	return str(int(value)) if value==floorf(value) else String.num(value,2)

static func _clock(seconds: int) -> String:
	seconds=maxi(0,seconds)
	return "%02d:%02d" % [seconds/3600,(seconds%3600)/60]
