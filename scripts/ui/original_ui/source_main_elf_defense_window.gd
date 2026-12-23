extends "res://scripts/ui/original_ui/source_main_window_kit.gd"
## The original 요정 숲 방어전 page (UI/Mission/Mission_Dungeon_ElfDefense, a
## page of Mission_Dungeon_All), opened from 요정 숲·영지 활동
## (content523_panel.gd). Original: the page's art, title, Btn_Back,
## Btn_Reward, the quest row's place, and the row, card and slot scenes.
## TWILIGHT choices (no original basis):
##   - the six 듀펠게넌 잔당 토벌 entry cards (elf_entry_cards.gd) lie on the
##     page itself; the client's own way to them (Btn_Dungeon, one grade) and
##     the tab column are not shown;
##   - the quest row shows one win reward (`shown_reward`);
##   - Btn_Reward shows all twelve rows in two columns in place of the cards,
##     without the page's picture (the row titles are hard to read over it);
##   - Label_Notice holds TWILIGHT's own rules (its authored text is 오림의
##     흔적's; the client's notice names match hours, grade decay and a daily
##     monster type this game does not have).
## Not shown because this offline game has no such function: the matching
## panel, the monster type, Btn_Shop and Btn_HelpBox (its original help
## member is not in the pack).
## The list's full-screen Btn_Close behind the page takes taps and does
## nothing: the client's page picture lies over it, so a tap that misses a
## card or a row must not leave the page.
## No rule is decided here: the panel's enter and claim actions run as from
## its own page (content523.enter_elf / claim_elf_reward).
const Dungeon=preload("res://scripts/ui/original_ui/source_main_dungeon_window.gd")
const Cards=preload("res://scripts/content523/elf_entry_cards.gd")
const RewardRows=preload("res://scripts/content523/elf_reward_rows.gd")
const PAGE="UI/Mission/Mission_Dungeon_ElfDefense.csb"
const P="Mission_Dungeon_ElfDefense/"
const NOTICE=P+"Label_Notice"
const PICTURE=P+"Panel_ElfDefensePage/Img_ChapterImg01"
const REWARD_BUTTON=P+"Nd_Title/Nd_Reward"
## Parts of the page without a function here.
const HIDDEN: Array[String]=["Mission_Panel_ElfDefense","Mission_List_ElfDefense_Quest","Nd_Title/Nd_Monster","Nd_Title/Nd_Dungeon","Nd_Title/Btn_Shop","Nd_Title/Nd_Reward/Sp_New","Btn_HelpBox"]
## The dungeon list's other pages (its own page names).
const OTHER_PAGES: Array[String]=["Mission_Dungeon_Special","Mission_Dungeon_Trial","Mission_Dungeon_TrialTower","Mission_Dungeon_TracesOrim","Mission_Popup_Time","ListView_Button"]
## The authored card starts 12.4 above Btn_Reward's lower edge: the row of
## cards is moved down to that edge, so neither takes the other's taps.
const CARD_DROP: float=12.42
## The authored place of Mission_List_ElfDefense_Quest in the page.
const QUEST_AT=Vector2(0.7035,201.3842)
## TWILIGHT placement of the twelve rows: two columns, rows 68 apart.
const REWARD_COLUMN: float=254.0
const REWARD_TOP: float=-155.0
const REWARD_PITCH: float=68.0
const REWARD_LINES: int=6
var _page: WeakRef
var _content: Node2D
var _rows_kit: RefCounted
var rewards_open: bool=false
## The last entry's or claim's answer, Label_Notice's third line: the HUD's
## message line would lie over the quest row.
var answer: String=""

func required_members() -> Array[String]:
	return [Dungeon.ROOT,PAGE,Dungeon.SPECIAL_ROW,RewardRows.ROW,RewardRows.SLOT]

func _root_member() -> String:
	return Dungeon.ROOT

func _root_position() -> Vector2:
	return Dungeon.LAYOUT_POSITION

