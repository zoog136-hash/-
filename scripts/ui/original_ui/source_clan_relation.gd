extends RefCounted
## 혈맹 정보's right side (Clan_Tab_Join_Info Nd_Relation): the 적대 혈맹 /
## 동맹 혈맹 / 동맹 요청 tabs over their own original pages. The clans, limits and
## the one day an enemy must stay are clan523_society's. 등록 / 요청 open the
## clan list of 혈맹 관리; 삭제 asks with the original count text. 공유, the
## memo of 세부 정보 and the clan marks have no rule in this game and stay out.
const Tree523=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const Roster=preload("res://scripts/ui/original_ui/source_clan_roster.gd")
const Review=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
const STATE=preload("res://scripts/ai_users/ai_user_state.gd")
const PAGES={"enemy":"UI/Clan/Clan_Tab_Join_Info_Enemy.csb","ally":"UI/Clan/Clan_Tab_Join_Info_Alliance.csb","request":"UI/Clan/Clan_Tab_Join_Info_Request.csb"}
const ROWS={"enemy":"UI/Clan/Clan_List_Join_Enemy.csb","ally":"UI/Clan/Clan_List_Join_Alliance.csb"}
const TABS={"enemy":"Btn_Enemy","ally":"Btn_Alliance","request":"Btn_Request"}
const SPANS={
	"UI/Clan/Clan_Tab_Join_Info_Enemy.csb":[20350869,99660,"32b584240d383b07b54c933dca4c97f247186be1d3b54a69811a9d01c3d0a8e5"],
	"UI/Clan/Clan_Tab_Join_Info_Alliance.csb":[20450572,92913,"4349ac84b72194b14c2c1b763bc3cfcac82d3739a0d9277ddd4c3acc2bf22e8f"],
	"UI/Clan/Clan_Tab_Join_Info_Request.csb":[20543527,47684,"d957db70803765245977919077da2da37a597f2950ebd2a0c0719041b150673b"],
	"UI/Clan/Clan_List_Join_Enemy.csb":[24149166,44930,"f5e6cb157a188e767983a2edf1677a029eda7dac3393749693c084b6c6642d0f"],
	"UI/Clan/Clan_List_Join_Alliance.csb":[23586087,41417,"5eefe835a1953ef36e1dfd63bbef075e08a5941e7ca4d0142cc6919b10ae853a"]
}
## The pages' own clip that shows the list, and the rows' check states.
const LIST_FRAME: float=70.0
const CHECK_FRAME: float=45.0
const UNCHECK_FRAME: float=80.0
var tab: String="enemy"
var checked: Array[String]=[]
var _key: String=""
var _records: Dictionary={}
var _host: WeakRef

func reset() -> void:
	tab="enemy"
	checked.clear()

func available(pack: RefCounted) -> bool:
	var source:=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	if pack==null or source.is_empty():return false
	var key:=str(pack.get_instance_id())+"|"+source
	if key!=_key:
		_key=key
		_records=Roster.read_records(source.get_base_dir().path_join("complete_pack/original_ui.json"),SPANS)
	return not _records.is_empty()

## The tab buttons of the mounted 혈맹 정보 page.
func tab_spec(host: RefCounted, prefix: String) -> Dictionary:
	_host=weakref(host)
	# The window hides its own Nd_TabMenu (창설) by the same name.
	var spec: Dictionary={prefix+"Nd_TabMenu":{"visible":true},prefix+"Nd_TabMenu/Sprite_New":{"visible":false}}
	for name: String in TABS:
		spec[prefix+"Nd_TabMenu/"+TABS[name]+"_On"]={"visible":name==tab}
		spec[prefix+"Nd_TabMenu/"+TABS[name]+"_Off"]={"visible":name!=tab,"activate":_select.bind(name)}
	return spec

func _society() -> RefCounted:
	return _host.get_ref()._world.get_ref().ai_users.society()

func _clans() -> Array:
	var state: Object=_society().ai
	return STATE.rules().get("clans",[]).filter(func(clan: Dictionary) -> bool:
		return state.declared(str(clan.id)) if tab=="enemy" else tab=="ally" and state.allied(str(clan.id)))

