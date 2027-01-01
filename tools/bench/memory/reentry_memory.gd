extends SceneTree
# lobby -> world -> lobby -> world ... on the player's own route
var done=false;var ok=false
var old=[];var last=0.0;var peak=0.0;var t0=Time.get_ticks_msec();var phase=""
func _initialize():call_deferred("run")
func arg(n,d):
	for v in OS.get_cmdline_user_args():
		if v.begins_with("--"+n+"="):return v.split("=",true,1)[1]
	return d
func st():return Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0
func rs(k):
	var f=FileAccess.open("/proc/self/status",FileAccess.READ)
	for i in 60:
		var l=f.get_line()
		if l.begins_with(k):return int(l.get_slice(":",1).replace("kB",""))/1024
	return 0
func mark(n):
	var s=st()
	print("RE %-16s t %5.1f static %7.1f (%+7.1f) peak %7.1f rss %5d nodes %6d res %5d obj %6d orphan %4d alive %s"%[n,(Time.get_ticks_msec()-t0)/1000.0,s,s-last,peak,rs("RssAnon"),Performance.get_monitor(Performance.OBJECT_NODE_COUNT),Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),Performance.get_monitor(Performance.OBJECT_COUNT),Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),str(old.map(func(o):return is_instance_id_valid(o)))]);last=s;peak=0
func wp(l):
	done=false;ok=false;l.finished.connect(func(r):done=true;ok=r)
	while not done:await process_frame;peak=maxf(peak,st())
	return ok
func frames(n):
	for i in n:await process_frame;peak=maxf(peak,st())
var S={}      # hash -> [containers]
var cur=[0,0,0,0,0,0]  # dict entries bytes, key strings, value strings, arrays/packed, duplicate bytes, containers
var dupstack=0
func _sz(s)->int:return 32+4*(s.length()+1)
var OWN={}
var curname=""
var pairs={}
func _known(v)->int: # 0 new, 1 same object, 2 equal copy
	var h=hash(v)
	var l=S.get(h)
	if l==null:S[h]=[v];OWN[h]=curname;return 0
	for o in l:
		if is_same(o,v):return 1
	l.append(v)
	return 2 if typeof(l[0])==typeof(v) and l[0]==v else 0
func walk(v,dup:=false,d:=0)->int:
	var ty=typeof(v)
	if ty==TYPE_DICTIONARY:
		var n=v.size();if n==0:return 0
		var k0=_known(v)
		if k0==1:return 0
		var isdup=dup or k0==2
		var own=120+int(n*92);cur[0]+=own;cur[5]+=1
		var sum=own
		for k in v:
			if typeof(k)==TYPE_STRING:var z=_sz(k);cur[1]+=z;sum+=z
			var c=v[k];var tc=typeof(c)
			if tc==TYPE_STRING:
				if c!="":var z2=_sz(c);cur[2]+=z2;sum+=z2
			elif tc==TYPE_OBJECT:Q.append(c)
			elif tc>=TYPE_DICTIONARY:sum+=walk(c,isdup,d+1)
		if k0==2 and not dup:
			cur[4]+=sum;var pk=curname+"  <=copy of=  "+str(OWN.get(hash(v)));pairs[pk]=pairs.get(pk,0)+sum
		return sum
	if ty==TYPE_ARRAY:
		var n2=v.size();if n2==0:return 0
		var k1=_known(v)
		if k1==1:return 0
		var isdup2=dup or k1==2
		var own2=64+n2*24;cur[3]+=own2;cur[5]+=1
		var sum2=own2
		if v.is_typed() and v.get_typed_builtin() in [TYPE_INT,TYPE_FLOAT,TYPE_BOOL]:return sum2
		for c in v:
			var tc=typeof(c)
			if tc==TYPE_STRING:
				if c!="":var z3=_sz(c);cur[2]+=z3;sum2+=z3
			elif tc==TYPE_OBJECT:Q.append(c)
			elif tc>=TYPE_DICTIONARY:sum2+=walk(c,isdup2,d+1)
		if k1==2 and not dup:
			cur[4]+=sum2;var pk2=curname+"  <=copy of=  "+str(OWN.get(hash(v)));pairs[pk2]=pairs.get(pk2,0)+sum2
		return sum2
	if ty>=TYPE_PACKED_BYTE_ARRAY:
		if v.size()<16:return 32
		var k2=_known(v)
		if k2==1:return 0
		var e={TYPE_PACKED_BYTE_ARRAY:1,TYPE_PACKED_INT32_ARRAY:4,TYPE_PACKED_FLOAT32_ARRAY:4,TYPE_PACKED_INT64_ARRAY:8,TYPE_PACKED_FLOAT64_ARRAY:8,TYPE_PACKED_VECTOR2_ARRAY:8,TYPE_PACKED_STRING_ARRAY:60,TYPE_PACKED_VECTOR3_ARRAY:12,TYPE_PACKED_COLOR_ARRAY:16}.get(ty,8)
		cur[3]+=32+v.size()*e
		if k2==2 and not dup:cur[4]+=v.size()*e
		return 32+v.size()*e
	return 0
