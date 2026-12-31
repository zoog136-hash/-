extends "res://tests/skill_original_effects_main_test.gd"
## Every skill card (deck 41, 12 of each class) from stage 0 to 3 on actual Main
## with the original pack. Stage 0 must stay what it was; stage 3 must do what
## the card's own text (UIBuffCardLevelUpDesc) says.
##  - without a stage the catalog reads through its one plain reader, and a
##    record prepared again without a stage is the record it had;
##  - raised to 3 and back to 0, nothing of the class is left changed;
##  - a "number" of the text is the change of that stat, chance or time.
const WEAPONS := {"요정":"활", "총사":"라이플", "투사":"체인소드", "다크엘프":"크로우", "사신":"사이드", "뇌신":"창", "광전사":"도끼", "마법사":"지팡이", "군주":"한손검", "신성검사":"한손검", "암흑기사":"한손검"}
## Read at the shot, the cast or the kill, not in the resolved skills: 총사's
## (gunner_spells523_main_test stages()), 트리플 애로우, 오버 히트 (melee weapons) and
## 데스 리퍼 below, 스태틱 필드 and 카운터 리벤지(다크로드) in picked().
const ELSEWHERE: Array[int] = [17274, 17504, 17424, 38071, 350, 64043, 62744, 69581, 35032]
## Cards whose stage has no reader in this game yet (reported, not hidden): 차징 스턴
## (there is no charging). The test fails when one starts to work, too.
const NOT_YET: Array[int] = [65961]
## Text of a card -> [catalog.stat key, sign].
const STATS := {"AC -":["def", 1], "근거리 명중 +":["meleeHit", 1], "근거리 대미지 +":["meleeDamage", 1], "원거리 회피력 +":["er", 1], "최대 HP +":["hp", 1], "Max HP +":["hp", 1], "최대 MP +":["mp", 1],
	"Max MP +":["mp", 1], "PVP 대미지 리덕션 +":["pvpDamageReduction", 1], "PVE 대미지 리덕션 +":["pveDamageReduction", 1], "CON +":["con", 1], "MR +":["mr", 1], "공격 속도 +":["attackSpeed", 1],
	"근거리 치명타 +":["meleeCrit", 1], "대미지 리덕션 +":["damageReduction", 1], "대미지 리덕션 무시 +":["reductionIgnore", 1], "스턴 내성 +":["stunResistance", 1], "물약 회복량 +":["potionFlat", 1], "물약 회복률 +":["potionPct", 1]}
## Lines of a text no reader of this game takes yet (reported, not hidden), and
## those read when the skill runs, checked in apart() and picked().
const NOT_READ := {37951:["브레이크 샷: 배리어"], 77531:["이레이즈 이뮨 투 함"], 70171:["번개 표식"], 47422:["스킬 적중 확률"],
	95642:["환영 대미지"], 63004:["망령 대미지"], 54734:["PC 처치"], 36182:["스킬 적중 확률"], 69601:["HP 회복량"], 95662:["술자 HP 회복량"]}
## Its row 47422 says 50 -> 59 %, the text +8 %: the row counts.
const ROW_NOT_TEXT := {"셰이프 체인지.status_chance":0.09}
## Text -> the field of the resolved action that carries it, and its scale.
const FIELDS := {"스킬 적중 확률 +":[["status_chance", "hit_chance", "reference_hit_chance"], 0.01], "스턴 내성 무시 +":[["resist_ignore"], 1.0]}

func marker() -> String: return "SKILL_CARD_STAGES"

