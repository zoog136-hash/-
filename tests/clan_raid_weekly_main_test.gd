extends SceneTree
## 혈맹 레이드 once a week per account (user decision 2026-12-25 "추천대로 해",
## clan523_raid_account.gd), with two characters of one account on actual Main
## and the original pack: a failed raid can be started again, a cleared one is
## refused without a key spent until Monday 05:10 Korea time, for the other
## character and after a reload too, and nobody starts while the other
## character's raid runs. A save from before has no clear of the week.
const ACCOUNT=preload("res://scripts/characters/account_store.gd")
const CATALOG=preload("res://scripts/characters/class_catalog.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const CLAN=preload("res://scripts/clan523/clan523.gd")
const RAID=preload("res://scripts/clan523/clan523_raid.gd")
const SHARED=preload("res://scripts/clan523/clan523_raid_account.gd")
const LEFT=preload("res://scripts/maps/left_land_release.gd")
const KEY: int=8102
const JAILER: int=1
const AKMO: int=32
## Friday 2026-12-25 12:00 and Monday 2026-12-28 05:10, Korea time.
const FRIDAY: int=1798167600
const MONDAY: int=1798402200
var world: Node
var store: RefCounted
var checks: int=0
var failures: Array[String]=[]

class OpenField extends PlayableField:
	func _init() -> void:
		bounds=Rect2(0,0,4000,4000)
		data={"map_id":"clan_raid_weekly_test","map_name":"혈맹 레이드 시험 필드","monster_spawn":[]}
	func walkable(p: Vector2) -> bool:return bounds.has_point(p)
	func point_clear(_p: Vector2,_padding: float=24.0) -> bool:return true
	func is_safe(_p: Vector2) -> bool:return false
	func line_clear(_from: Vector2,_to: Vector2) -> bool:return true
	func path(_from: Vector2,to: Vector2) -> PackedVector2Array:return PackedVector2Array([to])
	func region_at(_p: Vector2) -> Dictionary:return {"id":"field","type":"combat"}

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("CLAN_RAID_WEEKLY_FAIL: ",label)
	return ok

func _initialize() -> void:run.call_deferred()

func run() -> void:
	var installed: bool=PROFILE.pack_configured()
	if installed:
		if OS.get_environment("TWILIGHT_CHARACTER_REGRESSION_ISOLATED")!="1" or FileAccess.file_exists(ACCOUNT.DEFAULT_PATH):check(false,"a fresh isolated profile is required; the player's save is untouched")
		else:await play()
	else:check(not "--clan-raid-weekly" in OS.get_cmdline_user_args(),"the original pack is required")
	ACCOUNT.session.clear()
	print("CLAN_RAID_WEEKLY_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures},installed,"the weekly clan raid of two characters on actual Main")))
	quit(0 if failures.is_empty() else 1)

func raid() -> Object:return world.ai_users.raid
func keys() -> int:return RAID.key_count(world,KEY)
func at(unix: int) -> void:world.ai_users.state.now_override=unix

func enter(id: String,label: String) -> bool:
	if not check(store.open().get("ok",false) and store.select_character(id).get("ok",false),label+" is selected"):return false
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer=-1000000.0
	await QA.wait_for_aden_source(self,world)
	if world.current523_aden_play_active:world.close_current523_aden_play(false)
	world.player.set_physics_process(false)
	world.field_map=OpenField.new()
	world.player.global_position=Vector2(1600,1600)
	world.hp=world._effective_max_hp()
	world.ai_users.on_map_changed()
	return true

func leave() -> void:
	world.ai_users.clear_actors()
	world.queue_free()
	await process_frame
	await process_frame

## A clan high enough for both raids and real 차원의 열쇠.
func found(clan_name: String,count: int) -> void:
	world.clan523.import_state({"schema":1,"name":clan_name,"created_at":1,"experience":int(CLAN.definition().levels[12].cumulative),"day":1,"week":1,"donations":{},"day_points":{},"week_points":0,"weekly_claimed":[]})
	add_keys(count)
	check(keys()==count and world.clan523.level()>=12,"%s holds %d keys"%[clan_name,count])

func add_keys(count: int) -> void:
	var staged: Dictionary=CLAN._stage_item(world,{"gold":int(world.gold),"inventory":world.inventory.duplicate(true),"item_instances":world.item_instances.duplicate(true)},KEY,count,1,{"kind":"clan_raid_weekly_test"})
	if check(staged.get("ok",false) and world._save_game(true,staged.overrides)==OK,"%d keys are saved"%count):
		world.inventory=staged.overrides.inventory
		world.item_instances=staged.overrides.item_instances

func refused(id: int,words: String,label: String) -> void:
	var held: int=keys()
	var boss: Node=raid().target()
	var before: String=JSON.stringify(world.clan523.export_state())
	var answer: Dictionary=raid().start(id)
	check(not answer.ok and str(answer.reason).contains(words) and keys()==held and JSON.stringify(world.clan523.export_state())==before and raid().target()==boss,"%s: %s"%[label,answer.reason])

func kill() -> void:
	var boss: Node=raid().target()
	if not check(boss!=null,"the boss is there"):return
	boss.take_damage(boss.hp+10,false,"")
	for _i: int in 5:await process_frame

func play() -> void:
	root.size=Vector2i(1280,720)
	check(RAID.week_key(MONDAY-1)==RAID.week_key(FRIDAY) and RAID.week_key(MONDAY)==RAID.week_key(FRIDAY)+7 and RAID.next_week_at(FRIDAY)==MONDAY and RAID.next_week_at(MONDAY)==MONDAY+604800,"the raid week starts on Monday 05:10 Korea time")
	var catalog=CATALOG.new()
	store=ACCOUNT.new()
	if not check(catalog.configure() and store.open().get("ok",false),"a new account"):return
	var first: String=str(store.create_character("첫째시험",8,1,catalog).get("id",""))
	if not await enter(first,"the first character"):return
	check(not world.clan_raid_account.cleared(JAILER,0) and world.clan_raid_account.run.is_empty(),"no clear at the start")
	found("첫째혈맹",12)
	at(FRIDAY)
	# A failed raid may be tried again, for its key.
	check(raid().start(JAILER).ok and keys()==11,"the first try costs a key")
	refused(AKMO,"이미 혈맹 레이드가 진행 중","one raid at a time")
	check(raid().abandon().ok and raid().quote(JAILER).ok,"given up: it can be started again")
	check(raid().start(JAILER).ok and keys()==10,"the second try costs another")
	at(FRIDAY+3601)
	raid()._clock=0.0
	raid().tick(0.1)
	check(raid().active().is_empty() and raid().quote(JAILER).ok,"out of time: it can be started again")
	check(raid().start(JAILER).ok and keys()==9,"the third try")
	# A travel leaves the boss behind (left_land_release.gd): neither a kill nor
	# a reason to wait for its memory.
	var left: Node=raid().target()
	var release: Node=LEFT.new()
	world.add_child(release)
	release.take_actor(left)
	release.set_process(false)
	raid()._clock=0.0
	raid().tick(0.1)
	check(is_instance_valid(left) and raid().target()!=null and raid().target()!=left and not raid().active().is_empty() and not raid().record().get("clears",{}).has(str(JAILER)),"a travel: the boss returns at full HP and the raid goes on")
	release.free()
	await kill()
	var clears: Dictionary=raid().record().get("clears",{})
	check(int(clears.get(str(JAILER),0))==1 and raid().active().is_empty() and world.clan_raid_account.run.is_empty(),"cleared once")
	check(int(raid().record().get("box_weeks",{}).get(str(JAILER),-1))==int(world.clan_raid_account.weeks.get(str(JAILER),-2)),"the weekly box and the clear name the same week")
	refused(JAILER,"이미 클리어한 레이드입니다","cleared: no second time this week")
	refused(JAILER,"12월 28일(월) 05:10","and the refusal says when it opens")
	var row: Dictionary=raid().snapshot().raids.filter(func(each: Dictionary) -> bool:return each.id==JAILER)[0]
	check(row.cleared and not row.ready and row.reason.contains("05:10") and row.box_notice.is_empty(),"혈맹 관리 says it too")
	check(raid().quote(AKMO).ok,"the other raids stay open")
	await leave()
	if not await enter(first,"the first character again"):return
	at(FRIDAY+7200)
	refused(JAILER,"이미 클리어한 레이드입니다","after a reload")
	check(raid().start(AKMO).ok and keys()==5,"아크모 for four keys")
	await leave()
	# The other character of the account.
	if not check(store.open().get("ok",false),"the lobby reads the account"):return
	var second: String=str(store.create_character("둘째시험",8,2,catalog).get("id",""))
	if not await enter(second,"the second character"):return
	check(raid().record().is_empty(),"its own clan has no raid record")
	found("둘째혈맹",9)
	at(FRIDAY+7300)
	refused(JAILER,"이미 클리어한 레이드입니다","the second character: the account has cleared it")
	refused(AKMO,"도전중인 캐릭터가 있어서","the first one's raid still runs")
	at(FRIDAY+7200+3601)
	check(raid().start(AKMO).ok and keys()==5,"its time is over: the second character starts it")
	await kill()
	refused(AKMO,"이미 클리어한 레이드입니다","cleared by the second character")
	await leave()
	if not await enter(first,"back to the first character"):return
	at(FRIDAY+7200+3700)
	raid()._clock=0.0
	raid().tick(0.1)
	check(raid().active().is_empty() and not raid().record().get("clears",{}).has(str(AKMO)),"its own 아크모 ran out")
	refused(AKMO,"이미 클리어한 레이드입니다","and is cleared for the account")
	at(MONDAY-1)
	refused(JAILER,"05:10","Monday 05:09:59")
	at(MONDAY)
	check(raid().quote(JAILER).ok and raid().quote(AKMO).ok,"Monday 05:10:00 opens both")
	check(raid().start(JAILER).ok and keys()==4,"and the new week's raid starts")
	await kill()
	check(int(raid().record().clears[str(JAILER)])==2,"cleared again in the new week")
	refused(JAILER,"1월 4일(월) 05:10","until the next Monday")
	at(FRIDAY)
	refused(JAILER,"1월 4일(월) 05:10","a clock set back names the week of the clear")
	at(MONDAY)
	check(raid().start(AKMO).ok and keys()==0,"아크모 runs when the older save is written")
	await leave()
	await old_save(first)

## A save written before the shared record existed.
func old_save(id: String) -> void:
	var payload: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ACCOUNT.DEFAULT_PATH))
	check(payload.has(SHARED.SAVE_KEY) and payload[ACCOUNT.KEY].shared.has(SHARED.SAVE_KEY),"the record is a shared part of the account")
	for each: Dictionary in payload[ACCOUNT.KEY].characters:check(not each.state.has(SHARED.SAVE_KEY),"and of no single character")
	payload.erase(SHARED.SAVE_KEY)
	payload[ACCOUNT.KEY].shared.erase(SHARED.SAVE_KEY)
	var file:=FileAccess.open(ACCOUNT.DEFAULT_PATH,FileAccess.WRITE)
	file.store_string(JSON.stringify(payload))
	file.close()
	ACCOUNT.session.clear()
	if not check(store.open().get("ok",false),"the older account opens"):return
	var other: String=str(payload[ACCOUNT.KEY].characters.filter(func(each: Dictionary) -> bool:return each.id!=id)[0].id)
	if not await enter(other,"the other character of the older save"):return
	at(MONDAY+30)
	refused(JAILER,"도전중인 캐릭터가 있어서","a raid from before the update holds the account too")
	await leave()
	if not await enter(id,"the older save"):return
	at(MONDAY+60)
	check(raid().abandon().ok and world.clan_raid_account.run.is_empty(),"its own raid ends")
	add_keys(4)
	check(keys()==4 and int(raid().record().clears[str(JAILER)])==2 and raid().quote(JAILER).ok,"an older save keeps its record and has no clear of this week")
	check(raid().start(JAILER).ok,"so the raid starts")
	await kill()
	check(str(raid().service.events[-1].text).contains("이번 주 S등급 보상은 이미") or raid().service.events.any(func(event: Dictionary) -> bool:return str(event.text).contains("이번 주 S등급 보상은")),"the box of the week is not given twice")
	refused(JAILER,"이미 클리어한 레이드입니다","and is counted from here on")
	await leave()
