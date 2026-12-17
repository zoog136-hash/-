"""Runner-only replay using the approved game parts and A2. No release commands."""
import subprocess
import os
import sys
from pathlib import Path
import hashlib
import json
from replay_523 import stage, engine, stages, work, temp, pack, pinned
pinned['ticket']='93b77549f7531ae8743690b51b888be9d6d11d28'

pinned['base']='769d8d0e92f2c0f011728124c6417279ccf019d5'
sys.path[:0] = [str(Path('tools/boot').resolve()),str(Path('tools/android').resolve())]
from published_startup import selection_bindings
import startup_ota

plain = temp/'twilight-update-1778.pck'
assert hashlib.sha256(plain.read_bytes()).hexdigest() == '404a3c61d7d85e3a9727c28fd7569cd2b0281a6c7b69adbcb3499a8da5206ca3'
ticket = json.loads(Path('tools/android/published_startup_ticket.json').read_bytes())
pins = ticket['pin']
assert pins['release_tag'] == 'startup-523.1709'
print('PAIR_JOB seed source binding',selection_bindings(pack)['pack_with_addons']==pins['source'],flush=True)
env = os.environ.copy()


from build_startup_bakes import REQUIRED
print('PAIR_JOB A2 binding', {k:v==pins['source'] for k,v in selection_bindings(pack).items()},flush=True)
for path in (pack/'startup_bakes').glob('*/startup_bakes.json'):
    key=path.parent.name
    assert hashlib.sha256(path.read_bytes()).hexdigest()==key
    files=json.loads(path.read_bytes())['files']
    print('PAIR_JOB seed-index',key,len(files),key in {x['index_sha256'] for x in pins['archives']},flush=True)
    for name in sorted(set(files)&(set(REQUIRED)|{'source523_shop_input','equipment_rules_cold','shop_skill_book_contracts523'})):
        print('PAIR_JOB seed',name,files[name]['key'],files[name]['sha256'],flush=True)

def play(tag,runtime,script,profile,extra=()):
    settings = dict(env, XDG_DATA_HOME=str(profile/'data'),XDG_CACHE_HOME=str(profile/'cache'),
                    XDG_CONFIG_HOME=str(profile/'cfg'), TWILIGHT_BAKE_DISK_REQUIRED='1')
    p = subprocess.run([str(engine),'--headless','--main-pack',str(runtime),'--script',str(script.resolve()),
                        '--',f'--source523-pack={pack}',*extra],env=settings,cwd=work,text=True,
                        stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=660)
    lines = p.stdout.splitlines()
    errors = [s[:180] for s in lines if 'SCRIPT ERROR' in s or 'Parse Error' in s]
    for line in lines:
        if line.startswith('PAIR_JOB '):
            print(tag,line,flush=True)
    if errors or p.returncode or not any('"scope":"craft"' in l for l in lines):
        print('PAIR_JOB runner diagnostics', [s[:130] for s in lines if s.startswith('ERROR:')][:5],flush=True)
        print(tag,'exit',p.returncode,errors[:8],flush=True)
        raise ValueError('private replay failed')
    return [json.loads(x[9:]) for x in lines if x.startswith('PAIR_JOB {')]


stage('base')
# The OTA excludes assets/maps. Supply only the unchanged base art dependencies
# from the verified core tree and its imports. No script or table overlays.
import zipfile
base = stages['base']
support = work/'art.zip'
with zipfile.ZipFile(support,'w') as out:
    for sub in ('assets','.godot/imported'):
        for src in (base/sub).rglob('*'):
            if src.is_file() and src.suffix not in ('.gd','.gdc','.json'):
                out.write(src,src.relative_to(base).as_posix())
    assert 'assets/maps/aden/ground.gdshader' in out.namelist()
