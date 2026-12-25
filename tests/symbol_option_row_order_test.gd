extends SceneTree
## 문양 window (source_main_symbol_window.gd) stage option list order.
## Device bug: the 아인하사드 list read "IX 27단계, X 30단계, I 3단계, II 6단계,
## III 9단계, IV 12단계, VI 18단계, VII, VIII, IX 27단계 ..." because the rows
## followed the cache's SymbolBonus table-ID order, which restarts the stage
## sequence for every UIPriority group (and that group has no 15단계 row).
## Original basis: SymbolBonus.Enchant (stage), SymbolBonus.UIPriority (order
## inside a stage), SymbolEnchant.UIText (the Roman tier per stage, blank for
## 0~2). Rows are lit (Nd_On) once the stage reaches their Enchant, and the
## page's Enchant_<n> parts play On_Loop for n <= stage.
## No pack: synthetic rows reproduce the bug and prove the order, then the
## committed cache (data/growth/symbol_source523.json) is checked the same way.
## Pack (optional, prints EMBLEM_STAGE_LIST_* lines for another session):
##  - the original definition archive installed (current523_definition_rows):
##    the original SymbolBonus / SymbolEnchant rows of 아인하사드;
##  - -- --pack=<private original main UI pack dir>: Symbol_All mounted on the
##    아인하사드 page at stage 8, the rows as placed and the parts' clips.
## Release view: an original text node draws source_text.shown_text(); with
## build_flags.release_screens_preview on, no row may show the TWILIGHT note
## "설정 가능" (or "근사"), while numerals, order and lit states stay.
const WINDOW=preload("res://scripts/ui/original_ui/source_main_symbol_window.gd")
const SOURCE523=preload("res://scripts/growth/symbol_source523.gd")
const SOURCE_PACK=preload("res://scripts/ui/original_ui/source_pack.gd")
const OPTIONS=preload("res://scripts/ui/original_ui/source_item_option_rows.gd")
const COMMON=preload("res://scripts/resources/current523_definition_rows.gd")
const SOURCE_TEXT=preload("res://scripts/ui/original_ui/source_text.gd")
const FLAGS=preload("res://scripts/boot/build_flags.gd")
## The numeral the old code derived (at/3-1 clamped) - only to show "before".
const OLD_ROMAN: Array[String]=["Ⅰ","Ⅱ","Ⅲ","Ⅳ","Ⅴ","Ⅵ","Ⅶ","Ⅷ","Ⅸ","Ⅹ"]
const TIERS: Array[String]=["I","II","III","IV","V","VI","VII","VIII","IX","X"]
var checks: int=0
var failures: Array[String]=[]

class FakeGrowth extends RefCounted:
	var source523
	var development: bool=false
	var state: Dictionary={"points":0,"emblems":{}}
	var config: Dictionary={"emblems":[]}
	var rerolls: Dictionary={}
	func _init(source) -> void:
		source523=source
		for id: String in ["eva","paagrio","maphr","sayha","grankain","einhasad","shilen"]:config.emblems.append({"id":id,"name":id})
	func progress(id: String) -> Dictionary:
		return state.emblems.get(id,{"stage":0,"attempts":0,"spent":0}).duplicate(true)
	func probabilities(_id: String) -> Array:
		return [62.5,33.0,4.5]
	func symbol_stage_limit() -> int:
		return 30
	func quote(action: String, id: String="", count: int=1) -> Dictionary:
		return {"ok":false,"message":"%s %s %d" % [action,id,count]}

class FakeHud extends Node:
	func show_message(_text: String) -> void:
		pass

class FakeWorld extends Node:
	var growth: RefCounted

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		print("SYMBOL_OPTION_ROW_ORDER_FAIL "+label)

func _initialize() -> void:
	_run.call_deferred()