## `page`: the 요정 숲·영지 활동 panel (elf_view, enter_elf_grade, claim_elf_win).
func open(parent: Node, page: Object) -> Dictionary:
	if not is_instance_valid(page) or not page.has_method("elf_view"):return _fail("source_elf_defense_page_unavailable")
	close()
	_page=weakref(page)
	rewards_open=false
	answer=""
	if _rows_kit==null:
		var kit=RewardRows.new()
		var configured: Dictionary=kit.configure(_pack,hud())
		if not configured.get("ok",false):return configured
		_rows_kit=kit
	var opened: Dictionary=open_window(parent)
	if not opened.get("ok",false):close()
	return opened

func close() -> void:
	_content=null
	super.close()

func _spec() -> Dictionary:
	var spec: Dictionary={"Mission_Dungeon_ElfDefense":{"visible":true},
		P+"Btn_Back":{"activate":Callable(self,"_close_requested")},
		REWARD_BUTTON:{"visible":true},
		REWARD_BUTTON+"/Btn_Reward":{"activate":Callable(self,"_open_rewards")},
		PICTURE:{"visible":true},
		NOTICE:{"role":"source_text","text":_notice()}}
	for name: String in Dungeon.OTHER:
		if name!="Mission_Dungeon_ElfDefense":spec[name]={"exclude":true}
	for name: String in OTHER_PAGES:spec[name]={"exclude":true}
	for name: String in HIDDEN:spec[P+name]={"exclude":true}
	return spec

func _view() -> Dictionary:
	var page: Object=_page.get_ref() if _page!=null else null
	return page.elf_view() if is_instance_valid(page) else {}

func _notice() -> String:
	var view: Dictionary=_view()
	return "%s · 승리: %s\n%s%s" % [str(view.get("place","")),str(view.get("goal","")),str(view.get("progress","")),"" if answer.is_empty() else "\n"+answer]

func _fill(root: Node2D, out: Dictionary) -> Dictionary:
	# The page starts see-through at its opening clip's first frame: its own
	# loop clip, as the dungeon list's 오림의 흔적 page.
	var located: Dictionary=_locate(root,out,"Mission_Dungeon_ElfDefense")
	var holder: Variant=located.player.source_nodes.get(located.offset) if located.get("ok",false) else null
	var nested: Variant=(holder as Node).get_meta("source_project_player") if holder is Node and (holder as Node).has_meta("source_project_player") else null
	if not nested is Node2D or not nested.play("Fx_Loop",true).get("ok",false):return _fail("source_elf_defense_loop_missing")
	return _fill_content(root,out)

## Replaces only the cards / rows: the page, its art and its clip stay.
func refresh() -> Dictionary:
	if not is_open():return {"ok":true,"handled":false}
	var filled: Dictionary=_fill_content(_scene,_out)
	if filled.get("ok",false):last_result={"ok":true,"handled":true,"member":_root_member(),"filled":filled}
	return filled

func _fill_content(root: Node2D, out: Dictionary) -> Dictionary:
	var view: Dictionary=_view()
	if view.is_empty():return _fail("source_elf_defense_page_unavailable")
	var next:=Node2D.new()
	next.name="ElfDefense523Content"
	var built: Dictionary=_build_rewards(next,view) if rewards_open else _build_cards(next,view)
	if not built.get("ok",false):
		next.free()
		return built
	for pair: Array in [[PICTURE,not rewards_open],[REWARD_BUTTON,not rewards_open]]:
		var target: Dictionary=_locate(root,out,str(pair[0]))
		if not target.get("ok",false) or not target.player.set_bound_visible(target.offset,bool(pair[1])).get("ok",false):
			next.free()
			return _fail("source_elf_defense_node_missing")
	var notice: Dictionary=_locate(root,out,NOTICE)
	if notice.get("ok",false):notice.player.set_bound_text(notice.offset,_notice())
	# A press that moves off is no entry and no claim, as in the page's lists.
	_forward_row_drags(next,"ElfDefense523Content")
	var previous: Node2D=_content
	root.add_child(next)
	_content=next
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()
	return built

