extends RefCounted
## The installed UI52 keeps the Clan_All ProjectNodes in layout_sources.
## The five child records are in the selected 523 complete UI index.
const Tree523=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const Kit=preload("res://scripts/ui/original_ui/source_main_window_kit.gd")
const Review=preload("res://scripts/ui/original_ui/source_main_awakening_review.gd")
const ROOT="UI/Clan/Clan_All.csb"
const ROOT_SHA="d4193f17fe4fb030c02900100bb5f32774f3486b15b19438260a14544a917cee"
const MEMBER="UI/Clan/Clan_Tab_Join_Member.csb"
const REQUEST="UI/Clan/Clan_Tab_Join_Request.csb"
const PERSON="UI/Clan/Clan_List_Join_Member.csb"
const APPLICATION="UI/Clan/Clan_List_Join_Request.csb"
const RANK="UI/Clan/Clan_Popup_Join_Appoint.csb"
const SPANS={
	MEMBER:[19998191,167831,"5f46885a31bdc185c391fab919cfef04a9b7baecaeab3c6af78cdd39501a00a7"],
	PERSON:[24267560,69583,"a58edafff1ba824b9ca891b38ed4ce481d1e19ead1d042d54dda815c25ed0e1f"],
	REQUEST:[19953883,20198,"6f79a53c39130d1f717a562fefcac5c2614760e89054e2843b3c4d56f4830c13"],
	APPLICATION:[24407174,14312,"ba9eee711fda51f988b28b94448151e1d1646939769c6b524d53864a281c0b18"],
	RANK:[22323445,53765,"ec8491bdc2ec170554db61098fed6f352b4ff1eae55b68a0513d00a6bdf74aff"]
}
const SORT_LINE: int=32140
var section: String=""
var selected: String=""
var appoint: int=0
var _key: String=""
var _records: Dictionary={}
var _host: WeakRef
var _generation: int=0
var _scroll: RefCounted
var _kit:=Kit.new()
var problem: Dictionary={}

func reset() -> void:
	section=""
	selected=""
	appoint=0
	_scroll=null
	_generation+=1

func available(pack: RefCounted) -> bool:
	if pack==null or not pack.has_method("layout_source"):return false
	var source:=OS.get_environment("TWILIGHT_SOURCE523_UI_ICONS")
	if source.is_empty():return false
	var key:=str(pack.get_instance_id())+"|"+str(pack.manifest_sha256)+"|"+source
	if key==_key:return not _records.is_empty()
	_key=key
	_records={}
	if pack.manifest.files.get(ROOT,{}).get("sha256")!=ROOT_SHA:return false
	var layout: Dictionary=pack.layout_source(ROOT)
	if layout.get("_source_sha256")!=ROOT_SHA:return false
	var records:=read_records(source.get_base_dir().path_join("complete_pack/original_ui.json"))
	if records.is_empty():return false
	records[ROOT]=layout
	_records=records
	return true

static func read_records(path: String, spans: Dictionary=SPANS) -> Dictionary:
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:return {}
	var records: Dictionary={}
	for member: String in spans:
		var span: Array=spans[member]
		if file.get_length()<int(span[0])+int(span[1]):return {}
		file.seek(int(span[0]))
		var bytes:=file.get_buffer(int(span[1]))
		var digest:=HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(bytes)
		if digest.finish().hex_encode()!=span[2]:return {}
		var record: Variant=JSON.parse_string(bytes.get_string_from_utf8())
		if not record is Dictionary or not record.get("nodeTree") is Dictionary:return {}
		records[member]=record
	return records