func cases() -> void:
	ground = world.player.global_position
	var cards = world.skill_cards523
	var kept: Dictionary = cards.state.cards.duplicate(true)
	cards.state.cards.clear()
	prepared_again()
	var seen: int = 0
	var idle: Array = []
	var slowest: Array = [0, 0, 0]
	for row: Dictionary in SOURCE.rows("BuffCard"):
		if int(row.BuffCardDeckID) != 41 or cards.max_stage(int(row.ID)) <= 0: continue
		seen += 1
		whole_class(row, cards.skill_key(int(row.ID)))
		raise(row, 0)
		var base: Dictionary = shot()
		check(is_same(catalog.source523, catalog._plain523), "%s: stage 0 reads the plain rows" % row.Name)
		var plain: int = clocked(row, 0)
		var raised: int = clocked(row, 3)
		slowest = [maxi(slowest[0], plain), maxi(slowest[1], raised), maxi(slowest[2], rebuilt())]
		var up: Dictionary = shot()
		var changed: Array = up.keys().filter(func(key: String) -> bool: return base.get(key) != up[key])
		var still: Array = unmoved(row, base, up)
		if changed.is_empty(): idle.append(int(row.SpellClassID))
		else: says(str(row.Name), str(cards.stage_descriptions(int(row.ID)).get(3, "")), base, up)
		raise(row, 0)
		var after: Dictionary = shot()
		check(after == base, "%s: back at 0 the class is as before: %s" % [row.Name, after.keys().filter(func(key: String) -> bool: return base.get(key) != after[key]).slice(0, 5)])
		# With nothing learned but the card's skill and what it asks for; one that
		# asks for more (a spirit, an awakening) is judged with the whole class.
		learned_only(current_job, needed(cards.skill_key(int(row.ID))), WEAPONS.get(current_job, "한손검"))
		raise(row, 0)
		base = shot()
		raise(row, 3)
		if catalog.enabled(catalog.by_id[cards.skill_key(int(row.ID))]): still = unmoved(row, base, shot())
		check(still.is_empty(), "%s: no number moves by %s" % [row.Name, still])
		raise(row, 0)
	idle.sort()
	var missing: Array = NOT_YET + ELSEWHERE
	missing.sort()
	check(seen == 156, "156 cards: %d" % seen)
	check(idle == missing, "cards without effect: %s, known %s" % [idle, missing])
	evidence["slowest rebuild usec: stage 0, raised to 3, again at 3"] = slowest
	evidence["bytes of the records as they were"] = catalog._unprepared.values().reduce(func(sum: int, packed: Array) -> int: return sum + packed[1].size(), 0)
	elf()
	picked()
	apart()
	saved_card()
	in_play()
	death_reaper()
	cards.state.cards = kept
	cards.revision += 1

func prepared_again() -> void:
	catalog.source523 = catalog.SOURCE523.STAGES.staged(catalog._plain523, {"spell":{}, "buff":{}})
	var differ: Array = []
	catalog._raw = {}
	for packed: Array in catalog._unprepared.values(): catalog._raw.merge(bytes_to_var(packed[1].decompress(int(packed[0]), FileAccess.COMPRESSION_ZSTD)))
	catalog._raw_public = catalog.REFERENCE_PROFILES523.profiles()
	var ids: Array = catalog._raw.keys()
	for id: String in ids:
		if catalog.by_id.has(id) and catalog._stage_record(catalog.by_id[id]) != catalog.by_id[id]: differ.append(catalog.by_id[id].name)
	catalog.source523 = catalog._plain523
	catalog._staged_records.clear()
	catalog._raw = {}
	catalog._raw_public = {}
	check(differ.is_empty() and ids.size() > 400, "prepared again without a stage, %d records are the same: %s" % [ids.size(), differ])

func whole_class(row: Dictionary, id: String) -> void:
	var record: Dictionary = catalog.by_id[id]
	current_job = str(record.get("class", "공용"))
	for sign: String in {"[정령]":"요정", "[흑정령]":"다크엘프", "단]":"마법사", "단계]":"마법사"}:
		if str(row.Name).contains(sign) and current_job == "공용": current_job = {"[정령]":"요정", "[흑정령]":"다크엘프"}.get(sign, "마법사")
	if current_job == "공용": current_job = "마법사"
	held = WEAPONS.get(current_job, "양손검")
	arrange([], held, 99)
	for one: Dictionary in catalog.class_records(): catalog.learned[str(one.id)] = 1
	catalog.revision += 1
	catalog.stat_signature = ""

func raise(row: Dictionary, stage: int) -> void:
	catalog.may_wait = false # not in the running game
	world.skill_cards523.state.cards.clear()
	if stage > 0: world.skill_cards523.state.cards[str(int(row.ID))] = {"level":stage, "exp":0}
	world.skill_cards523.revision += 1

