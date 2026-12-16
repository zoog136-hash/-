extends SceneTree
## Only numeric IDs and derived candidate counts, never source rows or art.
const LINKS=preload("res://scripts/maps/patch523_world_links.gd")
const SPAWNS=preload("res://scripts/maps/current523_source_spawns.gd")
const PACK=preload("res://scripts/boot/source523_pack.gd")
const POLICY=preload("res://scripts/monsters/patch523_spawn_policy.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const ZONES=["알비노","오만의탑","설벽","풍룡의둥지","화룡의둥지","고룡의성지","굳어버린용암","폭젠","밀집","집중스폰"]
var failures: Array[String]=[]
var checks: int=0

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("HOTSPOT_FAIL ",label)

func zone(title: String) -> String:
	var compact:=title.replace(" ","")
	for candidate: String in ZONES:
		if compact.contains(candidate):return candidate
	return ""

class Host extends RefCounted:
	var data: Dictionary={}
	var source_bounds:=Rect2i()

func _initialize() -> void:
	var authored: Dictionary={"ID":1,"Name":"폭젠","StartX":20,"StartY":20,"EndX":39,"EndY":39}
	var used: Dictionary={}
	var area:=Rect2i(20,20,20,20)
	check(SPAWNS.hotspot_bonus(4,authored,area,false,2,1,used)==4,"five live slots fit a small cluster")
	check(SPAWNS.hotspot_bonus(4,authored,area,false,2,1,used)==0,"duplicate rectangle never stacks")
	for label: String in ["일반 사냥터","[이벤트] 폭젠","보스 폭젠","폭젠 소환"]:
		authored.Name=label
		check(SPAWNS.hotspot_bonus(4,authored,area,false,2,1,{})==0,"non-repeat "+label)
	authored.Name="폭젠"
	check(SPAWNS.hotspot_bonus(4,authored,area,true,2,1,{})==0,"scheduled hold")
	check(SPAWNS.hotspot_bonus(4,authored,area,false,1,1,{})==0,"per-view cap retained")
	check(SPAWNS.hotspot_bonus(4,authored,area,false,3,3,{})==0,"per-relation cap retained")
	check(SPAWNS.hotspot_bonus(51122,authored,area,false,2,1,{})==0,"no defense stage")
	authored.EndX=49
	area.size.x=30
	check(SPAWNS.hotspot_bonus(4,authored,area,false,2,1,{})==5,"six live slots fit a larger cluster")
	check(zone("오만의 탑 1층")=="오만의탑" and zone("임의 사냥터")=="","explicit candidate names")
	var base: String=""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--source523-pack="):base=arg.trim_prefix("--source523-pack=")
	if OS.get_cmdline_user_args().has("--verify-hunt-territories"):check(not base.is_empty(),"world links are required")
	if not base.is_empty():
		var read: Dictionary=PACK.read_descriptor(base.path_join("source523_pack.json"))
		check(read.ok and PACK.apply(PACK.selections(base,read.descriptor,PACK.read_addons(base))).ok,"apply current links")
		if failures.is_empty():audit()
	print("FIELD_HOTSPOTS_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures},not base.is_empty(),"hunt territories in the installed world links")))
	quit(0 if failures.is_empty() else 1)

func audit() -> void:
	var settings: Dictionary=POLICY.settings()
	var lands: Dictionary={4:""}
	for row: Dictionary in SOURCE.rows("Land"):
		var key:=zone(str(row.get("Name","")))
		if not key.is_empty():lands[int(row.ID)]=key
	for row: Dictionary in SOURCE.rows("Territories"):
		var key:=zone(str(row.get("Name","")))
		if not key.is_empty() and not lands.has(int(row.LandID)):lands[int(row.LandID)]=key
	var aden: RefCounted=LINKS.shared_land(str(settings.root),4,"Aden/",str(settings.sha))
	check(aden!=null,"verified Aden namespace")
	if aden==null:return
	var index: Dictionary=aden.manifest.lands
	var totals: Dictionary={}
	for id: int in lands:
		var asset:=str(index.get(str(id),{}).get("asset_path",""))
		var links: RefCounted=LINKS.shared_land(str(settings.root),id,asset,str(settings.sha))
		if links==null:continue
		if id in [4,48774,49324,49362,49721,51084,51242]:
			var host:=Host.new()
			var projection: Dictionary=SPAWNS.apply(host,links)
			check(projection.ok,"production spawn projection "+str(id))
			var repeat: Dictionary=SPAWNS.apply(host,links)
			check(repeat.get("hotspots",[])==projection.get("hotspots",[]) and repeat.slots==projection.slots,"repeat projection "+str(id))
			var named: Dictionary={}
			for row: Dictionary in host.data.monster_spawn:
				var t: Dictionary=links.territories[row.source_territory_id]
				if not str(t.get("Name","")).contains("폭젠"):continue
				var stats: Array=named.get_or_add(row.source_territory_id,[0,0,0])
				stats[0]+=int(row.max_count)
				stats[1]+=1
				if row.mode!="normal" or row.has("source_open_windows"):stats[2]+=1
				check(row.max_count<=SPAWNS.MAX_PER_VIEW,"original per-view maximum")
			print("AUTO_ROUTE_BENCH ",JSON.stringify({"scope":"hunt.bonus","land":id,"changes":projection.get("hotspots",[]),"named":named}))
		var normal: Dictionary={}
		var counts: Dictionary={}
		for relation: Dictionary in links.shard.spawn_relations:
			var region: int=int(relation.TerritoriesID)
			var territory: Dictionary=links.territories[region]
			var key:=zone(str(territory.get("Name","")))
			if key.is_empty():key=lands[id]
			if key.is_empty():continue
			var pack:=int(relation.NpcSpawnPackID)
			var views: int=0
			if not SPAWNS._excluded_territory(territory).is_empty() or links.has_spawn_hold(pack):continue
			for view: Dictionary in links.views_by_pack.get(pack,[]):
				var npc: Dictionary=links.npcs.get(int(view.NpcClassID),{})
				if LINKS.definition_state(view)!="DEFINED_IS_SPAWN_1_ACTIVATION_UNKNOWN":continue
				if SPAWNS._enemy(links.context_rows("NpcCategory"),npc) and not SPAWNS.spawn_boss(npc,territory):views+=1
			if views==0:continue
			var w:=int(territory.EndX)-int(territory.StartX)+1
			var h:=int(territory.EndY)-int(territory.StartY)+1
			if mini(w,h)<=0 or w*h>SPAWNS.MAX_TERRITORY_CELLS:continue
			var slots:=mini(clampi(ceili(float(w*h)/SPAWNS.CELLS_PER_ACTOR),1,SPAWNS.MAX_PER_RELATION),views*SPAWNS.MAX_PER_VIEW)
			var selected: Dictionary=normal.get_or_add(key,{})
			selected[region]=int(selected.get(region,0))+slots
			var cell: Vector2i=Vector2i(floori((float(territory.StartX)+float(territory.EndX))/32.0),floori((float(territory.StartY)+float(territory.EndY))/32.0))
			var clusters: Dictionary=counts.get_or_add(key,{})
			var cluster: Dictionary=clusters.get_or_add(cell,{"count":0,"ids":[],"diameter":0})
			cluster.count+=slots
			if not region in cluster.ids:cluster.ids.append(region)
			cluster.diameter=maxi(cluster.diameter,maxi(w,h))
		for key: String in normal:
			var clusters: Dictionary=counts[key]
			var ranked: Array=clusters.keys()
			ranked.sort_custom(func(a: Vector2i,b: Vector2i)->bool:return clusters[a].count>clusters[b].count)
			var results: Array=[]
			for cell: Vector2i in ranked.slice(0,5):
				var entry: Dictionary=clusters[cell]
				results.append([cell.x,cell.y,entry.count,entry.diameter,entry.ids.slice(0,6)])
			var group: Array=totals.get_or_add(key,[])
			group.append([id,normal[key].size(),ranked.size()])
			if key!="오만의탑" or group.size()<=3:
				print("AUTO_ROUTE_BENCH ",JSON.stringify({"scope":"hunt.candidates","zone":key,"land":id,"cells16":results}))
	print("AUTO_ROUTE_BENCH ",JSON.stringify({"scope":"hunt.totals","lands":totals}))
	check(not totals.is_empty(),"authored hunt candidates found")
