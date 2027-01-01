extends "res://tests/quest_item_everywhere_main_test.gd"
## Quest rewards the player could hold but never use. Actual Main, original pack:
## - the four unlimited items (만능 요리, 전투 강화의 주문서, 블레스드 아머) are
##   ordinary items: used from the bag they start their original buff and stay,
##   also when an older save holds them as "[원본 보상] …";
## - the twelve 영웅 변신 주문서 of quests 262~50021 give their own row's form;
## - 시련의 보상상자(상) gives one of its six original rewards;
## - a material or an item whose original period is over says so.
## Each paid item is used once, and a save and load keeps the result.
const USES=preload("res://scripts/loot/original_item_uses523.gd")
## item -> [BuffClassID, typed effects of its original BuffBonus rows]
const UNLIMITED: Dictionary={
	282793:[78583,{"melee_damage":2,"melee_accuracy":1,"mr":10,"damage_reduction":2,"ranged_damage":2,"ranged_accuracy":1,"sp":2,"regen_hp":2,"regen_mp":3}],
	295524:[80852,{"melee_damage":2,"melee_accuracy":1,"mr":10,"damage_reduction":2,"ranged_damage":2,"ranged_accuracy":1,"sp":2,"regen_hp":2,"regen_mp":3}],
	295544:[223,{"melee_damage":3,"melee_accuracy":3,"ranged_damage":3,"ranged_accuracy":3,"sp":3,"magic_accuracy":3}],
	302461:[5,{"def":3}]}
## scroll -> [BuffClassID, typed effects, MaxAttackRange, {SpellClassID: hit %}]
const FORMS: Dictionary={
	398:[46,{"def":1,"attack_speed":4},3,{}],789:[162,{"melee_accuracy":3,"attack_speed":9},1,{}],797:[52651,{"cast_speed":15,"move_speed":2,"attack_speed":98},0,{}],
	809:[182,{"attack_speed":9,"sp":1,"cast_speed":5},1,{}],811:[184,{"ranged_accuracy":3,"attack_speed":9},0,{}],822:[193,{"attack_speed":2},1,{}],
	890:[225,{"melee_damage":2,"attack_speed":9},1,{}],96294:[52334,{"attack_speed":109,"cast_speed":15,"mr":2,"move_speed":2,"ranged_accuracy":4,"pvp_ranged_damage":2},0,{17564:2.0}],
	116372:[53482,{"cast_speed":15,"melee_accuracy":2,"pvp_melee_damage":2,"move_speed":2,"attack_speed":106},0,{29152:1.0}],
	122162:[53332,{"melee_damage":2,"melee_accuracy":2,"attack_speed":6},3,{}],122172:[52614,{"attack_speed":9,"ranged_accuracy":3,"regen_mp":1},0,{}],189664:[66214,{"attack_speed":9,"melee_damage":2},3,{}]}
const BOX: int=8581
const BOX_GIVES: Dictionary={754:1,8361:1,366:7,379:7,739:7,3702:7}
const NOTES: Dictionary={8271:"만들 수 있는 것이 없습니다",96014:"정상의 가호를 만드는 재료",198813:"2021.12.29",128933:"2019.12.26",128943:"2019.12.18"}

func result_marker() -> String:return "QUEST_REWARD_USES_RESULT"
func pack_part() -> String:return "held quest rewards used on actual Main"

func exact(_archive: String) -> void:
	installed_exact=true
	controller=h.original_main_ui_controller
	w.level=90
	if w.death_recovery.blocked():w.death_recovery.resurrect()
	var wanted: Array=UNLIMITED.keys()+FORMS.keys()+NOTES.keys()+[BOX]
	for row: Dictionary in w.quest_service.source.quests:
		var quest: Dictionary=w.quest_service.full(row,false)
		for reward: Dictionary in quest.get("source_rewards",[]):
			var id: int=int(reward.get("RewardClassID",0))
			if reward.get("type_name")=="Item" and id in wanted and not rewards.has(id) and int(reward.get("RewardEnhancementTypeID",1))==1:rewards[id]={"quest":str(quest.id),"reward":reward,"class_id":int(reward.CharacterClassID)}
	if ck(rewards.size()==wanted.size(),"the original quests pay each of them: %d / %d" % [rewards.size(),wanted.size()]):
		unlimited()
		forms()
		box()
		notes()
	print("QUEST_REWARD_USES_EVIDENCE ",JSON.stringify(evidence))

func fresh() -> void:
	reset()
	w.active_item_buffs={};w.item_use_cooldowns={};w.equipped_catalog["변신"]={}

func use(reference: String) -> void:
	h.message_label.text=""
	w._on_inventory_item_activated(reference)

func reload(label: String) -> void:
	ck(w._save_game(true)==OK,label+": saves")
	w._load_game(true)
	ck(str(w.patch523_owner_state_problem).is_empty() and not w.quest_service.save_blocked,label+": loads")

func buff_of(id: int) -> Dictionary:
	for key: String in w.active_item_buffs:
		if int(w.active_item_buffs[key].get("source_item_class_id",0))==id:return w.active_item_buffs[key]
	return {}

func same_effects(buff: Dictionary,effects: Dictionary) -> bool:
	return effects.keys().all(func(key: String) -> bool:return float(buff.get(key,buff.get({"regen_hp":"hp_regen_tick","regen_mp":"mp_regen_tick"}.get(key,""),0)))==float(effects[key]))