## Synthetic SymbolBonus rows laid out like the 아인하사드 cache: one per-stage
## group (UIPriority 0), then a UIPriority 1 group for 3..30, then a UIPriority
## 2 group without 15단계 (one estimate row at 12단계), IDs ascending.
static func _synthetic_rows() -> Array:
	var rows: Array=[]
	var id: int=1000
	for at: int in range(1,31):
		rows.append(_detail(id,at,0,""));id+=10
	for at: int in range(3,31,3):
		rows.append(_detail(id,at,1,""));id+=10
	for at: int in [3,6,9,12,18,21,24,27,30]:
		rows.append(_detail(id,at,2,"estimate: synthetic" if at==12 else ""));id+=10
	return rows

static func _detail(id: int, at: int, priority: int, policy: String) -> Dictionary:
	var detail: Dictionary={"row":{"ID":id,"SymbolTypeID":999,"Enchant":at,"BonusID":id+1,"UIPriority":priority},
		"display_name":"합성%d" % id,"description":{},"bonus_type":{"Name":"Synthetic"},
		"bonus":{"Value":1,"BonusApplicationTypeID":0},"unit":{"Name":"Value"},"status":"applied"}
	if not policy.is_empty():detail["local_policy"]=policy
	return detail

## Synthetic SymbolEnchant: the same shape as the original table (0..30).
static func _synthetic_levels() -> Array:
	var rows: Array=[]
	for at: int in range(31):
		rows.append({"Enchant":at,"UIText":" " if at<3 else TIERS[at/3-1],"EnchantLevel":at/3})
	return rows

static func _old_numeral(at: int) -> String:
	return OLD_ROMAN[clampi(at/3-1,0,OLD_ROMAN.size()-1)]

## [{num,text,on,id}] read back from the row specs the window built.
static func _shown(rows: Array, ordered: Array) -> Array:
	var shown: Array=[]
	for index: int in range(rows.size()):
		var spec: Dictionary=rows[index].spec
		if int(rows[index].get("grade",0))>0:continue
		shown.append({"num":str(spec["Panel_List/Nd_On/Label_Num"].text),"text":str(spec["Panel_List/Nd_On/Label_Buff"].text),
			"on":bool(spec["Panel_List/Nd_On"].visible),"off":bool(spec["Panel_List/Nd_Off"].visible),
			"id":int(ordered[index].row.ID) if index<ordered.size() else -1})
	return shown

func _verify(label: String, normal: Array, window, growth: FakeGrowth, stage: int) -> Array:
	var rows: Array=window._option_rows(growth,stage,[])
	var ordered: Array=WINDOW.stage_option_order(normal)
	var shown: Array=_shown(rows,ordered)
	check(shown.size()==normal.size(),label+": every original row is listed: %d/%d" % [shown.size(),normal.size()])
	var ids: Dictionary={}
	for detail: Dictionary in normal:ids[int(detail.row.ID)]=int(ids.get(int(detail.row.ID),0))+1
	var seen: Dictionary={}
	for row: Dictionary in shown:seen[row.id]=int(seen.get(row.id,0))+1
	check(seen==ids,label+": each original row exactly once (no duplicate, none missing)")
	var previous: Array=[-1,-1,-1]
	var sorted: bool=true
	for detail: Dictionary in ordered:
		var key: Array=[int(detail.row.Enchant),int(detail.row.get("UIPriority",0)),int(detail.row.ID)]
		if key<previous:sorted=false
		previous=key
	check(sorted,label+": rows follow Enchant, then UIPriority, then ID")
	# Tier blocks I..X: each appears once, contiguous, in order.
	var blocks: Array[String]=[]
	for row: Dictionary in shown:
		if row.num.is_empty():continue
		if blocks.is_empty() or blocks[-1]!=row.num:blocks.append(row.num)
	var present: Array[String]=[]
	for tier: String in TIERS:
		if blocks.has(tier):present.append(tier)
	check(blocks==present,label+": tier blocks I..X are contiguous and in order: "+str(blocks))
	for index: int in range(shown.size()):
		var at: int=int(ordered[index].row.Enchant)
		var expected: String="" if at<3 else TIERS[at/3-1]
		if shown[index].num!=expected:
			check(false,label+": row %d stage %d numeral %s != SymbolEnchant.UIText %s" % [index,at,shown[index].num,expected])
			break
		if shown[index].on!=(at<=stage) or shown[index].off==shown[index].on:
			check(false,label+": row %d stage %d lit state wrong at stage %d" % [index,at,stage])
			break
		# Label_Buff is the option alone; the tier is the numeral's.
		if shown[index].text!=growth.source523.option_text(ordered[index]) or shown[index].text.contains("단계") or shown[index].text.contains(".0"):
			check(false,label+": row %d text %s" % [index,shown[index].text])
			break
	return shown

