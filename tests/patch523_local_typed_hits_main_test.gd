extends "res://tests/patch523_equipment_invokes_main_test.gd"
## Focused actual HP consumer proof after the separate complete102-state matrix.
func run() -> void:
 var world: TwilightWorld=(load("res://Main.tscn") as PackedScene).instantiate()
 root.add_child(world);world.set_process(false);world.save_timer=-100000
 check(QA.enter_game(world,"다크엘프"),"actual Main with previously installed exact source catalog")
 world.player.set_physics_process(false);world.field_population.configure(world,null);world.monsters_root.process_mode=Node.PROCESS_MODE_DISABLED
 check(int(world.patch523_craft_catalog_status.get("registered_count",0))>0 and int(world.patch523_craft_catalog_status.get("registered_count",0))==int(preload("res://scripts/loot/patch523_monster_drops.gd").data().get("current_native_registered_count",-1)),"reuse full catalog installation without another download/install (count from the original tables, not the retired 30,398-row catalog)")
 var actor: TwilightMonster=world.MONSTER_SCENE.instantiate();world.add_child(actor)
 # monster_db is empty since 2026-11-10 (monsters come from the 523 pack); a
 # plain fixture monster carries the same combat inputs (same as
 # patch523_local_status_main_test).
 actor.setup({"name":"상태 이상 검증","hp":1000000,"lv":1,"ac":0,"mr":0},world.player,world,null)
 actor.set_process(false);actor.set_physics_process(false);actor.max_hp=1000000;actor.undead=false;actor.monster_type="일반";actor.global_position=world.player.global_position+Vector2(32,0)
 world.active_skill_buffs={};world.original_skills.proc_depth=1;world.original_skills.status.clear()
 var policy: Dictionary=world.PATCH523_ENHANCE.policy()
 var typed_states: int=0
 for sample: Array in [["882","melee"],["883","ranged"],["885","magic"]]:
  var ranks: Dictionary={}
  for row: Dictionary in world.patch523_equipment.data.items[sample[0]].enchant_effects:
   var bonus: Dictionary=world.patch523_equipment.data.bonuses[str(int(row.BonusID))]
   if int(bonus.BonusTypeID) in [3342,462,2102]:ranks[int(row.EnchantLevel)]=int(bonus.Value)
  for rank: int in ranks:
   for blessing: int in [1,2]:
    var worn: Dictionary=own(world,sample[0],rank,blessing);worn["instance_id"]="90001";world.equipped_items={"rune":worn};world._invalidate_equipment_static()
    check(COMBAT.typed_flat_ignore(world,sample[1])==ranks[rank],"all42 exact source derivation states remain eligible")
    typed_states+=1
 check(typed_states==42,"entire21-row typed source family in both blessing states")
 for sample: Array in [["882","melee"],["883","ranged"],["885","magic"]]:
  var record: Dictionary=own(world,sample[0],8,1);record["instance_id"]="90001";world.equipped_items={"rune":record};world._invalidate_equipment_static()
  var kind: String=sample[1];var amount: int=COMBAT.typed_flat_ignore(world,kind)
  # User rule 2026-12-10 / policy a-2: the typed ignore is a damage-reduction
  # ignore (the target's flat reduction is lowered, never below 0), never
  # damage. With the rune worn, a target with reduction R loses
  # max(R - amount, 0) less HP than one with reduction 0; the policy value is
  # display only (damage stat and hit unchanged by it).
  var rng_before: int=world.rng.state
  var zero_damage: int=-1
  for reduction: int in [0,amount+6,maxi(1,amount/2)]:
   world.original_skills.status.debuffs[actor.get_instance_id()]={"life_id":int(actor.get("life_id")),"remaining":600.0,"values":{"reduction":reduction}}
   var damage: Array=[];var stats: Array=[]
   for mode: String in ["disabled","existing_typed_flat_damage_projection"]:
    policy.source_typed_flat_ignore_consumer=mode
    stats.append(world._melee_damage_stat() if kind=="melee" else world._ranged_normal_damage_stat() if kind=="ranged" else world._magic_damage_stat())
    actor.hp=actor.max_hp
    world._deal_successful_player_hit(actor,stats[0],false,kind,true,kind=="magic")
    damage.append(actor.max_hp-actor.hp)
   check(stats[1]==stats[0] and damage[1]==damage[0],"typed policy value is display only: no damage stat or HP change %s R %d" % [kind,reduction])
   if reduction==0:zero_damage=damage[0]
   else:check(amount>0 and zero_damage-damage[0]==maxi(reduction-amount,0),"actual target HP: reduction %d lowered by the typed ignore %d, never below 0, never damage %s" % [reduction,amount,kind])
  world.original_skills.status.debuffs.erase(actor.get_instance_id())
  check(world.rng.state==rng_before,"deterministic typed source amount does not introduce proc RNG "+kind)
  world.hud.open_patch523_equipment_info();await process_frame
  var info: Control=world.hud.workspace.find_child("Patch523EquipmentInfo",true,false)
  check(info!=null and info.detail.text.contains("대상의 대미지 감소에서 차감(0 미만 없음)"),"actual UI labels the reduction ignore "+kind)
 # A stored opaque field with the new spelling must not become extra damage.
 var record: Dictionary=own(world,"882",8,1)
 record["instance_id"]="90001";record["source_melee_flat_reduction_ignore"]=99999
 world.item_instances["90001"].record=record.duplicate(true);world.equipped_items={"rune":record};world._invalidate_equipment_static()
 var original_instance: Dictionary=world.item_instances["90001"].duplicate(true)
 check(COMBAT.typed_flat_ignore(world,"melee")==7,"opaque same-named base field cannot be promoted to a source bonus")
 check(world.item_instances["90001"]==original_instance,"source-only reader does not rewrite opaque physical record")
 world.equipped_items["ring1"]=world.equipped_items.rune.duplicate(true)
 check(COMBAT.typed_flat_ignore(world,"melee")==7,"same physical source ID cannot be counted twice")
 world.equipped_items={"rune":record}
 world.item_instances["90001"].sourceId="m523:item:883"
 check(COMBAT.typed_flat_ignore(world,"melee")==0,"physical/source identity mismatch is refused without rewriting it")
 world.original_skills.proc_depth=0
 print("PATCH523_LOCAL_TYPED_HITS_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"actual_damage_channels":3,"typed_physical_states":typed_states,"controlled_actor_stats":true,"matrix_reused":"local36-actual-main-corrected657","delivery":"LOCAL_ONLY"}))
 actor.queue_free();world.queue_free();await process_frame;quit(0 if failures.is_empty() else 1)
