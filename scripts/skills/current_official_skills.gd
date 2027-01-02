extends RefCounted
## Current official supplement. Reference IDs cannot enter legacy combat defaults.
const BUILT_IN_DATA = preload("res://scripts/resources/built_in_startup_data.gd")
var records: Array[Dictionary] = []
var index: Dictionary = {}
var mode_audit: Dictionary = {}
var local_design: Dictionary = {}

func _init() -> void:
	local_design = JSON.parse_string(FileAccess.get_file_as_string("res://data/skills/local_design_missing12.json"))
	var document: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/skills/current_official_specs.json"))
	var roster: Dictionary = BUILT_IN_DATA.read_json("res://data/skills/official_roster.json")
	var observed: Array = document.get("records", []).duplicate()
	observed.append_array(roster.get("references", []))
	for row: Dictionary in observed:
		var spec: Dictionary = row.current_official
		var current_name := str(row.name)
		var id := "lmref_" + (str(row["class"]) + ":" + current_name).sha256_text().substr(0, 16)
		var mode := str(spec.get("mode", "unknown"))
		var activation := str(spec.get("activation", "unknown"))
		var toggle := mode == "toggle_proc"
		if toggle: activation = "toggle"
		elif mode in ["passive", "upgrade_passive", "on_attack_proc", "counter_proc"]: activation = "passive"
		var grade: Variant = spec.get("grade", row.get("grade"))
		var record: Dictionary = {"id":id,"name":current_name,"class":row["class"],"classes":row.get("classes",[row["class"]]),
			"grade":"미확인" if grade == null else str(grade),"activation":activation,"mode":"official_pending",
			"origin":"OFFICIAL_REFERENCE_20261029","runtime_blocked":true,"local_kind":"reference_only","official_mode":mode,"toggle_classified":toggle,
			"minimum_level":spec.get("learning_level",spec.get("minimum_level")),"mp":spec.get("mp_cost",spec.get("mp")),
			"hp":spec.get("hp_cost",spec.get("hp")),"cooldown":spec.get("cooldown_seconds"),
			"duration":spec.get("duration_seconds",spec.get("duration")),"book_cost":null,"book_name":null,
			"historical_aliases":row.get("historical_aliases",[]),"official":spec.duplicate(true),"historical":row.historical.duplicate(true),
			"visual_reference_name":row.get("visual_reference_name",""),"visual_matching_basis":row.get("visual_matching_basis",""),
			"class_observations":row.get("class_observations",[]),"missing_runtime_fields":row.get("missing_runtime_fields",[]),"desc":str(spec.get("effect_summary",row.historical.get("effect_summary","")))}
		var design: Dictionary = local_design.get("records",{}).get(id,{})
		if not design.is_empty():
			record.merge(design.runtime.duplicate(true),true)
			record["design_provenance"] = design.fields.duplicate(true)
			record["implementation"] = "TWILIGHT_LOCAL_DESIGN"
		records.append(record)
		index[id] = record
		index[current_name] = record
		for alias: String in record.historical_aliases: index[alias] = record
	var audit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/skills/current_mode_audit.json"))
	for issue: Dictionary in audit.get("official_other_issues", []): mode_audit[str(issue.our_id)] = issue
	# The records above hold their own copies; only the relations are read later.
	local_design = {"relations":local_design.get("relations", {})}

func record_for(key: String) -> Dictionary:
	return index.get(key, {})

static func mode_label(row: Dictionary) -> String:
	if bool(row.get("toggle_classified", false)):
		return "ON/OFF 패시브" if str(row.name) == "슈팅 스타" else "ON/OFF 토글"
	if str(row.activation) == "passive": return "패시브"
	if str(row.activation) == "mixed_active_passive": return "액티브 + 패시브"
	return "액티브" if str(row.activation) == "active" else "운용 방식 미확인"

static func value_text(value: Variant, suffix: String = "") -> String:
	return "미확인" if value == null else str(value) + suffix