qa = Path('tests/qa_class_selection.gd').read_text().split('extends RefCounted',1)[1]
script = work/'ticket.gd'
body = Path('tools/validation/replay_ticket.gd').read_text()
body = body.replace('if OS.get_cmdline_user_args().has("--audit-tables"):tables()',"""var evidence: Array=[]
	for cid: int in [251312,251322]:
		var recipe: Dictionary=r.recipe_evidence(cid)
		evidence.append(JSON.stringify(recipe,"",true,true).sha256_text())
	var names: Array=r.recipes.keys()
	names.sort()
	var source: Dictionary={}
	for model_id: String in installed:
		if model_id in ["native_item_templates","equipment_rules","equipment_rules_catalog_records","equipment_rules_runtime","source523_image_pack","card_slot_relic523_records","world_initial_item_weights","player_original_profiles523","quest_startup_rewards523"]:
			var row: Dictionary=installed[model_id].get("meta",{})
			source[model_id]=[row.get("key",""),row.get("sha256","")]
	var materialized: Dictionary=r.materialized_data()
	var sections: Dictionary={}
	var item_shas: Dictionary={}
	for part: String in materialized:
		if part=="items":
			for identity: Variant in materialized.items:
				var entry: Array=[materialized.items[identity],r.catalog_record_of(str(identity))]
				item_shas[str(identity)]=JSON.stringify(entry,"",true,true).sha256_text()
		else:sections[part]=JSON.stringify(materialized[part],"",true,true).sha256_text()
	var stamps:=FileAccess.open("user://model-check.json",FileAccess.WRITE)
	stamps.store_string(JSON.stringify(item_shas))
	stamps.close()
	print("PAIR_JOB ",JSON.stringify({"scope":"models","sections":sections,"seed":source,"recipes":names.size(),"ids":JSON.stringify(names).sha256_text(),"evidence":evidence}))""")
body = body.replace('var t:=Time.get_ticks_msec()', f'''if not ProjectSettings.load_resource_pack("{support}",false):
		quit(4)
		return
	var t:=Time.get_ticks_msec()''')
body=body.replace('	w.queue_free()', '''	var shop: Object=w.source_shop
	var labels: Dictionary={}
	for key_id: Variant in shop._bindings:
		var data: Dictionary=shop._bindings[key_id]
		labels[key_id]=[data.get("name",""),data.get("record",{}).get("sourceId",""),data.get("record",{}).get("grade",""),data.get("record",{}).get("weight",-1),data.get("record",{}).get("desc","")]
	print("PAIR_JOB ",JSON.stringify({"scope":"bindings","count":labels.size(),"sha":JSON.stringify(labels,"",false,true).sha256_text()}))
	var cp: Variant=load("res://scripts/shop/source523_cash_packages.gd")
	var tables: Dictionary=cp._definitions
	print("PAIR_JOB ",JSON.stringify({"scope":"definitions","count":tables.size(),"sha":JSON.stringify(tables,"",true,true).sha256_text()}))
	if OS.get_cmdline_user_args().has("--verify-offers"):
		var catalog: Variant=shop.catalog
		var paths: Array=[null,cp._install_lookup(w,catalog,true)]
		var reduced: Variant=load("res://scripts/shop/source523_shop_catalog.gd").new()
		reduced._shared["ItemClass"]=PackedInt32Array([0])
		var fallback: Variant=cp._install_lookup(w,reduced,true)
		var baseline: Dictionary={}
		var mismatch:=0
		var measurements: Array=[]
		for path: Variant in [null,paths[1],fallback,paths[1],null]:
			var start:=Time.get_ticks_usec()
			var fields: Dictionary={}
			for num: int in tables:
				fields[num]=[cp.label(num,path),cp._grade(num,path),cp._weight(num,path)]
			measurements.append(Time.get_ticks_usec()-start)
			if baseline.is_empty():baseline=fields
			elif fields!=baseline:mismatch+=1
		var actual: Variant=paths[1]
		var subset: bool=fallback!=null and not fallback.has_method("fields")
		var hits: int=actual.projected if actual!=null and actual.has_method("fields") else 0
		print("PAIR_JOB ",JSON.stringify({"scope":"bind","count":baseline.size(),"times_us":measurements,"delta":mismatch,"subset":subset,"hits":hits}))
		if actual!=null:actual.close()
		if fallback!=null:fallback.close()
	if OS.get_cmdline_user_args().has("--floor-check"):
		var floor_status: Dictionary=await floor_replay(w)
		print("PAIR_JOB ",JSON.stringify({"scope":"floor","results":floor_status}))
	w.queue_free()''')+'''\nfunc deposit(w: Node,n: int) -> String:
	var reward: Dictionary=w.CURRENCY_DROP.wallet_record("다이아")
	reward["hunt_reward"]=true
	var b: Button=w._spawn_ground_drop("다이아",w.player.global_position,n,w.ground_loot.begin_hunt_batch(),{"item_record":reward})
	return str(b.get_meta("id","")) if is_instance_valid(b) else ""

func floor_replay(w: Node) -> Dictionary:
	var result: Dictionary={}
	var loot: Object=w.ground_loot
	var initial: int=int(w.inventory.get("다이아",0))
	w.level=90
	w.player.set_auto_enabled(false)
	w.player.set_physics_process(false)
	var home: Array=w.orim_current_land().get("cell",[33441,32813])
	var waive: Array=w.ITEM523_TELEPORT_WAIVE.duplicate()
	waive.append("LandCondition")
	waive.append("CompetitionDungeonLand")
	var near: Array=[int(home[0])-2,int(home[1])-2,int(home[0])+2,int(home[1])+2]
	var away: Array=[32758,32700,32796,32712]
	var a: String=deposit(w,3)
	result["base"]=loot.views.has(a)
	if a.is_empty():return result
	var b: String=""
	for n: int in range(3):
		var move: Dictionary=w.content523_enter_land(4 if n==1 else 46952,near if n==1 else away,waive)
		result["move"+str(n)]=move.ok
		if not move.ok:return result
		for frame: int in range(10):await process_frame
		if n==0:
			b=deposit(w,7)
			result["away"]=loot.views.has(b) and not loot.views.has(a) and loot.records.has(a)
			if b.is_empty():return result
			continue
		var own: String=a if n==1 else b
		var other: String=b if n==1 else a
		result["isolation"+str(n)]=loot.views.has(own) and not loot.views.has(other) and (loot.records.has(other)==(n==1))
		if not loot.views.has(own):return result
		await create_timer(1.05).timeout
		var where: Array=loot.records[own].position
		w.player.global_position=Vector2(float(where[0]),float(where[1]))
		result["claim"+str(n)]=w._collect_ground_drop(loot.views[own]) and not loot.records.has(own)
		result["balance"+str(n)]=int(w.inventory.get("다이아",0))-initial
	return result
'''
script.write_text(body.replace('const QA=preload("res://tests/qa_class_selection.gd")','').replace('QA.', '')+'\n'+qa)
profile = work/'compare'


