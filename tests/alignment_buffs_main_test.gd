extends SceneTree
## The original stage effects of the player's alignment (alignment_buff523) on
## actual Main with the 523 pack: the written-out rows against the original
## tables, AC proven by thousands of real monster hits, kills raising the value
## by the monster's level, one stat publish per stage change, death, an old
## save and two characters. Without the pack only the rules are checked.
const BUFF=preload("res://scripts/ai_users/alignment_buff523.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const ROWS=preload("res://scripts/resources/current523_definition_rows.gd")
const QA=preload("res://tests/qa_class_selection.gd")
const ACCOUNT=preload("res://scripts/characters/account_store.gd")
const PLAYER="player"
const HITS=3000
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var w: Node
var npc: Node
var ran: bool=false

class OpenField extends PlayableField:
	func _init() -> void:data={"map_id":"alignment_buffs","map_name":"검증 필드"}
	func is_safe(_at: Vector2) -> bool:return false

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("ALIGNMENT_BUFFS_FAIL ",label)
	return ok

func _initialize() -> void:run.call_deferred()

func frames(count: int) -> void:
	for i: int in range(count):await process_frame

func run() -> void:
	var expected: Dictionary={-32768:-5,-30000:-5,-29999:-3,-20000:-3,-19999:-1,-1:-1,0:0,499:0,500:1,19999:1,20000:2,29999:2,30000:3,32767:3}
	for value: int in expected:check(_def_at(value)==expected[value],"AC effect at %d is %+d" % [value,expected[value]])
	if PRESENCE.definitions():
		tables()
		await main()
	print("ALIGNMENT_BUFFS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},ran,"original rows and actual Main")))
	quit(0 if failures.is_empty() else 1)

static func _section(value: int) -> int:
	for row: Array in BUFF.SECTIONS:
		if value>=int(row[1]) and value<=int(row[2]):return int(row[0])
	return -1

static func _def_at(value: int) -> int:
	return int((BUFF.STAGES[_section(value)].get("ac",[0,0,0]) as Array)[2])

## AlignmentSection stays on the cut list, so its rows come from the archive.
func archive_rows(table: String) -> Array:
	var root_path: String=""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--source523-pack="):root_path=arg.trim_prefix("--source523-pack=")
	var zip:=ZIPReader.new()
	if zip.open(root_path.path_join("tables/source.zip"))!=OK:return []
	var rows: Array=[]
	for name: String in zip.get_files():
		if name.get_file()==table+".json":
			var value: Variant=JSON.parse_string(zip.read_file(name).get_string_from_utf8().trim_prefix(char(0xFEFF)))
			rows=value.get("rows",[]) if value is Dictionary else value
	zip.close()
	return rows

func tables() -> void:
	var rows: Array=archive_rows("AlignmentSection")
	check(rows.size()==BUFF.SECTIONS.size(),"AlignmentSection has the seven rows (%d)" % rows.size())
	var ac_type: int=0
	for index: int in range(ROWS.row_count("BonusType")):
		var row: Dictionary=ROWS.row_at("BonusType",index)
		if row.get("Name")=="ArmorClassBonus":ac_type=int(row.ID)
	for original: Dictionary in rows:
		var id: int=int(original.ID)
		var own: Array=BUFF.SECTIONS.filter(func(row: Array) -> bool:return int(row[0])==id)
		check(own.size()==1 and int(own[0][1])==int(original.AlignmentMin) and int(own[0][2])==int(original.AlignmentMax),"section %d range" % id)
		var held: Dictionary=BUFF.STAGES[id]
		check(int(held.buff)==int(original.BuffClassID) and int(ROWS.row("BuffClass",int(held.buff)).get("DescID",0))==int(held.name),"section %d BuffClass and its name" % id)
		var found: Array=[]
		for link: Dictionary in ROWS.related("BuffBonus","BuffClassID",int(held.buff)):
			var bonus: Dictionary=ROWS.row("Bonus",int(link.BonusID))
			if int(bonus.get("BonusTypeID",0))==ac_type:found=[int(link.ID),int(bonus.ID),int(bonus.Value)]
		check(found==held.get("ac",[]),"section %d ArmorClassBonus row: %s" % [id,str(found)])

func set_value(value: int) -> void:
	w.ai_users.state.set_alignment(PLAYER,value)

func monster(level: int, experience: int) -> Node:
	var made: Node=load("res://scenes/Monster.tscn").instantiate()
	w.monsters_root.add_child(made)
	made.setup({"name":"검증 대상","lv":level,"hp":1000,"atk":50,"ac":0,"mr":0,"sprite_id":"","exp":experience},w.player,w,null)
	made.set_process(false);made.set_physics_process(false)
	made.global_position=w.player.global_position+Vector2(-30,0)
	return made

func start_main() -> bool:
	w=load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene=w
	w.save_timer=-100000
	if not check(QA.enter_game(w,"기사"),"actual Main map entry"):return false
	await QA.wait_for_aden_source(self,w)
	w.field_population.set_process(false);w.player.set_physics_process(false)
	await frames(5)
	return true

func main() -> void:
	if not await start_main():return
	ran=true
	hits()
	await kills()
	await player_kill()
	await saves()
	w.queue_free()
	await frames(4)

## Real strikes through _on_player_hit, the same draws for every stage.
func hits() -> void:
	var field: Variant=w.field_map
	w.field_map=OpenField.new()
	npc=monster(50,0)
	set_value(0)
	var neutral_ac: int=w._effective_ac()
	# About 15 % before the monsters' x3, so no stage meets the 95 % cap.
	npc.melee_accuracy=int(round((15.0+w._effective_dg()-75.0)/0.7))-neutral_ac
	var seen: Dictionary={}
	for value: int in [30000,0,-30000]:
		set_value(value)
		var landed: int=0
		var lost: int=0
		for i: int in range(HITS):
			w.rng.seed=i*7919+13
			w.hp=1000000
			w._on_player_hit(npc,50,"melee")
			if w.hp<1000000:
				landed+=1
				lost+=1000000-int(w.hp)
		seen[value]={"ac":w._effective_ac(),"chance":snappedf(w._monster_hit_chance(npc,"melee"),0.0001),"rate":snappedf(float(landed)/HITS,0.0001),"damage_per_hit":snappedf(float(lost)/maxi(1,landed),0.01)}
	evidence["hits"]=seen
	w.hp=w._effective_max_hp()
	check(seen[30000].ac==neutral_ac-3 and seen[-30000].ac==neutral_ac+5,"shown AC: lawful 3 is 3 lower (better), chaotic 3 is 5 higher (worse): "+str(seen))
	check(seen[30000].rate<seen[0].rate and seen[0].rate<seen[-30000].rate,"monsters hit lawful 3 less and chaotic 3 more often")
	for value: int in seen:check(absf(seen[value].rate-seen[value].chance)<0.03,"%d: the counted rate is the formula's" % value)
	npc.queue_free()
	w.field_map=field

func kill(level: int, experience: int, summoned: bool=false) -> void:
	var target: Node=monster(level,experience)
	if summoned:target.set_meta("summoned",true)
	target.dead=true
	w._on_monster_died(target)
	w._on_monster_died(target)
	if is_instance_valid(target):target.queue_free()

func kills() -> void:
	w.level=95
	w.exp_need=1<<40
	set_value(100)
	w._update_hud()
	await frames(3)
	var full: int=w.hud_publish_counts.full
	kill(50,1000)
	check(w.ai_users.state.alignment(PLAYER)==150,"a level 50 kill gives 50, once: %d" % w.ai_users.state.alignment(PLAYER))
	await frames(3)
	check(w.hud_publish_counts.full==full,"no full stat publish inside a stage")
	check(controller_text()=="150","the HUD number follows: "+controller_text())
	kill(50,1000,true)
	check(w.ai_users.state.alignment(PLAYER)==150,"a summoned helper gives none")
	set_value(480)
	w._update_hud()
	await frames(3)
	full=w.hud_publish_counts.full
	var ac: int=w._effective_ac()
	kill(50,1000)
	check(w.ai_users.state.alignment(PLAYER)==530 and w._effective_ac()==ac-1,"crossing 500 makes AC one better at once")
	check(w.hud_publish_counts.full==full+1,"and publishes the stats once (%d)" % (w.hud_publish_counts.full-full))
	check(int(w.hud.character_state.get("ac",999))==w._effective_ac(),"the character sheet shows it")
	set_value(-20)
	kill(50,1000)
	check(w.ai_users.state.alignment(PLAYER)==30 and w.alignment_buff.stage()==1,"from chaotic to neutral")
	set_value(32760)
	kill(50,1000)
	check(w.ai_users.state.alignment(PLAYER)==32767,"the original upper end holds")
	set_value(100)
	var ai: Node=ai_user()
	var claimed: Node=monster(50,1000)
	claimed.set_meta("ai_user_killing_blow",ai.user_id)
	claimed.dead=true
	w._on_monster_died(claimed)
	check(w.ai_users.state.alignment(PLAYER)==100,"an AI user's kill gives the player nothing")
	await frames(2)

func controller_text() -> String:
	var shown: RefCounted=w.hud.original_main_ui_controller._alignment
	return str(shown.shown_value) if shown!=null else ""

func ai_user() -> Node:
	var state: RefCounted=w.ai_users.state
	state.ensure_roster(24,w.level,w.rng)
	var id: String=str(state.state.roster.keys()[0])
	var actor: Node=preload("res://scenes/AiUser.tscn").instantiate()
	w.monsters_root.add_child(actor)
	actor.configure(w.ai_users,w,state.member(id),w.ai_users.stats_for(state.member(id)))
	w.ai_users.actors[id]=actor
	return actor

func player_kill() -> void:
	set_value(600)
	w._update_hud()
	var ac: int=w._effective_ac()
	var rows: Dictionary=w.hud.passive_buff_rows()
	check(str(rows.get("alignment",{}).get("display_name","")).contains("로우풀 1단계"),"the effect row names the held stage")
	var actor: Node=ai_user()
	w.ai_users.state.set_alignment(actor.user_id,0)
	w.ai_users.state.purple.clear();w.ai_users.state.state.grudges.clear()
	var full: int=w.hud_publish_counts.full
	actor.receive_damage(100000000,PLAYER)
	check(w.ai_users.state.alignment(PLAYER)==-(1000+50*int(actor.monster_level)),"the loss for a PK is as before")
	check(w._effective_ac()==ac+2 and w.hud_publish_counts.full>full,"the PK stage applies at once (AC %d -> %d)" % [ac,w._effective_ac()])
	check(str(w.hud.passive_buff_rows().get("alignment",{}).get("display_name","")).contains("카오틱 1단계"),"and the effect row follows")
	var info: Script=preload("res://scripts/ui/original_ui/source_main_buff_info_window.gd")
	evidence["effect_text"]=[info._effect_description(rows.alignment),info._effect_description(w.hud.passive_buff_rows().alignment)]
	check(str(evidence.effect_text[0]).begins_with("AC -1") and str(evidence.effect_text[1]).begins_with("AC +1"),"버프 정보 states the applied AC: "+str(evidence.effect_text))
	set_value(0)
	check(not w.hud.passive_buff_rows().has("alignment"),"neutral shows no effect row")
	# Death and respawn: IsImmuneToDead, so the stage stays.
	set_value(-25000)
	var worse: int=w._effective_ac()
	w.hp=0
	w._respawn_player("검증")
	await frames(5)
	check(w.ai_users.state.alignment(PLAYER)==-25000 and w.alignment_buff.buff_value("def")==-3 and w._effective_ac()==worse,"a death keeps the stage")
	if w.death_recovery.blocked():
		w.death_recovery.state=w.death_recovery.fresh()
		w.hp=w._effective_max_hp()

func saves() -> void:
	# An older save that already holds a negative value.
	set_value(-31000)
	if not check(w._save_game(true)==OK,"save"):return
	set_value(0)
	w._load_game(true)
	await frames(5)
	check(w.ai_users.state.alignment(PLAYER)==-31000 and w.alignment_buff.buff_value("def")==-5,"a loaded negative value works at once")
	# A save from before AI users has no value at all.
	w.ai_users.import_state({})
	check(w.alignment_buff.stage()==1 and w.alignment_buff.buff_value("def")==0,"a save without the value is neutral")
	# The value belongs to the character, not to the account.
	check("ai_users" not in ACCOUNT.SHARED,"each character keeps its own value")