func mount(host: RefCounted, parent: Node2D) -> Dictionary:
	var pack: RefCounted=host._pack
	var member: String=PAGES[tab]
	var clans: Array=_clans()
	checked.assign(checked.filter(func(id: String) -> bool:return clans.any(func(clan: Dictionary) -> bool:return str(clan.id)==id)))
	var policies: Dictionary=_society().rules().get("policies",{})
	var scroll: RefCounted=host.WeeklyScroll.new()
	var spec: Dictionary={"Nd_Details":{"exclude":true},"Btn_Share":{"exclude":true},"Text_Message":{"visible":clans.is_empty()},"ListView":{"input":scroll.input}}
	for button: String in ["Btn_Register","Btn_Request"]:
		spec[button]={"activate":host._manage.bind("diplomacy")}
	spec["Btn_Delete"]={"activate":_delete,"displaystate":not checked.is_empty()}
	spec["Btn_Delete/Normal"]={"visible":not checked.is_empty()}
	spec["Btn_Delete/Disabled"]={"visible":checked.is_empty()}
	if tab=="request":
		# An AI clan answers a request at once: none is ever waiting.
		spec["Nd_Receive"]={"exclude":true}
		spec["Nd_Send"]={"visible":true}
		spec["Nd_Send/Btn_Cancel"]={"exclude":true}
		spec["Nd_Number"]={"exclude":true}
	else:
		var limit: int=int(policies.get("MaxEnemyClanCount" if tab=="enemy" else "MaxAllyClanCount",0))
		spec["Nd_Number/Text_Number"]={"role":"source_text","text":"%s %d/%d" % ["적대 혈맹" if tab=="enemy" else "동맹 혈맹",clans.size(),limit]}
	var tree:=Tree523.new(pack,{},true)
	var reads: Dictionary={}
	for key: String in _records:reads["scene|"+str(pack.get_instance_id())+"|"+key]=_records[key]
	var out: Dictionary={}
	var built:=tree.scene_of(member,spec,out,reads)
	if not built.get("ok",false):return built
	parent.add_child(built.scene)
	if tab=="request":return {"ok":true}
	built.scene.seek_frame(LIST_FRAME)
	var content: Variant=host._list_content(built.scene,out,"ListView")
	if not is_instance_valid(content):return {"ok":false,"code":"clan_relation_list_missing"}
	var size:=Tree523.list_size(out,pack,member,"ListView",reads)
	var lines: Array[Node2D]=[]
	var height: float=1.0
	for index: int in clans.size():
		var line:=tree.scene_of(ROWS[tab],_row(clans[index]),{},reads)
		if not line.get("ok",false):return line
		height=tree.add_row(content,ROWS[tab],line.scene,index,size,0.0,reads)
		line.scene.seek_frame(CHECK_FRAME if checked.has(str(clans[index].id)) else UNCHECK_FRAME)
		lines.append(line.scene)
	scroll.bind(content,lines,height,size.y)
	return {"ok":true}

func _row(clan: Dictionary) -> Dictionary:
	var id: String=str(clan.id)
	var spec: Dictionary={"Btn_List":{"activate":_toggle.bind(id)},"Btn_CheckBox":{"activate":_toggle.bind(id)},
		"Btn_List/Label_Name":{"role":"source_text","text":str(clan.get("name",""))}}
	for name: String in ["Fx_Select_ClanList","Icn_Mark_Dummy","Label_Leader","Btn_List/Button"]:spec[name]={"exclude":true}
	# The time left until the enemy may be deleted.
	var wait: int=_society().withdraw_wait(id) if tab=="enemy" else 0
	spec["Label_Time"]={"role":"source_text","text":"%02d:%02d" % [wait/3600,wait/60%60]} if wait>0 else {"exclude":true}
	return spec

func _select(name: String) -> Dictionary:
	tab=name
	checked.clear()
	return _host.get_ref().refresh()

func _toggle(id: String) -> Dictionary:
	if checked.has(id):checked.erase(id)
	else:checked.append(id)
	return _host.get_ref().refresh()

func _delete() -> Dictionary:
	var host: RefCounted=_host.get_ref()
	if checked.is_empty():return {"ok":false}
	if tab=="enemy" and checked.any(func(id: String) -> bool:return _society().withdraw_wait(id)>0):
		host._say(host.original_text(58298,"적대 해제 대기시간이 남아 있어 삭제할 수 없습니다."))
		return {"ok":false,"reason":"withdraw_wait"}
	var enemy: bool=tab=="enemy"
	var body: String=host.original_text(55224,"선택한 {0}개의 적대 혈맹을 적대 혈맹 대상에서 삭제하시겠습니까?") if enemy else host.original_text(55214,"선택한 {0}개의 동맹 혈맹을 동맹 혈맹 대상에서 삭제하시겠습니까?")
	Review.request(host._hud.get_ref(),"적대 혈맹" if enemy else "동맹 혈맹",body.replace("{0}",str(checked.size())),"삭제",_deleted.bind(checked.duplicate(),enemy))
	return {"ok":true,"review":"delete"}

func _deleted(_count: int, ids: Array, enemy: bool) -> void:
	var host: RefCounted=_host.get_ref()
	if host==null or not host.is_open():return
	var done: int=0
	for id: String in ids:
		if host._world.get_ref().ai_users.clan_action("withdraw" if enemy else "break",id).get("ok",false):done+=1
	checked.clear()
	if done>0:host._say((host.original_text(55244,"적대 혈맹 {0}개가 삭제되었습니다.") if enemy else host.original_text(55234,"동맹 혈맹 {0}개가 삭제되었습니다.")).replace("{0}",str(done)))
	host.refresh()