from build_startup_bakes import REQUIRED
def launch(tag, runtime):
    found={row['scope']:row for row in play(tag,runtime,script,profile,['--floor-check'] if tag=='1779-2' else ['--verify-offers'] if tag.startswith('candidate') else ())}
    observed={}
    times={}
    misses=[]
    writes={}
    logs=list(profile.rglob("boot_progress.log"))
    assert len(logs)==1
    for line in logs[0].read_text().splitlines():
        values=dict(seg.split('=',1) for seg in line.split() if '=' in seg)
        name=values.get('stage')
        if values.get('ev')=='end' and (name.startswith(('shop_','rules_','item_')) or name in ['world_ready','world_shop','world_patch523_equipment','world_load_data']):
            times.setdefault(name,[]).append(values.get('ms'))
        if values.get('ev')=='cache' and values.get('result')=='miss':misses.append([name,values.get('reason')])
        if name=='shop_cash_bind' and values.get('ev')=='end':
            found['stats']={k:int(values.get(k,0)) for k in ('projected','repeated','rows')}
            print('PAIR_JOB applied',tag,found['stats'],flush=True)
        if name not in set(REQUIRED)|{'equipment_rules_cold','shop_skill_book_contracts523','source523_shop_input'}: continue
        if values.get('ev')=='cache':
            observed.setdefault(name,[values.get('result'),values.get('reason'),values.get('seed')])
        if values.get('ev')=='io' and values.get('op') in ('write','commit'):
            writes[name]=[values.get('op'),values.get('reason'),values.get('bytes')]
    for key in ['native_item_templates','source523_shop_input','equipment_rules','equipment_rules_cold','world_initial_item_weights']:
        path=logs[0].parent/'current523_bake'/(key+'.json')
        if path.is_file():
            meta=json.loads(path.read_bytes())
            print('PAIR_JOB local',tag,key,meta['key'],meta['sha256'],meta['bytes'],flush=True)
    print('PAIR_JOB times',tag,times,misses,flush=True)
    print('PAIR_JOB timeline',tag,observed, 'rebuilt', writes,flush=True)
    models={}
    for name in sorted(REQUIRED):
        if name not in observed:
            print('PAIR_JOB not read',tag,name,flush=True)
        if observed.get(name,[None]*3)[2]=='true':
            models[name]=found['models']['seed'].get(name,[])
        else:
            meta=logs[0].parent/'current523_bake'/(name+'.json')
            if not meta.exists():continue
            raw=json.loads(meta.read_bytes())
            file=meta.parent/raw.get('file',name+'.bin')
            with file.open('rb') as stream:
                sha=hashlib.file_digest(stream,'sha256').hexdigest()
            assert raw['sha256']==sha
            models[name]=[raw['key'],sha]
        print('PAIR_JOB model',tag,name,models[name],flush=True)
    return found,observed,models,json.loads((logs[0].parent/"model-check.json").read_text())

