extends SceneTree
## Device reports name the original definition stores the phone still built
## after start instead of reading them from the startup seed (boot.missed):
## 523.1854 (card level-up / merge, blessing powder, elixir craft, item use
## refusal text, Icon) and 523.1868 (the bag detail 세트효과 page of #1950:
## ItemForItemSet / ItemSet / ItemSetBonus, and the awakening body effect:
## BuffCardAwakenEffect), 523.1870 (지배석 DominationStone* of #1943, the card
## swap BuffCardRuleSwap*, ViewNpcSpellAttack and its ID index), 523.1884 (연금술
## Alchemy*, the disk table AlchemyResult, 제련 Refine*). The seed build (tools/boot/benchmark_full_startup.gd)
## stores the tables and relation indexes of SEED (its SEED_DEFINITION_TABLES /
## SEED_RELATIONS); every reported store must be one of them, listed once.
## With the original 523 installed (--source523-pack) each reported table is
## also absent on this fresh profile and stored by the seed build step, and
## each reported relation index is built (the same calls the build makes).
const SEED := "res://data/config/startup_seed_definitions.json"
const REPORTED_TABLES: Array[String] = [
	# 523.1854 (T111050Z)
	"UIErrorTextData_Korean", "BuffCardRuleMergeView", "ItemConsumeRate", "ElixirCraft",
	"BuffCardLevelUpMapping", "UIBuffCardLevelUpDesc", "BuffCardLevelUp", "BlessPowderAmount", "Icon",
	# 523.1868 (T232641Z)
	"ItemForItemSet", "ItemSet", "ItemSetBonus", "BuffCardAwakenEffect",
	# 523.1870 (T025007Z)
	"DominationStoneGroup", "DominationStoneItemClass", "DominationStoneMergeInput", "DominationStoneMergeOutputGrade", "DominationStoneMergeOutputGroup", "DominationStoneQuest",
	"DominationStoneQuestGroup", "DominationStoneQuestRerollCost", "DominationStoneSet", "DominationStoneSetBonus", "DominationStoneSetGroup", "DominationStoneTower",
	"DominationStoneFloor", "DominationStoneConstant", "UIDominationStoneMergeDivinationProb", "UIDominationStoneSet", "BuffCardRuleSwap", "BuffCardRuleSwapCost", "ViewNpcSpellAttack",
	# 523.1884 (T105928Z)
	"AlchemyRecipeType", "RefineItem", "RefineItemGroup", "RefineInput", "RefineOutput", "RefineConstants", "AlchemyItem",
	"AlchemyConstants", "AlchemyConstantByRecipeGroup", "AlchemyElementalEnchantPriceGroup", "AlchemyBlessPriceGroup", "AlchemyEnchantPriceGroup", "AlchemyResult",
	# later reports: clan windows, card experience / level-up / fixed merge
	"BuffCardExperienceMapping", "ClanPolicies", "UIClanBenefit", "BuffCardRuleFixedMergeView", "ClanDonateReward", "ClanExperience", "ClanReward", "BuffCardLevelUpProbability",
	"ClanDonateWeeklyReward", "ClanMemberRankType", "ClanMemberRank", "ClanDonate", "BuffCardExperienceGrade", "BuffCardExperience", "ClanDonatePolicy", "ClanCreateGameClass",
	# not from a report: 스태틱 필드 (static_field523.gd) reads them at its first cast
	"BuffStack", "BuffStackBonus",
	# not from a report: the sprite groups of 룬 마스터리 and of lasting states
	"SpriteGroupData",
	# 523.2433 (release start): auto schedule, teleport pictures
	"AutoScheduleCategory", "AutoScheduleLandTeleport", "TeleportEffect",
	# not from a report: level_stat_points523.gd reads it for a level-up
	"Experience",
	# not from a report: elixir_extension523.gd reads it at the 확장 button
	"CurrencyUnitClass",
	# 523.2008: 오림의 흔적, map shortcuts, 오만의 탑 travel
	"OrimsTrailSpellClass", "OrimsTrailExperience", "OrimsTrailSpellType", "OrimsTrailSpellMaxCount", "OrimsTrailSpellGroup", "OrimsTrailSynergySpellCombination",
	"OrimsTrailNpcType", "OrimsTrailNpc", "OrimsTrailMessage", "UIMapShortcut", "UIOmanTower", "UIMapQuickTeleportOman",
	# read by the same screens, not named in that report
	"OrimsTrailCharacter", "OrimsTrailMultipleSpellCastGroupEntity", "OrimsTrailSynergySpellCombinationRequirement", "OrimsTrailSynergySpellCombinationReward",
	"UIOrimsTrailCharacter", "UIOrimsTrailStage", "UIMapLevelType",
	# not from a report: clan523.gd (clan window), clan523_raid.gd (raid list), original_item_uses523.gd (예배당 amulet)
	"AttendanceType", "AttendanceVersion", "AttendanceReward",
	"ClanRaidClass", "ClanBossRaidView", "ClanRaidRankReward", "ClanRaidRankGrade", "ClanRaidRankGradeReward",
	"NagvasArtifact", "NagvasConstant",
	# not from a report: pvp_message_source523.gd (PVP message emoticons, 조롱 prices)
	"PVPBook", "SpriteAnimation", "SpriteAnimationAsset",
	# 523.2576 start with the cooked actors on: table_effect_sprites523.gd
	"BuffCardSkillAwakenValue"]
