extends "res://scripts/ui/original_ui/source_main_doll_explore_window.gd"
## The original 523 성물 제단 window: Change_WinTotal with its
## Change_PrayView page (지구라트 제단) for the 성물 deck (MagicDollExpeditionSpot
## BuffCardDeckID 98, one relic per altar). It is the 마법인형 탐험 window for
## another deck: every rule, cost, roll and save stays in the existing
## expedition runtime (world.expedition_local prepare / start / resurrect /
## claim), and the Change_Popup_Explore_Set / Info popups, Nd_Option
## (오늘 수집 횟수, 일괄 재수집, 보관함 사용, reset), the log, item and
## experience lists are that window's.
## - Left: the owned 성물 cards (Nd/Nd_CardList); a tap selects the relic
##   for the open altar.
## - Altars: one Change_Pray_Btn marker per deck-98 spot at its SpotAsset
##   coordinates in the altar picture (실렌의 제단 in front of the middle, as in
##   the original picture of HelpBox_Change_Pray).
## - The 준비 / 진행 popups are Change_Popup_Pray_Set / _Info (수집 시간, 수집
##   시작 ...), with the altar's own god behind the relic.
const PRAY_P="Change_PrayView/"
const PRAY_DECK: int=98
const PRAY_SPOT="UI/Change/Change_Pray_Btn.csb"
const PRAY_STATE="UI/Change/Change_Card_A_Pray.csb"
const PRAY_SET="UI/Change/Change_Popup_Pray_Set.csb"
const PRAY_INFO="UI/Change/Change_Popup_Pray_Info.csb"
const PRAY_FX="UI/Change/Fx_Change_Popup_Pray_Set.csb"
## SpotAsset SymbolTypeID -> the altar panel of PRAY_FX.
const ALTAR_PANELS={14:"Panel_Eva",64:"Panel_Paagrio",54:"Panel_Maphr",34:"Panel_Sayha",124:"Panel_Silen",112:"Panel_Einhasad",81:"Panel_Grankain",0:"Panel_Normal"}

func _init() -> void:
	deck=PRAY_DECK

func _page() -> String:
	return "Change_PrayView"

func _tab() -> String:
	return "pray"

func _p() -> String:
	return PRAY_P

func _cards_path() -> String:
	return PRAY_P+"Nd/Nd_CardList/"

func _notice_path() -> String:
	return PRAY_P+"Nd/"

func _map_path() -> String:
	return PRAY_P+"Nd/Nd_Altar/Panel_Altar"

func _option_path() -> String:
	return PRAY_P+"Nd/Nd_Altar/Nd_Option/"

func open(parent: Node) -> Dictionary:
	category="성물"
	var catalogue: Object=_catalogue()
	if _runtime()==null or catalogue==null or not catalogue.ready():return _fail("source_holy_altar_catalogue_unavailable")
	_reset_popup()
	return open_window(parent)

func _spec() -> Dictionary:
	var spec: Dictionary=super._spec()
	# The page is authored hidden in Change_WinTotal (the client shows it).
	spec[_page()]={"visible":true}
	spec[PRAY_P+"Nd/Text_Notice_4"]={"visible":false}
	# The altar picture's full-size Panel_Btn would swallow the spot markers.
	spec[PRAY_P+"Nd/Nd_Altar/Panel_Altar"]={"touch_enabled":false}
	spec[PRAY_P+"Nd/Nd_Altar/Panel_Altar/Panel_Btn"]={"touch_enabled":false}
	# The altar's cloud loops are a looping effect over the picture.
	for loop: String in ["Fx_CloudLoop_01","Fx_CloudLoop_02"]:spec[PRAY_P+"Nd/Nd_Altar/Panel_Altar/"+loop]={"exclude":true}
	return spec

## The installed complete UI holds the 성물 scenes; without it the 마법인형
## ones stand in as before.
func _spot_member() -> String:
	return PRAY_SPOT if _use(PRAY_SPOT) else EXPLORE_SPOT

func _state_member() -> String:
	return PRAY_STATE if _use(PRAY_STATE) else EXPLORE_STATE

func _state_node() -> String:
	return "Nd_Pray" if _use(PRAY_STATE) else "Nd_Explore"

func _set_member() -> String:
	return PRAY_SET if _use(PRAY_SET) and _use(PRAY_FX) else EXPLORE_SET