func card_row(spell: int) -> Dictionary: return SOURCE.related("BuffCard", "SpellClassID", spell).filter(func(row: Dictionary) -> bool: return int(row.BuffCardDeckID) == 41)[0]

func learned_only(job_name: String, names: Array, weapon_type: String) -> void:
	current_job = job_name
	arrange(names, weapon_type, 90)

## 요정: what the shot, the counter and the melee weapon really use.
func elf() -> void:
	learned_only("요정", ["트리플 애로우"], "활")
	for stage: int in [0, 1, 2, 3]:
		raise(card_row(350), stage)
		var shot_skill: Dictionary = skills.progression.repeat_skill(record("트리플 애로우"))
		check(int(shot_skill.get("source523_cast_buff", {}).get("range_damage", 0)) == stage, "트리플 애로우 stage %d: +%d on its shots: %s" % [stage, stage, shot_skill.get("source523_cast_buff", {})])
		check(int(shot_skill.get("hits", 3)) == int(skills.progression.repeat_skill(record("트리플 애로우")).get("hits", 3)), "and its three arrows")
	learned_only("요정", ["엘리멘탈 실드", "엘리멘탈 실드(스피릿)"], "활")
	raise(card_row(37761), 3)
	var guard: Array = resolved("엘리멘탈 실드(스피릿)").counter_chances
	check(is_equal_approx(guard[1].ranged, 0.21) and is_equal_approx(guard[1].magic, 0.09) and is_equal_approx(guard[0].melee, 0.33) and is_equal_approx(guard[0].magic, 0.18), "엘리멘탈 실드(스피릿) stage 3: every counter 3 %% more: %s" % [guard])
	learned_only("요정", ["오버 히트"], "한손검")
	var school: String = str(catalog.schools.get("요정", "water"))
	catalog.schools["요정"] = "fire"
	catalog.revision += 1
	raise(card_row(64043), 0)
	var before: float = catalog.stat("reductionIgnorePct")
	raise(card_row(64043), 3)
	check(is_equal_approx(catalog.stat("reductionIgnorePct") - before, 5.0), "오버 히트 stage 3 ignores 5 %% more reduction: %s" % (catalog.stat("reductionIgnorePct") - before))
	catalog.schools["요정"] = school
	learned_only("요정", ["엘리멘탈 웨폰"], "활")
	for stage: int in [0, 3]:
		raise(card_row(77821), stage)
		catalog.stat("hp")
		skills.local_runtime._elemental_weapon_key = []
		var worn: Dictionary = skills.local_runtime.elemental_weapon()
		check(int(worn["equipment523_element_flat_" + str(worn.element)]) == (20 if stage > 0 else 15), "엘리멘탈 웨폰 stage %d: element damage %s" % [stage, worn])
	raise(card_row(350), 0)

## A card raised in an older save counts as soon as the save is read.
func saved_card() -> void:
	learned_only("요정", ["네이쳐스 터치"], "활")
	raise(card_row(2262), 0)
	var before: float = catalog.stat("hp")
	raise(card_row(2262), 3)
	var saved: Variant = JSON.parse_string(JSON.stringify(world.skill_cards523.export_state()))
	raise(card_row(2262), 0)
	world.skill_cards523.import_state(saved)
	check(is_equal_approx(catalog.stat("hp") - before, 100.0), "네이쳐스 터치 of a read save: HP +%s" % (catalog.stat("hp") - before))
	raise(card_row(2262), 0)
	# The whole save read in the running game: the HP is not cut to the maximum of the former stage.
	learned_only("광전사", ["기간틱", "기간틱(라이징)"], "도끼")
	raise(card_row(48591), 3)
	world.hp = world._effective_max_hp()
	var full: int = world.hp
	check(world._save_game(true) == OK, "the save is written")
	raise(card_row(48591), 0)
	check(world._effective_max_hp() < full, "기간틱(라이징) raises the maximum")
	world.hp = mini(world.hp, world._effective_max_hp())
	skills.tick(0.01)
	world._load_game(true)
	for frame: int in 300:
		skills.tick(0.01)
		if not catalog.stage_waits(): break
	check(world.hp == full and world._effective_max_hp() == full, "read in play: HP %d of %d, saved %d" % [world.hp, world._effective_max_hp(), full])
	raise(card_row(48591), 0)