static func blocked_reason(row: Dictionary) -> String:
	# A row blocked because no original 523 spell exists (skill_catalog
	# original_spell_bound) names that reason first.
	if row.has("blocked_reason"): return "실행 보류: " + str(row.blocked_reason)
	if row.has("reference_offline_hold523"):
		return "오프라인 실행 보류 · " + str(row.reference_offline_hold523)
	var missing := PackedStringArray(["습득 스킬북·입수/가격"])
	for field: String in row.get("missing_runtime_fields",[]): missing.append(field)
	# User decision 2026-11-12: original CastDelay(ms) is the reuse delay, so a
	# bound reference no longer lists it as missing.
	if row.cooldown == null and str(row.activation) != "passive" and not row.has("source523_cast_delay_ms"): missing.append("재사용 시간")
	for hold: Variant in row.get("source_direct523_hold", []): missing.append("원본 표 직접 실행 불가: " + str(hold))
	match str(row.name):
		"슈팅 스타": missing.append("분열 피해·발동 확률·MP 차감 시점")
		"아쿠아 애로우": missing.append("치유량·시전 방식·아군 PC 대상 연결")
		"엘리멘탈 가디언": missing.append("소환체 능력·정령 마법 계수")
		"엘리멘탈 웨폰": missing.append("방어 무시·근거리 효과 계수")
		"엘븐 윙 슈즈": missing.append("대시·윙 실드 조건/수치")
		"아쿠아 프리즌": missing.append("발동 확률·제어 지속·회피 감소 수치")
		"아쿠아 프리즌(스피릿)": missing.append("기본 스킬·강화 계수·HP 흡수량")
		"프라이드": missing.append("이동/공격속도 증가·회피 무시 수치")
		"디그니티": missing.append("더블 스탭 확률·피해 계수")
		"블러디 크로우": missing.append("발동 확률·범위 피해·흡수량")
		"버서커스": missing.append("명중·피해·AC·INT 비례 계수")
	var move: Dictionary = row.get("spell_move523", {})
	if not move.is_empty():
		if bool(move.get("ok", false)): missing.append("원본 이동 효과는 연결됨(%s)" % str(move.get("kind", "")))
		else:
			for field: Variant in move.get("missing", []): missing.append("원본 이동: " + str(field))
	return "실행 보류: " + " / ".join(missing)

static func detail_text(row: Dictionary) -> String:
	if not row.get("official") is Dictionary:
		# A TWILIGHT master row with no original 523 spell has no reference
		# page; only the block reason is shown.
		return "%s\n\n%s" % [str(row.get("name", "")), blocked_reason(row)]
	var spec: Dictionary = row.official
	var class_facts: String = ""
	for fact: Dictionary in row.get("class_observations",[]):
		class_facts += "\n%s: Lv.%s / MP %s / 지속 %s" % [fact["class"],fact.level_display,fact.mp_display,fact.duration_display]
	var material: Variant = spec.get("materials",spec.get("material"))
	var material_text := "미확인"
	if material is Array:
		var parts := PackedStringArray()
		for item: Dictionary in material: parts.append(str(item.name) + " " + str(item.count) + "개")
		material_text = " · ".join(parts)
	elif material != null: material_text = str(material)
	if spec.has("on_proc_materials"):
		material_text += "\n발동 재료: "
		for item: Dictionary in spec.on_proc_materials: material_text += str(item.name) + " " + str(item.count) + "개 "
	var preview_note: String = ""
	if not str(row.get("visual_reference_name","")).is_empty(): preview_note = "\n유사 효과 프리뷰: " + str(row.visual_reference_name) + " · 원작 외형/전투 동작 미검증"
	var aliases: Array = row.historical_aliases
	var duration: String = value_text(row.duration, "초") if row.duration is int or row.duration is float else value_text(row.duration)
	var weapons: Variant = spec.get("weapon_requirements")
	var weapon_text := "미확인" if weapons == null else " · ".join(weapons)
	var prerequisite := str(spec.get("requires_skill", "미확인"))
	return ("[font_size=20]%s[/font_size]\n%s · %s · %s\n2026 현재 공식 자료 · 실행 보류\n%s\n\n습득 레벨 %s\nMP %s / HP %s\n재료 %s\n지속 %s / 재사용 %s\n대상 %s\n이전 명칭 %s\n\n%s\n\n공식 출처: %s" % [str(row.name),str(row.get("display_class"," · ".join(row.get("classes",[row["class"]])))),str(row.grade) + (" (TWILIGHT)" if row.get("design_provenance",{}).get("grade",{}).get("status","") in ["local_design","existing_shared_policy"] else ""),mode_label(row),str(row.desc),value_text(row.minimum_level),value_text(row.mp),value_text(row.hp),material_text,duration,value_text(row.cooldown,"초"),str(spec.get("target","미확인"))," · ".join(aliases) if not aliases.is_empty() else "없음",blocked_reason(row),str(spec.get("source_url",""))]) + "\n사용 무기 " + weapon_text + "\n선행 스킬 " + prerequisite + class_facts + preview_note

