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
	for row: Array in [[32767,0],[6000,0],[0,0],[-5999,0],[-6000,1],[-11999,1],[-12000,2],[-18000,3],[-24000,4],[-29999,4],[-30000,5],[-32768,5]]:
		check(BUFF.chaotic_steps(row[0])==row[1],"chaotic weapon steps at %d are %d" % row)
	if PRESENCE.definitions():
		tables()
		weapon_rows()
		potion_unit()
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
	var potion_type: int=0
	for index: int in range(ROWS.row_count("BonusType")):
		var row: Dictionary=ROWS.row_at("BonusType",index)
		if row.get("Name")=="ArmorClassBonus":ac_type=int(row.ID)
		elif row.get("Name")=="HPPotionDecreasePercent":potion_type=int(row.ID)
	for original: Dictionary in rows:
		var id: int=int(original.ID)
		var own: Array=BUFF.SECTIONS.filter(func(row: Array) -> bool:return int(row[0])==id)
		check(own.size()==1 and int(own[0][1])==int(original.AlignmentMin) and int(own[0][2])==int(original.AlignmentMax),"section %d range" % id)
		var held: Dictionary=BUFF.STAGES[id]
		check(int(held.buff)==int(original.BuffClassID) and int(ROWS.row("BuffClass",int(held.buff)).get("DescID",0))==int(held.name),"section %d BuffClass and its name" % id)
		var found: Array=[]
		var potion: Array=[]
		for link: Dictionary in ROWS.related("BuffBonus","BuffClassID",int(held.buff)):
			var bonus: Dictionary=ROWS.row("Bonus",int(link.BonusID))
			if int(bonus.get("BonusTypeID",0))==ac_type:found=[int(link.ID),int(bonus.ID),int(bonus.Value)]
			elif int(bonus.get("BonusTypeID",0))==potion_type:potion=[int(link.ID),int(bonus.ID),int(bonus.Value)]
		check(potion==held.get("potion",[]),"section %d HPPotionDecreasePercent row: %s" % [id,str(potion)])
		check(found==held.get("ac",[]),"section %d ArmorClassBonus row: %s" % [id,str(found)])

## The ten written-out weapons against ItemBonus -> Bonus and their WeaponType.
func weapon_rows() -> void:
	for id: int in BUFF.WEAPONS:
		var found: Array=[]
		var weapon_type: int=0
		for link: Dictionary in ROWS.related("ItemBonus","ItemClassID",id):
			var bonus: Dictionary=ROWS.row("Bonus",int(link.BonusID))
			var type_name: String=str(ROWS.row("BonusType",int(bonus.BonusTypeID)).get("Name",""))
			if type_name=="AlignmentWeaponDamageBonus":found.append([int(bonus.Value),int(bonus.BonusApplicationTargetID)])
			elif type_name=="WeaponType":weapon_type=int(bonus.Value)
		check(found==[[1,BUFF.WEAPON_POINTS_PER_STEP]],"weapon %d row: %s" % [id,str(found)])
		var ranged: bool=int(ROWS.row("WeaponType",weapon_type).get("AmmoItemCategoryID",0))>0
		check(weapon_type>0 and BUFF.WEAPONS[id]==("ranged_damage" if ranged else "melee_damage"),"weapon %d attack kind (WeaponType %d)" % [id,weapon_type])

## The unit: rows of the same type whose own text states the percentage.
func potion_unit() -> void:
	for row: Array in [[58614,100000,"-10%"],[64682,200000,"20%"],[100,500000,"반감"],[94108,1000000,"회복 불가"]]:
		var values: Array=ROWS.related("BuffBonus","BuffClassID",row[0]).map(func(link: Dictionary) -> Dictionary:return ROWS.row("Bonus",int(link.BonusID))).filter(func(bonus: Dictionary) -> bool:return int(bonus.get("BonusTypeID",0))==128).map(func(bonus: Dictionary) -> int:return int(bonus.Value))
		var buff: Dictionary=ROWS.row("BuffClass",row[0])
		var text: String=str(ROWS.row("DescData_Korean",int(buff.get("SubDescID",0))).get("Description",""))
		check(values==[row[1]] and text.contains(row[2]),"BuffClass %d: %s is \"%s\"" % [row[0],str(values),text.replace("\n"," ")])