func mount(host: RefCounted, parent: Node2D, scroll: RefCounted) -> Dictionary:
	_host=weakref(host)
	_generation+=1
	var pack: RefCounted=host._pack
	var world: Node=host._world.get_ref()
	var society: RefCounted=world.ai_users.society()
	var snap: Dictionary=society.snapshot()
	if not snap.get("ok",false) or not snap.has_clan:return {"ok":false,"code":"clan_roster_unavailable"}
	var members:=section=="members"
	var member:=MEMBER if members else REQUEST
	var line:=PERSON if members else APPLICATION
	var prefix:=member.get_file().get_basename()
	var suffix: String=prefix+("/Nd_Clan_MemberList/ListView" if members else "/Nd_Clan_RequestList/ListView")
	var offsets: Array=[4960] if members else [5464]
	var rows: Array=snap.members.duplicate() if members else snap.requests
	if members:
		rows.push_front({"id":"","name":host._leader(world),"rank_name":snap.ranks[0].name,"level":world.level,"class":world.job_class})
	if not selected.is_empty() and not rows.any(func(row: Dictionary)->bool:return row.id==selected):
		selected=""
		appoint=0
	if _scroll==null:_scroll=scroll
	var spec: Dictionary={prefix:{"visible":true},suffix:{"input":_scroll.input}}
	if members:
		_member_spec(spec)
		if appoint>0:
			offsets.append(2396)
			_rank_spec(spec,snap)
	else:
		spec["Nd_Notice"]={"visible":rows.is_empty()}
		spec["Label_Member"]={"role":"source_text","text":"현재 혈맹원 수 : %d/%d"%[snap.member_count,snap.policies.MaxMemberCount]}
		spec["Label_Request"]={"role":"source_text","text":"혈맹 가입 신청 캐릭터 수 : %d/%d"%[rows.size(),snap.policies.MaxEnterMemberCount]}
	var tree:=Tree523.new(pack,{ROOT:offsets},true)
	var reads: Dictionary={}
	for key: String in _records:reads["scene|"+str(pack.get_instance_id())+"|"+key]=_records[key]
	var out: Dictionary={}
	var built:=tree.scene_of(ROOT,spec,out,reads)
	if not built.get("ok",false):return built
	var root: Node2D=built.scene
	parent.add_child(root)
	# Two authored lines share the name Img_Line; the one beside the left out
	# 정렬 / 접속 buttons would stand alone.
	for path: String in tree.duplicate_paths:
		for entry: Dictionary in tree.duplicate_paths[path]:
			if entry.member==MEMBER and int(entry.offset)==SORT_LINE:
				var line_owner: Dictionary=root.project_player(entry.chain)
				if line_owner.get("ok",false):line_owner.player.source_nodes[SORT_LINE].hide()
	var content: Variant=host._list_content(root,out,suffix)
	if not is_instance_valid(content):return {"ok":false,"code":"clan_roster_list_missing"}
	var size:=Tree523.list_size(out,pack,member,suffix,reads)
	var lines: Array[Node2D]=[]
	var height: float=0
	for i: int in rows.size():
		var row: Dictionary=rows[i]
		var fields:=_member_row(row) if members else _request_row(row,society.now())
		var result:=tree.scene_of(line,fields,{},reads)
		if not result.get("ok",false):return result
		var item: Node2D=result.scene
		_kit._forward_row_drags(item,"","",_scroll.input)
		height=tree.add_row(content,line,item,i,size,0.0,reads)
		lines.append(item)
	_scroll.bind(content,lines,height,size.y)
	if members and not selected.is_empty() and appoint==0:
		var submenu:=Tree523.locate(root,out,"Nd_SubMenu/Fx_SubMenu")
		if not submenu.get("ok",false):return submenu
		submenu.player.seek_frame(60.0)
	if appoint>0:
		var popup:=Tree523.locate(root,out,"Clan_Popup_Join_Appoint/Text_Title")
		if not popup.get("ok",false):return popup
		_show_component(popup.player)
	return {"ok":true}

## Clan_Member_All mounts the 임명 popup transparent; the popup's own root is
## opaque (alpha 255). This scene comes from the pinned records above, not the
## pack manifest, so activate_authored_component_opacity() refuses it.
static func _show_component(player: Node2D) -> void:
	var node: Variant=player.source_nodes.get(int(player.source_tree.nodeTree._offset))
	if not is_instance_valid(node):return
	var rgba: Array=node.get_meta("source_rgba",[255,255,255,255]).duplicate()
	rgba[3]=255
	node.set_meta("source_rgba",rgba)
	player._sync_source_display(player,player._source_parent_display())

func _member_spec(spec: Dictionary) -> void:
	for name: String in ["Img_Deco","Nd_TitleBar_Siege","Btn_Sort","Nd_Contact","Nd_TabMenu","Btn_Clan_Benefit","Label_Notice","Btn_NickName","Btn_Friend","Btn_Voice","Fx_Click_01","Bg_Black","Sp_Block"]:
		spec[name]={"exclude":true}
	for name: String in ["Label_2","Label_3","Label_4","Label_5","Label_Point_Hunt","Label_Score_Donate","Label_Score_Request"]:
		spec["Nd_TitleBar/"+name]={"exclude":true}
	if selected.is_empty() or appoint>0:
		spec["Nd_SubMenu"]={"exclude":true}
	else:
		spec["Btn_Appoint"]={"activate":_press.bind("appoint",selected,_generation)}
		spec["Btn_Out"]={"activate":_press.bind("expel",selected,_generation)}
		spec["Btn_Appoint/Disabled"]={"exclude":true}
		spec["Btn_Out/Disabled"]={"exclude":true}