## While the game runs the next stage is prepared one skill a frame, the former
## one counting until all of it is ready.
## Cards whose rows are reached by a node or a name only (spell_stages523.PICKED):
## [class, learned, weapon, card's spell, what to read, stage 0, stage 3].
## 다크 블레이드(어벤져) stops at its SpellHitProbabilityMax, 8 %.
func picked() -> void:
	for line: Array in [
		["총사", ["래피드 샷"], "라이플", 17324, func() -> Array: return [resolved("래피드 샷").power], [38], [41]],
		["총사", ["데스샷"], "라이플", 44262, func() -> Array: return [resolved("데스샷").status_chance, resolved("데스샷").duration_bounds, resolved("데스샷").get("resist_ignore", 0.0)], [0.75, [2.0, 7.0], 0.0], [0.81, [3.0, 7.0], 9.0]],
		["투사", ["썬더 그랩", "썬더 그랩(임팩트)"], "체인소드", 30822, func() -> Array: return [resolved("썬더 그랩").status_chance], [0.7], [0.79]],
		["암흑기사", ["다크 블레이드", "다크 블레이드(어벤져)"], "양손검", 36182, func() -> Array: return [resolved("다크 블레이드").attack_change523.on.approx_tail523.hit_chance], [0.03], [0.08]],
		["암흑기사", ["다크 소울", "다크 소울(어벤져)"], "양손검", 54734, func() -> Array: return [float(resolved("다크 소울").heal), catalog.stat("criticalDrainHp"), skills.hit_stats().get("criticalDrainHp", 0.0)], [10.0, 1.0, 1.0], [16.0, 4.0, 4.0]],
		["신성검사", ["세인트 크로스", "세인트 크로스(디바인)"], "한손검", 41611, func() -> Array: return [int(resolved("세인트 크로스").power)], [72], [83]],
		["다크엘프", ["베놈 마스터리", "베놈 마스터리(데스티니)"], "이도류", 66291, func() -> Array: return [int(resolved("베놈 마스터리").tick_damage)], [60], [90]],
		["뇌신", ["체인 라이트닝", "체인 라이트닝(미스틱)"], "창", 69481, func() -> Array: return skills.original_procs.options().map(func(option: Dictionary) -> Variant: return int(option.waves[0].base)), [90, 90], [111, 111]],
		["뇌신", ["스태틱 필드"], "창", 69581, func() -> Array:
			var progression = skills.progression
			return progression.RECOVERY.values(progression.RULES.node_for(progression.spec(record("스태틱 필드")).graph, 107963), "SpellDamageBase", "Value"), [123.0], [146.0]],
		["암흑기사", ["다크 언데드"], "양손검", 34982, func() -> Array: return [skills.invokes.of("spell")[0].nodes[0].hit_chance, skills.invokes.of("spell")[0].nodes[0].modifiers.get("mr", 0.0)], [0.5, 0.0], [0.55, -30.0]],
		["다크엘프", ["쉐도우 쇼크"], "이도류", 6283, func() -> Array:
			var stun: Dictionary = skills.invokes.of("spell")[0].nodes[-1]
			return [stun.status_chance_base, stun.resist_ignore, stun.modifiers.ac], [1.25, 7.0, 10.0], [1.3, 13.0, 25.0]],
		["마검사", ["라이프 서클", "라이프 서클(에이스)"], "한손검", 96022, func() -> Array: return [int(resolved("라이프 서클").heal)], [20], [23]],
		["암흑기사", ["카운터 리벤지", "카운터 리벤지(다크로드)"], "양손검", 35032, func() -> Array:
			skills._open_stage(record("카운터 리벤지"), 88902, [], false, 5.0)
			var part: Dictionary = skills.stages[str(record("카운터 리벤지").id)].skill.approx_child
			while int(part.get("spell_id", 0)) != 39831 and part.has("next"): part = part.next
			skills.stages.clear()
			return [part.hit_chance, part.duration, part.get("resist_ignore", 0.0)], [0.85, [2.0, 6.0], 3.0], [0.91, [3.0, 6.0], 12.0]]]:
		learned_only(line[0], line[1], line[2])
		for stage: int in [0, 3, 0]:
			raise(card_row(line[3]), stage)
			catalog.stat("hp")
			var got: Array = line[4].call()
			check(str(got) == str(line[6] if stage > 0 else line[5]), "%s stage %d: %s" % [line[1][-1], stage, got])
	# 다크 언데드's card and 카운터 리벤지(다크로드)'s own leave the MR of 65121 as it is.
	learned_only("암흑기사", ["다크 언데드", "카운터 리벤지", "카운터 리벤지(다크로드)"], "양손검")
	var borrowed := func() -> Array:
		skills._open_stage(record("카운터 리벤지"), 88902, [], false, 5.0)
		var part: Dictionary = skills.stages[str(record("카운터 리벤지").id)].skill.approx_child
		while int(part.get("spell_id", 0)) != 65121 and part.has("next"): part = part.next
		skills.stages.clear()
		return [int(part.spell_id), part.modifiers, skills.invokes.of("spell")[0].nodes[0].modifiers.get("mr", 0.0)]
	catalog.stat("hp")
	var plain: Array = borrowed.call()
	for card: int in [34982, 35032]:
		raise(card_row(card), 3)
		catalog.stat("hp")
		var got: Array = borrowed.call()
		check(got[0] == 65121 and got[1] == plain[1] and (got[2] != plain[2]) == (card == 34982), "%d stage 3: 65121 lays %s, 다크 언데드 MR %s" % [card, got[1], got[2]])
		raise(card_row(card), 0)
		catalog.stat("hp")
	# 다크 소울(어벤져): another user's kill heals 60 + 9 % of the maximum.
	learned_only("암흑기사", ["다크 소울", "다크 소울(어벤져)"], "양손검")
	var victim: TwilightMonster = spawn(Vector2(64, 0))
	for stage: int in [0, 3]:
		raise(card_row(54734), stage)
		world.hp = 1
		skills.original_procs.on_player_kill(victim)
		check(world.hp == 1 + int(world._effective_max_hp() * (0.6 + 0.03 * stage)), "다크 소울(어벤져) stage %d: a user's kill heals to %d of %d" % [stage, world.hp, world._effective_max_hp()])
		var gained: Array = []
		for critical: bool in [false, true]:
			world.hp = 1
			world._deal_successful_player_hit(victim, 10, critical, "melee")
			gained.append(world.hp)
		check(gained[1] - gained[0] == 1 + stage, "다크 소울(어벤져) stage %d: a critical hit takes %d HP more" % [stage, gained[1] - gained[0]])
	raise(card_row(54734), 0)