var Q=[]
var DUMPS={}
func dump(tag):
	S={};Q=[];OWN={};pairs={}
	var t0=Time.get_ticks_msec();var s0=st()
	var rows=[];var paths=[];scripts("res://scripts",paths);var re=RegEx.new();re.compile("(?m)^static var (\\w+)")
	var tot=[0,0,0,0,0,0]
	var add=func(name,v):
		cur=[0,0,0,0,0,0];curname=name;walk(v)
		var b=cur[0]+cur[1]+cur[2]+cur[3]
		for i in 6:tot[i]+=cur[i]
		if b>500000:rows.append([b,name,cur.duplicate()])
	for p in paths:
		if not ResourceLoader.has_cached(p):continue
		var sc=load(p)
		for m in re.search_all(FileAccess.get_file_as_string(p)):
			var v=sc.get(m.get_string(1))
			if v==null:continue
			if typeof(v)==TYPE_OBJECT:Q.append(v)
			else:add.call("static "+p.get_file()+"."+m.get_string(1),v)
		for kc in sc.get_script_constant_map():
			var vc=sc.get_script_constant_map()[kc]
			if typeof(vc)>=TYPE_DICTIONARY:add.call("const "+p.get_file()+"."+str(kc),vc)
	Q.append(root);var seen={};var agg={}
	while not Q.is_empty():
		var o=Q.pop_back()
		if not is_instance_valid(o) or o is Script or seen.has(o.get_instance_id()) or o==self:continue
		seen[o.get_instance_id()]=true
		if o is Node:Q.append_array(o.get_children(true))
		var sc2=o.get_script()
		if sc2==null:continue
		var label=str(sc2.resource_path).get_file()
		for pr in o.get_property_list():
			if not (pr.usage&PROPERTY_USAGE_SCRIPT_VARIABLE) or (label=="source_dungeon_runtime.gd" and not str(pr.name).begins_with("_")):continue
			var v2=o.get(pr.name)
			if typeof(v2)==TYPE_OBJECT:Q.append(v2);continue
			if typeof(v2)<TYPE_DICTIONARY:continue
			cur=[0,0,0,0,0,0];curname="obj "+label+"."+str(pr.name);walk(v2)
			for i in 6:tot[i]+=cur[i]
			var r=agg.get_or_add("obj "+label+"."+str(pr.name),[0,0,0,0,0,0,0]);for i in 6:r[i]+=cur[i]
			r[6]+=1
	for k in agg:
		var b=agg[k][0]+agg[k][1]+agg[k][2]+agg[k][3]
		if b>500000:rows.append([b,k+" x%d"%agg[k][6],agg[k]])
	var now={};var total=0.0
	for r in rows:now[r[1]]=r[0]/1048576.0;total+=r[0]/1048576.0
	rows.sort_custom(func(x,y):return x[0]>y[0]) #TOPABS
	print("RE dumptot ",tag," dict %.0f keys %.0f strs %.0f arrays %.0f dup %.0f containers %d"%[tot[0]/1048576.0,tot[1]/1048576.0,tot[2]/1048576.0,tot[3]/1048576.0,tot[4]/1048576.0,tot[5]])
	for r in rows.slice(0,70):print("RE ABS %s %7.1f dup %6.1f c %7d %s"%[tag,r[0]/1048576.0,r[2][4]/1048576.0,r[2][5],r[1]])
	print("RE dump ",tag," sum %.1f own static %.1f ms %d"%[total,st(),Time.get_ticks_msec()-t0])
	for p in DUMPS:
		var keys=now.keys()
		for q in DUMPS[p]:
			if not now.has(q):keys.append(q)
		keys.sort_custom(func(x,y):return absf(now.get(x,0.0)-DUMPS[p].get(x,0.0))>absf(now.get(y,0.0)-DUMPS[p].get(y,0.0)))
		for q in keys.slice(0,28):
			var dd=now.get(q,0.0)-DUMPS[p].get(q,0.0)
			if absf(dd)>=1.0:print("RE   %s-%s %+7.1f (%.1f -> %.1f) %s"%[tag,p,dd,DUMPS[p].get(q,0.0),now.get(q,0.0),q])
	DUMPS[tag]=now
	S={};Q=[];OWN={};pairs={}