func _build_cards(host: Node2D, view: Dictionary) -> Dictionary:
	var cells: Array[Control]=Cards.cells(_pack,view.grades,int(view.wins),int(view.level),Callable(self,"_enter"))
	if cells.is_empty():return _fail("source_elf_defense_cards_unavailable")
	var list:=Node2D.new()
	list.name="ElfForest523Cards"
	host.add_child(list)
	var pitch: float=cells[0].size.x+Cards.GAP
	for i: int in cells.size():_put(list,cells[i],Vector2((float(i)-float(cells.size()-1)*0.5)*pitch,CARD_DROP))
	var shown: Dictionary=shown_reward(view.rewards,view.payable)
	if not shown.is_empty() and not _put_reward(host,shown,int(view.week_wins),QUEST_AT):return _fail("source_elf_defense_row_unavailable")
	return {"ok":true,"cards":cells.size(),"quest":int(shown.get("win_no",0))}

func _build_rewards(host: Node2D, view: Dictionary) -> Dictionary:
	var rows: Array=view.rewards
	var list:=Node2D.new()
	list.name="ElfForest523Rewards"
	host.add_child(list)
	for i: int in rows.size():
		var at:=Vector2(REWARD_COLUMN*(-1.0 if i<REWARD_LINES else 1.0),REWARD_TOP+REWARD_PITCH*float(i%REWARD_LINES))
		if not _put_reward(list,rows[i],int(view.week_wins),at):return _fail("source_elf_defense_row_unavailable")
	return {"ok":true,"rewards":rows.size()}

func _put_reward(host: Node2D, row: Dictionary, week_wins: int, at: Vector2) -> bool:
	var cell: Control=_rows_kit.cell(row,week_wins,Callable(self,"_claim"))
	if cell==null:return false
	_put(host,cell,at)
	return true

## The cell whose original scene's own origin lies at `at`.
static func _put(host: Node2D, cell: Control, at: Vector2) -> void:
	cell.position=at-(cell.get_child(0) as Node2D).position
	host.add_child(cell)

## The win reward the page's one quest row shows: the first that can be
## claimed now, else the first not claimed yet that the player can receive.
## A reward the claim refuses (`payable` false: 잔당 토벌 시간 충전석) comes only
## when nothing else is left; with all claimed, the last one.
static func shown_reward(rows: Array, payable: Callable) -> Dictionary:
	var open: Array=rows.filter(func(row: Dictionary) -> bool:return not bool(row.claimed))
	if open.is_empty():return rows[-1] if not rows.is_empty() else {}
	var receivable: Array=open.filter(func(row: Dictionary) -> bool:return payable.call(row))
	if not receivable.is_empty():open=receivable
	for row: Dictionary in open:
		if bool(row.reached):return row
	return open[0]

func _open_rewards() -> Dictionary:
	return _show_rewards(true)

func _show_rewards(value: bool) -> Dictionary:
	_close_item_info()
	answer=""
	rewards_open=value
	var filled: Dictionary=refresh()
	if not filled.get("ok",false):rewards_open=not value
	return filled

func _close_item_info() -> void:
	var controller: Variant=hud().get("original_main_ui_controller") if hud()!=null else null
	if is_instance_valid(controller) and controller.has_method("close_item_tooltip"):controller.close_item_tooltip()

func _claim(win_no: int) -> Dictionary:
	var page: Object=_page.get_ref() if _page!=null else null
	if not is_open() or not is_instance_valid(page):return _fail("source_elf_defense_page_unavailable")
	var result: Dictionary=page.claim_elf_win(win_no)
	answer=str(page.status.text)
	refresh()
	return result

## An entry that succeeds leaves the player on the field, as the dungeon
## list's own entries; a refusal keeps the page.
func _enter(grade_id: int) -> Dictionary:
	var page: Object=_page.get_ref() if _page!=null else null
	if not is_open() or not is_instance_valid(page):return _fail("source_elf_defense_page_unavailable")
	var result: Dictionary=page.enter_elf_grade(grade_id)
	answer=str(page.status.text)
	if not result.get("ok",false):
		refresh()
	elif is_open():
		super._close_requested()
		_message(answer)
	return result

## Btn_Back and the back key: the reward
## rows give way to the cards, the cards to 요정 숲·영지 활동.
func _close_requested() -> Dictionary:
	if rewards_open:return _show_rewards(false)
	_close_item_info()
	close()
	var owner: Object=hud()
	if owner!=null:owner.call("return_to_content523")
	return {"ok":true,"closed":true}