func _run() -> void:
	var host:=FakeWorld.new()
	var hud:=FakeHud.new()
	host.add_child(hud)
	root.add_child(host)
	var window=WINDOW.new()
	window._hud=weakref(hud)
	window.selected="einhasad"

	# 1) Synthetic rows (no pack).
	var synthetic=SOURCE523.new()
	var normal: Array=_synthetic_rows()
	synthetic.data={"emblems":{"einhasad":{"normal":normal,"absolute":{"2":{"options":[_detail(9000,30,0,"estimate: synthetic")]}}}},"enchant_levels":_synthetic_levels()}
	var growth:=FakeGrowth.new(synthetic)
	host.growth=growth
	var before: Array[String]=[]
	for detail: Dictionary in normal:before.append("%s %d" % [_old_numeral(int(detail.row.Enchant)),int(detail.row.Enchant)])
	var window_before: Array[String]=[]
	for index: int in range(38,48):window_before.append(before[index])
	check(window_before==["Ⅸ 27","Ⅹ 30","Ⅰ 3","Ⅱ 6","Ⅲ 9","Ⅳ 12","Ⅵ 18","Ⅶ 21","Ⅷ 24","Ⅸ 27"],
		"synthetic table-ID order reproduces the device list (IX X I II III IV VI ... IX): "+str(window_before))
	var shown: Array=_verify("synthetic",normal,window,growth,8)
	var on_tiers: Dictionary={}
	for row: Dictionary in shown:
		if row.on and not row.num.is_empty():on_tiers[row.num]=true
	check(on_tiers.keys()==["I","II"],"stage 8: tiers I and II are acquired, III+ not: "+str(on_tiers.keys()))
	var configurable: Array=shown.filter(func(row: Dictionary) -> bool: return row.text.contains("설정 가능"))
	check(configurable.size()==1 and configurable[0].num=="IV" and not configurable[0].on,
		"the estimate row keeps its 설정 가능 note at IV 12단계 and is lit only by the stage rule: "+str(configurable))
	check(shown[0].num=="" and shown[0].text=="합성1000 +1","1~2단계 rows carry the original blank UIText and only their option: "+str(shown[0]))
	var lit: Array[int]=[]
	for index: int in range(1,WINDOW.PARTS+1):
		if WINDOW.part_clip(index,8)=="On_Loop":lit.append(index)
	check(lit==[1,2,3,4,5,6,7,8],"stage 8 lights Enchant_1..8 and nothing else: "+str(lit))
	check(WINDOW.part_clip(1,0)=="Off" and WINDOW.part_clip(30,30)=="On_Loop","stage 0 lights none, stage 30 lights Enchant_30")
	check(WINDOW._grade_clip(8)=="Grade_6" and WINDOW._grade_clip(30)=="Grade_30","the grade clip follows the tier: "+WINDOW._grade_clip(8))
	var shuffled: Array=normal.duplicate()
	shuffled.reverse()
	var again: Array=WINDOW.stage_option_order(shuffled)
	var same: bool=again.size()==normal.size()
	for index: int in range(mini(again.size(),normal.size())):
		if int(again[index].row.ID)!=int(WINDOW.stage_option_order(normal)[index].row.ID):same=false
	check(same,"the order does not depend on the cache order")

	_release_view("synthetic",window._option_rows(growth,8,[]),"합성")

	# 2) The committed cache of the original rows (no pack needed).
	var cached=SOURCE523.new()
	var real: Array=cached.data.get("emblems",{}).get("einhasad",{}).get("normal",[])
	check(real.size()>0 and cached.stage_text(3)=="I" and cached.stage_text(30)=="X" and cached.stage_text(2)=="",
		"cache SymbolEnchant.UIText: 3=I, 30=X, 2 blank")
	var real_growth:=FakeGrowth.new(cached)
	host.growth=real_growth
	var old_sequence: PackedStringArray=[]
	for detail: Dictionary in real:old_sequence.append("%s %d단계" % [_old_numeral(int(detail.row.Enchant)),int(detail.row.Enchant)])
	print("EMBLEM_STAGE_LIST_BEFORE einhasad ",", ".join(old_sequence))
	var real_shown: Array=_verify("cache einhasad",real,window,real_growth,8)
	var new_sequence: PackedStringArray=[]
	for row: Dictionary in real_shown:new_sequence.append("%s %s%s" % [row.num if not row.num.is_empty() else "-",row.text.get_slice(" ",0)," *" if row.on else ""])
	print("EMBLEM_STAGE_LIST_AFTER einhasad stage=8 ",", ".join(new_sequence))
	_release_view("cache einhasad",window._option_rows(real_growth,8,[]),"대미지 감소 무시")
	_option_wording(cached)
	for god: String in WINDOW.GODS:
		window.selected=god
		_verify("cache "+god,cached.data.get("emblems",{}).get(god,{}).get("normal",[]),window,real_growth,8)
	window.selected="einhasad"

	# 3) Original definition archive (pack mode): print the original rows.
	if not COMMON.identity().is_empty():_original_rows(cached)
	else:print("EMBLEM_STAGE_LIST_ORIGINAL unavailable (original definition archive not installed: %s)" % COMMON.problem())
	var pack_dir: String=""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--pack="):pack_dir=value.trim_prefix("--pack=")
	if not pack_dir.is_empty():await _mounted(pack_dir,cached)
	else:print("EMBLEM_STAGE_LIST_MOUNTED unavailable (no --pack=<original main UI pack dir>)")
	host.queue_free()
	await process_frame
	print("SYMBOL_OPTION_ROW_ORDER_RESULT ",JSON.stringify({"checks":checks,"failures":failures,
		"original_rows_checked":not COMMON.identity().is_empty(),"ui_pack_checked":not pack_dir.is_empty()}))
	quit(0 if failures.is_empty() else 1)

