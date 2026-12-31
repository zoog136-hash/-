extends RefCounted
## Original InvokeOption rows at run time (source_invoke_rows523,
## source_invokes523): counters and evasion, evade / defence / death spells,
## attack terms, sprites, plates and upkeep. Expectations come from the rows.
const JOB := "기사"
const HIT := 1000
const INVENTORY := preload("res://scripts/loot/patch523_item_inventory.gd")
const STACK := preload("res://scripts/loot/current523_native_stack.gd")
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const COOKED = preload("res://scripts/resources/cooked_actor_store.gd")
const DETAIL = preload("res://scripts/ui/original_ui/source_main_skill_detail.gd")
var t
## `--effect-index=<decoded effect index>`: the sprites are selected as on the
## phone, so what a cast shows is checked too; without it which rows it asks for.
var rendering: bool = false
var effect_index: Dictionary = {}

## Only the cases that look at sprites draw them: a loop of thousands of
## attacks within one frame would keep every overlay.
func draw(on: bool) -> void:
	if rendering: EFFECT.cooked_domain_index = effect_index if on else {}

func run(suite) -> void:
	t = suite
	for arg: String in OS.get_cmdline_user_args():
		if not arg.begins_with("--effect-index="): continue
		var index: Variant = bytes_to_var(COOKED.zstd_frame_bytes(FileAccess.get_file_as_bytes(arg.trim_prefix("--effect-index=")), 256 * 1024 * 1024))
		rendering = index is Dictionary and index.has("domains")
		if rendering: effect_index = index
	var cases: Array[Callable] = [counter_barrier, other_weapon, authority, incarnation, titan, saint_counter, thunder_armor, imperial_armor, illusion, ghost_counter, counter_revenge, berserker, burning_heart, howl, berserker_rows, urakan, saint_cast_effects, rune, lunatic_and_double, brave_mental, grim_reaper, aqua_arrow, magic_mirror, hand_only, counter_magic, upkeep, original_stack_pays, several_stacks_pay, upkeep_after_load, locked_materials, recovery, enemy_counters, imperial_master, waves, proc_choices, seraphim_without_stones, switches, saint_cross, triple_spirit, one_owner, hit_costs, kept_answers, prepared_pictures, leftovers, elf_once]
	var only: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--case="): only = arg.trim_prefix("--case=")
	for case: Callable in cases:
		if only.is_empty() or case.get_method() in only.split(","): case.call()

func job(name: String, skills: Array, weapon: String, level: int = 90) -> void:
	t.current_job = name
	t.arrange(skills, weapon, level)
	t.skills.event_counts.clear()

func seen(key: String) -> int: return int(t.skills.event_counts.get(key, 0))
func chance(link: int) -> float: return t.original("BuffBonus", link) / 1000000.0
func option(id: int) -> Dictionary: return t.SOURCE.row("InvokeOption", id)
## The original chance of an option in one buff.
func odds(buff: int, id: int, level: int = 0) -> float:
	var best: Array = [-1, 0.0]
	for entry: Dictionary in t.catalog.source523.buff_data(buff).bonuses:
		if str(entry.type.Name) == "InvokeOption" and int(entry.bonus.BonusApplicationTargetID) == id and int(entry.link.CharacterLevel) <= level and int(entry.link.CharacterLevel) > best[0]: best = [int(entry.link.CharacterLevel), float(entry.bonus.Value) / 1000000.0]
	return best[1]

func eventually(act: Callable, limit: int = 2000) -> bool:
	for i: int in limit:
		if act.call(): return true
	return false

## How many of `count` received attacks were evaded.
func received(enemy: TwilightMonster, kind: String, count: int = 2000) -> int:
	var evaded: int = 0
	for i: int in count:
		t.world.hp = t.world._effective_max_hp()
		t.skills.incoming_damage(enemy, kind, HIT)
		if t.skills.last_evaded: evaded += 1
	return evaded

func near(got: float, wanted: float, count: int, label: String) -> void:
	t.check(absf(got - wanted * count) <= maxf(3.0, 5.0 * sqrt(count * wanted * (1.0 - wanted))), "%s: %d of %d, original %.1f%%" % [label, int(got), count, wanted * 100.0])

func counter_barrier() -> void:
	job("기사", ["카운터 배리어"], "양손검")
	var enemy = t.spawn(Vector2(32, 0))
	t.check(t.cast("카운터 배리어"), "카운터 배리어 starts")
	for row: Array in [["melee", 861], ["ranged", 871], ["magic", 1193]]:
		var hp: int = enemy.hp
		near(received(enemy, row[0]), odds(81821, row[1]), 2000, "카운터 배리어 " + row[0])
		t.check(enemy.hp < hp, "and it strikes back")
	near(seen("invoke_effect:27077"), option(10391).Param1 / 1000000.0, seen("invoke_effect:27075"), "critical counter 10391")
	# The answer is a weapon attack × Param1.
	var plain: float = 0.0
	for i: int in 400: plain += float(t.skills._roll_skill_damage({"source523_weapon_attack":true, "proc523":true, "attack_type":"melee"}, enemy).amount)
	var before: int = enemy.hp
	var answers: int = seen("invoke:861")
	received(enemy, "melee", 3000)
	var average: float = float(before - enemy.hp) / maxf(1.0, seen("invoke:861") - answers)
	var wanted: float = plain / 400.0 * option(861).Param1 / 1000000.0 * 1.25
	t.check(absf(average - wanted) < wanted * 0.12, "answer %.0f, weapon attack × 3 with 25%% twice that: %.0f" % [average, wanted])
	job("기사", ["카운터 배리어", "카운터 배리어(베테랑)"], "양손검")
	enemy = t.spawn(Vector2(32, 0))
	t.cast("카운터 배리어")
	near(received(enemy, "melee"), odds(81831, 901), 2000, "카운터 배리어(베테랑) through its SpellTransformID")

func wield(weapon: String) -> void:
	t.held = weapon
	t.world.equipped_items = {"weapon":t.weapon()}
	t.world._invalidate_equipment_static()

## 81821 WeaponType 7: cast with one weapon, then fighting with another.
func other_weapon() -> void:
	job("기사", ["카운터 배리어"], "양손검")
	var enemy = t.spawn(Vector2(32, 0))
	t.cast("카운터 배리어")
	t.check(received(enemy, "melee") > 0, "카운터 배리어 with its 양손검")
	wield("한손검")
	var hp: int = enemy.hp
	t.check(t.world.active_skill_buffs.has("카운터 배리어") and received(enemy, "melee") == 0 and enemy.hp == hp, "none with a 한손검")
	wield("양손검")
	near(received(enemy, "melee"), odds(81821, 861), 2000, "and again with the 양손검")

## 83221 → 103931: 8 cells, AC, MR and attack speed for 5 s every 5 s, alone.
func authority() -> void:
	job("군주", ["어쏘리티"], "한손검")
	var close = t.spawn(Vector2(60, 0))
	var far = t.spawn(Vector2(300, 0))
	var out = t.spawn(Vector2(500, 0))
	t.check(t.cast("어쏘리티"), "어쏘리티 starts")
	var node: Dictionary = t.skills.invokes.reader.nodes(103931)[0]
	t.check(int(node.modifiers.ac) == 10 and int(node.modifiers.mr) == -20, "67888: %s" % [node.modifiers])
	for i: int in 4: t.skills.tick(0.1)
	var gaps: int = 0
	for i: int in 400:
		t.skills.tick([0.1, 0.033, 0.05][i % 3])
		for enemy: TwilightMonster in [close, far]:
			for key: String in node.modifiers:
				if t.skills.status.modifier(enemy, key) != float(node.modifiers[key]): gaps += 1
	t.check(gaps == 0, "near and far keep the values of 67888 for 24 s, %d gaps" % gaps)
	t.check(t.skills.status.modifier(out, "ac") == 0.0, "within 8 cells")
	t.check(close.slow_remaining == 0.0, "without the local pulse")
	t.check(is_equal_approx(close._debuff_move_factor, 0.8) and close.source_523_speed_factor() < out.source_523_speed_factor(), "67888 MoveSpeedDecrease 20%%: ×%s" % close._debuff_move_factor)
	t.skills.dispel_active_buff("어쏘리티")
	t.pass_time(6.0)
	t.check(t.skills.status.debuffs.is_empty() and close._debuff_move_factor == 1.0, "and it ends with the buff")

## 74442: 5% (a PC 8%) for a 2 s stun, 79522, through the status service.
func incarnation() -> void:
	job("신성검사", ["인카네이션"], "한손검")
	t.world.inventory["신성석"] = 100000
	var enemy = t.spawn(Vector2(32, 0))
	t.check(t.cast("인카네이션"), "인카네이션 starts")
	for i: int in 2000: t.attack(enemy)
	near(seen("invoke:14632"), odds(74442, 14632), 2000, "인카네이션 on a monster")
	t.check(seen("invoke:20874") == 0 and enemy.silence_remaining == 0.0, "not its PC option, and no local silence")
	var pc = t.spawn(Vector2(32, 0))
	pc.set_meta("is_player_combatant", true)
	var before: int = seen("invoke:14632")
	for i: int in 2000: t.attack(pc)
	near(seen("invoke:20874"), odds(74442, 20874), 2000, "인카네이션 on a PC")
	t.check(seen("invoke:14632") == before, "not the monster option")
	# Fighting at two attacks a second, all timers running.
	var rules: Dictionary = t.skills.status.rules
	var immune = t.spawn(Vector2(32, 0))
	immune.status_immunities.append("stun")
	var boss = t.spawn(Vector2(32, 0))
	boss.is_boss = true
	var shares: Dictionary = {}
	for target: TwilightMonster in [t.spawn(Vector2(32, 0)), boss, immune]:
		var stunned: int = 0
		var starts: int = 0
		var longest: float = 0.0
		var casts: int = seen("invoke:14632")
		for step: int in 40000: # 4000 s of 0.1 s
			t.world.hp = t.world._effective_max_hp()
			t.world.mp = 1000
			t.world.skill_cooldowns["invoke_spell:119034"] = float(t.world.skill_cooldowns.get("invoke_spell:119034", 0)) - 0.1
			var was: float = target.stun_remaining
			if step % 5 == 0: t.attack(target, "melee", true)
			if target.stun_remaining > was: starts += 1; longest = maxf(longest, target.stun_remaining)
			if target.is_stunned(): stunned += 1
			target._tick_stun(0.1)
		var name: String = "boss" if target.is_boss else ("immune" if target == immune else "monster")
		shares[name] = {"casts":seen("invoke:14632") - casts, "stuns":starts, "longest":longest, "stunned":stunned / 40000.0}
		for i: int in 21: target._tick_stun(0.1)
		t.check(not target.is_stunned(), "the stun of the %s ends by itself" % name)
	t.evidence["incarnation"] = shares
	t.check(is_equal_approx(shares.monster.longest, 2.0) and shares.monster.stuns > 100, "a monster for 2 s: %s" % [shares.monster])
	t.check(is_equal_approx(shares.boss.longest, 2.0 * float(rules.boss_duration_factor)), "a boss for 0.7 s: %s" % [shares.boss])
	near(shares.boss.stuns, float(rules.boss_chance_factor), shares.boss.casts, "a boss resists")
	t.check(shares.boss.stunned < 0.05, "and is free %.1f%% of the time" % (100.0 - shares.boss.stunned * 100.0))
	t.check(shares.immune.casts > 100 and shares.immune.stuns == 0, "nothing on a stun-immune one")

