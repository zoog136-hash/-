extends "res://tests/original_proc_main_base.gd"
## 고스트 셰이프, 고스트 마리오네트 and 고스트 렐릭 (user decision "원본대로"): their
## original rows name a card deck and 1800 seconds, nothing else ("변신 / 마법인형 /
## 성물 소환 주문서 사용 효과"). They gave a speed bonus, an unseen creature that
## fought, and a shield that every press filled again.
const SPELLS := {
	"고스트 셰이프":[62714, 1, "변신", "transform"],
	"고스트 마리오네트":[62734, 2, "마법인형", "doll"],
	"고스트 렐릭":[92903, 98, "성물", "relic"]}
const STATS := ["speed", "attackSpeed", "mr", "pveDamageReduction"]

func job() -> String: return "사신"
func marker() -> String: return "REAPER_CARD_SKILLS"

func numbers() -> Array:
	return STATS.map(func(key: String) -> float: return skills.stat(key)) + [skills.shields.size(), skills.summons.active(), world._effective_max_hp()]

func cases() -> void:
	prepare(SPELLS.keys())
	for name: String in SPELLS: rows(name)
	for name: String in SPELLS: await use(name)
	old_save()

func rows(name: String) -> void:
	var spell: Array = SPELLS[name]
	var kinds: Dictionary = {}
	for link: Dictionary in SOURCE.related("SpellBonus", "SpellClassID", spell[0]):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.BonusID))
		kinds[str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).Name)] = int(bonus.Value)
		check(int(link.get("MinSpellLevel", 0)) == 0, name + " has no higher stage")
	check(kinds.BuffDeckID == spell[1] and kinds.SpellBuffDuration == 1800 and not kinds.has("BuffClassID") and not kinds.has("SummonCompanion"), "%s: %s" % [name, kinds])
	var skill: Dictionary = catalog.resolve(catalog.record_for(name))
	check(str(skill.mode) == "buff" and skill.get("stats", {}).is_empty() and not skill.has("reference_shield") and not skill.has("summon_power") and str(skill.reference_deck) == spell[3] and float(skill.duration) == 1800.0, "%s gives nothing of its own" % name)

func use(name: String) -> void:
	var category: String = SPELLS[name][2]
	for worn: bool in [false, true]:
		var card: Dictionary = {}
		if worn:
			for record: Dictionary in world.catalog_db.get(category, []):
				if str(record.get("source_snapshot", "")) == "patch523" or world.BASE508.native(record): card = record; break
			check(not card.is_empty(), "a card of " + category)
		world.equipped_catalog[category] = card.duplicate(true)
		world._invalidate_equipment_static()
		world.active_skill_buffs.clear(); skills.shields.clear(); skills.summons.clear()
		var before: Array = numbers()
		var kept: Dictionary = world.equipped_catalog.duplicate(true)
		for press: int in 2:
			world.skill_cooldowns.clear(); world.skill_global_cooldown = 0.0
			world.hud.message_label.text = ""
			check(skills.cast(catalog.record_for(name)), "%s is cast: %s" % [name, world.hud.message_label.text])
		check(numbers() == before, "%s, card %s: %s -> %s" % [name, worn, before, numbers()])
		check(world.equipped_catalog == kept, "the worn cards stay")
		check(world.active_skill_buffs.has(name) and absf(float(world.active_skill_buffs[name].remaining) - 1800.0) < 1.0, "%s lasts 1800 s" % name)
		if not worn: check(world.hud.message_label.text.contains("장착한 " + category), "without a card it says so: " + world.hud.message_label.text)
		elif category == "마법인형": check(str(world.doll_motion.record.get("sourceId", "")) == str(card.sourceId) if "record" in world.doll_motion else true, "the worn doll is called")
	await process_frame

## What a save of an older version still holds of them.
func old_save() -> void:
	var ids: Dictionary = {}
	for name: String in SPELLS: ids[name] = str(catalog.record_for(name).id)
	world.active_skill_buffs.clear()
	var before: Array = numbers()
	for name: String in SPELLS:
		world.active_skill_buffs[name] = {"name":name, "skill_id":ids[name], "remaining":600.0, "duration":1800.0, "skill_stats":{"speed":1.16, "attackSpeed":12, "mr":7, "pveDamageReduction":5}}
	world.active_skill_buffs["고스트 마리오네트"]["summon_stage"] = "creature"
	skills.import_state({"shields":{ids["고스트 렐릭"]:{"amount":148, "remaining":60.0}}, "summon":{"skill_id":ids["고스트 마리오네트"], "remaining":600.0, "order":"guard"}})
	skills.summons.tick(0.1)
	check(numbers() == before, "no old speed, shield or creature: %s -> %s" % [before, numbers()])
	check(not world.active_skill_buffs["고스트 마리오네트"].has("summon_stage"), "no mark of the creature")
	for name: String in SPELLS: check(is_equal_approx(float(world.active_skill_buffs[name].remaining), 600.0), name + " keeps its time")