var POOL={};var RO=0;var SEENSH={};var NE=0
func I(c):
	if typeof(c)!=TYPE_STRING or c.length()>200:return c
	var g=POOL.get(c)
	if g==null:POOL[c]=c;return c
	return g
func share(v,d):
	if d>40:return
	if typeof(v)==TYPE_DICTIONARY:
		if v.size()==0:return
		if v.is_read_only():
			RO+=v.size()
			for c in v.values():
				if typeof(c)==TYPE_DICTIONARY or typeof(c)==TYPE_ARRAY:share(c,d+1)
			return
		NE+=v.size()
		var k=v.keys();var z=v.values();v.clear()
		for i in k.size():
			var c=z[i];v[I(k[i])]=I(c)
			if typeof(c)==TYPE_DICTIONARY or typeof(c)==TYPE_ARRAY:share(c,d+1)
	elif typeof(v)==TYPE_ARRAY:
		if v.size()==0:return
		if v.is_read_only():
			for c in v:
				if typeof(c)==TYPE_DICTIONARY or typeof(c)==TYPE_ARRAY:share(c,d+1)
			return
		for i in v.size():
			var c=v[i]
			if typeof(c)==TYPE_STRING:v[i]=I(c)
			elif typeof(c)==TYPE_DICTIONARY or typeof(c)==TYPE_ARRAY:share(c,d+1)