func titan() -> void:
	job("광전사", ["타이탄 : 락", "타이탄 : 블릿", "타이탄 : 매직"], "도끼")
	var enemy = t.spawn(Vector2(32, 0))
	t.world.inventory["인장석"] = 100000
	for row: Array in [["melee", 61431, 5821], ["ranged", 61441, 5841], ["magic", 61451, 5861]]:
		var stones: int = int(t.world.inventory["인장석"])
		var evaded: int = received(enemy, row[0])
		near(evaded, odds(row[1], row[2]), 2000, "타이탄 " + row[0])
		t.check(stones - int(t.world.inventory["인장석"]) == evaded * int(option(row[2]).MaterialAmount), "one 인장석 each")
	t.world.inventory.erase("인장석")
	t.world.hud.message_label.text = ""
	for kind: String in ["melee", "ranged", "magic"]:
		var hp: int = enemy.hp
		var taken: int = 0
		for i: int in 400:
			t.world.hp = t.world._effective_max_hp()
			if t.skills.incoming_damage(enemy, kind, HIT) == HIT and not t.skills.last_evaded: taken += 1
		# The whole path of a monster's attack, missed ones too.
		var fired: int = seen("invoke:5821") + seen("invoke:5841") + seen("invoke:5861")
		var hurt: int = 0
		for i: int in 200:
			t.world.hp = t.world._effective_max_hp()
			t.world._resolve_player_hit(enemy, HIT, kind)
			if t.world.hp < t.world._effective_max_hp(): hurt += 1
		t.check(hurt > 0 and fired == seen("invoke:5821") + seen("invoke:5841") + seen("invoke:5861"), "its %s attacks hurt and are not answered: %d of 200" % [kind, hurt])
		t.check(taken == 400 and enemy.hp == hp, "no 인장석: only the %s counter stays away, %d of 400 land in full" % [kind, taken])
	t.check(t.world.hud.message_label.text.is_empty(), "and no message at the hits: " + t.world.hud.message_label.text)
	t.world.inventory["인장석"] = 100000
	job("광전사", ["타이탄 : 락", "타이탄 : 블릿", "타이탄 : 매직", "타이탄(라이징)"], "도끼")
	t.world.inventory["인장석"] = 100000
	enemy = t.spawn(Vector2(32, 0))
	near(received(enemy, "melee"), odds(61681, 12142), 2000, "타이탄(라이징) replaces 락")
	t.check(seen("invoke:12142") > 0 and seen("invoke:5821") == 0, "at its own scale")

func saint_counter() -> void:
	job("신성검사", ["세인트 카운터"], "한손검")
	var enemy = t.spawn(Vector2(32, 0))
	for row: Array in [["melee", 1791], ["ranged", 1811], ["magic", 1841]]: near(received(enemy, row[0]), odds(57921, row[1]), 2000, "세인트 카운터 " + row[0])
	t.check(enemy.hp == enemy.max_hp, "Param1 0: it evades and does not strike back")
	t.world.hp = 100
	t.world.skill_cooldowns.clear()
	t.check(eventually(func() -> bool: return t.skills.counter(enemy, "melee", HIT)), "a counter within 2000 attacks")
	t.skills.on_evaded(enemy)
	t.check(t.world.hp > 100 and seen("invoke_effect:8908") > 0, "an evasion heals, with 8908")
	job("신성검사", ["세인트 카운터", "세인트 카운터(디바인)"], "한손검")
	enemy = t.spawn(Vector2(32, 0))
	near(received(enemy, "melee"), odds(58421, 1871), 2000, "디바인 replaces it")
	t.check(enemy.hp < enemy.max_hp, "and its Evade_Spell 79872 strikes")

func thunder_armor() -> void:
	job("뇌신", ["썬더 아머"], "창")
	var enemy = t.spawn(Vector2(32, 0))
	t.cast("썬더 아머")
	near(received(enemy, "melee"), odds(70241, 10901), 2000, "썬더 아머 melee")
	near(received(enemy, "magic"), odds(70241, 10991), 2000, "썬더 아머 magic")
	var before: int = enemy.hp
	t.skills.on_evaded(enemy, "melee")
	var dealt: int = before - enemy.hp
	t.check(dealt >= 55 + 6 and dealt <= 55 + 24, "70671: 55 + 6d4 on every evasion, got %d" % dealt)

func imperial_armor() -> void:
	job("군주", ["임페리얼 아머"], "한손검")
	var enemy = t.spawn(Vector2(32, 0))
	t.check(t.cast("임페리얼 아머"), "임페리얼 아머 starts")
	near(received(enemy, "melee"), odds(68223, 15788), 2000, "임페리얼 아머 melee")
	enemy.attack_element = "dark"
	near(received(enemy, "magic"), odds(68223, 24094), 2000, "and dark spells")
	t.world.skill_cooldowns.clear()
	t.skills.invokes.clear()
	t.world.hp = 1000
	t.skills.on_evaded(enemy, "melee")
	t.skills.on_evaded(enemy, "melee")
	for i: int in 60: t.skills.invokes.tick(0.1)
	t.check(t.world.hp == 1000 + 5 * 20 + 5 * 10, "71348 once in 15 s: 20 and 10 a second for 5 s, got %d" % (t.world.hp - 1000))

func illusion() -> void:
	job("마검사", ["일루전 카운터"], "마검")
	var enemy = t.spawn(Vector2(32, 0))
	t.cast("일루전 카운터")
	var hits: int = 0
	for i: int in 4000:
		t.skills.invokes.evade_left = 0
		if t.skills.counter(enemy, "ranged", HIT): hits += 1
	near(hits, odds(79212, 17062), 4000, "일루전 카운터, any attack")
	t.check(enemy.hp < enemy.max_hp, "95182 strikes")
	t.skills.invokes.evade_left = 0
	t.check(eventually(func() -> bool: return t.skills.counter(enemy, "melee", HIT)), "a counter within 2000 attacks")
	t.check(t.skills.counter(enemy, "melee", HIT) and t.skills.counter(enemy, "magic", HIT) and t.skills.invokes.evade_left == 0, "95252: the next two are evaded")

func ghost_counter() -> void:
	job("사신", ["고스트 아머", "고스트 카운터"], "낫")
	var enemy = t.spawn(Vector2(32, 0))
	t.check(t.cast("고스트 카운터"), "고스트 카운터 starts")
	near(received(enemy, "melee"), odds(65884, 8704), 2000, "고스트 카운터 melee")
	near(received(enemy, "magic"), odds(65884, 8794), 2000, "고스트 카운터 magic")
	near(seen("invoke:8844"), odds(65884, 8844), seen("invoke:8704") + seen("invoke:8784") + seen("invoke:8794") + seen("invoke:8714"), "망령 on an evasion")
	t.check(enemy.is_poisoned(), "62774 poisons")

func counter_revenge() -> void:
	job("암흑기사", ["카운터 리벤지"], "한손검")
	var enemy = t.spawn(Vector2(32, 0))
	t.skills._keep_always_on()
	var before: int = enemy.hp
	t.skills.on_evaded(enemy, "melee")
	t.check(before - enemy.hp >= 300 and seen("invoke:16512") == 1, "89392: 299 + 1 and the weapon on each evasion, got %d" % (before - enemy.hp))
	job("암흑기사", ["카운터 리벤지", "카운터 리벤지(어벤져)"], "한손검")
	enemy = t.spawn(Vector2(32, 0))
	t.skills._keep_always_on()
	t.skills.on_evaded(enemy, "melee")
	t.check(seen("invoke:16512") == 0 and seen("invoke:16532") == 1, "the 어벤져 tier replaces it (BuffGroup 1794)")

func berserker() -> void:
	job("광전사", ["버서커"], "도끼")
	var enemy = t.spawn(Vector2(32, 0))
	var fired: int = 0
	for i: int in 1500:
		t.world.skill_cooldowns.clear()
		t.world.active_skill_buffs.clear()
		t.skills.invokes.last_received = 10
		var before: int = seen("invoke:19702")
		t.skills.trigger("on_damaged", enemy)
		fired += seen("invoke:19702") - before
	near(fired, odds(61791, 19702), 1500, "버서커 when hit")
	t.check(t.world.active_skill_buffs.has("버서커 (발동)") or fired > 0, "광폭화 starts")
	t.world.skill_cooldowns.clear()
	t.check(t.skills.invokes.cast(t.skills.invokes.of("defence_spell")[0], enemy), "starts")
	t.check(not t.skills.invokes.ready(t.skills.invokes.of("spell").filter(func(row): return int(row.option_id) == 19712)[0]), "attack and defence share 114662's 15 s")
	t.world.hp = 500
	for i: int in 400: t.attack(enemy)
	near(seen("invoke:12472"), odds(89692, 12472), 400, "HP 흡수 while enraged")
	t.check(t.world.hp > 500, "76802 heals what it dealt")

func burning_heart() -> void:
	job("광전사", ["기간틱(라이징)", "버닝 하트"], "도끼")
	var enemy = t.spawn(Vector2(32, 0))
	t.world.hp = 100
	t.world.hp -= t.skills.incoming_damage(enemy, "melee", 5000)
	t.check(t.world.hp == int(option(19512).Param2), "a lethal hit leaves HP 1, got %d" % t.world.hp)
	t.check(t.skills.incoming_damage(enemy, "melee", 5000) == 0 and t.world.active_skill_buffs.has("버닝 하트 (불사)"), "113522: nothing for 6 s")
	reload()
	t.check(t.skills.incoming_damage(enemy, "melee", 5000) == 0, "also after a save and a load")
	t.world.active_skill_buffs.erase("버닝 하트 (불사)")
	t.check(t.skills.incoming_damage(enemy, "melee", 5000) > 0, "and not again for 180 s")
	# 79552: BuffClass 74342 keeps a minimum HP for its 8 s.
	job("신성검사", ["세인트 카운터", "세인트 카운터(디바인)", "세인트 카운터(슈프림)"], "한손검")
	enemy = t.spawn(Vector2(32, 0))
	for blow: int in 2:
		t.world.hp = 100
		eventually(func() -> bool:
			t.world.hp -= t.skills.incoming_damage(enemy, "melee", 5000)
			return not t.skills.last_evaded)
		t.check(t.world.hp > 0, "슈퍼 아머 keeps a minimum HP at blow %d: %d" % [blow + 1, t.world.hp])
	for name: String in t.world.active_skill_buffs.keys(): t.world.active_skill_buffs.erase(name)
	t.world.hp = 100
	eventually(func() -> bool:
		t.world.hp -= t.skills.incoming_damage(enemy, "melee", 5000)
		return not t.skills.last_evaded)
	t.check(t.world.hp <= 0, "and not again for 45 s")
	t.world.hp = t.world._effective_max_hp()

func howl() -> void:
	job("광전사", ["하울"], "도끼")
	var enemy = t.spawn(Vector2(40, 0))
	t.check(t.cast("하울", enemy), "하울 starts")
	var hits: Array = [enemy.damage_hit_count]
	for i: int in 30:
		t.skills.invokes.tick(0.1)
		if enemy.damage_hit_count > hits[-1]: hits.append(enemy.damage_hit_count)
	var row: Dictionary = t.skills.invokes.reader.plate(114342)
	t.evidence["howl"] = hits
	t.check(hits[-1] >= int(ceilf(float(row.duration) / float(row.interval))) - 1 and hits.size() >= 3, "하울 hits every 0.8 s for 2.6 s: %s" % [hits])

	# 버서커(라이징) 114372, another plate: every 0.6 s for 2.6 s. A hit may
	# miss (about 1 in 20), so the most hits of 12 casts are counted.
	row = t.skills.invokes.reader.plate(114372)
	var last: int = 1 + floori(2.41 / float(row.interval))
	var most: int = 0
	var later: int = 0
	for turn: int in 12:
		job("광전사", ["하울", "버서커(라이징)"], "도끼")
		enemy = t.spawn(Vector2(40, 0))
		t.check(t.cast("하울", enemy), "하울(라이징) starts")
		for i: int in 24: t.skills.invokes.tick(0.1)
		most = maxi(most, enemy.damage_hit_count)
		var by_then: int = enemy.damage_hit_count
		for i: int in 30: t.skills.invokes.tick(0.1)
		later = maxi(later, enemy.damage_hit_count - by_then)
	t.check(most == last, "하울(라이징) hits %d times in 2.4 s: %d" % [last, most])
	t.check(later == 0, "and none after 2.6 s: %d" % later)