func _member_row(row: Dictionary) -> Dictionary:
	var leader: bool=row.id==""
	var spec: Dictionary={"Panel_Siege":{"exclude":true},"Nd_List_Focused":{"visible":not leader and selected==row.id},
		"Btn_List_Normal":{"activate":_press.bind("select",row.id,_generation)},
		"Label_Name":{"role":"source_text","text":str(row.name)},"Label_Grade":{"role":"source_text","text":str(row.rank_name)},
		"Icn_Leader":{"visible":leader},"Icn_Guard":{"visible":not leader and str(row.rank_name).begins_with("수호")}}
	# No inferred activity, chat, class portraits or contribution values.
	for name: String in ["Fx_Clan_List_Select","Nd_List_Disabled","Label_Point_2","Label_Point_1","Label_Point_Hunt","Label_Score_Donate","Label_Score_Request","Label_Message","Icn_VoiceChat","Img_Class","Nd_Attendance"]:
		spec[name]={"exclude":true}
	return spec

func _request_row(row: Dictionary, now: int) -> Dictionary:
	var minutes:=maxi(0,int((now-int(row.at))/60.0))
	return {"Img_Class":{"exclude":true},"Label_Name":{"role":"source_text","text":str(row.name)},
		"Label_Leader":{"role":"source_text","text":str(row.problem) if not str(row.problem).is_empty() else str(row["class"])},"Label_Time":{"role":"source_text","text":"%d분 전"%minutes},
		"Btn_Cancel":{"activate":_press.bind("reject",row.id,_generation)},
		"Btn_Confirm":{"activate":_press.bind("accept",row.id,_generation),"displaystate":str(row.problem).is_empty()}}

func _rank_spec(spec: Dictionary,snap: Dictionary) -> void:
	spec["Clan_Popup_Join_Appoint"]={"visible":true}
	spec["Clan_Popup_Join_Appoint/Btn_Cancel"]={"activate":_press.bind("cancel",selected,_generation)}
	spec["Clan_Popup_Join_Appoint/Btn_Confirm "]={"activate":_press.bind("rank",selected,_generation)}
	for rank: Dictionary in snap.ranks:
		var key: String={"Sergeant":"Guard","PrivateFirstClass":"General"}.get(rank.key,"")
		if key.is_empty():continue
		var active: bool=appoint==int(rank.id)
		var path: String="Nd_Button/Btn_"+key
		spec[path+"_On"]={"visible":active}
		spec[path+"_Off"]={"visible":not active,"activate":_press.bind("pick",selected,_generation,int(rank.id))}

func _press(kind: String,id: String,generation: int,value: int=0) -> Dictionary:
	var host: Object=_host.get_ref()
	if host==null or generation!=_generation or not host.is_open():return {"ok":false}
	var world: Node=host._world.get_ref()
	var service: Object=world.ai_users
	if appoint>0 and not kind in ["pick","rank","cancel"]:return {"ok":false}
	if kind in ["rank","pick","cancel","expel","appoint"] and (id.is_empty() or id!=selected):return {"ok":false}
	match kind:
		"select":
			selected="" if selected==id else id
		"appoint":
			for row: Dictionary in service.society().snapshot().members:
				if row.id==id:appoint=int(row.rank)
		"pick":appoint=value
		"cancel":appoint=0
		"expel":
			var member: Dictionary=service.state.member(id)
			if member.is_empty():return {"ok":false}
			Review.request(host._hud.get_ref(),"혈맹원 추방","%s 님을 추방하시겠습니까?"%str(member.name),"추방",_expel.bind(id,generation))
			return {"ok":true}
		"rank","reject","accept":
			var result: Dictionary=service.clan_action(kind,id,appoint)
			if result.get("ok",false):
				selected=""
				appoint=0
				host._say(str(result.get("reason","")))
			host.refresh()
			return result
		_:return {"ok":false}
	return host.refresh()

func _expel(_amount: int,id: String,generation: int) -> void:
	var host: Object=_host.get_ref()
	if host==null or generation!=_generation or not host.is_open():return
	var result: Dictionary=host._world.get_ref().ai_users.clan_action("expel",id)
	if result.get("ok",false):host._say(str(result.get("reason","")))
	selected=""
	host.refresh()