func share_all():
	var rows=[];var paths=[];scripts("res://scripts",paths);var re=RegEx.new();re.compile("(?m)^static var (\\w+)");Q=[]
	var one=func(n,v):
		RO=0;NE=0;var s0=st();var t=Time.get_ticks_usec();share(v,0);var ms=(Time.get_ticks_usec()-t)/1000.0;var g=s0-st()
		if absf(g)>.25 or ms>10:rows.append([g,n,ms,NE,RO])
	for p in paths:
		if not ResourceLoader.has_cached(p):continue
		var sc=load(p)
		for m in re.search_all(FileAccess.get_file_as_string(p)):
			var v=sc.get(m.get_string(1))
			if typeof(v)==TYPE_OBJECT:Q.append(v)
			elif typeof(v)==TYPE_DICTIONARY or typeof(v)==TYPE_ARRAY:one.call("static "+p.get_file()+"."+m.get_string(1),v)
	Q.append(root);var seen={}
	while not Q.is_empty():
		var o=Q.pop_back()
		if not is_instance_valid(o) or o is Script or seen.has(o.get_instance_id()) or o==self:continue
		seen[o.get_instance_id()]=true
		if o is Node:Q.append_array(o.get_children(true))
		var sc2=o.get_script()
		if sc2==null:continue
		for pr in o.get_property_list():
			if not (pr.usage&PROPERTY_USAGE_SCRIPT_VARIABLE):continue
			var v2=o.get(pr.name)
			if typeof(v2)==TYPE_OBJECT:Q.append(v2);continue
			if typeof(v2)==TYPE_DICTIONARY or typeof(v2)==TYPE_ARRAY:
				if v2.is_read_only() and v2.size()<8:continue
				one.call("obj "+str(sc2.resource_path).get_file()+"."+str(pr.name),v2)
	rows.sort_custom(func(x,y):return x[0]>y[0]);var tot=0.0;var tm=0.0
	for r in rows:tot+=r[0];tm+=r[2]
	print("RE SHARE total %.1f MB ms %.0f pool %d"%[tot,tm,POOL.size()])
	for r in rows.slice(0,70):print("RE SH %7.1f ms %6.0f n %7d ro %7d %s"%[r[0],r[2],r[3],r[4],r[1]])
var IMG={}
func drop(v):
	if v.is_read_only():return false
	v.clear();return true
func ablate():
	var rows=[];var paths=[];scripts("res://scripts",paths);var re=RegEx.new();re.compile("(?m)^static var (\\w+)");Q=[];var items=[];var t0=st()
	for p in paths:
		if not ResourceLoader.has_cached(p):continue
		var sc=load(p)
		for m in re.search_all(FileAccess.get_file_as_string(p)):
			var v=sc.get(m.get_string(1))
			if typeof(v)==TYPE_OBJECT:Q.append(v)
			elif typeof(v)>=TYPE_DICTIONARY:items.append(["static "+p.get_file()+"."+m.get_string(1),sc,m.get_string(1)])
	Q.append(root);var seen={};var ims=0;var imn=0;var tx={}
	while not Q.is_empty():
		var o=Q.pop_back()
		if not is_instance_valid(o) or o is Script or seen.has(o.get_instance_id()) or o==self:continue
		seen[o.get_instance_id()]=true
		if o is Image:ims+=o.get_data_size();imn+=1;continue
		if o is Node:Q.append_array(o.get_children(true))
		for pr in o.get_property_list():
			if o.get_script()==null:break
			if not (pr.usage&PROPERTY_USAGE_SCRIPT_VARIABLE):continue
			if str(o.get_script().resource_path).ends_with("source_dungeon_runtime.gd") and not str(pr.name).begins_with("_"):continue
			var v2=o.get(pr.name)
			if typeof(v2)==TYPE_OBJECT:Q.append(v2)
			elif typeof(v2)>=TYPE_DICTIONARY:items.append(["obj "+str(o.get_script().resource_path).get_file()+"."+str(pr.name),o,str(pr.name)])
			if typeof(v2)==TYPE_DICTIONARY or typeof(v2)==TYPE_ARRAY:
				var vs=v2.values() if typeof(v2)==TYPE_DICTIONARY else v2
				for c in vs.slice(0,3000):
					if typeof(c)==TYPE_OBJECT:Q.append(c)
	print("RE AB images %.1f MB n %d objects %d items %d"%[ims/1048576.0,imn,seen.size(),items.size()])
	var agg={}
	for it in items:
		if not is_instance_valid(it[1]):continue
		var v=it[1].get(it[2]);var s0=st()
		if v==null:continue
		if typeof(v)==TYPE_DICTIONARY or typeof(v)==TYPE_ARRAY:
			if not v.is_read_only():v.clear()
			else:v=null;it[1].set(it[2],{} if typeof(it[1].get(it[2]))==TYPE_DICTIONARY else [])
		else:v=null;it[1].set(it[2],type_convert([],typeof(it[1].get(it[2]))))
		v=null
		var g=s0-st();var a=agg.get_or_add(it[0],[0.0,0]);a[0]+=g;a[1]+=1
	var K=agg.keys();K.sort_custom(func(x,y):return agg[x][0]>agg[y][0]);var tot=0.0
	for k in K:tot+=agg[k][0]
	print("RE AB total %.1f from %.1f to %.1f"%[tot,t0,st()])
	for k in K.slice(0,130):print("RE ABL %7.2f x%d %s"%[agg[k][0],agg[k][1],k])
