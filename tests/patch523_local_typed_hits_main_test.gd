extends "res://tests/patch523_equipment_invokes_main_test.gd"
## Focused actual HP consumer proof after the separate complete102-state matrix.
func result_tag() -> String:
 return "PATCH523_LOCAL_TYPED_HITS_RESULT"
func run() -> void:
 if preload("res://tests/pack_presence.gd").absent(self,"PATCH523_LOCAL_TYPED_HITS_RESULT","original equipment enchant rows"):return
 var world: TwilightWorld=(load("res://Main.tscn") as PackedScene).instantiate()
 root.add_child(world);world.set_process(false);world.save_timer=-100000
 check(QA.enter_game(world,"다크엘프"),"actual Main with previously installed exact source catalog")
 world.player.set_physics_process(false);world.field_population.configure(world,null);world.monsters_root.process_mode=Node.PROCESS_MODE_DISABLED
 check(int(world.patch523_craft_catalog_status.get("registered_count",0))>0 and int(world.patch523_craft_catalog_status.get("registered_count",0))==int(preload("res://scripts/loot/patch523_monster_drops.gd").data().get("current_native_registered_count",-1)),"reuse full catalog installation without another download/install (count from the original tables, not the retired 30,398-row catalog)")
 var actor: TwilightMonster=world.MONSTER_SCENE.instantiate();world.add_child(actor)
 check(setup_fixture_actor(world,actor,"타입 피해 검증"),"controlled actor setup")
 actor.set_process(false);actor.set_physics_process(false);actor.max_hp=1000000;actor.undead=false;actor.monster_type="일반";actor.global_position=world.player.global_position+Vector2(32,0)
 world.active_skill_buffs={};world.original_skills.proc_depth=1;world.original_skills.status.clear()
 var policy: Dictionary=world.PATCH523_ENHANCE.policy()
 var typed_states: int=0
 for sample: Array in [["882","melee"],["883","ranged"],["885","magic"]]:
  var ranks: Dictionary={}
  # Enchant rows and Bonus rows stay on the original reader (bounded rules
  # model); read them through its accessors, as the runtime does.
  for row: Dictionary in enchant_effects(world.patch523_equipment,sample[0]):
   var bonus: Dictionary=world.patch523_equipment.bonus_row(str(int(row.BonusID)))
   if int(bonus.get("BonusTypeID",0)) in [3342,462,2102]:ranks[int(row.EnchantLevel)]=int(bonus.Value)
  result_counts["typed_rows_"+sample[1]]=ranks.size()
  for rank: int in ranks:
   for blessing: int in [1,2]:
    var worn: Dictionary=own(world,sample[0],rank,blessing);worn["instance_id"]="90001";world.equipped_items={"rune":worn};world._invalidate_equipment_static()
    check(COMBAT.typed_flat_ignore(world,sample[1])==ranks[rank],"all42 exact source derivation states remain eligible")
    typed_states+=1;result_counts["typed_physical_states"]=typed_states
 print("PATCH523_LOCAL_TYPED_HITS_STATES ",JSON.stringify({"typed_physical_states":typed_states}))
 check(typed_states==42,"entire21-row typed source family in both blessing states ("+str(typed_states)+")")
 # Standing user policy a-2 (2026-12-10, patch523_equipment_combat.typed_flat_ignore):
 # Pierce{Melee,Range,Magic}DamageReduction (BonusTypeID 3342/462/2102) is a
 # damage-reduction ignore of that attack kind, never extra damage. The typed
 # source amount raises world._damage_reduction_ignore(kind) by exactly that
 # amount, leaves the damage stat untouched in every consumer policy mode
 # (the published "existing_typed_flat_damage_projection" value no longer
 # projects it into damage), and only lowers the hit target's flat reduction
 # (skill_service.target_damage). The fixture actor gets a flat status
 # reduction so the ignore is observable in the actual HP delta.
 var original_consumer: Variant=policy.get("source_typed_flat_ignore_consumer","disabled")
 var kind_label: Dictionary={"melee":"근거리","ranged":"원거리","magic":"마법"}
 var probe_damage: int=100000
 for sample: Array in [["882","melee"],["883","ranged"],["885","magic"]]:
  var record: Dictionary=own(world,sample[0],8,1);record["instance_id"]="90001";world.equipped_items={"rune":record};world._invalidate_equipment_static()
  var kind: String=sample[1];var amount: int=int(world._equipment_inven_sum("source_"+kind+"_flat_reduction_ignore"))
  check(amount>0 and COMBAT.typed_flat_ignore(world,kind)==amount,"exact source typed reduction-ignore amount is read "+kind+" ("+str(amount)+")")
  var rng_before: int=world.rng.state
  var per_mode: Array=[]
  for mode: String in ["disabled","existing_typed_flat_damage_projection"]:
   policy.source_typed_flat_ignore_consumer=mode
   var state: Dictionary={}
   for worn: bool in [false,true]:
    world.equipped_items={"rune":record} if worn else {};world._invalidate_equipment_static()
    var ignore: int=world._damage_reduction_ignore(kind)
    var stat: int=world._melee_damage_stat() if kind=="melee" else world._ranged_normal_damage_stat() if kind=="ranged" else world._magic_damage_stat()
    # Flat status reduction above every ignore in play, so neither clamps at 0.
    var reduction: int=ignore+amount+100
    var hits: Array=[]
    for flat: int in [0,reduction]:
     world.original_skills.status.debuffs.erase(actor.get_instance_id())
     if flat>0:world.original_skills.status.debuffs[actor.get_instance_id()]={"target":weakref(actor),"life_id":int(actor.get("life_id")),"remaining":600.0,"values":{"reduction":flat},"sources":{}}
     actor.hp=actor.max_hp
     world._deal_successful_player_hit(actor,probe_damage,false,kind,true,kind=="magic")
     hits.append(actor.max_hp-actor.hp)
    world.original_skills.status.debuffs.erase(actor.get_instance_id())
    state["worn" if worn else "bare"]={"ignore":ignore,"stat":stat,"reduction":reduction,"hp_no_reduction":hits[0],"hp_with_reduction":hits[1],"reduction_taken":hits[0]-hits[1]}
   per_mode.append(state)
   var bare: Dictionary=state.bare;var worn_state: Dictionary=state.worn
   check(worn_state.ignore-bare.ignore==amount,"typed source raises target-reduction ignore by exactly the source amount "+kind+" ["+mode+"]")
   # Reduction actually taken from the hit = status reduction - ignore, so
   # the worn typed row must remove exactly `amount` more reduction.
   check(bare.reduction_taken==bare.reduction-bare.ignore and worn_state.reduction_taken==worn_state.reduction-worn_state.ignore,"actual target HP reflects reduction ignore against the fixture flat reduction "+kind+" ["+mode+"]")
   check((worn_state.reduction-worn_state.reduction_taken)-(bare.reduction-bare.reduction_taken)==amount,"actual HP delta: typed row lowers the target reduction by exactly the source amount "+kind+" ["+mode+"]")
   print("PATCH523_LOCAL_TYPED_HITS_IGNORE ",JSON.stringify({"kind":kind,"mode":mode,"source_amount":amount,"ignore_before":bare.ignore,"ignore_after":worn_state.ignore,"damage_stat_before":bare.stat,"damage_stat_after":worn_state.stat,"fixture_flat_reduction_before":bare.reduction,"fixture_flat_reduction_after":worn_state.reduction,"hp_delta_before":bare.hp_with_reduction,"hp_delta_after":worn_state.hp_with_reduction,"reduction_taken_before":bare.reduction_taken,"reduction_taken_after":worn_state.reduction_taken}))
  # a-2: no consumer mode turns the ignore into damage. The damage stat and
  # every HP delta are identical in "disabled" and in the published
  # "existing_typed_flat_damage_projection" value.
  check(per_mode[1].worn.stat==per_mode[0].worn.stat and per_mode[1].bare.stat==per_mode[0].bare.stat,"real production damage stat is NOT raised by the typed reduction ignore (a-2) "+kind)
  check(per_mode[1].worn.hp_no_reduction==per_mode[0].worn.hp_no_reduction and per_mode[1].worn.hp_with_reduction==per_mode[0].worn.hp_with_reduction,"projection policy value adds no extra damage to target HP (a-2) "+kind)
  check(world.rng.state==rng_before,"deterministic typed source amount does not introduce proc RNG "+kind)
  world.equipped_items={"rune":record};world._invalidate_equipment_static()
  world.hud.open_patch523_equipment_info();await process_frame
  var info: Control=world.hud.workspace.find_child("Patch523EquipmentInfo",true,false)
  var detail_text: String=info.detail.text if info!=null else ""
  var ignore_label: String="%s 대미지 감소 무시 %d · 대상의 대미지 감소에서 차감(0 미만 없음)" % [kind_label[kind],amount]
  check(detail_text.contains(ignore_label),"actual UI labels the typed row as target damage-reduction ignore "+kind)
  check(not detail_text.contains("게임 추가 피해 해석"),"actual UI no longer labels the typed row as a damage projection "+kind)
  var stale_line: bool=false
  for line: String in detail_text.split("\n"):
   if line.contains("추가 피해 해석") and (line.contains("리덕션") or line.contains("대미지 감소")):stale_line=true
  print("PATCH523_LOCAL_TYPED_HITS_UI ",JSON.stringify({"kind":kind,"label":ignore_label,"label_present":detail_text.contains(ignore_label),"old_projection_label_present":detail_text.contains("게임 추가 피해 해석"),"stale_damage_interpretation_wording":stale_line}))
 policy.source_typed_flat_ignore_consumer=original_consumer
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