## Every Label_Buff / Label_Num text as the release (phone) build draws it.
func _release_view(label: String, rows: Array, estimate_prefix: String) -> void:
	var developer_note: bool=false
	FLAGS.release_screens_preview=true
	var leaked: Array=[]
	var changed: Array=[]
	var estimate_seen: bool=false
	var absolute_notes: int=0
	var absolute_clean: int=0
	for row: Dictionary in rows:
		var spec: Dictionary=row.spec
		for state: String in ["Nd_Off","Nd_On","Nd_On_MaxOption"]:
			var raw: String=str(spec["Panel_List/%s/Label_Buff" % state].text)
			var shown: String=SOURCE_TEXT.shown_text(raw)
			if shown.contains("설정 가능") or shown.contains("근사"):leaked.append(shown)
			if raw.contains("설정 가능"):
				developer_note=true
				if int(row.get("grade",0))>0 and spec["Panel_List/"+state].visible:
					absolute_notes+=1
					if not shown.is_empty() and not shown.begins_with("절대 ") and not shown.contains("자체") and not shown.contains(" · "):absolute_clean+=1
				if int(row.get("grade",0))==0 and raw.begins_with(estimate_prefix) and not shown.is_empty() and shown.begins_with(estimate_prefix) and not shown.contains(" · "):estimate_seen=true
			elif raw.find("근사")<0 and shown!=raw:changed.append([raw,shown])
			if state!="Nd_On_MaxOption":
				var num: String=str(spec["Panel_List/%s/Label_Num" % state].text)
				if SOURCE_TEXT.shown_text(num)!=num:changed.append([num,SOURCE_TEXT.shown_text(num)])
	FLAGS.release_screens_preview=false
	check(developer_note,label+": the developer text still carries the 설정 가능 note (existing developer pattern)")
	check(leaked.is_empty(),label+": release view shows no 설정 가능 / 근사: "+str(leaked.slice(0,3)))
	check(estimate_seen,label+": release view keeps the estimate row's option and value, only the note is gone")
	check(absolute_notes==absolute_clean and absolute_notes>0,
		label+": 절대 옵션 estimate rows show the option and its value alone: %d/%d" % [absolute_clean,absolute_notes])
	check(changed.is_empty(),label+": release view leaves every other row text and numeral as is: "+str(changed.slice(0,3)))
	var developer_shown: String=""
	for row: Dictionary in rows:
		var raw: String=str(row.spec["Panel_List/Nd_Off/Label_Buff"].text)
		if raw.contains("설정 가능"):developer_shown=SOURCE_TEXT.shown_text(raw)
	check(not FLAGS.developer_ui() or developer_shown.contains("설정 가능"),label+": developer builds keep the note")