func in_play() -> void:
	learned_only("요정", ["엘리멘탈 웨폰", "트리플 애로우", "트리플 애로우(스피릿)", "피어스 애로우"], "활")
	raise(card_row(350), 0)
	catalog.stat("hp")
	skills.tick(0.01)
	world.skill_cards523.state.cards = {str(int(card_row(350).ID)):{"level":3, "exp":0}, str(int(card_row(77821).ID)):{"level":3, "exp":0}}
	world.skill_cards523.revision += 1
	catalog._stages._generation = -2 # nothing read yet, as at the first card
	var slowest: int = Time.get_ticks_usec()
	var before: float = catalog.stat("rangedCrit")
	slowest = Time.get_ticks_usec() - slowest
	var frames: int = 0
	check(catalog.stage_waits(), "a change in play waits")
	while catalog.stage_waits() and frames < 300:
		check(catalog.stat("rangedCrit") == before, "the former stage counts until then")
		var from: int = Time.get_ticks_usec()
		skills.tick(0.01)
		slowest = maxi(slowest, Time.get_ticks_usec() - from)
		frames += 1
	check(frames > 1 and frames < 200 and catalog.stat("rangedCrit") - before == 15.0, "taken after %d frames: ranged critical +%s" % [frames, catalog.stat("rangedCrit") - before])
	evidence["frames to a new stage in play, slowest usec"] = [frames, slowest]
	raise(card_row(350), 0)
	# What was read while the stage was prepared is read again: a proc's chance ...
	learned_only("투사", ["체인 플레임"], "체인소드")
	raise(card_row(30562), 0)
	var chances: Callable = func() -> Array: return skills.original_procs.options().map(func(option: Dictionary) -> float: return snappedf(float(option.chance), 0.0001))
	catalog.stat("hp")
	var plain: Array = chances.call()
	raise_in_play(card_row(30562), 3, chances)
	check(not plain.is_empty() and chances.call() == plain.map(func(chance: float) -> float: return snappedf(chance + 0.02, 0.0001)), "체인 플레임 in play: %s -> %s" % [plain, chances.call()])
	raise(card_row(30562), 0)
	# ... and a buff that is on, or put on meanwhile.
	for meanwhile: bool in [false, true]:
		learned_only("마법사", ["이뮨 투 함", "이뮨 투 함(에이션트)"], "지팡이")
		raise(card_row(77531), 0)
		world.active_skill_buffs.clear()
		if not meanwhile: check(cast("이뮨 투 함"), "이뮨 투 함 starts")
		var reduction: Callable = func() -> float:
			if world.active_skill_buffs.is_empty(): return 0.0
			return float(world.active_skill_buffs.values()[0].get("skill_stats", {}).get("damageReduction", 0.0))
		var former: float = float(resolved("이뮨 투 함").get("stats", {}).get("damageReduction", 0.0))
		raise_in_play(card_row(77531), 3, func() -> void:
			if meanwhile and world.active_skill_buffs.is_empty(): cast("이뮨 투 함"))
		skills.refresh_relic_buffs()
		check(former > 0.0 and reduction.call() == former + 6.0, "이뮨 투 함 on %s: %s -> %s" % ["meanwhile" if meanwhile else "before", former, reduction.call()])
	world.active_skill_buffs.clear()
	raise(card_row(77531), 0)