func unlimited() -> void:
	for id: int in UNLIMITED:
		for older: bool in [false,true]:
			var label: String="%d %s" % [id,"older save" if older else "claimed"]
			fresh()
			if older:held(id,"9001");reload(label+" held")
			elif not ck(claim(id).is_empty(),label+": claimed"):continue
			var found: Array=pieces(id)
			if not ck(found.size()==1 and not str(w.item_instances[found[0]].name).begins_with(HELD.PREFIX),label+": an ordinary item"):continue
			use(str(w.item_instances[found[0]].name)+"@@@"+str(found[0]))
			var buff: Dictionary=buff_of(id)
			if not ck(int(buff.get("source_buff_class",{}).get("ID",0))==UNLIMITED[id][0] and same_effects(buff,UNLIMITED[id][1]) and float(buff.get("duration",0))==1800.0,label+": its original buff runs: %s %s" % [str(h.message_label.text),str(buff).left(400)]):continue
			ck(pieces(id)==found and int(w.inventory[w.item_instances[found[0]].name])==1,label+": it stays")
			reload(label)
			ck(not buff_of(id).is_empty() and pieces(id).size()==1,label+": the buff and the item after a load")

func forms() -> void:
	for id: int in FORMS:
		fresh()
		var name: String=held(id,"9001")
		ck(w._save_game(true)==OK,"%d: saves" % id)
		ck(w._quickslot_item_supported(name+"@@@9001"),"%d goes on a quick slot" % id)
		use(name+"@@@9001")
		var buff: Dictionary=buff_of(id)
		if not ck(int(buff.get("source_buff_class",{}).get("ID",0))==FORMS[id][0] and same_effects(buff,FORMS[id][1]) and float(buff.get("duration",0))==600.0,"%d: its own form: %s %s" % [id,str(h.message_label.text),str(buff).left(300)]):continue
		ck(not w.item_instances.has("9001") and not w.inventory.has(name),"%d: one scroll is paid" % id)
		ck(int(w.worn_transform_record().get("source_card_id",0))==int(USES.FORMS[id]),"%d: the card's look" % id)
		ck(USES.form_range_cap(w)==FORMS[id][2],"%d: its attack range %d" % [id,USES.form_range_cap(w)])
		for spell: int in FORMS[id][3]:ck(w.source_active_card_spell_bonus(spell,"hit")==FORMS[id][3][spell] and w.source_active_card_spell_bonus(spell+1,"hit")==0.0,"%d: the spell's hit chance" % id)
		reload("form %d" % id)
		ck(not buff_of(id).is_empty() and pieces(id).is_empty() and not w.inventory.has(name) and w.quest_service.claimed.has(rewards[id].quest),"%d: the form and the finished quest after a load" % id)
		for spell: int in FORMS[id][3]:ck(w.source_active_card_spell_bonus(spell,"hit")==FORMS[id][3][spell],"%d: the spell's hit chance after a load" % id)
	# Only the quest's own piece: no other supplier gives a TestItem.
	fresh()
	ck(not SUPPLY.quote_grant(w,{"item_class_id":797,"amount":1,"bless_raw":1,"enchant":0}).get("ok",false),"no shop or drop gives the scroll")
	# A receipt of another quest is no proof.
	var name: String=held(797,"9001")
	w.item_instances["9001"].quest_reward_receipt["reward_id"]=1
	use(name+"@@@9001")
	ck(buff_of(797).is_empty() and w.item_instances.has("9001"),"an unproven scroll is kept and does nothing")

func box() -> void:
	var seen: Dictionary={}
	for turn: int in 12:
		fresh()
		var name: String=held(BOX,"9001")
		w.rng.seed=turn+1
		use(name+"@@@9001")
		ck(not w.item_instances.has("9001") and not w.inventory.has(name),"box %d is paid: %s" % [turn,str(h.message_label.text)])
		var given: Dictionary={}
		for uid: String in w.item_instances:given[int(w.item_instances[uid].record.source_item_class_id)]=int(w.inventory[w.item_instances[uid].name])
		if not ck(given.size()==1 and BOX_GIVES.get(given.keys()[0],0)==given.values()[0],"box %d gives one original reward: %s" % [turn,str(given)]):continue
		seen[given.keys()[0]]=true
		if turn==0:
			var before: Dictionary=w.inventory.duplicate()
			reload("box")
			ck(w.inventory==before,"the reward after a load")
	ck(seen.size()>=3,"different rewards come out: "+str(seen.keys()))
	# A failed save keeps the box.
	fresh()
	var kept: String=held(BOX,"9001")
	w.equipment_collections.test_save_writer=func(_path: String,_data: Dictionary)->Error:return ERR_CANT_CREATE
	use(kept+"@@@9001")
	w.equipment_collections.test_save_writer=Callable()
	ck(w.item_instances.has("9001") and w.inventory=={kept:1},"a failed save keeps the box and gives nothing")

func notes() -> void:
	for id: int in NOTES:
		fresh()
		var name: String=held(id,"9001")
		use(name+"@@@9001")
		ck(str(h.message_label.text).contains(NOTES[id]) and w.item_instances.has("9001"),"%d: %s" % [id,str(h.message_label.text)])