## The original wording: UIBonusTypeView names, prefixes and units, no " .0",
## no PVE in place of PVP, one row per 절대 옵션 (UISymbolAbsoluteDesc sentence).
func _option_wording(cached) -> void:
	var lines: Dictionary={}
	for god: String in WINDOW.GODS:
		for detail: Dictionary in cached.data.emblems[god].normal:lines[cached.option_text(detail)]=true
	for expected: String in ["Max HP +10","물약 회복률 +1%","물약 쿨타임 감소 5%","물리 방어력(AC) -1","무게 보너스 +5","축복 소모량 감소 1%","발동: 실렌의 장막 1%"]:
		check(lines.has(expected),"stage option is worded as the original: "+expected)
	var grades: Dictionary={"eva3":["순간이동 조종 가능"],"maphr1":["HP 30%이하 피해량 감소 3%"],"maphr2":["PVP 대미지 리덕션 +5"],"maphr4":["스턴 적중 +5%"],
		"paagrio1":["PVP 근거리 추가 대미지 +3","PVP 원거리 추가 대미지 +3","PVP 마법 추가 대미지 +3"],"paagrio3":["HP 흡수 3"],"grankain1":["스턴 상태 대미지 리덕션+5"],
		"shilen5":["PVP 근거리 회피력 무시 +2","PVP 원거리 회피력 무시 +2"]}
	for key: String in grades:
		var shown: Array[String]=cached.absolute_lines(key.left(-1),int(key.right(1)))
		check(Array(shown)==grades[key],"절대 옵션 %s is worded as the original: %s" % [key,str(shown)])
	FLAGS.release_screens_preview=true
	var armor: Array[String]=cached.absolute_lines("grankain",3)
	check(armor.size()==1 and SOURCE_TEXT.shown_text(armor[0])=="아머 브레이크 피해량 감소 18%","the three armor break bonuses are the one original sentence: "+str(armor))
	FLAGS.release_screens_preview=false
	for text: String in lines:check(not text.contains("PVE") and not text.contains("단독플레이") and not text.contains(".0"),"no own wording in a stage option: "+text)

