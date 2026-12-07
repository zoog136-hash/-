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
## - Altars: the page's own Panel_Altar sprites carry one Change_Explore_Btn
##   marker per deck-98 spot in source order (TWILIGHT 근사(근거 약함): the
##   client's altar-to-spot order is not in the data;
##   docs/original_ui523_approx.md).
const PRAY_P="Change_PrayView/"
const PRAY_DECK: int=98
## Panel_Altar/Nd_Altar sprites, centre first, then outwards.
const ALTARS: Array[String]=["Altar_2_1_Center","Altar_2_2_Left","Altar_2_2_Right","Sp_Altar_3_1_Left","Sp_Altar_3_1_Right",
	"Altar_2_3_Left","Altar_2_3_Right","Altar_3_1_Left","Altar_3_1_Right","Altar_3_2_Left","Altar_3_2_Right"]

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

func _option_path() -> String:
	return PRAY_P+"Nd/Nd_Altar/Nd_Option/"

func open(parent: Node) -> Dictionary:
	category="성물"
	var catalogue: Object=_catalogue()
	if _runtime()==null or catalogue==null or not catalogue.ready():return _fail("source_holy_altar_catalogue_unavailable")
	popup=""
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

## One marker per altar spot on the page's own altar sprites.
func _place_spots(root: Node2D, out: Dictionary) -> Dictionary:
	var spots: Array=_spots()
	var jobs: Dictionary=_jobs()
	var placed: int=0
	# The altar sprites carry no authored texture (the client binds them at
	# run time), so the kit keeps them hidden: each marker sits on their
	# visible Nd_Altar parent at the sprite's own position.
	var parent: Dictionary=_locate(root,out,PRAY_P+"Nd/Nd_Altar/Panel_Altar/Nd_Altar")
	var host: Node2D=parent.player.source_nodes.get(parent.offset) if parent.get("ok",false) else null
	if host==null:return {"ok":true,"spots":0,"missing":"Panel_Altar/Nd_Altar"}
	for index: int in range(mini(spots.size(),ALTARS.size())):
		var located: Dictionary=_locate(root,out,PRAY_P+"Nd/Nd_Altar/Panel_Altar/Nd_Altar/"+ALTARS[index])
		var altar: Node2D=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
		if altar==null:continue
		var spot: Dictionary=spots[index]
		var built: Dictionary=_scene_of(EXPLORE_SPOT,_spot_spec(spot,jobs.get(int(spot.ID),{})),{})
		if not built.get("ok",false):return built
		host.add_child(built.scene)
		(built.scene as Node2D).position=altar.position
		placed+=1
	return {"ok":true,"spots":placed,"altars":ALTARS.size(),"deck_spots":spots.size()}