## 가이아(버닝 하트) 89702: 20000 more HP while it is on. 샤우팅 and 타이탄 스턴
## show the rows that hold their sprites. 데스페라도 61471: a potion is damage.
func berserker_rows() -> void:
	job("광전사", ["가이아", "버닝 하트"], "도끼")
	var world = t.world
	var full: int = world._effective_max_hp()
	world.hp = full
	t.check(t.cast("가이아"), "가이아 is cast")
	var buffs: Array = world.active_skill_buffs.values().filter(func(buff: Dictionary) -> bool: return float(buff.get("skill_stats", {}).get("hp", 0)) > 0.0)
	var added: int = int(t.original("BuffBonus", 344032))
	t.check(added == 20000 and buffs.size() == 1 and world._effective_max_hp() >= full + added, "%d more HP: %d, %d" % [added, full, world._effective_max_hp()])
	world.hp = world._effective_max_hp()
	for i: int in 51: world._tick_skill_buffs(0.1)
	t.check(world._effective_max_hp() == full and world.hp == full, "after 5 s both are back: %d / %d" % [world.hp, world._effective_max_hp()])
	job("광전사", ["가이아"], "도끼")
	full = world._effective_max_hp()
	t.check(t.cast("가이아") and world._effective_max_hp() == full, "not without 버닝 하트")
	job("광전사", ["타이탄 스턴", "샤우팅"], "도끼")
	draw(true)
	t.skills.trigger("on_kill", t.spawn(Vector2(40, 0)))
	t.check(world.active_skill_buffs.has("샤우팅"), "샤우팅 is on")
	t.check(t.cast("타이탄 스턴", t.spawn(Vector2(40, 0))), "타이탄 스턴 is cast")
	if rendering:
		for key: String in ["row_effect:74352:effect", "row_effect:49711:effect", "row_effect:52591:cast"]: t.check(seen(key) == 1, "%s once: %d" % [key, seen(key)])
	# 토마호크: 28375 flies to each of the four and 28377 explodes where it lands.
	job("광전사", ["토마호크"], "도끼")
	for i: int in 4: t.spawn(Vector2.from_angle(TAU * i / 4.0) * 200.0)
	t.world.selected_monster = null
	t.check(t.cast("토마호크"), "토마호크 is cast")
	if rendering: t.check(seen("thrown523") == 4 and seen("row_effect:115262:impact") == 4 and seen("row_effect:115262:effect") == 0, "four axes, four explosions: %s" % [t.skills.event_counts])
	draw(false)
	job("광전사", ["데스페라도"], "도끼")
	var b = preload("res://tests/skill_effects523/engine_b.gd").new()
	b.t = t
	var ai = b.ai_user(Vector2(40, 0))
	if ai == null: return
	for held: bool in [false, true]:
		ai.potions = 10
		ai.potion_cooldown = 0.0
		ai.hp = int(ai.max_hp / 2)
		if held: t.check(t.skills.status.modifier(ai, "source_potion_heal_decrease_raw") > 0.0 or hold_potions(ai), "데스페라도 is on it")
		var before: int = ai.hp
		var raw: float = ai.source_equipment_modifier("source_potion_heal_decrease_raw")
		t.check(ai.drink_potion() and (ai.hp > before if not held else ai.hp < before) and (raw == 1500000.0) == held, "%s: %d to %d" % ["데스페라도: the potion hurts" if held else "a potion heals", before, ai.hp])
	b.leave(ai)

func hold_potions(actor) -> bool:
	for i: int in 200:
		t.cast("데스페라도", actor)
		if t.skills.status.modifier(actor, "source_potion_heal_decrease_raw") > 0.0: return true
	return false

func urakan() -> void:
	job("뇌신", ["우라칸"], "창")
	var enemy = t.spawn(Vector2(40, 0))
	t.check(t.cast("우라칸", enemy), "우라칸 starts")
	var first: int = enemy.damage_hit_count
	t.pass_time(5.9)
	var plate: int = enemy.damage_hit_count - first
	t.check(plate >= 11 and plate <= 11, "107203 every 0.5 s for 5.8 s: %d more hits" % plate)
	var buff: Dictionary = t.world.active_skill_buffs.get("우라칸", {})
	buff["remaining"] = 0.05
	t.world._tick_skill_buffs(0.1)
	t.check(enemy.damage_hit_count == first + plate + 1, "107233 when it runs out")

func saint_cast_effects() -> void:
	job("신성검사", ["세인트 소드 마스터리"], "한손검")
	var enemy = t.spawn(Vector2(32, 0))
	for i: int in 400: t.attack(enemy)
	near(seen("invoke_effect:24745"), odds(58441, 1961, 90), 400, "세인트 소드 마스터리 shows 24745 when it fires")

func rune() -> void:
	job("마검사", ["룬 마스터리"], "마검")
	t.skills.stacks["engine_c"] = {"count":1, "stats":{"lfe":20.0}, "remaining":1000.0}
	var lfe: float = t.skills.stat("lfe")
	t.check(lfe >= 20.0, "LFE %s" % lfe)
	t.check(t.skills.invokes.of("flat_damage").size() == 1, "룬 마스터리 17122")
	var added: int = t.skills.outgoing_damage(1000, t.skills.attack_context("melee", false, true)) - 1000
	t.check(added == int(lfe * 0.25), "LFE %s × 0.25 = %d" % [lfe, added])
	job("마검사", ["룬 마스터리", "룬 마스터리(에이스)"], "마검")
	added = t.skills.outgoing_damage(1000, t.skills.attack_context("melee", false, true)) - 1000
	t.check(added == int(t.skills.stat("lfe") * 1.0), "에이스 × 1 replaces it: %d" % added)
	var picked: Dictionary = EFFECT.select_invoke_effect(option(17142), "AttackerEffectSpriteGroupID", {"sprite_group_turn":0})
	t.check(not str(picked.get("reason", picked.get("error", ""))).contains("table_not_supported"), "the group table of its pictures (26347, 26453) is read: %s" % [picked])
	t.skills.stacks.erase("engine_c")
	# 샌드 스톰: every enemy within 3 cells, 에테르 결정체 3.
	job("마검사", ["샌드 스톰"], "마검")
	var enemies: Array = [t.spawn(Vector2(32, 0)), t.spawn(Vector2(-60, 0)), t.spawn(Vector2(300, 0))]
	t.world.inventory["에테르 결정체"] = 300
	eventually(func() -> bool:
		t.attack(enemies[0])
		return seen("invoke:17342") > 0)
	t.check(int(t.world.inventory["에테르 결정체"]) == 300 - int(option(17342).MaterialAmount), "샌드 스톰 pays 3")
	t.check(enemies[1].hp < enemies[1].max_hp and enemies[2].hp == enemies[2].max_hp, "and hits its area")
	# 슈퍼 소닉: ON or OFF, never both; ON unless the player switched it.
	job("마검사", ["소닉 블레이드", "슈퍼 소닉"], "마검")
	enemies = [t.spawn(Vector2(32, 0)), t.spawn(Vector2(64, 0)), t.spawn(Vector2(96, 0))]
	t.world.inventory["에테르 결정체"] = 100000
	for i: int in 400: t.attack(enemies[0])
	near(seen("invoke:16982") + seen("invoke:16992"), odds(79062, 16982), 400, "슈퍼 소닉 once at 18%")
	t.check(seen("invoke:16992") == 0 and enemies[1].hp < enemies[1].max_hp, "ON chains to the next enemy")
	t.world.inventory.erase("에테르 결정체")
	var chained: int = seen("invoke:16982")
	for i: int in 200: t.attack(enemies[0])
	t.check(seen("invoke:16992") == 0 and seen("invoke:16982") == chained, "ON without the material: neither (79062 removes 79072)")
	switch("슈퍼 소닉", false)
	for i: int in 400: t.attack(enemies[0])
	near(seen("invoke:16992"), odds(79072, 16992), 400, "OFF strikes once, free")
	t.check(seen("invoke:16982") == chained, "and never chains")

func lunatic_and_double() -> void:
	job("다크엘프", ["더블 브레이크"], "이도류")
	t.cast("더블 브레이크")
	t.skills.invokes.of("weapon_scale")
	var doubled: int = 0
	for i: int in 2000:
		if t.skills.invokes.weapon_damage(100, 20) == 100 + int(120 * (option(701).Param1 / 1000000.0 - 1.0)): doubled += 1
	near(doubled, odds(21593, 701, 90), 2000, "더블 브레이크 doubles the weapon damage")
	for weapon: String in ["이도류", "활", "단검"]:
		job("다크엘프", ["더블 브레이크"], weapon)
		t.cast("더블 브레이크")
		var scaled: int = range(4000).filter(func(_i: int) -> bool: return t.skills.outgoing_damage(1000, t.skills.attack_context("ranged" if weapon == "활" else "melee", false, true)) != 1000).size()
		t.check(t.world.active_skill_buffs.has("더블 브레이크") and scaled == 0, "더블 브레이크 with %s: no scale of the whole hit, %d" % [weapon, scaled])
		if weapon != "이도류": t.check(t.skills.invokes.of("weapon_scale").is_empty(), "and none of the weapon damage (group 23)")
	# 701 BySpellAttack false: a normal attack, never the weapon roll of a skill.
	job("다크엘프", ["더블 브레이크", "루나틱"], "이도류")
	t.world.equipped_items.weapon.merge({"small_damage":50, "large_damage":50}, true)
	t.world._invalidate_equipment_static()
	t.cast("더블 브레이크")
	var enemy = t.spawn(Vector2(32, 0))
	for kind: String in ["normal", "skill"]:
		var scales: int = 0
		for i: int in 2000:
			t.skills.invokes.fired.clear()
			if kind == "normal": t.world._normal_hit_damage_roll(enemy, "melee", {}, 0, true)
			else: t.skills._roll_skill_damage({"source523_weapon_based":true, "attack_type":"melee", "power":0}, enemy)
			if t.skills.invokes.fired.has(701): scales += 1
		if kind == "normal": near(scales, odds(21593, 701, 90), 2000, "더블 브레이크 on a normal attack")
		else: t.check(scales == 0, "and never on a skill: %d" % scales)
	t.skills.invokes.fired.clear()
	job("다크엘프", ["루나틱"], "이도류")
	var added: Dictionary = t.skills.invokes.reinforced()
	t.check(int(added.get(681, {}).get("raw", 0)) == 50000 and int(added.get(741, {}).get("raw", 0)) == 50000, "루나틱 adds 5%% to the weapon options 681 and 741: %s" % [added])

func brave_mental() -> void:
	job("군주", ["브레이브 멘탈", "브레이브 멘탈(마스터)"], "한손검")
	var total: float = 0.0
	for i: int in 4000: total += t.skills.outgoing_damage(1000, t.skills.attack_context("melee", false, true)) / 1000.0
	t.check(absf(total / 4000.0 - (1.0 + 0.35 * 3.0)) < 0.09, "마스터 alone: %.3f, original 2.05" % (total / 4000.0))
	job("군주", ["브레이브 멘탈"], "한손검")
	var enemy = t.spawn(Vector2(32, 0))
	for i: int in 300: t.attack(enemy)
	near(seen("invoke_effect:27184"), odds(10632, 841), 300, "브레이브 멘탈 shows 27184")

func grim_reaper() -> void:
	job("사신", ["그림리퍼"], "낫")
	var enemy = t.spawn(Vector2(32, 0))
	t.skills.invokes.struck = enemy
	t.skills.invokes.of("amplify_stat")
	var fired: int = 0
	var wanted: float = 3.0 + float(t.world._effective_attribute("DTH")) * 0.05
	for i: int in 3000:
		var got: Array = t.skills.invokes.stat_multiplier(t.skills.attack_context("melee", false, true))
		if int(got[1]) == 16653 and is_equal_approx(float(got[0]), wanted): fired += 1
	near(fired, odds(77663, 16653), 3000, "그림 리퍼 at 3 + DTH × 0.05")
	enemy.global_position = t.world.player.global_position + Vector2(400, 0)
	var far: bool = range(300).any(func(_i: int) -> bool: return int(t.skills.invokes.stat_multiplier(t.skills.attack_context("melee", false, true))[1]) != 0)
	t.check(not far, "within 3 cells")

func aqua_arrow() -> void:
	job("요정", ["이글 아이", "이글 아이(스피릿)"], "활")
	t.skills.invokes.of("heal_scale")
	var fired: int = 0
	for i: int in 2000:
		if t.skills.invokes.heal_scale() == option(13121).Param1 / 1000000.0: fired += 1
	near(fired, odds(58523, 13121, 1), 2000, "이글 아이(스피릿) doubles the 아쿠아 애로우 heal")

func magic_mirror() -> void:
	job("신성검사", ["매직 미러"], "한손검")
	var enemy = t.spawn(Vector2(64, 0))
	var other = t.spawn(Vector2(-64, 0))
	t.success_rate("매직 미러", 0.65, 200, func() -> bool:
		t.skills.invokes.contract = {}
		t.world.mp = 1000
		t.cast("매직 미러", enemy)
		return not t.skills.invokes.contract.is_empty())
	# 41641 SpellHitProbabilityByLevel: 5 %p for each level above the target.
	enemy.monster_level = int(t.world.level) - 4
	t.success_rate("매직 미러, 4 levels above", 0.85, 200, func() -> bool:
		t.skills.invokes.contract = {}
		t.world.mp = 1000
		t.cast("매직 미러", enemy)
		return not t.skills.invokes.contract.is_empty())
	eventually(func() -> bool:
		t.world.mp = 1000
		t.cast("매직 미러", enemy)
		return not t.skills.invokes.contract.is_empty())
	var before: int = enemy.hp
	var taken: int = t.skills.incoming_damage(enemy, "magic", 1000)
	t.check(taken == 700 and before - enemy.hp == 300, "30%% less, 30%% back: took %d, returned %d" % [taken, before - enemy.hp])
	t.check(t.skills.incoming_damage(other, "magic", 1000) == 1000, "that enemy only")
	t.pass_time(7.1)
	t.check(t.skills.incoming_damage(enemy, "magic", 1000) == 1000, "for 7 s")