const REPORTED_RELATIONS: Array = [["Icon", "ID"], ["ViewNpcSpellAttack", "ID"], ["NpcSpecialResistance", "NpcClassID"],
	# not from a report: required_buff523.gd given_by reads it at a tap on a town NPC
	["NpcAttribute", "Value"]]
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("STARTUP_SEED_DEVICE_MISSED_FAIL ", label)

func _initialize() -> void:
	var document: Variant = JSON.parse_string(FileAccess.get_file_as_string(SEED))
	check(document is Dictionary and document.get("schema") == "twilight.startup-seed-definitions.v1", "seed list readable: " + SEED)
	if not document is Dictionary: document = {}
	var tables: Array[String] = []
	var relations: Array = []
	for group: Variant in document.get("tables", []):
		for table: Variant in (group as Dictionary).get("tables", []): tables.append(str(table))
	for group: Variant in document.get("relations", []):
		for relation: Variant in (group as Dictionary).get("relations", []): relations.append([str(relation[0]), str(relation[1])])
	var seen: Dictionary = {}
	for table: String in tables:
		check(table.is_valid_identifier() and not seen.has(table), "seed table listed once: " + table)
		seen[table] = true
	for table: String in REPORTED_TABLES:
		check(seen.has(table), "reported table is seeded: " + table)
	for relation: Array in REPORTED_RELATIONS:
		check(relations.has(relation), "reported relation is seeded: " + ".".join(relation))
	var rows := load("res://scripts/resources/current523_definition_rows.gd") as Script
	var pack: bool = rows != null and not rows._not_installed and rows._open()
	var timings: Dictionary = {}
	if pack:
		for table: String in REPORTED_TABLES:
			var before: bool = rows.stored_current(table)
			var started: int = Time.get_ticks_usec()
			rows.prepare_table(table)
			timings[table] = Time.get_ticks_usec() - started
			check(not before and rows.stored_current(table), "seed build stores %s (before=%s problem=%s)" % [table, str(before), str(rows.problem())])
		for relation: Array in REPORTED_RELATIONS:
			rows.related(relation[0], relation[1], 0)
			check(rows._relations.has(relation[0] + ":" + relation[1]), "seed build indexes " + ".".join(relation))
	print("STARTUP_SEED_DEVICE_MISSED_RESULT ", JSON.stringify({"checks":checks, "failures":failures, "pack":pack, "convert_us":timings}))
	quit(0 if failures.is_empty() else 1)