## A stage raised while the game runs; `each` runs in every frame until it counts.
func raise_in_play(row: Dictionary, stage: int, each: Callable) -> void:
	skills.tick(0.01) # may wait again after raise()
	world.skill_cards523.state.cards = {str(int(row.ID)):{"level":stage, "exp":0}}
	world.skill_cards523._refresh_skills()
	catalog.stat("hp")
	check(catalog.stage_waits(), "%s waits in play" % row.Name)
	for frame: int in 300:
		if not catalog.stage_waits(): break
		each.call()
		skills.tick(0.01)
	check(not catalog.stage_waits(), "%s is taken" % row.Name)

func death_reaper() -> void:
	learned_only("사신", ["데스 리퍼"], "사이드")
	for stage: int in [0, 3]:
		raise(card_row(62744), stage)
		catalog.stat("hp")
		world.hp = 100
		skills.original_procs.on_kill()
		check(world.hp - 100 == 2 + stage, "데스 리퍼 stage %d heals %d a kill" % [stage, world.hp - 100])
		check(catalog.source523.stage_add("buff", 65794, "KillPCDrainHPProbability") == 10000.0 * stage, "and by %d %% more of the users killed" % stage)
	raise(card_row(62744), 0)

func apart() -> void:
	for line: Array in [
		["마검사", ["일루전 카운터", "일루전 카운터(레전드)"], 95642, func() -> Variant: return catalog.source523.approx_child_spell(95622).base, [100, 105, 110, 115]],
		["사신", ["고스트 카운터"], 63004, func() -> Variant: return catalog.source523.approx_child_spell(63194).tick_damage, [220, 255, 285, 320]],
		["군주", ["컨트롤 오라"], 37691, func() -> Variant: return int(catalog.stat("meleeDamage")), [0, 1, 2, 3]],
		["광전사", ["크래쉬"], 48471, func() -> Variant: return resolved("크래쉬").get("relic_invoke_probability", {}).get("delta", 0.0), [0.0, 0.005, 0.01, 0.015]],
		["기사", ["데몰리션"], 37831, func() -> Variant: return int(resolved("데몰리션").power), [140, 150, 160, 169]]]:
		learned_only(line[0], line[1], WEAPONS.get(line[0], "한손검"))
		var got: Array = []
		for stage: int in 4:
			raise(card_row(line[2]), stage)
			catalog.stat("hp")
			got.append(line[3].call())
		check(str(got) == str(line[4]), "%s by stage: %s" % [line[1][-1], got])
		raise(card_row(line[2]), 0)
	# The guardian's own stun has the stage of 엘리멘탈 스턴 (after_failed_status).
	learned_only("요정", ["엘리멘탈 스턴"], "활")
	var stun: Callable = func() -> Array:
		var part: Dictionary = catalog.source523.approx_child_spell(119862, 2)
		while str(part.get("effect", "")) != "debuff": part = part.next
		return [part.hit_chance, part.resist_ignore]
	for stage: int in [0, 3]:
		raise(card_row(45192), stage)
		catalog.stat("hp")
		check(str(stun.call()) == str([0.85, 8.0] if stage == 0 else [0.9, 14.0]), "119862 stage %d: %s" % [stage, stun.call()])
	raise(card_row(45192), 0)
	# 임페리얼 배리어 heals every second of its stage only.
	learned_only("군주", ["임페리얼 배리어"], "한손검")
	for stage: int in [0, 3]:
		raise(card_row(37951), stage)
		world.active_skill_buffs.clear()
		check(cast("임페리얼 배리어"), "임페리얼 배리어 starts")
		world.hp = 100
		for step: int in 25: skills.tick(0.1)
		check(world.hp - 100 == 200 * stage, "임페리얼 배리어 stage %d heals %d in 2.5 s" % [stage, world.hp - 100])
	world.active_skill_buffs.clear()
	raise(card_row(37951), 0)