static func runtime_text(row: Dictionary) -> String:
	var source: Dictionary = row.official
	var official_mp: Variant = source.get("mp_cost",source.get("mp"))
	var official_duration: Variant = source.get("duration_seconds",source.get("duration"))
	var text := "[font_size=20]%s[/font_size]\n%s · %s · %s\n%s\n\n공식 공개: Lv.%s / MP %s / 지속 %s\n공식 대상: %s\n\n%s\n" % [str(row.name),str(row.get("display_class"," · ".join(row.get("classes",[row["class"]])))),str(row.grade) + (" (TWILIGHT)" if row.get("design_provenance",{}).get("grade",{}).get("status","") in ["local_design","existing_shared_policy"] else ""),mode_label(row),str(row.desc),value_text(row.minimum_level),value_text(official_mp),value_text(official_duration),str(source.get("target","미확인")),"원본 523 수치 · 일부 추정" if row.has("weapon_effects") or row.get("design_provenance",{}).get("local_kind",{}).get("status","")=="original523" else "TWILIGHT 설계 · 원작 수치 아님"]
	var labels := {"cooldown":"재사용(초)","book_cost":"스킬북(아데나)","proc_chance":"발동 확률","proc_cooldown":"발동 간격(초)","power":"추가 피해","heal":"치유량","stats":"버프","passive_stats":"패시브","proc_mp":"발동 MP","wing_reduction":"윙 실드 경감","dash_distance":"대시 거리"}
	for key: String in labels:
		# The resolved description already shows the complete roll. Its former
		# flat heal and the generic attack power are not additional effects.
		if row.has("heal_dice") and key in ["heal", "power"]: continue
		if row.has("source_damage_dice") and key == "power": continue
		if row.has(key):
			var value: Variant = row[key]
			if key=="proc_chance": value = String.num(float(value)*100,2)+"%"
			elif value is Dictionary:
				var names := {"attackSpeed":"공격속도(%)","meleeHit":"근거리 명중","rangedHit":"원거리 명중","meleeDamage":"근거리 피해","def":"방어","speed":"이동 배율","attackRangeCells":"사거리(칸)"}
				var parts := PackedStringArray()
				for stat: String in value: parts.append(str(names.get(stat,stat))+" "+str(value[stat]))
				value = " · ".join(parts) if not parts.is_empty() else "해당 없음"
			text += str(labels[key])+": "+str(value)+"\n"
	for phase: String in ["items","proc_items"]:
		var materials := PackedStringArray()
		for item: String in row.get(phase,{}): materials.append(item+" "+str(row[phase][item])+"개")
		text += ("시전 재료: " if phase=="items" else "\n발동 재료: ") + (" · ".join(materials) if not materials.is_empty() else "없음 (TWILIGHT)")
	# A switch or proc without a list names its weapon in the text above.
	if not row.get("weapons",[]).is_empty(): text += "\n무기: "+", ".join(row.weapons)
	text += "\n이전 명칭: "+str(row.historical_aliases)
	return text