## Pack: every text the cache produces equals the installed tables' own line.
func _original_wording(cached) -> void:
	var compared: int=0
	var differs: Array=[]
	for god: String in WINDOW.GODS:
		var native: Dictionary=cached.data.emblems[god]
		var details: Array=native.normal.duplicate()
		for grade: String in native.absolute:details.append_array(native.absolute[grade].options)
		for detail: Dictionary in details:
			var line: Dictionary=OPTIONS.line_of(detail.bonus)
			if line.is_empty():continue
			var expected: String=str(line.name)+(" "+str(line.value) if not str(line.value).is_empty() else "")
			var shown: String=cached.option_text(detail).get_slice(" · 자체",0)
			compared+=1
			if shown!=expected:differs.append([expected,shown])
	check(compared>400 and differs.is_empty(),"%d option texts equal the original UIBonusTypeView line: %s" % [compared,str(differs.slice(0,3))])
	print("SYMBOL_OPTION_ORIGINAL_WORDING compared=",compared," differs=",differs.size())
	var sentences: Dictionary={}
	for row: Dictionary in COMMON.rows("UISymbolAbsoluteDesc"):
		if not sentences.has(int(row.SymbolTypeID)):sentences[int(row.SymbolTypeID)]={}
		sentences[int(row.SymbolTypeID)][int(row.Grade)]=str(COMMON.row("DescData_Korean",int(row.DescID)).get("Description",""))
	check(sentences==SOURCE523.ABSOLUTE_SENTENCES,"the 절대 옵션 sentences equal UISymbolAbsoluteDesc: "+str(sentences))
	check(str(COMMON.row("DescData_Korean",int(COMMON.row("InvokeOption",15333).get("DescID",0))).get("Description",""))==SOURCE523.VEIL_NAME,"the invoke option keeps its original name")

func _original_rows(cached) -> void:
	_original_wording(cached)
	var type_id: int=-1
	for row: Dictionary in COMMON.rows("SymbolType"):
		if str(row.get("Name",""))=="Einhasad":type_id=int(row.ID)
	print("EMBLEM_STAGE_LIST_ORIGINAL_SYMBOL_TYPE Einhasad ID=",type_id)
	var original: Array=[]
	for row: Dictionary in COMMON.rows("SymbolBonus"):
		if int(row.get("SymbolTypeID",-1))==type_id:
			original.append(row)
			print("EMBLEM_STAGE_LIST_ORIGINAL_ROW ID=%d Enchant=%d UIPriority=%d BonusID=%d" % [int(row.ID),int(row.Enchant),int(row.get("UIPriority",-1)),int(row.BonusID)])
	var symbol_type: Dictionary=COMMON.row("SymbolType",type_id)
	for field: String in ["DescID","ShortDescID"]:
		var desc: Array[Dictionary]=COMMON.related("DescData_Korean","ID",int(symbol_type.get(field,0)))
		print("EMBLEM_STAGE_LIST_ORIGINAL_DESC SymbolType.%s=%d text=%s" % [field,int(symbol_type.get(field,0)),JSON.stringify(desc[-1].get("Description","")) if not desc.is_empty() else "<none>"])
	for row: Dictionary in original:
		if int(row.get("UIPriority",-1))!=0:continue
		var bonus: Dictionary=COMMON.row("Bonus",int(row.BonusID))
		var kind: Dictionary=COMMON.row("BonusType",int(bonus.get("BonusTypeID",0)))
		print("EMBLEM_STAGE_LIST_ORIGINAL_PRIORITY0 ID=%d Enchant=%d Value=%s BonusType=%s DescPriority=%s IsShowOnToolTip=%s" % [int(row.ID),int(row.Enchant),str(bonus.get("Value")),str(kind.get("Name")),str(kind.get("DescPriority")),str(kind.get("IsShowOnToolTip"))])
	for row: Dictionary in COMMON.rows("SymbolEnchant"):
		print("EMBLEM_STAGE_LIST_ORIGINAL_UITEXT Enchant=%d UIText=%s EnchantLevel=%d" % [int(row.Enchant),str(row.get("UIText","")).strip_edges(),int(row.get("EnchantLevel",-1))])
	var cached_ids: Array=[]
	for detail: Dictionary in cached.data.get("emblems",{}).get("einhasad",{}).get("normal",[]):cached_ids.append(int(detail.row.ID))
	var original_ids: Array=[]
	for row: Dictionary in original:original_ids.append(int(row.ID))
	cached_ids.sort();original_ids.sort()
	check(cached_ids==original_ids,"the cache lists exactly the original 아인하사드 SymbolBonus rows")
	print("EMBLEM_STAGE_LIST_ORIGINAL_MATCH ",cached_ids==original_ids," rows=",original_ids.size())