## The time of the whole rebuild after a stage changed.
func clocked(row: Dictionary, stage: int) -> int:
	raise(row, stage)
	return rebuilt()

## As after a weapon change.
func rebuilt() -> int:
	catalog.resolved_signature = "" # as after any change
	catalog.stat_signature = ""
	var from: int = Time.get_ticks_usec()
	catalog.stat("hp")
	return Time.get_ticks_usec() - from

func shot() -> Dictionary:
	var result: Dictionary = {}
	catalog.stat("hp")
	skills.hit_stats()
	for record: Dictionary in catalog.class_records():
		var one: Dictionary = catalog.resolve(record)
		one.erase("relic_spell_effect")
		for key: String in ["desc", "runtime_desc", "unread523"]: one.erase(key) # words only
		for key: String in one: result[str(record.name) + "." + key] = one[key]
		if str(record.get("mode", "")) in ["buff", "counter", "stealth"]:
			for buff: int in skills.invokes._skill_buffs(str(record.id), str(record.name)): result["worn %s %d" % [record.name, buff]] = skills.invokes.reader.buff_invokes(buff).map(func(invoke: Dictionary) -> Array: return [invoke.option_id, invoke.chance])
	for key: String in catalog.static_stat_totals: result["stat:" + key] = catalog.static_stat_totals[key]
	result["speed"] = catalog.speed()
	for kind: String in ["spell", "amplify", "counter", "illusion", "aura"]: result["invokes:" + kind] = var_to_str(skills.invokes.of(kind))
	result["procs"] = skills.original_procs.options().map(func(option: Dictionary) -> Array: return [option.key, option.get("chance"), option.get("waves")])
	if current_job == "요정":
		skills.local_runtime._elemental_weapon_key = []
		result["elemental weapon"] = skills.local_runtime.elemental_weapon().duplicate()
	return result

## The skill, the tiers under it and the skills its rows ask for, by name.
func needed(id: String, found: Dictionary = {}) -> Array:
	if found.has(id) or not catalog.by_id.has(id): return found.keys().map(func(one: String) -> String: return str(catalog.by_id[one].name))
	found[id] = true
	var relation: Dictionary = catalog.relations.get(id, {})
	var asked: Array = relation.get("requires_skill", []) + [str(relation.get("upgrades_from", ""))]
	for entry: Dictionary in catalog._plain523.spell_rows(catalog._plain523._source_spell(id)):
		if str(entry.type.get("Name", "")) == "RequiredSpellClassID": asked.append(catalog._plain523.record_for_spell(int(entry.bonus.Value)))
	for one: String in asked: needed(one, found)
	return needed(id, found)