func scripts(dir,out):
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):out.append(dir+"/"+f)
	for d in DirAccess.get_directories_at(dir):scripts(dir+"/"+d,out)
var OLD={}
func note_world(w):
	OLD={}
	var q=[w];var seen={}
	while not q.is_empty():
		var o=q.pop_back()
		if not is_instance_valid(o) or o is Script or seen.has(o.get_instance_id()):continue
		seen[o.get_instance_id()]=true
		if o is Node:q.append_array(o.get_children(true))
		var sc=o.get_script()
		if sc==null:continue
		for pr in o.get_property_list():
			if not pr.usage&PROPERTY_USAGE_SCRIPT_VARIABLE:continue
			var v=o.get(pr.name);var ty=typeof(v)
			if ty==TYPE_OBJECT:
				if v is RefCounted:q.append(v)
			elif (ty==TYPE_DICTIONARY or ty==TYPE_ARRAY) and v.size()>0:note(v,str(sc.resource_path).get_file()+"."+pr.name,0)
func note(v,n,d):
	var h=v.hash() if v.size()<40 else v.size()*1000003+typeof(v)
	var l=OLD.get_or_add(h,[])
	for x in l:
		if is_same(x[0],v):return
	l.append([v,n])
	if d<1 and v.size()<4000:
		for c in (v.values() if typeof(v)==TYPE_DICTIONARY else v):
			if (typeof(c)==TYPE_DICTIONARY or typeof(c)==TYPE_ARRAY) and c.size()>100:note(c,n+"/",d+1)
func held():
	# refcount is not visible: report statics that reach an old container
	var paths=[];scripts("res://scripts",paths);var re=RegEx.new();re.compile("(?m)^static var (\\w+)");var out={}
	for p in paths:
		if not ResourceLoader.has_cached(p):continue
		var sc=load(p)
		for m in re.search_all(FileAccess.get_file_as_string(p)):
			var v=sc.get(m.get_string(1))
			if typeof(v)==TYPE_OBJECT:
				if is_instance_valid(v) and not v is Script:reach_obj(v,p.get_file()+"."+m.get_string(1),out,0)
			elif typeof(v)==TYPE_DICTIONARY or typeof(v)==TYPE_ARRAY:reach(v,p.get_file()+"."+m.get_string(1),out,0)
	for k in out:print("RE HELD ",k," <- ",out[k])
func reach_obj(o,n,out,d):
	if d>2 or o.get_script()==null or o is Node:return
	for pr in o.get_property_list():
		if pr.usage&PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v=o.get(pr.name)
			if typeof(v)==TYPE_DICTIONARY or typeof(v)==TYPE_ARRAY:reach(v,n+"."+pr.name,out,d+1)
func reach(v,n,out,d):
	var h=v.hash() if v.size()<40 else v.size()*1000003+typeof(v)
	if v.size()>0:
		for x in OLD.get(h,[]):
			if is_same(x[0],v):
				var r=out.get_or_add(n,{});r[x[1]]=int(r.get(x[1],0))+1;return
	if d>4 or v.size()>20000:return
	for c in (v.values() if typeof(v)==TYPE_DICTIONARY else v):
		if typeof(c)==TYPE_DICTIONARY or typeof(c)==TYPE_ARRAY:reach(c,n,out,d+1)
		elif typeof(c)==TYPE_OBJECT and is_instance_valid(c) and c is RefCounted:reach_obj(c,n+"(obj)",out,d+1)