func _mounted(pack_dir: String, cached) -> void:
	var receipt: Variant=JSON.parse_string(FileAccess.get_file_as_string(pack_dir.path_join("receipt.json")))
	check(receipt is Dictionary,"pack receipt readable")
	if not receipt is Dictionary:return
	var pack=SOURCE_PACK.new()
	var loaded: Dictionary=pack.open(pack_dir,str(receipt.manifest_sha256))
	check(loaded.get("ok",false),"pack opens: "+str(loaded))
	if not loaded.get("ok",false):return
	var world:=FakeWorld.new()
	var growth:=FakeGrowth.new(cached)
	growth.state.emblems["einhasad"]={"stage":8,"attempts":6,"spent":0}
	world.growth=growth
	var hud:=FakeHud.new()
	world.add_child(hud)
	root.add_child(world)
	var parent:=Node2D.new()
	root.add_child(parent)
	var window=WINDOW.new()
	check(window.configure(pack,hud).get("ok",false),"window configures")
	var opened: Dictionary=window.open(parent,"einhasad")
	check(opened.get("handled",false),"Symbol_All mounts on 아인하사드: "+str(opened.get("code","")))
	if opened.get("handled",false):
		var key: String=window._list(window._scene,window._out,WINDOW.OPTION_LIST).key
		var step: float=float(window._scrolls[key].pitch)
		var value: float=0.0
		var printed: Dictionary={}
		while true:
			window._scroll_to(key,value)
			for index: int in window._option_views:
				if printed.has(index):continue
				var view: Dictionary=window._option_views[index]
				var spec: Dictionary=window._shown_options[index].spec
				var max_row: bool=spec.get("Panel_List/Nd_On_MaxOption",{}).get("visible",false)
				var state: String="Nd_On_MaxOption" if max_row else ("Nd_On" if spec["Panel_List/Nd_On"].visible else "Nd_Off")
				var label: Dictionary=window._locate(view.scene,view.out,"Panel_List/%s/Label_Buff" % state)
				var buff: String=str(spec["Panel_List/%s/Label_Buff" % state].text)
				FLAGS.release_screens_preview=true
				var release: String=SOURCE_TEXT.shown_text(buff)
				FLAGS.release_screens_preview=false
				check(not release.contains("설정 가능") and not release.contains("근사"),"pack row %d release text has no TWILIGHT note: %s" % [index,release])
				print("EMBLEM_STAGE_LIST_SHOWN index=%d y=%.1f state=%s num=%s text=%s release=%s located=%s" % [index,view.scene.position.y,state,
					str(spec.get("Panel_List/%s/Label_Num" % state,{}).get("text","")),buff,release,label.get("ok",false)])
				printed[index]=true
			if value<=float(window._scrolls[key].min):break
			value=maxf(float(window._scrolls[key].min),value-step)
		check(printed.size()==window._shown_options.size(),"every row was mounted while scrolling: %d/%d" % [printed.size(),window._shown_options.size()])
		for index: int in range(1,WINDOW.PARTS+1):
			var part: Dictionary=window._locate(window._scene,window._out,"Symbol_Tap_Einhasad/Nd_Symbol/Nd_Parts/Enchant_%d" % index)
			var clip: String="?"
			if part.get("ok",false):
				var holder: Variant=part.player.source_nodes.get(part.offset)
				var player: Variant=(holder.get_meta("source_project_player") if holder.has_meta("source_project_player") else null) if is_instance_valid(holder) else null
				if player!=null:clip=str(player.playback_status().get("clip","?"))
			print("EMBLEM_STAGE_LIST_PART Enchant_%d expected=%s clip=%s" % [index,WINDOW.part_clip(index,8),clip])
	window.close()
	window.discard_parked_scene()
	await process_frame
	parent.queue_free()
	world.queue_free()