## Every number of the text of stage 3 is the change of some number of the
## class: the same amount (in one of the units), or for a "+n %" of a damage or
## a healing at least that part of it (its dice stay).
## Returns the lines without one.
func unmoved(row: Dictionary, base: Dictionary, up: Dictionary) -> Array:
	var result: Array = []
	if int(row.SpellClassID) in ELSEWHERE + NOT_YET: return result
	var before: Dictionary = {}
	var after: Dictionary = {}
	numbers(base, "", before)
	numbers(up, "", after)
	var rises: Array = after.keys().filter(func(key: String) -> bool: return not is_equal_approx(after[key], before.get(key, 0.0)))
	for line: String in str(world.skill_cards523.stage_descriptions(int(row.ID)).get(3, "")).split("\n"):
		line = line.strip_edges()
		if NOT_READ.get(int(row.SpellClassID), []).any(func(words: String) -> bool: return line.begins_with(words)): continue
		var amounts: Array = RegEx.create_from_string("\\d+\\.?\\d*").search_all(line)
		if amounts.is_empty(): continue
		var amount: float = float(amounts[-1].get_string())
		if not rises.any(func(key: String) -> bool:
			var more: float = absf(after[key] - before.get(key, 0.0))
			if [1.0, 0.01, 100.0, 10000.0].any(func(unit: float) -> bool: return absf(more - amount * unit) < 0.001 * unit * maxf(1.0, amount)): return true
			return line.ends_with("%") and (line.contains("대미지") or line.contains("회복량")) and before.get(key, 0.0) > 0.0 and ["base", "power", "heal"].any(func(word: String) -> bool: return key.contains(word)) and more / before[key] >= amount / 100.0 * 0.99): result.append(line)
	return result

func numbers(value: Variant, path: String, found: Dictionary) -> void:
	if value is Dictionary:
		for key: Variant in value: numbers(value[key], path + "." + str(key), found)
	elif value is Array:
		for index: int in value.size():
			# A stage row stands elsewhere in the list: rows go by what they are.
			var row: Variant = value[index]
			numbers(row, "%s.%s" % [path, "%s/%s" % [row.stat, row.get("part", "")] if row is Dictionary and row.has("stat") else str(index)], found)
	elif value is String and path.begins_with(".invokes:"):
		var texts: Array = RegEx.create_from_string("-?\\d+\\.?\\d*").search_all(value)
		for index: int in texts.size(): found["%s#%d" % [path, index]] = float(texts[index].get_string())
	elif value is int or value is float: found[path] = float(value)

## Each number of the text that has a plain place to look at.
func says(name: String, text: String, base: Dictionary, up: Dictionary) -> void:
	for line: String in text.split("\n"):
		line = line.strip_edges()
		for words: String in STATS:
			if not line.begins_with(words) or line.ends_with("%") != (words in ["공격 속도 +", "근거리 치명타 +", "스턴 내성 +", "물약 회복률 +"]): continue
			var key: String = "stat:" + str(STATS[words][0])
			var more: float = float(up.get(key, 0.0)) - float(base.get(key, 0.0))
			if not is_zero_approx(more): check(is_equal_approx(more, float(line.trim_prefix(words).trim_suffix("%"))), "%s: %s, %s rose by %s" % [name, line, key, more])
		for words: String in FIELDS:
			if not line.begins_with(words): continue
			var wanted: float = float(line.trim_prefix(words).trim_suffix("%")) * float(FIELDS[words][1])
			for key: String in up:
				if not up[key] is Dictionary and str(key).get_slice(".", 1) in FIELDS[words][0]:
					var more: float = float(up[key]) - float(base.get(key, 0.0))
					if not is_zero_approx(more): check(absf(more - float(ROW_NOT_TEXT.get(key, wanted))) < 0.0005, "%s: %s, %s rose by %s" % [name, line, key, more])
