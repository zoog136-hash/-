extends RefCounted
## Reads the scripts of the everyday original windows on a worker during play.
## GDScript is read and compiled by the load() of a window's first open, inside
## the tap that asked for it: measured on PC (Godot 4.7.2, original 523 pack) an
## equipped item's detail spent 274 of 404 ms there, only to learn that the item
## book window exists, and the 상점 570 of 938 ms. The phone record 523.2278
## has 1.0-1.8 s taps in the character, skill, store and bag windows.
##
## Only the script resources are kept, as the first open would keep them. No
## window is built, configured or shown, and a tap that comes earlier loads its
## script itself (or joins the worker) as before. One script at a time.
##
## The worker is a thread of its own, not ResourceLoader.load_threaded_request:
## that one takes a low-priority WorkerThreadPool place, of which a 4-core
## device has one, and the save (world._start_background_save) needs the same
## place. Measured on 4 cores: a save task started 345 ms late, after the
## script, and 12 ms late with a thread.
const PATHS: Array[String]=[
	"res://scripts/ui/original_ui/source_main_item_tooltip.gd",
	"res://scripts/ui/original_ui/source_main_item_book_window.gd",
	"res://scripts/ui/original_ui/source_main_skill_window.gd",
	"res://scripts/ui/original_ui/source_main_store_window.gd",
	"res://scripts/ui/renewal_shop.gd",
	"res://scripts/ui/original_ui/source_main_shop_window.gd",
	"res://scripts/ui/original_ui/source_main_enchant_window.gd",
	# The other windows of the menu and the bag opened most (30-270 ms each on
	# a PC); about 10 MB of scripts, which a first open keeps as well.
	"res://scripts/ui/original_ui/source_main_quest_window.gd",
	"res://scripts/ui/original_ui/source_main_change_window.gd",
	"res://scripts/ui/original_ui/source_main_card_fusion_window.gd",
	"res://scripts/ui/original_ui/source_main_fusion_result_window.gd",
	"res://scripts/ui/original_ui/source_main_card_collection_window.gd",
	"res://scripts/ui/original_ui/source_main_card_awakening_window.gd",
	"res://scripts/dungeons/source_dungeon_view.gd",
	"res://scripts/ui/original_ui/source_main_schedule_window.gd",
	"res://scripts/ui/original_ui/source_main_attendance_window.gd",
	"res://scripts/ui/original_ui/source_main_gacha_craft_window.gd",
	"res://scripts/ui/original_ui/source_main_craft_result_window.gd",
	"res://scripts/ui/original_ui/source_main_refine_window.gd",
	"res://scripts/ui/original_ui/source_main_stat_window.gd",
	"res://scripts/ui/original_ui/source_main_season_shop_window.gd",
	"res://scripts/ui/original_ui/source_main_buff_info_window.gd",
	# The 수호성 windows (phone 523.2494: 48 and 17 opens in one record); 120,
	# 75 and 80 ms on a PC, 1.2 MB together.
	"res://scripts/ui/original_ui/source_main_guardian_window.gd",
	"res://scripts/ui/original_ui/source_main_guardian_find_window.gd",
	"res://scripts/ui/original_ui/source_main_guardian_enchant_window.gd",
	"res://scripts/ui/renewal_warehouse.gd",
	"res://scripts/ui/renewal_sell.gd",
]
## Seconds of play after the HUD is bound (startup keeps every window cold).
const START_SECONDS: float=5.0

## The one read in flight, of any HUD: a HUD freed during it never waits, the
## next one takes over when it is over, and a quit joins it (finish()).
static var _reader: Thread

var _wait: float=START_SECONDS
var _next: int=0
var _asked: bool=false
var _kept: Array[Script]=[]

func done() -> bool:
	return _next>=PATHS.size()

## The scripts kept so far (tests).
func kept() -> Array[Script]:
	return _kept

static func reading() -> bool:
	return _reader!=null and _reader.is_alive()

## Joins the read in flight; process teardown (exit_task_drain.gd) and tick().
static func finish() -> Script:
	if _reader==null:return null
	var read: Script=_reader.wait_to_finish() as Script
	_reader=null
	return read

static func _read(path: String) -> Script:
	# Only window scripts are read here, never a picture.
	return ResourceLoader.load(path) as Script if path.begins_with("res://scripts/") else null

## One frame of play. Never waits: a script still being read is asked again on
## the next frame.
func tick(delta: float) -> void:
	if done():return
	if _wait>0.0:
		_wait-=delta
		return
	if reading():return
	var read: Script=finish()
	if _asked:
		# A script that could not be read is loaded by its window as before.
		_asked=false
		_keep(read)
		return
	var path: String=PATHS[_next]
	# Already read by an opened window: next frame, next script.
	read=ResourceLoader.get_cached_ref(path) as Script
	if read!=null:
		_keep(read)
		return
	_reader=Thread.new()
	if _reader.start(_read.bind(path))==OK:
		_asked=true
		return
	_reader=null
	_keep(null)

func _keep(script: Script) -> void:
	if script!=null:_kept.append(script)
	_next+=1