func run():
	root.size=Vector2i(1280,720)
	preload("res://scripts/resources/sp2_background_loader.gd").enabled=false
	preload("res://scripts/animation/source_sp2_compositor.gd").screen_copy_available=false
	preload("res://scripts/ui/original_ui/source_blend.gd").screen_copy_available=false
	load("res://scripts/resources/current523_source_effect_selection.gd").raw_effects_in_play=false
	load("res://scripts/resources/cooked_actor_store.gd").phone_required=true
	var L=load("res://scenes/boot/Loading.tscn").instantiate();L.destination="res://scenes/boot/Characters.tscn";L.title_in_headless=true
	root.add_child(L);current_scene=L
	print("RE roster ",await wp(L));mark("title")
	while is_instance_valid(L) and not L.is_awaiting_title():await process_frame
	if is_instance_valid(L):
		var tap=InputEventKey.new();tap.pressed=true;tap.keycode=KEY_ENTER;L._input(tap)
	while get_first_node_in_group("twilight_loading")!=null:await process_frame
	for turn in int(arg("turns","3")):
		var lob=current_scene
		while lob==null or not lob.has_method("_roster_ready") or not lob._roster_ready():await process_frame;lob=current_scene
		await frames(60);mark("lobby %d"%turn)
		if arg("held","0")=="1" and turn>0:held();OLD={}
		if arg("dump","")=="lobby" and turn>0:dump("lobby%d"%turn)
		var ch=lob.snapshot.get("characters",[]);var id=""
		if ch.is_empty():
			var c=lob.store.create_character("메모리측정요정",3 if arg("cls","")=="" else int(arg("cls","3")),1,lob.catalog)
			if not c.get("ok",false):c=lob.store.create_character("메모리측정기사",1,1,lob.catalog)
			id=str(c.id);lob._show_roster()
		else:id=str(ch[0].id)
		lob.find_child("Character_"+id,true,false).pressed.emit();lob.find_child("EnterCharacter",true,false).pressed.emit()
		while get_first_node_in_group("twilight_loading")==null:await process_frame
		var l2=get_first_node_in_group("twilight_loading");print("RE main ",await wp(l2))
		var w=current_scene;old.append(w.get_instance_id());mark("ready %d"%turn)
		if arg("dump","")=="ready":dump("ready%d"%turn)
		await frames(30);w.hp=w.max_hp;w.player.set_auto_enabled(true)
		var until=Time.get_ticks_msec()+int(arg("play","20"))*1000
		while Time.get_ticks_msec()<until:w.hp=w.max_hp;await process_frame;peak=maxf(peak,st())
		mark("played %d"%turn)
		if OS.has_environment("MHGO"):FileAccess.open(OS.get_environment("MHGO"),FileAccess.WRITE).store_string("x");await create_timer(8).timeout
		if "played" in arg("ablate",""):ablate();OS.kill(OS.get_process_id())
		if arg("share","")!="":share_all();mark("shared");await frames(120);mark("after");
		if "played" in arg("dump",""):dump("played%d"%turn)
		if arg("held","0")=="1":note_world(w)
		print("RE back ",w.return_to_character_lobby());w=null
		while current_scene==null or not current_scene.has_method("_roster_ready"):await process_frame;peak=maxf(peak,st())
	var lb=current_scene
	while not lb._roster_ready():await process_frame
	await frames(120);mark("lobby end")
	if "lobby" in arg("ablate",""):ablate();OS.kill(OS.get_process_id())
	if "lobby" in arg("dump",""):dump("lobbyE")
	if arg("dump","0")=="1":
		pass
	print("RE heap ",load("res://scripts/boot/memory_map_report.gd").summary().get("heap_steps"))
	print("RE done");quit()