## 도펠겡어 킹 and 매직 미러 are cast by hand only (IsAuto false): no AUTO by
## registration, by the pull or from an older save; the detail names the cost.
func hand_only() -> void:
	for id: int in [67191, 88912, 41641]: t.check(t.SOURCE.row("SpellClass", id).IsAuto == false, "%d is for the hand" % id)
	var world: Node = t.world
	var slots: Array = world.quickslots.duplicate(true)
	for row: Array in [["신성검사", "매직 미러", "명예 코인", 12], ["암흑기사", "도펠겡어 킹", "흑마법 결정체", 4]]:
		var name: String = row[1]
		job(row[0], [name], "한손검")
		var skill: Dictionary = t.record(name)
		var enemy = t.spawn(Vector2(64, 0))
		world.selected_monster = enemy
		world.inventory[row[2]] = 1000
		t.check(int(t.SOURCE.row("SpellClass", 41641 if name == "매직 미러" else 88912).SpellMaterialItemAmount) == row[3], "%s: the original amount" % name)
		var text: String = DETAIL.description(skill, t.resolved(name)) + str(DETAIL.readout(skill, t.resolved(name)))
		t.check(text.contains("%s %d개" % [row[2], row[3]]), "%s: its detail names %s %d개" % [name, row[2], row[3]])
		t.check(world._quickslot_registration_error("skill", name).is_empty() and world._quickslot_registration_error("skill_auto", name) == "자동사용을 지원하지 않는 스킬입니다", "%s: a slot takes it, AUTO not" % name)
		world._on_quickslot_assignment_requested(0, "skill", name)
		world._on_quickslot_edit_requested("auto_on", 0, -1)
		t.check(not bool(world.quickslots[0].get("auto", false)) and world.hud.message_label.text.begins_with("자동사용을 지원하지 않는"), "%s: the pull is refused: %s" % [name, world.hud.message_label.text])
		# The mark of an older save.
		world.quickslots[0]["auto"] = true
		world.auto_buff_check_timer = 0.0
		var cast: bool = world._run_auto_buff_quickslots(1.0) or world._run_auto_area_quickslots() or world._run_auto_combat_quickslots()
		t.check(not cast and not t.skills.auto_wants(skill, enemy) and world.pending_attack.is_empty() and not world.active_skill_buffs.has(name) and int(world.inventory[row[2]]) == 1000, "%s: AUTO never casts it" % name)
		world._update_job_skillbar() # as a load does
		t.check(world.quickslots[0].get("skill_id") == skill.id and world.quickslots[0].auto == false and not bool(world.effective_quickslots()[0].auto), "%s: the slot stays, its AUTO mark goes" % name)
		t.check(t.cast(name, enemy), "%s: by hand it is cast" % name)
		world.active_skill_buffs.clear()
		# One too few: said, nothing used and nothing started.
		world.inventory[row[2]] = row[3] - 1
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0
		world.pending_attack.clear()
		world.hud.message_label.text = ""
		var mp: int = world.mp
		t.check(not t.skills.cast(skill, true) and world.hud.message_label.text.begins_with(row[2]) and world.hud.message_label.text.contains("부족"), "%s: refused with %d: %s" % [name, row[3] - 1, world.hud.message_label.text])
		t.check(world.mp == mp and int(world.inventory[row[2]]) == row[3] - 1 and world.active_skill_buffs.is_empty() and world.pending_attack.is_empty() and t.reuse(name) == 0.0, "%s: and nothing is used" % name)
	world.selected_monster = null
	world.quickslots = slots

func counter_magic() -> void:
	job("요정", ["카운터 매직"], "활")
	var enemy = t.spawn(Vector2(64, 0))
	t.check(t.cast("카운터 매직"), "카운터 매직 starts")
	var hit: Callable = func(spell: Dictionary) -> bool:
		t.world.hp = t.world._effective_max_hp()
		var held: bool = t.world.active_skill_buffs.has("카운터 매직")
		for i: int in 200:
			t.world._on_player_hit(enemy, 50, "magic", not spell.is_empty(), "", spell)
			if t.world.hp < t.world._effective_max_hp(): return true
			if held and not t.world.active_skill_buffs.has("카운터 매직"): return false
		return false
	t.check(hit.call({"ID":1, "IsPierceCounterMagic":true}) and t.world.active_skill_buffs.has("카운터 매직"), "a piercing spell passes and leaves it")
	t.check(not hit.call({}) and not t.world.active_skill_buffs.has("카운터 매직"), "any other is cancelled once")
	t.check(t.world.hud.log_history.has("카운터 매직: 마법 1회 무효화"), "and the player is told")
	t.check(hit.call({}), "the next one hurts")

func enemy_counters() -> void:
	job("기사", ["블로우 어택"], "양손검")
	var ids: Array = t.skills.hit_stats().keys().filter(func(key: String) -> bool: return key.begins_with("counterIgnore"))
	var id: int = int(str(ids[0]).trim_prefix("counterIgnore")) if t.check(not ids.is_empty(), "블로우 어택 has a counter it passes") else 0
	var passed: int = 0
	for i: int in 3000:
		if t.skills.counter_avoided(id): passed += 1
	near(passed, t.skills.hit_stat("counterIgnore%d" % id) / 100.0, 3000, "블로우 어택 passes counter %d" % id)
	job("다크엘프", ["루시퍼"], "이도류")
	t.check(is_equal_approx(t.skills.counter_damage_left(), 0.85), "루시퍼 takes 15% less of a counter")
	job("신성검사", ["세인트 카운터"], "한손검")
	t.check(t.skills.counter_damage_left() == 0.0, "세인트 카운터 takes none")

func imperial_master() -> void:
	job("군주", ["임페리얼 아머", "임페리얼 아머(마스터)"], "한손검")
	var near_one = t.spawn(Vector2(60, 0))
	var far = t.spawn(Vector2(200, 0))
	near_one.poison_resistance = 0
	t.cast("임페리얼 아머")
	var switch: Dictionary = t.record("임페리얼 아머(마스터)")
	t.check(switch.has("switch523") and not t.skills.original_procs.is_on(str(switch.id)), "the area starts OFF")
	near(received(near_one, "melee"), odds(55661, 15628), 2000, "임페리얼 아머(마스터) melee, OFF")
	t.check(t.skills.stat("dg") >= 20.0 and not near_one.is_poisoned(), "OFF: its armour, no area")
	t.world.skill_cooldowns.clear()
	t.world.skill_global_cooldown = 0.0
	t.check(t.skills.cast(switch, true) and t.skills.original_procs.is_on(str(switch.id)), "switched ON: " + t.world.hud.message_label.text)
	near(received(near_one, "melee"), odds(55661, 15628), 2000, "임페리얼 아머(마스터) melee, ON")
	t.check(near_one.is_poisoned() and not far.is_poisoned(), "ON: 103661 poisons within 2 cells")
	t.skills.toggles.clear()

func upkeep() -> void:
	job("암흑기사", ["도펠겡어 킹"], "한손검")
	t.world.inventory["흑마법 결정체"] = 500
	t.check(t.cast("도펠겡어 킹"), "도펠겡어 킹 starts")
	var stones: int = int(t.world.inventory["흑마법 결정체"])
	t.pass_time(3.05)
	t.check(stones - int(t.world.inventory["흑마법 결정체"]) == 3 * 4, "4 흑마법 결정체 a second: %d" % (stones - int(t.world.inventory["흑마법 결정체"])))
	# 석화 / 기절: no item is used by hand, the seconds go on and the buff stays.
	t.world.patch523_npc_spells.player_buffs[-1] = {"id":-1, "remaining":60.0, "values":{"CannotUseItem":1}, "kind":""}
	t.check(t.world.patch523_npc_spells.blocks("CannotUseItem"), "no item can be used")
	stones = int(t.world.inventory["흑마법 결정체"])
	t.pass_time(2.0)
	t.world.patch523_npc_spells.player_buffs.erase(-1)
	t.check(t.world.active_skill_buffs.has("도펠겡어 킹") and stones - int(t.world.inventory["흑마법 결정체"]) == 2 * 4, "도펠겡어 킹 stays on while no item can be used: %d" % (stones - int(t.world.inventory["흑마법 결정체"])))
	t.world.inventory["흑마법 결정체"] = 3
	t.world.hud.message_label.text = ""
	t.pass_time(1.0)
	t.check(not t.world.active_skill_buffs.has("도펠겡어 킹") and int(t.world.inventory["흑마법 결정체"]) == 3, "it ends when they run out")
	t.check(t.world.hud.message_label.text == "도펠겡어 킹 OFF · 흑마법 결정체가 부족합니다.", "and says so: " + t.world.hud.message_label.text)
	t.world.hud.message_label.text = ""
	t.pass_time(3.0)
	t.check(t.world.hud.message_label.text.is_empty(), "once")
	job("신성검사", ["인카네이션"], "한손검")
	t.world.inventory["신성석"] = 0
	t.check(not t.skills.auto_wants(t.record("인카네이션")), "AUTO does not cast 인카네이션 for less than a second")
	t.world.inventory["신성석"] = 1
	t.check(t.skills.auto_wants(t.record("인카네이션")), "with one second's worth it does")
	incarnation_without_stones()
	job("다크엘프", ["쉐도우 하이딩"], "이도류")
	t.cast("쉐도우 하이딩")
	t.world.mp = 1000
	t.pass_time(2.05)
	t.check(1000 - t.world.mp == 2 * maxi(15, int(t.world._effective_max_mp() * 0.01)), "쉐도우 하이딩: 1%% of the maximum MP a second, at least 15: %d" % (1000 - t.world.mp))