## Every HP potion path ends in extensions.healing(amount, true).
func potions() -> void:
	var healing: Object=w.patch523_npc_spells.extensions
	for row: Array in [[0,1000],[600,1000],[-1,980],[-20000,950],[-30000,920]]:
		set_value(row[0])
		check(healing.healing(1000,true)==row[1],"a 1000 HP potion heals %d at %d" % [row[1],row[0]])
		check(healing.healing(1000,false)==1000,"healing magic stays 1000 at %d" % row[0])
	# A real potion (#233 체력 회복제) through the quick slot, same draw.
	var supply: Script=preload("res://scripts/loot/patch523_item_inventory.gd")
	check(supply.commit(w,[{"item_class_id":233,"amount":10,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"issue HP potions")
	var name: String=""
	for key: String in w.inventory:
		if int(w._find_catalog_item_record(key).get("source_item_class_id",0))==233:name=key
	var drunk: Dictionary={}
	for value: int in [0,600,-1,-20000,-30000]:
		set_value(value)
		w.item_use_cooldowns.clear()
		w.rng.seed=523
		w.hp=1
		w._use_quick_item(name)
		drunk[value]=int(w.hp)-1
	evidence["potion_233"]=drunk
	check(drunk[0]>0 and drunk[-30000]==int(drunk[0]*0.92),"a drunk potion heals 8 %% less at chaotic 3: %s" % str(drunk))
	# AUTO drinks the same potion from the HUD slot (no quick slot needed).
	var auto: Dictionary={}
	for value: int in [0,-1,-20000,-30000]:
		set_value(value)
		w.item_use_cooldowns.clear()
		w.rng.seed=523
		w.hp=1
		w.auto_item_clock=0.0
		w._run_auto_item_quickslots(1.0)
		auto[value]=int(w.hp)-1
	evidence["auto_potion"]=auto
	var full: int=auto[0]
	check(full>0 and auto[-1]==int(full*98/100) and auto[-20000]==int(full*95/100) and auto[-30000]==int(full*92/100),"AUTO potions follow the stages: "+str(auto))
	set_value(-30000)
	w.hp=1
	w.apply_patch523_healing(100,false)
	var magic: int=int(w.hp)
	set_value(0)
	w.hp=1
	w.apply_patch523_healing(100,false)
	check(magic==int(w.hp),"a heal spell gives the same at chaotic 3 and neutral")
	w.hp=w._effective_max_hp()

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
	potions()
	await kills()
	await chaotic_weapon()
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
	await frames(1) # Shown at the start of the next frame.
	check(w.hud_publish_counts.full==full+1,"and publishes the stats once (%d)" % (w.hud_publish_counts.full-full))
	check(int(w.hud.character_state.get("ac",999))==w._effective_ac(),"the character sheet shows it")
	set_value(-20)
	kill(50,1000)
	check(w.ai_users.state.alignment(PLAYER)==30 and w.alignment_buff.stage()==1,"from chaotic to neutral")
	set_value(32760)
	kill(50,1000)
	check(w.ai_users.state.alignment(PLAYER)==32767,"the original upper end holds")
	# What one kill inside a stage adds (value, stage check, HUD number).
	set_value(1000)
	var controller: Node=w.hud.original_main_ui_controller
	var started: int=Time.get_ticks_usec()
	for i: int in range(500):
		w.alignment_buff.on_player_kill(5)
		controller.refresh_alignment()
	evidence["per_kill_us"]=(Time.get_ticks_usec()-started)/500.0
	started=Time.get_ticks_usec()
	for i: int in range(500):w.alignment_buff.on_player_kill(5)
	evidence["per_kill_without_text_us"]=(Time.get_ticks_usec()-started)/500.0
	# AI users copy the player's gear, never the player's stage.
	var member: Dictionary=w.ai_users.state.state.roster.values()[0] if not w.ai_users.state.state.roster.is_empty() else {"class_id":"knight","gear":1.0,"level":95}
	var strength: Array=[]
	for value: int in [0,30000,-30000]:
		set_value(value)
		strength.append(w.ai_users.stats_for(member))
	check(strength[0]==strength[1] and strength[0]==strength[2],"AI users' strength does not follow the player's stage: "+str(strength[0].armor_class))
	set_value(100)
	var ai: Node=ai_user()
	var claimed: Node=monster(50,1000)
	claimed.set_meta("ai_user_killing_blow",ai.user_id)
	claimed.dead=true
	w._on_monster_died(claimed)
	check(w.ai_users.state.alignment(PLAYER)==100,"an AI user's kill gives the player nothing")
	await frames(2)

## 붉은 기사의 대검 (446) worn by the knight.
func chaotic_weapon() -> void:
	set_value(0)
	var supply: Script=preload("res://scripts/loot/patch523_item_inventory.gd")
	check(supply.commit(w,[{"item_class_id":446,"amount":1,"bless_raw":1,"enchant":0}],{"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"}),"issue 446")
	var uid: String=""
	for key: String in w.item_instances:
		if int(w.item_instances[key].get("record",{}).get("source_item_class_id",0))==446:uid=key
	if not check(not uid.is_empty(),"a physical 446"):return
	w._equip_reference_in_slot("%s@@@%s" % [w.item_instances[uid].name,uid],"weapon")
	if not check(int(w.equipped_items.get("weapon",{}).get("source_item_class_id",0))==446,"446 is worn"):return
	var melee: int=w._melee_damage_stat()
	var ranged: int=w._ranged_damage_stat()
	for row: Array in [[32767,0],[-5999,0],[-6000,1],[-29999,4],[-30000,5],[-32768,5]]:
		set_value(row[0])
		check(w._melee_damage_stat()==melee+row[1] and w._ranged_damage_stat()==ranged,"446 at %d gives melee +%d only" % row)
	# One kill across -6000 and one across -12000, both inside chaotic 1.
	for row: Array in [[-6010,1,0],[-12010,2,1]]:
		set_value(row[0])
		w._update_hud()
		await frames(3)
		var full: int=w.hud_publish_counts.full
		var held: int=w.alignment_buff.stage()
		check(int(w.hud.character_state.melee_damage)==melee+row[1],"the sheet shows +%d at %d" % [row[1],row[0]])
		kill(50,1000)
		check(w.alignment_buff.stage()==held and int(w.hud.character_state.melee_damage)==melee+row[2],"a step inside the stage reaches the sheet: +%d" % row[2])
		check(w.hud_publish_counts.full==full,"without a full publish")
	# Every weapon: only the worn entry's ID is read.
	set_value(-30000)
	var worn: Dictionary=w.equipped_items.weapon
	for id: int in BUFF.WEAPONS.keys()+[303278,5881,248]:
		w.equipped_items.weapon={"source_item_class_id":id}
		var stat: String=BUFF.WEAPONS.get(id,"")
		check(w.alignment_buff.buff_value("melee_damage")==(5 if stat=="melee_damage" else 0) and w.alignment_buff.buff_value("ranged_damage")==(5 if stat=="ranged_damage" else 0),"weapon %d" % id)
	w.equipped_items.weapon={}
	check(w.alignment_buff.weapon_damage()==0,"bare hands give nothing")
	w.equipped_items.weapon=worn
	set_value(0)
	w._update_hud()
	await frames(3)

## --abuff-shots=<absolute dir>: pictures with a display (never committed).
func picture(name: String) -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--abuff-shots=") and DisplayServer.get_name()!="headless":
			await frames(10)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(arg.trim_prefix("--abuff-shots=").path_join(name+".png"))

func window_texts(window: RefCounted) -> Array:
	var result: Array=[]
	for node: Node in window._scene.find_children("*","",true,false):
		if node.has_meta("source_text") and node.is_visible_in_tree():result.append(str(node.get_meta("source_text").original_options.text))
	return result

func detail_label(window: RefCounted) -> Node2D:
	var body: Dictionary=window._locate(window._scene,window._out,window._tooltip_path()+"/"+window.DETAIL_LIST+"/Panel_set/Text_Desc")
	return body.player.source_nodes[body.offset].get_meta("source_text")

func drawn_lines(window: RefCounted) -> Array:
	return detail_label(window).line_placements().map(func(line: Dictionary) -> String:return line.text)

## The real 버프 정보 window: the list row and 상세보기 both state every value.
func buff_window() -> void:
	set_value(-3000)
	w._update_hud()
	var controller: Object=w.hud.original_main_ui_controller
	w.hud.open_buff_info("alignment_%d" % w.alignment_buff.stage())
	await frames(5)
	var window: RefCounted=controller.feature_window("buff_info")
	if not check(window!=null and window.is_open(),"버프 정보 opens"):return
	var texts: Array=window_texts(window)
	evidence["window_row"]=texts
	check(texts.has("AC +1, 물약 회복량 -2%"),"the list row shows AC and the potion penalty: "+str(texts))
	await picture("chaotic_row")
	check(window._show_details().get("opened",false),"상세보기 opens")
	await frames(2)
	var details: Array=window_texts(window).filter(func(text: String) -> bool:return text.contains("패널티"))
	evidence["window_details"]=details
	check(details.size()==1 and details[0].contains("AC +1") and details[0].contains("물약 회복량 -2%"),"상세보기 states both values and the original text: "+str(details))
	var drawn: Array=drawn_lines(window)
	check(drawn==["AC +1","물약 회복량 -2%","카오틱 캐릭터 패널티 적용"],"상세보기 draws all three lines: "+str(drawn))
	await picture("chaotic_details")
	var top: float=detail_label(window).line_placements()[0].y+detail_label(window).position.y
	window._show_details()
	check(is_equal_approx(top,detail_label(window).line_placements()[0].y+detail_label(window).position.y),"showing it again does not move the text")
	window._hide_details()
	set_value(-20000)
	window._tick()
	await frames(5)
	check(window_texts(window).has("AC +3, 물약 회복량 -5%"),"an open window follows a stage change: "+str(window_texts(window)))
	set_value(25000)
	window._tick()
	await frames(5)
	check(window_texts(window).has("AC -2"),"a lawful row shows its only value: "+str(window_texts(window)))
	window._close_requested()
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
	check(str(rows.get("alignment_2",{}).get("display_name","")).contains("로우풀 1단계"),"the effect row names the held stage")
	var actor: Node=ai_user()
	w.ai_users.state.set_alignment(actor.user_id,0)
	w.ai_users.state.purple.clear();w.ai_users.state.state.grudges.clear()
	# The roster is random: a member of the clan hostile to the player costs nothing.
	w.ai_users.state.member(actor.user_id).clan="crimson"
	check(not w.ai_users.state.innocent(PLAYER,actor.user_id),"a member of the hostile clan is no innocent victim")
	w.ai_users.state.member(actor.user_id).clan=""
	check(w.ai_users.state.innocent(PLAYER,actor.user_id),"the victim without a clan is innocent")
	var full: int=w.hud_publish_counts.full
	actor.receive_damage(100000000,PLAYER)
	check(w.ai_users.state.alignment(PLAYER)==-(1000+50*int(actor.monster_level)),"the loss for a PK is as before")
	check(w._effective_ac()==ac+2 and w.hud_publish_counts.full>full,"the PK stage applies at once (AC %d -> %d)" % [ac,w._effective_ac()])
	check(str(w.hud.passive_buff_rows().get("alignment_%d" % w.alignment_buff.stage(),{}).get("display_name","")).contains("카오틱 1단계"),"and the effect row follows")
	var info: Script=preload("res://scripts/ui/original_ui/source_main_buff_info_window.gd")
	evidence["effect_text"]=[info._effect_description(rows.alignment_2),info._effect_description(w.hud.passive_buff_rows().values()[0])]
	check(str(evidence.effect_text[0]).begins_with("AC -1") and str(evidence.effect_text[1]).begins_with("AC +1") and str(evidence.effect_text[1]).contains("물약 회복량 -2%"),"버프 정보 states the applied values: "+str(evidence.effect_text))
	# A second PK inside chaotic 1: 446's new step is on the sheet at once.
	set_value(0)
	var plain: int=w._melee_damage_stat()
	set_value(-11000)
	w._update_hud()
	await frames(3)
	var again: Node=ai_user()
	w.ai_users.state.set_alignment(again.user_id,0)
	w.ai_users.state.purple.clear();w.ai_users.state.state.grudges.clear()
	w.ai_users.state.member(again.user_id).clan=""
	again.receive_damage(100000000,PLAYER)
	var after: int=w.ai_users.state.alignment(PLAYER)
	check(after==-11000-(1000+50*int(again.monster_level)) and w.alignment_buff.stage()==9,"a second PK stays in chaotic 1: %d" % after)
	check(BUFF.chaotic_steps(after)>=2 and int(w.hud.character_state.melee_damage)==plain+BUFF.chaotic_steps(after),"and the weapon's new step shows at once")
	await buff_window()
	set_value(0)
	check(not w.hud.passive_buff_rows().keys().any(func(key: Variant) -> bool:return str(key).begins_with("alignment")),"neutral shows no effect row")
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
	# A new start with that save: the sheet counts the stage and the chaotic
	# weapon from the first frame (they were missing until the next full publish).
	for value: int in [-31000,31000]:
		set_value(value)
		if not check(w._save_game(true)==OK,"save at %d" % value):return
		var path: String=w.save_path()
		w.queue_free()
		await frames(4)
		if not await start_main():return
		check(w.save_path()==path and w.ai_users.state.alignment(PLAYER)==value,"the new start reads %d" % value)
		check(int(w.hud.character_state.ac)==w._effective_ac(),"the sheet's AC right after the login at %d: %d, live %d" % [value,w.hud.character_state.ac,w._effective_ac()])
		check(int(w.hud.character_state.melee_damage)==w._melee_damage_stat(),"its damage too at %d: %d, live %d" % [value,w.hud.character_state.melee_damage,w._melee_damage_stat()])