func _info_member() -> String:
	return PRAY_INFO if _use(PRAY_INFO) and _use(PRAY_FX) else EXPLORE_INFO

func _start_button() -> String:
	return "Btn_Pray" if _set_member()==PRAY_SET else "Btn_Explore"

func _set_spec() -> Dictionary:
	var spec: Dictionary=super._set_spec()
	spec["Nd_Info/Nd_Buff/Label"]={"role":"source_text","text":"수집 버프 구매"}
	return _altar_spec(spec)

func _info_spec(job: Dictionary) -> Dictionary:
	var spec: Dictionary=super._info_spec(job)
	spec["Nd_Info/Nd_Item/Label"]={"role":"source_text","text":"발견 아이템"}
	return _altar_spec(spec)

## The altar behind the relic: the panel of the spot's own god, still.
func _altar_spec(spec: Dictionary) -> Dictionary:
	var shown: String=str(ALTAR_PANELS.get(int(_altar_asset(popup_spot).get("SymbolTypeID",0)),"Panel_Normal"))
	spec["Nd_Card/Fx_Change_Popup_Pray_Info"]={"exclude":true}
	spec["Nd_Card/Fx_Change_Popup_Pray_Set"]={"visible":true}
	for panel: String in ALTAR_PANELS.values():
		spec["Fx_Change_Popup_Pray_Set/"+panel]={"visible":true} if panel==shown else {"exclude":true}
	for loop: String in ["Fx_Spark","Fx_Spark_0","Fx_Fire","Particle_Fire","Particle_Fire_0","Particle_Glow"]:spec[shown+"/"+loop]={"exclude":true}
	return spec

func _altar_asset(spot_id: int) -> Dictionary:
	for asset: Dictionary in _catalogue().rows("MagicDollExpeditionSpotAsset"):
		if int(asset.SpotID)==spot_id:return asset
	return {}

func _spot_spec(spot: Dictionary, job: Dictionary) -> Dictionary:
	if _spot_member()!=PRAY_SPOT:return super._spot_spec(spot,job)
	var shown: String={"running":"Btn_Pray","completed":"Btn_Complete","dead":"Btn_Death"}.get(str(job.get("status","")),"Btn_Altar")
	var name: Dictionary={"role":"source_text","text":str(spot.get("Name",""))}
	var spec: Dictionary={"Btn_Altar/Label":name}
	for button: String in ["Btn_Altar","Btn_Pray","Btn_Complete","Btn_Death","Btn_Non"]:
		if button!=shown:
			spec["Panel_Altar/"+button]={"exclude":true}
			continue
		spec["Panel_Altar/"+button]={"visible":true,"activate":Callable(self,"_spot_pressed").bind(int(spot.ID))}
		spec[button+"/Nd_Title/Label_Spot"]=name
		for sample: String in ["CardSample","CardSample_Multi","CardSample_A"]:spec[button+"/"+sample]={"exclude":true}
	return spec

## One marker per altar spot. SpotAsset counts from the picture's top left;
## Nd_Altar is the middle of the 650x475 altar panel.
func _place_spots(root: Node2D, out: Dictionary) -> Dictionary:
	var jobs: Dictionary=_jobs()
	var placed: int=0
	var parent: Dictionary=_locate(root,out,_map_path()+"/Nd_Altar")
	var host: Node2D=parent.player.source_nodes.get(parent.offset) if parent.get("ok",false) else null
	if host==null:return {"ok":true,"spots":0,"missing":"Panel_Altar/Nd_Altar"}
	var middle: Vector2=_node_size(out,_map_path())*0.5
	for spot: Dictionary in _spots():
		var asset: Dictionary=_altar_asset(int(spot.ID))
		if asset.is_empty():continue
		var built: Dictionary=_scene_of(_spot_member(),_spot_spec(spot,jobs.get(int(spot.ID),{})),{})
		if not built.get("ok",false):return built
		(built.scene as Node2D).position=Vector2(float(asset.CoordinateX),float(asset.CoordinateY))-middle
		(built.scene as Node2D).z_index=int(asset.ZOrder)
		host.add_child(built.scene)
		placed+=1
	return {"ok":true,"spots":placed,"deck_spots":_spots().size()}