old=startup_ota.read_pack(plain)
old_info=startup_ota.pack_build(old)
print('PAIR_JOB published',old_info,flush=True)
assert old_info['commit']==pinned['base'] and old_info['version_code']==1778
assert startup_ota.is_plain_seed(old)
a=launch('1778-1',plain)
b=launch('1778-2',plain)
current=temp/'twilight-update-1779.pck'
feed=json.loads((temp/'public-feed.json').read_bytes())
digest=hashlib.sha256(current.read_bytes()).hexdigest()
assert feed['sha256']==digest=='7a8f1dd85c7e14f5aaba563dd37d83bf61077bda440e9df93fface6d1f35290a'
assert feed['file']==current.name and current.stat().st_size==feed['size']
public=startup_ota.read_pack(current)
current_info=startup_ota.pack_build(public)
assert current_info['commit']=='311d3bb9b9b77a108b2c6a90d3db546206572b0a' and current_info['version_code']==1779
assert public.metadata[startup_ota.PIN]==old.metadata[startup_ota.PIN]
assert current_info['compat_key']==old_info['compat_key'] and startup_ota.is_plain_seed(public)
print("PAIR_JOB feed", feed['file'],digest,current_info['commit'],flush=True)
profile=work/'current'
ma=launch('1779-1',current)
mb=launch('1779-2',current)
stage('ticket')
root = work/'ticket-ref'
import shutil
shutil.copytree(stages['ticket']/'assets',root/'assets',dirs_exist_ok=True,ignore=shutil.ignore_patterns('*.import'))
# No proof or replacement receipt. Use the ordinary AndroidUpdatePack export.
candidate = work/'local-only.pck'
subprocess.run([str(engine),'--headless','--editor','--import','--path',str(root),'--quit'],
               stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,check=True,timeout=900)
ver=subprocess.check_output([str(engine),'--version'],text=True).strip()
next_code=current_info['version_code']+1
subprocess.run(['python3','tools/android/update_pack.py','build-info','--version-code',str(next_code),'--version-name',f'523.{next_code}','--commit',pinned['ticket'],'--godot-version',ver],cwd=root,check=True)
startup_ota.export_godot(root,str(engine),candidate,ordinary=True)
assert startup_ota.is_plain_seed(startup_ota.read_pack(candidate))
line=subprocess.check_output(['python3','tools/android/replay_published_startup.py','apk-line','--update',str(candidate)],cwd=root,text=True).strip()
print('PAIR_JOB apk-line',line,'combined',pinned['ticket'],flush=True)

new=startup_ota.read_pack(candidate)
new_info=startup_ota.pack_build(new)
assert line=='same' and new_info['commit']==pinned['ticket'] and old_info['compat_key']==new_info['compat_key']
assert old.metadata[startup_ota.PIN]==new.metadata[startup_ota.PIN]
print('PAIR_JOB ordinary',new_info, 'pck',hashlib.sha256(candidate.read_bytes()).hexdigest(),
      'pin',hashlib.sha256(new.metadata[startup_ota.PIN]).hexdigest(),flush=True)
profile=work/'other'
c=launch('candidate-1',candidate)
d=launch('candidate-2',candidate)
profile=work/'compare'
e=launch('update',candidate)
for sample in [a,b,ma,mb,c,d,e]:
    assert sample[0]['bindings']==a[0]['bindings'] and sample[0]['definitions']==a[0]['definitions']
    if sample[0].get('bind'):
        item=sample[0]['bind']
        assert item['delta']==0 and item['subset'] and item['hits']>500 and item['count']>500
    assert sample[0]['craft']['map'] and sample[0]['craft']['compiled'] and sample[0]['craft']['tickets']==2
    assert set(sample[2])==set(REQUIRED) and sample[2]==a[2] and sample[3]==a[3]
assert b[0]['craft']['hit'] and d[0]['craft']['hit'] and e[0]['craft']['hit']
assert all(x[0]['stats']['projected']>0 and x[0]['stats']['repeated']>0 for x in [c,d,e])
print('PAIR_JOB verified 9 keys, 9 actual digests, every item all seven sessions',flush=True)