## The seconds paid from an original receipted stack (흑마법 결정체 124652): its
## count and its ledger go down together, nothing else in the bag is touched.
func original_stack_pays() -> void:
	var world: Node = t.world
	job("암흑기사", ["도펠겡어 킹"], "한손검")
	var kept: Array = [world.inventory, world.item_instances, world.consumable_service.export_state()]
	var staged: Dictionary = INVENTORY.stage(world, [{"item_class_id":124652, "amount":22, "bless_raw":1, "enchant":0}, {"item_class_id":302, "amount":1, "bless_raw":1, "enchant":0}], {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"})
	if not t.check(staged.get("ok", false), "an original stack: %s" % staged.get("reason", "")): return
	world.inventory = staged.overrides.inventory
	world.item_instances = staged.overrides.item_instances
	if staged.overrides.has("consumable_state"): world.consumable_service.import_state(staged.overrides.consumable_state)
	for key: String in world.inventory.keys(): if key == "흑마법 결정체": world.inventory.erase(key)
	var uid: String = str(world.item_instances.keys().filter(func(id: String) -> bool: return int(world.item_instances[id].get("record", {}).get("source_item_class_id", world.item_instances[id].get("source_native_stack_receipt", {}).get("source_item_class_id", 0))) == 124652)[0])
	var bag: String = str(world.item_instances[uid].name)
	var before: Dictionary = world.item_instances.duplicate(true)
	t.skills.apply_buff(t.resolved("도펠겡어 킹"))
	t.pass_time(3.05)
	t.check(int(world.inventory.get(bag, 0)) == 10 and int(STACK.proof(world, uid).get("remaining", 0)) == 10, "three seconds: %s left, proven %s" % [world.inventory.get(bag, 0), STACK.proof(world, uid).get("remaining")])
	t.check(before.keys().all(func(id: String) -> bool: return id == uid or world.item_instances.get(id) == before[id]), "the other items are as they were")
	t.check(STACK.override_error(world, {"inventory":world.inventory, "item_instances":world.item_instances, "consumable_state":world.consumable_service.export_state()}).is_empty(), "and the save would take it")
	t.pass_time(3.0)
	t.check(not world.active_skill_buffs.has("도펠겡어 킹") and int(world.inventory.get(bag, 0)) == 2, "with 2 left it ends: %s" % world.inventory.get(bag, 0))
	world.active_skill_buffs.clear()
	world.inventory = kept[0]
	world.item_instances = kept[1]
	world.consumable_service.import_state(kept[2])

## The seconds over several stacks: two original ones and a plain one, one of them
## locked, down to the last unit. Counted each second, nothing is lost or made.
func several_stacks_pay() -> void:
	var world: Node = t.world
	for case: Array in [["암흑기사", "도펠겡어 킹", 124652, "흑마법 결정체", 4], ["신성검사", "인카네이션", 0, "신성석", 1]]:
		var name: String = case[1]
		var plain: String = case[3]
		job(case[0], [name], "한손검")
		var item: int = case[2] if case[2] > 0 else int(t.catalog.source523.bindings.material_inventory_keys.values().filter(func(row: Dictionary) -> bool: return str(row.inventory_key) == plain)[0].native_item_id)
		var kept: Array = [world.inventory, world.item_instances, world.consumable_service.export_state(), world.ui_preferences.get("item_locks", {}).duplicate()]
		world.inventory = {}
		world.item_instances = {}
		var origin: Dictionary = {"kind":"twilight_debug_catalog", "initial_level_origin":"twilight_debug_default_zero"}
		var each: int = int(case[4])
		var granted: bool = true
		for amount: int in [each * 2 + 1, each * 3 - 1]: # one second falls across both
			var staged: Dictionary = INVENTORY.stage(world, [{"item_class_id":item, "amount":amount, "bless_raw":1, "enchant":0}], origin)
			if not staged.get("ok", false): granted = false; t.evidence["several stacks " + name] = staged; break
			world.inventory = staged.overrides.inventory
			world.item_instances = staged.overrides.item_instances
			if staged.overrides.has("consumable_state"): world.consumable_service.import_state(staged.overrides.consumable_state)
		var left := func() -> Array:
			var stacks: Array = world.item_instances.keys().map(func(uid: String) -> int: return int(STACK.proof(world, uid).get("remaining", -1)))
			stacks.sort()
			return [int(world.inventory.get(plain, 0)), stacks, world.inventory.keys().filter(func(key: String) -> bool: return key != plain).reduce(func(sum: int, key: String) -> int: return sum + int(world.inventory[key]), 0)]
		var usable: Array = left.call()
		t.evidence["several stacks " + name] = [granted, usable]
		if t.check(granted and usable[1].size() == 2, "%s: two original stacks: %s" % [name, usable]):
			# One second's worth of plain ones beside them.
			world.inventory[plain] = each
			var total: int = each + int(usable[2])
			t.skills.apply_buff(t.resolved(name))
			for second: int in total / each:
				t.pass_time(1.0 if second > 0 else 1.05)
				total -= each
				var now: Array = left.call()
				t.check(int(now[0]) + int(now[2]) == total and int(now[2]) == now[1].reduce(func(sum: int, count: int) -> int: return sum + count, 0), "%s second %d: %d left, the bag and the ledgers agree: %s" % [name, second + 1, total, now])
			t.check(world.active_skill_buffs.has(name), "%s: on to the last unit" % name)
			t.pass_time(1.0)
			t.check(not world.active_skill_buffs.has(name) and left.call() == [0, [], 0], "%s ends when nothing is left: %s" % [name, left.call()])
			# A locked stack is not touched, not even in part.
			var again: Dictionary = INVENTORY.stage(world, [{"item_class_id":item, "amount":each * 5, "bless_raw":1, "enchant":0}], origin)
			world.inventory = again.overrides.inventory
			world.item_instances = again.overrides.item_instances
			if again.overrides.has("consumable_state"): world.consumable_service.import_state(again.overrides.consumable_state)
			var bag: String = str(world.item_instances.values()[0].name)
			world.inventory[plain] = each
			world.ui_preferences.get_or_add("item_locks", {})[bag] = true
			t.skills.apply_buff(t.resolved(name))
			t.pass_time(2.1)
			t.check(not world.active_skill_buffs.has(name) and left.call() == [0, [each * 5], each * 5], "%s: the open unit pays one second, the locked stack stays whole: %s" % [name, left.call()])
		world.active_skill_buffs.clear()
		world.inventory = kept[0]
		world.item_instances = kept[1]
		world.consumable_service.import_state(kept[2])
		world.ui_preferences["item_locks"] = kept[3]

## A material behind the bag's lock pays nothing, whatever asks for it: a press,
## AUTO, each second of a buff, a proc, a switched aura. The reason is the lock.
func locked_materials() -> void:
	var world: Node = t.world
	var locks: Dictionary = world.ui_preferences.get_or_add("item_locks", {})
	var kept: Dictionary = locks.duplicate()
	var said: Callable = func(item: String) -> bool: return world.hud.message_label.text.ends_with("%s 아이템이 잠겨있어 진행 되지 않습니다. 잠금을 풀고 재시도 해주세요." % item)
	# A press, and AUTO's look at the slot.
	job("광전사", ["하울"], "도끼")
	var enemy = t.spawn(Vector2(32, 0))
	for lock: bool in [true, false]:
		locks.clear()
		if lock: locks["인장석"] = true
		world.inventory["인장석"] = 100
		world.hud.message_label.text = ""
		t.check(t.cast("하울", enemy) != lock and int(world.inventory["인장석"]) == (100 if lock else 85), "%s 인장석: %d left" % ["locked" if lock else "open", world.inventory["인장석"]])
		if lock: t.check(said.call("인장석"), "the press says why: " + world.hud.message_label.text)
		world.skill_cooldowns.clear()
		world.skill_global_cooldown = 0
		world.pending_attack.clear()
		world.hud.message_label.text = ""
		t.check(t.skills.ready(t.record("하울"), false, true, true) != lock and said.call("인장석") == lock, "AUTO passes it by and says so: " + world.hud.message_label.text)
		world.hud.message_label.text = ""
		t.skills.ready(t.record("하울"), false, true, true)
		t.check(world.hud.message_label.text.is_empty(), "once in 30 s")
	# Another stack of the same material still pays.
	locks["인장석"] = true
	var other: Array = t.skills.Catalog.SOURCE523.inventory_keys(t.resolved("하울"), "인장석").filter(func(key: String) -> bool: return key != "인장석")
	if not other.is_empty():
		world.inventory[other[0]] = 50
		t.check(t.cast("하울", enemy) and int(world.inventory["인장석"]) == 85 and int(world.inventory[other[0]]) == 35, "the open %s pays in its place" % other[0])
		world.inventory.erase(other[0])
	world.inventory["인장석"] = 0
	t.cast("하울")
	world.inventory["인장석"] = 0
	t.check(str(t.skills.material_plan(t.resolved("하울")).reason) == "인장석이 부족합니다.", "none at all is a shortage: " + str(t.skills.material_plan(t.resolved("하울")).reason))
	# Each second of a buff.
	locks.clear()
	job("암흑기사", ["도펠겡어 킹"], "한손검")
	world.inventory["흑마법 결정체"] = 500
	t.cast("도펠겡어 킹")
	locks["흑마법 결정체"] = true
	var left: int = int(world.inventory["흑마법 결정체"])
	world.hud.message_label.text = ""
	t.pass_time(2.0)
	t.check(not world.active_skill_buffs.has("도펠겡어 킹") and int(world.inventory["흑마법 결정체"]) == left and said.call("흑마법 결정체"), "도펠겡어 킹 ends: " + world.hud.message_label.text)
	# A proc of a normal attack, and an aura that comes by itself.
	for entry: Array in [["세라핌", "invoke:20774"], ["세인트 크로스", "invoke:14142"]]:
		locks.clear()
		job("신성검사", [entry[0]], "한손검")
		switch(entry[0], true)
		enemy = t.spawn(Vector2(32, 0))
		world.inventory["신성석"] = 500
		locks["신성석"] = true
		world.hud.message_label.text = ""
		for i: int in 300: t.attack(enemy, "melee", true)
		wait(13.0)
		t.check(seen(entry[1]) == 0 and int(world.inventory["신성석"]) == 500 and said.call("신성석"), "%s pays none: %d, %s" % [entry[0], world.inventory["신성석"], world.hud.message_label.text])
		locks.clear()
		for i: int in 300: t.attack(enemy, "melee", true)
		wait(13.0)
		t.check(seen(entry[1]) > 0 and int(world.inventory["신성석"]) < 500, "%s again once it is open" % entry[0])
	# Arrows and bullets go on, as for a normal attack.
	locks["화살"] = true
	world.inventory["화살"] = 50
	t.check(t.skills.material_plan({"id":"arrow", "items":{"화살":3}}) == {"reason":"", "spent":{"화살":3}, "physical_ammo":{}, "physical_materials":[]}, "locked arrows are still shot: %s" % t.skills.material_plan({"id":"arrow", "items":{"화살":3}}))
	locks.clear()
	locks.merge(kept)

## Pressed without the 신성석 of its first second it says so and starts nothing;
## AUTO goes on to the next slot.
func incarnation_without_stones() -> void:
	var world: Node = t.world
	var skill: Dictionary = t.record("인카네이션")
	t.check(int(t.SOURCE.row("SpellClass", 79442).SpellMaterialItemAmount) == 1, "79442 takes one a second")
	world.inventory["신성석"] = 0
	world.mp = world._effective_max_mp()
	world.skill_global_cooldown = 0
	world.skill_cooldowns.clear()
	world.hud.message_label.text = ""
	t.check(not t.skills.cast(skill, true) and world.hud.message_label.text == "신성석이 부족합니다.", "인카네이션 is refused: " + world.hud.message_label.text)
	t.check(world.active_skill_buffs.is_empty() and world.mp == world._effective_max_mp() and t.reuse("인카네이션") == 0.0, "and nothing is used")
	var next: Dictionary = {}
	for record: Dictionary in t.catalog.records:
		if not next.is_empty() or not t.catalog.permitted(record) or record.id == skill.id or not world._is_buff_skill(record): continue
		t.catalog.learned[str(record.id)] = 1
		t.catalog.revision += 1
		if t.resolved(str(record.id)).get("items", {}).is_empty() and t.skills.auto_wants(record): next = record
		else: t.catalog.learned.erase(str(record.id))
	t.catalog.revision += 1
	if not t.check(not next.is_empty(), "another buff for AUTO"): return
	var slots: Array = world.quickslots.duplicate(true)
	world.quickslots[0] = {"kind":"skill", "id":"인카네이션", "skill_id":str(skill.id), "auto":true}
	world.quickslots[1] = {"kind":"skill", "id":str(next.name), "skill_id":str(next.id), "auto":true}
	world.hud.message_label.text = ""
	world.auto_buff_check_timer = 0.0
	t.check(world._run_auto_buff_quickslots(1.0) and world.active_skill_buffs.has(str(next.name)) and not world.active_skill_buffs.has("인카네이션"), "AUTO casts %s behind it" % next.name)
	t.check(not world.hud.message_label.text.contains("신성석"), "without a word: " + world.hud.message_label.text)
	world.quickslots = slots
	world.active_skill_buffs.clear()

## A save and a load as the game does them (JSON).
func reload() -> void:
	var saved: Dictionary = JSON.parse_string(JSON.stringify({"buffs":t.world.active_skill_buffs, "skills":t.skills.export_state()}))
	t.world.active_skill_buffs = saved.buffs
	t.skills.import_state(saved.skills)

## A second of a buff costs the same after a load, also from a save made
## before the buff kept its own upkeep.
func upkeep_after_load() -> void:
	for row: Array in [["신성검사", "인카네이션", "한손검", "신성석"], ["암흑기사", "도펠겡어 킹", "한손검", "흑마법 결정체"], ["다크엘프", "쉐도우 하이딩", "이도류", "신성석"]]:
		job(row[0], [row[1]], row[2])
		var spent: Array = []
		for state: String in ["cast", "loaded", "loaded from an old save"]:
			t.world.inventory[row[3]] = 1000
			t.skills.apply_buff(t.resolved(row[1]))
			var buff: Dictionary = t.world.active_skill_buffs[row[1]]
			if state.ends_with("old save"):
				for key: String in ["upkeep_items", "upkeep_clock", "drain_mp_min", "expire_spell"]: buff.erase(key)
				if t.resolved(row[1]).has("reference_pulse"): buff["reference_pulse"] = t.resolved(row[1]).reference_pulse
			if state != "cast": reload()
			t.world.mp = t.world._effective_max_mp()
			t.pass_time(5.05)
			spent.append([1000 - int(t.world.inventory[row[3]]), t.world._effective_max_mp() - t.world.mp])
			t.check(t.world.active_skill_buffs.has(row[1]), "%s stays on: %s" % [row[1], state])
			t.world.active_skill_buffs.clear()
		t.check(int(spent[0][0]) + int(spent[0][1]) > 0 and spent[1] == spent[0] and spent[2] == spent[0], "%s costs the same after a load: %s" % [row[1], spent])

func recovery() -> void:
	draw(true)
	job("기사", ["클리어"], "한손검")
	t.world.hp = 500
	t.check(t.cast("클리어"), "클리어")
	shows("클리어", [66431, 66692])
	job("총사", ["마나 체인지"], "총")
	t.world.mp = 10
	t.cast("마나 체인지")
	shows("마나 체인지", [18304])
	draw(false)

func shows(name: String, rows: Array) -> void:
	var asked: Array = t.skills.invokes.reader.self_rows(t.skills.invokes.current_spell(str(t.record(name).id))).map(func(row: Dictionary) -> int: return int(row.ID))
	t.check(rows.all(func(id: int) -> bool: return asked.has(id)), "%s asks for %s: %s" % [name, rows, asked])
	if rendering: t.check(rows.all(func(id: int) -> bool: return seen("row_effect:%d:effect" % id) == 1), "%s shows each of %s once" % [name, rows])

func waves() -> void:
	job("요정", ["사이클론"], "활")
	var enemy = t.spawn(Vector2(64, 0))
	t.skills.toggles[str(t.record("사이클론").id)] = true
	t.world.inventory["정령옥"] = 100000
	draw(true)
	for i: int in 500:
		t.attack(enemy, "ranged")
		if seen("row_effect:120512:effect") + seen("row_effect:120462:effect") > 0: break
	if rendering: t.check(seen("row_effect:120512:effect") + seen("row_effect:120462:effect") == 1, "사이클론's first hit shows its own row once")
	draw(false)
	# 발라카스 65051 (needs its own awakening): the burn, then 87908.
	var burn: Array = t.skills.invokes.reader.nodes(65051)
	t.check(burn.size() == 2 and burn[0].status == "poison" and int(burn[0].tick_damage) == 300 and int(burn[1].spell_id) == 87908, "the burn and its extra hit both run: %s" % [burn])

func triple_spirit() -> void:
	job("요정", ["트리플 애로우", "트리플 애로우(스피릿)"], "활")
	var progression = t.skills.progression
	var reader = t.skills.invokes.reader
	var buff: Dictionary = progression.cast_buff(t.SOURCE.row("SpellClass", 77761), t.catalog.source523.spell_rows(77761), {})
	t.check(bool(buff.active) and is_equal_approx(float(buff.scale), option(13021).Param1 / 1000000.0) and int(buff.attacks) == 4, "77761's buff: × 1.5 for four attacks: %s" % [buff])
	progression.attack_buff = buff.merged({"left":4})
	var scales: Array = []
	for i: int in 5:
		progression.consume_attack_buff("ranged")
		scales.append(t.skills.after_reduction_multiplier(t.skills.attack_context("ranged", false, true)))
	t.check(scales == [1.5, 1.5, 1.5, 1.5, 1.0], "and it ends: %s" % [scales])

func proc_choices() -> void:
	# The PC and monster options of one skill stay apart.
	job("신성검사", ["세라핌"], "한손검")
	switch("세라핌", true)
	var enemy = t.spawn(Vector2(32, 0))
	t.world.inventory["신성석"] = 100000
	for i: int in 400: t.attack(enemy)
	near(seen("invoke:20774"), odds(91594, 20774), 400, "세라핌 on a monster")
	t.check(seen("invoke:20784") == 0, "its PC option waits for a PC")

## 세라핌 20774 takes 2 신성석: without them only the wings stay away.
func seraphim_without_stones() -> void:
	for stones: int in [100000, 1]:
		job("신성검사", ["세라핌", "세인트 카운터", "세인트 그레이스"], "한손검")
		switch("세라핌", true)
		var enemy = t.spawn(Vector2(32, 0))
		t.world.inventory["신성석"] = stones
		t.world.hud.message_label.text = ""
		for i: int in 600: t.attack(enemy, "melee", true) # its reuse time runs
		var wings: int = seen("invoke:20774")
		if stones == 1:
			t.check(wings == 0 and int(t.world.inventory["신성석"]) == 1, "no wings without 2 신성석, and the last one stays")
			t.check(not t.world.skill_cooldowns.has("invoke_spell:118344") and t.world.hud.message_label.text == "세라핌 · 신성석이 부족합니다.", "no reuse time starts, and it says why: " + t.world.hud.message_label.text)
			t.world.hud.message_label.text = ""
			for i: int in 300: t.attack(enemy, "melee", true)
			t.check(t.world.hud.message_label.text.is_empty() and float(t.world.skill_cooldowns.get("invoke:20774:missing", 0)) == 30.0, "once in 30 s, not at each hit")
			t.world.inventory["신성석"] = 3
			for i: int in 600: t.attack(enemy, "melee", true)
			t.check(seen("invoke:20774") == 1 and int(t.world.inventory["신성석"]) == 1, "with 3 it comes once")
		else: t.check(wings == 1 and t.world.skill_cooldowns.has("invoke_spell:118344"), "with them it comes, then waits its 0.5 s")
		near(received(enemy, "melee", 3000), odds(57921, 1791), 3000, "세인트 카운터 beside 세라핌, %d 신성석" % stones)
		t.check(int(t.resolved("세인트 그레이스").source523.get("effect_spell_id", 0)) == 118194 or float(t.resolved("세인트 그레이스").cooldown) == 300.0, "its 세인트 그레이스 (118194: 300 s) with %d" % stones)
		var pc = t.spawn(Vector2(32, 0))
		pc.set_meta("is_player_combatant", true)
		t.world.inventory["신성석"] = 0
		for i: int in 600: t.attack(pc)
		near(seen("invoke:20784"), odds(91594, 20784), 600, "its PC option needs no 신성석")

## Time for the skills and their cooldowns, without a frame of the world.
func wait(seconds: float, step: float = 0.05) -> void:
	for i: int in roundi(seconds / step):
		t.world._tick_skill_cooldowns(step)
		t.skills.tick(step)

## With a monster near, 세인트 크로스 comes again `seconds` after the last one, on
## the next tick: three in a row, measured from one cross to the next. A fixed
## window that starts anywhere holds one more or one less.
func _cross_period(seconds: float, label: String) -> void:
	const STEP := 0.05
	var gaps: Array = []
	var last: int = seen("invoke:14142")
	var clock: float = -1.0 # no cross seen yet
	for i: int in roundi((seconds * 5.0) / STEP):
		wait(STEP)
		if clock >= 0.0: clock += STEP
		if seen("invoke:14142") == last: continue
		if clock >= 0.0: gaps.append(snappedf(clock, STEP))
		t.check(seen("invoke:14142") == last + 1, label + ": one at a time")
		last = seen("invoke:14142")
		clock = 0.0
		if gaps.size() == 3: break
	t.check(gaps.size() == 3 and gaps.all(func(gap: float) -> bool: return gap > seconds - STEP * 0.5 and gap < seconds + STEP * 1.5), "%s: each %.0f s, not sooner and not later: %s" % [label, seconds, gaps])
	t.evidence.get_or_add("cross gaps", []).append([label, gaps])

## The nearest village ground around the test's own.
func safe_spot() -> Vector2:
	for ring: int in range(1, 120):
		for side: int in 16:
			var point: Vector2 = t.ground + Vector2.from_angle(TAU * side / 16.0) * ring * 64.0
			if t.world.field_map.is_safe(point): return point
	return Vector2.INF

## 세인트 크로스 ON (BuffClass 74332, Aura_Spell 14142): 118154 every CastDelay by
## itself, 4 신성석 each, at a monster within 4 cells and those 2 cells around it.
func saint_cross() -> void:
	const CROSS := "세인트 크로스"
	const DIVINE := "세인트 크로스(디바인)"
	var world = t.world
	var aura: Dictionary = option(14142)
	var row: Dictionary = t.SOURCE.row("SpellClass", int(aura.Param1))
	t.check(int(row.ID) == 118154 and int(aura.Param3) == 1 and int(row.CastDelay) == 6000 and int(row.TargetAreaRadius) == 4 and int(row.SpellMaterialItemAmount) == 4 and t.catalog.source523.bindings.material_inventory_keys[str(int(row.SpellMaterialTypeID))].inventory_key == "신성석", "118154: every 6 s, 4 cells, 4 신성석")
	t.check(str(t.SOURCE.row("TargetKind", int(row.TargetKindID)).Name) == "AttackableNPC", "monsters only")
	var change: Dictionary = t.SOURCE.related("SpellChangeCastGroup", "SpellClassID", 118154)[0]
	t.check(int(change.CastDelay) == 4000 and int(change.CharacterClassID) == 81 and t.read_value(118154, "RequiredChangeCastGroupSpellClassID") == 41611 and str(t.record(DIVINE).id) == t.catalog.source523.record_for_spell(41611), "4 s with 디바인")
	for divine: bool in [false, true]:
		job("신성검사", [CROSS, DIVINE] if divine else [CROSS], "한손검")
		var id: String = str(t.record(CROSS).id)
		var label: String = DIVINE if divine else CROSS
		var skill: Dictionary = t.resolved(CROSS)
		t.check(int(skill.proc_items.get("신성석", 0)) == 4 and int(skill.radius) == 96 and int(skill.power) == (72 if divine else 51) and int(skill.targets) == (5 if divine else 4) and not skill.has("proc_chance") and not skill.has("proc_cooldown"), label + ": the skill's own numbers")
		var enemy = t.spawn(Vector2(180, 0))
		var beside = t.spawn(Vector2(270, 0))
		var outside = t.spawn(Vector2(180, 110))
		world.inventory["신성석"] = 1000
		for i: int in 200: t.attack(enemy, "melee", true)
		wait(8)
		t.check(seen("invoke:14142") == 0 and int(world.inventory["신성석"]) == 1000, label + ": OFF, nothing comes")
		t.check(t.cast(CROSS) and int(world.inventory["신성석"]) == 1000, label + ": switching it is free")
		var hp: Array = [enemy.hp, beside.hp, outside.hp]
		wait(60.0)
		# A minute: at 0, 6 ... 54 s, or 0, 4 ... 56 s, with no attack at all.
		var crosses: int = 15 if divine else 10
		t.check(seen("invoke:14142") == crosses and int(world.inventory["신성석"]) == 1000 - crosses * 4, "%s: %d in a minute without an attack, %d 신성석 left" % [label, seen("invoke:14142"), world.inventory["신성석"]])
		t.check(enemy.hp < hp[0] and beside.hp < hp[1] and outside.hp == hp[2], label + ": the target and 2 cells around it, not farther")
		_cross_period(4.0 if divine else 6.0, label)
		crosses = int(1000 - int(world.inventory["신성석"])) / 4
		var before: int = seen("invoke:14142")
		for i: int in 400: t.attack(enemy, "melee", true)
		t.check(seen("invoke:14142") == before and int(world.inventory["신성석"]) == 1000 - crosses * 4, label + ": a normal attack starts none")
	job("신성검사", [CROSS], "한손검")
	var id: String = str(t.record(CROSS).id)
	world.inventory["신성석"] = 1000
	t.cast(CROSS)
	# No monster in 4 cells: nothing is paid, and the cross comes when one is.
	var far = t.spawn(Vector2(200, 0))
	wait(30.0)
	t.check(seen("invoke:14142") == 0 and int(world.inventory["신성석"]) == 1000, "nobody within 4 cells: no cross and no 신성석")
	var user = t.spawn(Vector2(48, 0))
	user.set_meta("is_player_combatant", true)
	wait(8.0)
	t.check(seen("invoke:14142") == 0 and int(world.inventory["신성석"]) == 1000, "an AI user calls none (NPC only)")
	far.global_position = t.ground + Vector2(100, 0)
	var user_hp: int = user.hp
	wait(0.3)
	t.check(seen("invoke:14142") == 1 and int(world.inventory["신성석"]) == 996 and user.hp == user_hp, "a monster that comes near is struck within 0.25 s, the user beside it is not")
	# Moving does not stop it; a stun, a silence and a fear do, until they end.
	wait(6.0)
	for state: String in ["stun_remaining", "silence_remaining", "fear_remaining"]:
		var before: int = seen("invoke:14142")
		world.player.set(state, 100.0)
		wait(12.0)
		t.check(seen("invoke:14142") == before, state + ": no cross")
		world.player.set(state, 0.0)
		wait(0.3)
		t.check(seen("invoke:14142") == before + 1, state + " over: one, not those missed")
	# 오림의 흔적 plays its own hero; 118154 has no target in a siege. The level it
	# needs can be lost again.
	var war = world.ai_users.siege_war()
	var held_run: Dictionary = world.dungeon_play.state.active
	for state: String in ["orim", "siege", "level"]:
		wait(6.0)
		var before: int = seen("invoke:14142")
		var stones: int = int(world.inventory["신성석"])
		match state:
			"orim":
				world.dungeon_play.state.active = {"id":"cross", "kind":"orim", "status":"active", "orim":{}}
				t.check(world.dungeon_play.hero_run(), "an Orim hero")
			"siege":
				war.mounted = true
				t.check(str(t.SOURCE.row("TargetKind", int(row.SiegeTargetKindID)).Name) == "NoOne" and world.ai_users.battle() != null, "a siege on this ground")
			"level": world.level = 44
		wait(12.0)
		t.check(seen("invoke:14142") <= before + (1 if state == "level" else 0) and int(world.inventory["신성석"]) >= stones - (4 if state == "level" else 0), state + ": no cross and no 신성석")
		world.dungeon_play.state.active = held_run
		war.mounted = false
		world.level = 90
		before = seen("invoke:14142")
		wait(6.5)
		t.check(seen("invoke:14142") > before, state + " over: it comes again")
	# No row names a weapon.
	for type: String in ["활", "양손검"]:
		t.held = type
		world.equipped_items = {"weapon":t.weapon()}
		world._invalidate_equipment_static()
		_cross_period(6.0, "with " + type)
	var village: Vector2 = safe_spot()
	if t.check(village.is_finite(), "a safe place on this map"):
		var guest = t.spawn(Vector2.ZERO)
		var spot: Vector2 = world.player.global_position
		world.player.global_position = village
		guest.global_position = village + Vector2(32, 0)
		var before: int = seen("invoke:14142")
		wait(12.0)
		t.check(seen("invoke:14142") == before and t.skills.targets({"shape":"self_circle", "radius":192, "targets":4}, null).has(guest), "no cross in a village, with a monster in sight")
		guest.free()
		world.player.global_position = spot
	# Switched OFF and ON, a map change or a death is no shortcut and leaves no
	# cross behind.
	wait(12.0)
	var count: int = seen("invoke:14142")
	for i: int in 200:
		if seen("invoke:14142") > count: break
		wait(0.05)
	count += 1
	for i: int in 5:
		t.cast(CROSS, null, true)
		world.skill_cooldowns.erase(CROSS)
		world.skill_global_cooldown = 0
		wait(0.3)
	t.skills.toggles[id] = true
	world._clear_combat_actions()
	wait(1.0)
	t.check(seen("invoke:14142") == count, "OFF and ON or a map change brings none early")
	wait(4.0)
	t.check(seen("invoke:14142") == count + 1, "the next one comes at its time")
	t.skills.toggles[id] = false
	wait(20.0)
	t.check(seen("invoke:14142") == count + 1 and t.skills.invokes._auras.is_empty() and not world.skill_cooldowns.has("invoke_spell:118154"), "OFF: no cross and no timer left")
	t.skills.toggles[id] = true
	world.hp = 0
	wait(10.0)
	t.check(seen("invoke:14142") == count + 1, "none while dead")
	world.hp = world._effective_max_hp()
	t.check(t.skills.export_state().toggles.get(id) == true, "the save holds the switch only")
	t.skills.import_state(t.skills.export_state())
	wait(0.3)
	t.check(seen("invoke:14142") == count + 2, "and a loaded one goes on")
	world.job_class = "기사"
	t.catalog.revision += 1
	wait(20.0)
	t.check(seen("invoke:14142") == count + 2, "none in another class")
	# Without 4 신성석.
	job("신성검사", [CROSS], "한손검")
	var enemy = t.spawn(Vector2(32, 0))
	t.cast(CROSS)
	world.inventory["신성석"] = 3
	world.hud.message_label.text = ""
	var hp: int = enemy.hp
	wait(0.3)
	t.check(world.hud.message_label.text == "세인트 크로스 · 신성석이 부족합니다.", "it says so: " + world.hud.message_label.text)
	var told: int = 0
	for i: int in 90:
		world.hud.message_label.text = ""
		wait(1.0)
		if world.hud.message_label.text.contains("신성석"): told += 1
	t.check(int(world.inventory["신성석"]) == 3 and enemy.hp == hp and t.skills.toggles[id] == true, "without 4 no cross comes, nothing is taken and it stays ON")
	t.check(told in [2, 3], "told once in 30 s: %d in 90 s" % told)
	world.inventory["신성석"] = 4
	wait(7.0)
	t.check(int(world.inventory.get("신성석", 0)) == 0 and enemy.hp < hp, "with 4 again the next one comes")
	world.inventory["신성석"] = 0
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0
	t.skills.cast(t.record(CROSS), true)
	world.skill_cooldowns.clear()
	world.skill_global_cooldown = 0
	t.check(t.skills.cast(t.record(CROSS), true) and world.hud.message_label.text.begins_with("세인트 크로스 ON · 신성석"), "switched on without any it says what it lacks: " + world.hud.message_label.text)

func switch(name: String, on: bool) -> void: t.skills.toggles[str(t.record(name).id)] = on

## 세라핌, 샌드 스톰 and 슈퍼 소닉 are switched as the original does: which
## options each state has, the first state, and what the player sees of it.
func switches() -> void:
	var world: Node = t.world
	var slots: Array = world.quickslots.duplicate(true)
	for row: Array in [["신성검사", "세라핌", "한손검", 117624, false, "신성석", 2], ["마검사", "샌드 스톰", "마검", 95162, true, "에테르 결정체", 3], ["마검사", "슈퍼 소닉", "마검", 94982, true, "에테르 결정체", 3]]:
		var name: String = row[1]
		var learned: Array = [name, "소닉 블레이드"] if name == "슈퍼 소닉" else [name, "세인트 그레이스"] if name == "세라핌" else [name]
		job(row[0], learned, row[2])
		var record: Dictionary = t.record(name)
		if not t.check(record.has("switch523"), name + " has a switch"): continue
		var id: String = str(record.id)
		var on_spell: int = t.read_value(row[3], "ToggleOnSpellClassID")
		var buffs: Dictionary = {false:t.read_value(row[3], "BuffClassID"), true:t.read_value(on_spell, "BuffClassID")}
		for spell: int in [row[3], on_spell]:
			var source: Dictionary = t.SOURCE.row("SpellClass", spell)
			t.check([int(source.MPCost), int(source.HPCost), int(source.SpellMaterialItemAmount), int(source.CastDelay)] == [0, 0, 0, 0] and source.IsAuto == false, "%d: free, no reuse time, not for AUTO" % spell)
		# The invokes of a state are the options its BuffClass alone holds.
		var own: Dictionary = {}
		for state: bool in buffs:
			own[state] = t.catalog.source523.buff_data(buffs[state]).bonuses.filter(func(entry: Dictionary) -> bool: return str(entry.type.Name) == "InvokeOption").map(func(entry: Dictionary) -> int: return int(entry.bonus.BonusApplicationTargetID))
		for state: bool in buffs:
			var wanted: Array = own[state].filter(func(option_id: int) -> bool: return not own[not state].has(option_id))
			var read: Array = t.skills.invokes.of("spell").filter(func(invoke: Dictionary) -> bool: return invoke.switch == state).map(func(invoke: Dictionary) -> int: return int(invoke.option_id))
			wanted.sort(); read.sort()
			t.check(read == wanted, "%s %s: %s of the rows %s" % [name, "ON" if state else "OFF", read, wanted])
		t.check(record.proc_items == {row[5]:row[6]}, "%s names %s %d" % [name, row[5], row[6]])
		t.check(t.procs.is_on(id) == row[4] and world._quickslot_toggle_state(record) == int(row[4]), "%s starts %s" % [name, "ON" if row[4] else "OFF"])
		# The quick slot: a pull and a tap switch it, AUTO never does.
		t.check(world._quickslot_registration_error("skill", name).is_empty() and world._quickslot_registration_error("skill_auto", name).is_empty(), name + " can be put on a quick slot")
		world._on_quickslot_assignment_requested(0, "skill", name)
		t.check(bool(world.effective_quickslots()[0].get("auto", false)) == row[4], name + ": the slot shows its state")
		for on: bool in [not row[4], row[4]]:
			world.skill_global_cooldown = 0
			world.mp = world._effective_max_mp()
			var before: Array = [world.mp, world.hp, int(world.inventory.get(row[5], 0))]
			world._on_quickslot_edit_requested("auto_on" if on else "auto_off", 0, -1)
			t.check(t.procs.is_on(id) == on and bool(world.effective_quickslots()[0].auto) == on and world.hud.message_label.text.begins_with(name + (" ON" if on else " OFF")), "%s: the pull switches it: %s" % [name, world.hud.message_label.text])
			t.check([world.mp, world.hp, int(world.inventory.get(row[5], 0))] == before, "%s: free: %s, %s" % [name, before, [world.mp, world.hp]])
			var shown: Array = DETAIL.proc_rows(record, t.resolved(name), t.skills, "")
			t.check(shown.has(["상태", "ON" if on else "OFF"]) and shown.has(["재료", "%s %d개" % [row[5], row[6]]]) and shown.any(func(line: Array) -> bool: return line[0] == "전환"), "%s: its detail says so: %s" % [name, shown])
			var icon: Dictionary = t.catalog.passive_buff_rows().get("passive:" + id, {})
			t.check(icon.is_empty() if t.SOURCE.row("BuffClass", buffs[on]).IsHide else int(icon.get("source_buff_class", {}).get("ID", 0)) == buffs[on], "%s: the effect icon is BuffClass %d's" % [name, buffs[on]])
			t.check(not t.skills.auto_wants(record, null), name + ": AUTO leaves it")
			t.check(t.skills.export_state().toggles.get(id) == on, name + ": the state is saved")
			reload()
			t.check(t.procs.is_on(id) == on, name + ": and read back")
			world._clear_combat_actions()
			t.check(t.procs.is_on(id) == on, name + ": a death or a map change leaves it")
		t.skills.import_state({})
		t.check(t.procs.is_on(id) == row[4], name + ": a save without a state")
		world.skill_global_cooldown = 0
		t.check(t.skills.cast(record, true) and t.procs.is_on(id) != row[4], name + ": a tap too")
		# OFF starts nothing that takes a material.
		switch(name, false)
		world.inventory[row[5]] = 100000
		var enemy = t.spawn(Vector2(32, 0))
		for i: int in 600: t.attack(enemy)
		t.check(int(world.inventory[row[5]]) == 100000, name + " OFF takes nothing")
		if name == "세라핌": t.check(enemy.hp == enemy.max_hp - 600 and float(t.resolved("세인트 그레이스").cooldown) == 300.0, "세라핌 OFF: no wings on anyone, its 세인트 그레이스 stays")
	world.quickslots = slots

## No InvokeOption is run by both original_procs523 and source_invokes523, and
## none twice by the latter, for any class with everything learned.
func one_owner() -> void:
	for entry: Array in [["기사", "양손검"], ["광전사", "도끼"], ["요정", "활"], ["군주", "한손검"], ["마법사", "지팡이"], ["투사", "체인소드"], ["암흑기사", "한손검"], ["총사", "총"], ["다크엘프", "이도류"], ["신성검사", "한손검"], ["사신", "사이드"], ["뇌신", "창"], ["마검사", "마검"]]:
		job(entry[0], [], entry[1])
		for record: Dictionary in t.catalog.records:
			if t.catalog.permitted(record): t.catalog.learned[str(record.id)] = 1
		t.catalog.revision += 1
		for record: Dictionary in t.catalog.records:
			if t.catalog.permitted(record) and str(record.mode) in ["buff", "counter", "stealth"]: t.skills.apply_buff(t.catalog.resolve(record))
		var run: Array = []
		t.skills.invokes.of("spell")
		for kind: String in t.skills.invokes._by_kind: run.append_array(t.skills.invokes._by_kind[kind].map(func(invoke: Dictionary) -> int: return int(invoke.option_id)))
		var elsewhere: Array = t.procs.options().map(func(row: Dictionary) -> int: return int(row.get("option", 0)))
		var twice: Array = run.filter(func(id: int) -> bool: return run.count(id) > 1 or elsewhere.has(id))
		t.check(not run.is_empty() or entry[0] == "마법사", "%s runs its options" % entry[0])
		t.check(twice.is_empty(), "%s runs none twice: %s" % [entry[0], twice])
	t.world.active_skill_buffs.clear()
	t.skills.clear()

## What a received hit costs, counted and not timed: once the first hits have
## read what they need, a hit makes no list, reads no table row, selects no
## picture and checks no learned skill's group anew, whatever answers it.
func hit_costs() -> void:
	draw(true)
	for entry: Array in [["기사", "양손검"], ["광전사", "도끼"], ["뇌신", "창"], ["마검사", "마검"], ["암흑기사", "도끼"], ["신성검사", "한손검"]]:
		job(entry[0], [], entry[1])
		for record: Dictionary in t.catalog.records:
			if t.catalog.permitted(record): t.catalog.learned[str(record.id)] = 1
		t.catalog.revision += 1
		for record: Dictionary in t.catalog.records:
			if t.catalog.permitted(record) and str(record.mode) in ["buff", "counter"] and t.catalog.enabled(record): t.skills.apply_buff(t.catalog.resolve(record))
		for item: String in ["인장석", "신성석", "흑마법 결정체", "번개석"]: t.world.inventory[item] = 1000000
		var enemy = t.spawn(Vector2(32, 0))
		var hits: int = 150
		var strike := func() -> int:
			var answered: int = 0
			t.world.rng.seed = 77
			for i: int in hits:
				t.world.hp = 1000000
				t.world.skill_cooldowns.clear()
				enemy.hp = 2000000000
				t.world._on_player_hit(enemy, HIT, "melee")
				answered += int(t.skills.last_evaded)
				if i % 10 == 9: free_pictures()
			return answered
		strike.call()
		var before: Array = made()
		var answered: int = strike.call()
		var after: Array = made()
		var names: Array = ["lists of options", "option rows", "effect rows", "group checks", "mastery sums", "picture selections"]
		for index: int in names.size(): t.check(after[index] == before[index], "%s: %d hits make no new %s (%d)" % [entry[0], hits, names[index], after[index] - before[index]])
		# Once in the hit's scope; what a hit runs outside of it adds a few.
		t.check(after[-1] - before[-1] <= hits * 3, "%s: the awakening inputs are compared about once a hit (%d)" % [entry[0], after[-1] - before[-1]])
		var log: RichTextLabel = t.world.hud.log_label
		t.check(log.get_paragraph_count() == log.get_line_count(), "the combat log counts its lines as before (%d)" % log.get_line_count())
		t.check(answered > 0 or entry[0] == "신성검사", "%s answers some of them (%d)" % [entry[0], answered])
	draw(false)
	# A worn buff is copied only once it answers: the walks over them read references.
	var code: String = FileAccess.get_file_as_string("res://scripts/skills/skill_service.gd")
	for name: String in ["func on_evaded(", "func counter("]:
		var body: String = code.get_slice(name, 1).get_slice("\nfunc ", 0)
		t.check(body.contains("_resolved_reference(") and not body.contains("catalog.resolve("), name + " copies no buff it only looks at")
	t.world.active_skill_buffs.clear()
	t.skills.clear()

## What the hits keep is what they would read anew, after each thing that can
## change it: weapon, learning, level, a buff's start and end, a card, mastery
## points added in place, a cleared character.
func kept_answers() -> void:
	draw(true)
	job("기사", [], "양손검")
	var world = t.world
	var enemy = t.spawn(Vector2(32, 0))
	var own: Array = t.catalog.records.filter(func(record: Dictionary) -> bool: return t.catalog.permitted(record))
	var wear := func(type: String) -> void:
		t.held = type
		world.equipped_items["weapon"] = t.weapon()
		world._invalidate_equipment_static()
	var buffs := func() -> void:
		for record: Dictionary in own: if str(record.mode) in ["buff", "counter"] and t.catalog.enabled(record): t.skills.apply_buff(t.catalog.resolve(record))
	var learn := func(records: Array) -> void:
		t.catalog.learned.clear()
		for record: Dictionary in records: t.catalog.learned[str(record.id)] = 1
		t.catalog.revision += 1
	var card := func(worn: bool) -> void:
		var cards: Dictionary = world.option_awakening.core.definitions.get("변신", {})
		if cards.is_empty(): return
		var id: String = cards.keys()[-1]
		world.card_draw_fusion.owned["변신"][id] = worn
		world.option_awakening.progress.get_or_add("cards", {}).get_or_add("변신", {})[id] = {"experience":0, "awakened":true}
		world.equipped_catalog["변신"] = world.option_awakening.core.catalog["변신"][id] if worn else {}
	var points := func() -> void:
		var core: RefCounted = world.weapon_mastery.core
		var base: int = core.normalize_weapon(world._mastery_actual_weapon_type())
		if base <= 0: return
		var entry: Dictionary = world.weapon_mastery.state.weapons.get_or_add(str(base), {"points":"0", "options":[], "colors":{}, "locks":{}})
		entry.points = str(int(core.levels[base][-1].CumulativePoint))
		for group: int in core.options: if core.options[group].has(base) and entry.options.size() < 4: entry.options.append({"group_id":group})
	var changes: Array = [["learning all", func() -> void: learn.call(own)], ["the buffs", buffs], ["another weapon", wear.bind("활")], ["the weapon back", wear.bind("양손검")],
		["a lower level", func() -> void: world.level = 60], ["the level back", func() -> void: world.level = 90], ["mastery options", points], ["a card", card.bind(true)], ["the card lost", card.bind(false)],
		["unlearning half", func() -> void: learn.call(own.slice(own.size() / 2))], ["no buff", func() -> void: world.active_skill_buffs.clear()], ["learning again", func() -> void: learn.call(own)], ["the buffs again", buffs], ["a cleared character", func() -> void: t.skills.clear()]]
	var weapons_before: Dictionary = world.weapon_mastery.state.duplicate(true)
	var awakened_before: Dictionary = world.option_awakening.progress.duplicate(true)
	for change: Array in changes:
		change[1].call()
		for i: int in 12:
			world.hp = 1000000
			enemy.hp = 2000000000
			world._on_player_hit(enemy, HIT, "melee")
		free_pictures()
		var kept: Array = answers_now()
		t.skills.invokes._lists.clear()
		t.skills.invokes._version = -1
		world.weapon_mastery._flat_inputs = []
		world.option_awakening._bonus_signature.clear()
		world.spell_group_conversion._known_bound.clear()
		EFFECT._kept.clear()
		var anew: Array = answers_now()
		var names: Array = ["option lists", "mastery sums", "awakening sums", "group answers", "pictures"]
		for index: int in names.size(): t.check(kept[index] == anew[index], "after %s the kept %s are the ones read anew" % [change[0], names[index]])
	var row: Dictionary = option(17142) # its group has two sprites
	var context: Dictionary = world.player.original_source_preview._reference_request_context
	if not row.is_empty(): t.check(EFFECT.kept_invoke_effect(row, "AttackerEffectSpriteGroupID", context.merged({"sprite_group_turn":7})) == EFFECT.kept_invoke_effect(row, "AttackerEffectSpriteGroupID", context.merged({"sprite_group_turn":1})), "a group's pictures come round again")
	world.weapon_mastery.state = weapons_before
	world.option_awakening.progress = awakened_before
	world.option_awakening._bonus_signature.clear()
	world.equipped_catalog["변신"] = {}
	world._invalidate_equipment_static()
	draw(false)

func answers_now() -> Array:
	var invokes = t.skills.invokes
	invokes._refresh()
	var world = t.world
	world._stat_memo_begin()
	for _read: int in 2: world.option_awakening._ensure_bonus_cache()
	var cards: Dictionary = world.option_awakening._totals.duplicate()
	world._stat_memo_end()
	var groups: Array = t.catalog.records.map(func(record: Dictionary) -> Array: return [world.spell_group_conversion.source_id(record), world.spell_group_conversion.allows(record)])
	var context: Dictionary = world.player.original_source_preview._reference_request_context
	var pictures: Array = invokes._option_rows.values().map(func(row: Dictionary) -> Array: return [EFFECT.kept_invoke_effect(row, "AttackerEffectSpriteID", context), EFFECT.kept_invoke_effect(row, "TargetEffectSpriteID", context)])
	return [hash([invokes._kinds_of, invokes._by_kind]), world.weapon_mastery._flat_totals(world._mastery_actual_weapon_type()).duplicate(), cards, groups, pictures]

func free_pictures() -> void:
	var shown: Array = t.world.player.original_source_preview._overlay_nodes
	for node: Variant in shown: if is_instance_valid(node): node.free()
	shown.clear()

func made() -> Array:
	return [t.skills.invokes.list_builds, t.skills.invokes._option_rows.size(), t.skills._effect_rows.size(), t.world.spell_group_conversion.bound_checks,
		t.world.weapon_mastery.flat_builds, EFFECT.kept_selections if rendering else 0, t.world.option_awakening.bonus_checks]

## The map entry reads the pictures of the learned counters and procs, worn or
## not, and of nothing that is not learned.
func prepared_pictures() -> void:
	job("기사", [], "양손검")
	var none: Array = t.skills.invokes.learned_pictures().options
	job("기사", ["카운터 배리어"], "양손검")
	var own: Array = t.skills.invokes.learned_pictures().options.filter(func(id: int) -> bool: return id not in none)
	t.check(861 in own and own.all(func(id: int) -> bool: return not option(id).is_empty()), "카운터 배리어's options are prepared before it is cast: %s" % [own])
	job("기사", [], "양손검")
	t.check(t.skills.invokes.learned_pictures().options == none, "and not once it is unlearned")
	draw(true)
	job("기사", ["카운터 배리어"], "양손검")
	var pictures: Array = preload("res://scripts/animation/effect_prewarm523.gd").option_selections(t.world)
	t.check(pictures.size() > 0 and pictures.all(func(item: Array) -> bool: return item.size() == 3 and item[1].has("ok")), "each option names its picture: %d" % pictures.size())
	if rendering: t.check(pictures.any(func(item: Array) -> bool: return item[1].ok), "and the installed pack has them")
	draw(false)

## Death, another map and a load leave no plate, delayed hit or contract.
func leftovers() -> void:
	var invokes = t.skills.invokes
	var start := func() -> TwilightMonster:
		job("광전사", ["하울"], "도끼")
		var enemy = t.spawn(Vector2(40, 0))
		t.cast("하울", enemy)
		invokes._queue.append({"owner":str(t.record("하울").id), "node":{"effect":"heal", "amount":1, "spell_id":114342}, "due":1.0, "target":weakref(enemy), "life_id":enemy.life_id, "map":t.world.field_map})
		invokes.contract = {"target":weakref(enemy), "life_id":enemy.life_id, "remaining":7.0, "send":0.3, "reduction":0.3, "least":1, "most":2}
		return enemy
	var clean := func() -> bool: return invokes._plates.is_empty() and invokes._queue.is_empty() and invokes.contract.is_empty() and invokes._regens.is_empty()
	start.call()
	t.check(not invokes._plates.is_empty(), "하울 leaves its plate")
	t.world.hp = 0
	t.skills.tick(0.1)
	t.check(clean.call(), "nothing is left after death")
	t.world.hp = t.world._effective_max_hp()
	start.call()
	var map: Variant = t.world.field_map
	t.world.field_map = null
	for i: int in 12: invokes.tick(0.1)
	t.check(invokes._plates.is_empty() and invokes._queue.is_empty(), "nor on another map")
	t.world.field_map = map
	var enemy: TwilightMonster = start.call()
	enemy.take_damage(1 << 30)
	t.pass_time(8.0)
	t.check(clean.call(), "nor of a dead target")
	start.call()
	t.skills.clear()
	t.check(clean.call(), "nor after a load")

## What another part of the 요정 runtime already does happens once.
func elf_once() -> void:
	draw(true)
	job("요정", ["네이쳐스 블레싱"], "활")
	for i: int in 40:
		t.skills.event_counts.clear()
		t.world.active_skill_buffs.clear()
		t.world.hp = 500
		t.cast("네이쳐스 블레싱")
		var life: int = 1 if t.world.active_skill_buffs.has("워터 라이프") or t.world.active_skill_buffs.has("네이쳐스 블레싱") else 0
		if seen("row_effect:44942:effect") != (life if rendering else 0): t.check(false, "15926 shows only with 워터 라이프: %d, %d" % [seen("row_effect:44942:effect"), life])
	# The element and spell group 아쿠아 애로우 belongs to.
	var conversion = t.world.spell_group_conversion
	var group: int = int(conversion.members[conversion._resolve_source_id(t.record("아쿠아 애로우"), true)].SpellGroupID)
	conversion.state.classes.get_or_add("요정", {"count":0})["group"] = group
	t.catalog.schools["요정"] = str(conversion.ELEMENTS.get(str(conversion.groups[group].Name), "water"))
	job("요정", ["아쿠아 애로우", "이글 아이", "이글 아이(스피릿)"], "활")
	var base: int = t.skills.elf523.aqua_amount()
	var most: int = 0
	for i: int in 400:
		t.world.hp = 100
		t.cast("아쿠아 애로우")
		most = maxi(most, t.world.hp - 100)
	t.check(most == base * 2, "이글 아이(스피릿) counts once: %d of %d" % [most, base])
	draw(false)
