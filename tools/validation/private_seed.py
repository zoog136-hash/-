"""Runner-only preparation and comparison. No release API, uploads or signing."""
from replay_523 import stage, engine, stages, work, temp, pack, pinned
import argparse
import os, json, shutil, subprocess, sys, hashlib, time, zipfile
from pathlib import Path
from collections import Counter

pinned['base']='769d8d0e92f2c0f011728124c6417279ccf019d5'
pinned['current']='311d3bb9b9b77a108b2c6a90d3db546206572b0a'
base=work/'base-ref'
root=work/'current-ref'
env={k:v for k,v in os.environ.items() if not k.startswith('TWILIGHT_')}
engine=str(engine)
version=subprocess.check_output([engine,'--version'],text=True).strip()
def note(*values):
    print('SEED_CHECK',*values,flush=True)
def file_sha(src):
    with src.open("rb") as data:return hashlib.file_digest(data,"sha256").hexdigest()
def subprofile(p):
    return dict(env,XDG_DATA_HOME=str(p/'data'),XDG_CACHE_HOME=str(p/'cache'),XDG_CONFIG_HOME=str(p/'config'))
def brief(path):
    if not path.is_file():return
    errors=[s[:155] for s in path.read_text(errors='replace').splitlines() if s.strip().startswith(('ERROR:','SCRIPT ERROR:','FULLSTARTUP_FAIL','PRIVATE_STARTUP_INSTALL_FAIL','Parse Error'))]
    note('diagnostic',path.name,errors[:5])

for tag,checkout,code in [('base',base,1778),('current',root,1779)]:
    stage(tag)
    shutil.copytree(stages[tag]/'assets',checkout/'assets',dirs_exist_ok=True,ignore=shutil.ignore_patterns('*.import'))
    subprocess.run([engine,'--headless','--editor','--import','--path',str(checkout),'--quit'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,check=True,env=env,timeout=900)
    subprocess.run(['python3','tools/android/update_pack.py','build-info','--version-code',str(code),'--version-name',f'523.{code}','--commit',pinned[tag],'--godot-version',version],cwd=checkout,check=True)
    note('staged',tag,code,pinned[tag])

sys.path[:0]=[str(root/'tools/boot'),str(root/'tools/android')]
import startup_ota as ota
import prepare_private_startup as prep
import build_startup_bakes as builder
from published_startup import selection_bindings
from build_startup_bake_reuse import read_verified_cache
assert ota.ROOT==prep.ROOT==root
pck=temp/'twilight-update-1779.pck'
feed=temp/'public-feed.json'
public=ota.read_pack(pck)
verified=ota.official_identity(feed,pck)
assert verified['version_code']==1779 and verified['commit']==pinned['current'] and ota.is_plain_seed(public)
sha=verified['pck_sha256']
assert sha=='7a8f1dd85c7e14f5aaba563dd37d83bf61077bda440e9df93fface6d1f35290a'
receipt=json.loads((root/'tools/android/published_startup_ticket.json').read_bytes())['pin']
src_key=receipt['source']
assert set(selection_bindings(pack).values())=={src_key}
previous=temp/'twilight-update-1778.pck'
assert file_sha(previous)=='404a3c61d7d85e3a9727c28fd7569cd2b0281a6c7b69adbcb3499a8da5206ca3'
shell=work/'prior-android.pck'
subprocess.run([engine,'--headless','--path',base,'--export-pack','Android',shell],env=env,timeout=900,stdout=subprocess.DEVNULL,check=True)
prior=ota.read_pack(shell)
assert ota.pack_build(prior)==ota.pack_build(ota.read_pack(previous))
assert ota.pack_build(prior)['compat_key']==verified['compat_key']
note('official',sha,src_key,verified['compat_key'])
clean=work/'clean'
prep.stage_selection(pack,clean)
(clean/'startup_bakes').rename(work/'set-aside')
assert prep.installed_selection(pack)==prep.installed_selection(clean)
assert selection_bindings(pack)==selection_bindings(clean)
assert not (clean/'startup_bakes').exists()
old={}
for archive in receipt['archives']:
    digest=archive['index_sha256']
    index=pack/'startup_bakes'/digest/'startup_bakes.json'
    assert file_sha(index)==digest
    rows=json.loads(index.read_bytes())['files']
    assert not set(rows).intersection(old)
    old.update(rows)
note('current-index',len(old),sum(a['archive_bytes'] for a in receipt['archives']),sum(m.get('stored_bytes',m['bytes']) for m in old.values()))
options=prep.make_options(clean)
ui=prep.ui_selection_sha256(clean)
required=prep.preparation_scope(options,ui,bool(ui) and prep.ui_has_lobby_scenes(clean))
note('requested',len(required),'UI',ui[:12] if ui else None)
compile_dir=work/'compile'
compile_dir.mkdir()
params=argparse.Namespace(godot=engine, previous_pack=shell, candidate_pack=pck,source523_pack=clean,timeout=1400)
try:
    cache,engine_id,elapsed=ota.compile_startup_cache(params,public,src_key,compile_dir,prepare_all=True)
except Exception:
    brief(compile_dir/'benchmark_full_startup.log')
    brief(compile_dir/'stage_startup_ota.log')
    raise
note('unseeded compile and move',elapsed,engine_id)
entries=read_verified_cache(cache,required=required)
note('cold computed',len(entries),'old-key-changes',sorted(k for k in builder.REQUIRED if entries[k]['key']!=old[k]['key']),'changed-output',sorted(k for k in builder.REQUIRED if entries[k]['sha256']!=old[k]['sha256']))
bundle=work/'seed'
stats=builder.build_release(cache,bundle,src_key,required=required,compact_godot=engine,timeout=1000)
pin=bundle/'source523_seed.json'
new_pin=json.loads(pin.read_bytes())
assert 'release_tag' not in new_pin and new_pin['source']==src_key
new={}
for n,a in enumerate(new_pin['archives'],1):
    item=bundle/f'twilight523-startup-{n:02d}.zip'
    assert file_sha(item)==a['archive_sha256'] and item.stat().st_size==a['archive_bytes']
    with zipfile.ZipFile(item) as z:
        raw=z.read('startup_bakes.json')
        assert hashlib.sha256(raw).hexdigest()==a['index_sha256']
        rows=json.loads(raw)['files']
        assert not set(new).intersection(rows)
        new.update(rows)
assert set(new)==set(entries) and all(all(new[k][f]==v for f,v in fields.items()) for k,fields in entries.items())
note('bundle',stats,'manifest_sha',file_sha(pin),'removed-from-old',sorted(old.keys()-new.keys())[:16])
for a in new_pin['archives']:note('private fragment',a['archive_bytes'],a['archive_sha256'])
compiled=prep.export(engine,"Android",work/'current.pck',env,950)
chosen=dict(env,**{prep.SEED_ENV:str(pin)})
runtime=work/'pinned.pck'
android=prep.export(engine,"Android",runtime,chosen,950)
overlay=prep.export(engine,"AndroidUpdatePack",work/'private-update.pck',chosen,950)
prep.verify_seed_exports(compiled,android,overlay,pin.read_bytes())
assert ota.pack_build(compiled)==ota.pack_build(public)==ota.pack_build(android)==ota.pack_build(overlay)
assert public.metadata[ota.PIN]==android.metadata[ota.PIN]==overlay.metadata[ota.PIN]
runtime_files=prep.producer_members(android)
diffs=[k for k,v in prep.producer_members(public).items() if runtime_files.get(k)!=v]
note("producer differences",len(diffs),diffs[:4],"legacy-install-pin-same",True,"private exports",runtime.stat().st_size,(work/'private-update.pck').stat().st_size)
launch=dict(subprofile(work/'installer-profile'),TWILIGHT_FULLSTARTUP_CONDITION='first',TWILIGHT_BAKE_DISK_REQUIRED='1')
delivery=work/'delivery'
delivery.mkdir()
try:
    report=prep.verify_delivery(engine,runtime,clean,delivery,bundle,launch,required,1200)
    note("official delivery",report)
except Exception:
    brief(delivery/'verify_private_startup_install.log')
    brief(delivery/'benchmark_full_startup.log')
    raise
installed=delivery/'installed-source'
assert prep.installed_selection(installed)==prep.installed_selection(pack)
assert all(file_sha(installed/'startup_bakes'/a['index_sha256']/'startup_bakes.json')==a['index_sha256'] for a in new_pin['archives'])

# Only observation added after the actual first move and original bag probe.
# No changes to Main, installer, loading, boot passes, checks, or the PCK.
stock=(root/'tools/boot/benchmark_full_startup.gd').read_text()
needle='\n\t_write()\n\nfunc _probe_movement'
assert stock.count(needle)==1
extra="""
	var live_shop: Object = world.source_shop
	var view: Dictionary = {}
	for code: Variant in live_shop._bindings:
		var product: Dictionary = live_shop._bindings[code]
		var record: Dictionary = product.get("record",{})
		view[code]=[product.get("name",""),record.get("sourceId",""),record.get("grade",""),record.get("weight",-1),record.get("desc","")]
	var cash: Variant=load("res://scripts/shop/source523_cash_packages.gd")
	var cfg: Variant=load("res://scripts/boot/startup_bake_pack.gd")
	var observed: Dictionary={
		"equipment":world.patch523_equipment.digest,
		"weight_count":world.item_weight_index.size(),
		"weights":JSON.stringify(world.item_weight_index,"",true,true).sha256_text(),
		"bindings":JSON.stringify(view,"",false,true).sha256_text(),
		"count":view.size(),
		"boxes":JSON.stringify(cash._definitions,"",true,true).sha256_text(),
		"aden":world.current523_aden_source_active(),
		"pins":cfg.build_pins(expected_source).size(),
		"first_trial_archive_allowed":not cfg.installation_pin(expected_source,int(OS.get_environment("MEASURE_LENGTH")),OS.get_environment("MEASURE_HASH")).is_empty()
	}
	print("CHECK_PRODUCTS ",JSON.stringify(observed))"""
probe=work/'measure_public.gd'
probe.write_text(stock.replace(needle,extra+needle))

def ready(profile):
    profile.mkdir()
    env1=subprofile(profile)
    (profile/'cache').mkdir()
    message=ota.run_startup_tool(engine,shell,'stage_startup_ota',[feed,pck],profile,env1,400)
    assert f"STARTUP_OTA_STAGED {sha}\n" in message

models=sorted(builder.REQUIRED | {'equipment_rules_cold','source523_shop_input','shop_skill_book_contracts523'})
def trial(tag,profile,source,first):
    opts=profile/'opts.json'
    opts.write_text(json.dumps(prep.make_options(source)))
    result=profile/(tag+'.json')
    pin1=new_pin['archives'][0]
    run=dict(subprofile(profile),TWILIGHT_ENTRY_OPTIONS=str(opts),TWILIGHT_ENTRY_RESULT=str(result),
             TWILIGHT_FULLSTARTUP_CONDITION='first' if first else 'next',TWILIGHT_BAKE_DISK_REQUIRED='1',
             TWILIGHT_FULLSTARTUP_MOVEMENT_PROBE='1',TWILIGHT_FULLSTARTUP_BAG_PROBE='1',
             TWILIGHT_EXPECT_STARTUP_OTA_SHA=sha,TWILIGHT_EXPECT_STARTUP_SOURCE=src_key,
             MEASURE_LENGTH=str(pin1['archive_bytes']),MEASURE_HASH=pin1['archive_sha256'])
    try:
        out,wall=prep.run_game(engine,shell,probe,source,profile,run,1200)
    except Exception:
        brief(profile/'measure_public.log')
        raise
    data=json.loads(result.read_bytes())
    obs=json.loads(next(x[len('CHECK_PRODUCTS '):] for x in out.splitlines() if x.startswith('CHECK_PRODUCTS ')))
    assert data['ok'] and data['startup_source_key']==src_key and data['startup_engine']==engine_id and obs['aden']
    note('views',tag,obs)
    assert obs['count']>0 and obs['weight_count']>0 and obs['equipment'] and not obs['first_trial_archive_allowed']
    files=list((profile/'data').rglob('boot_progress.log'))
    assert len(files)==1
    timeline={}
    totals=Counter()
    elapsed={}
    rebuild=set()
    misses=[]
    for row in files[0].read_text().splitlines():
        v=dict(pair.split('=',1) for pair in row.split() if '=' in pair)
        name=v.get("stage","")
        if v.get('ev')=='cache':
            totals[v.get('result')]+=1
            if v.get('result')=='miss':misses.append(name)
            if name in models:timeline.setdefault(name,('seed' if v.get('seed')=='true' else 'device') if v.get('result')=='hit' else v.get('reason'))
        if v.get('ev')=='io' and v.get('op') in ('write','commit') and v.get('reason')=='ok' and name in models:
            rebuild.add(name)
        if v.get('ev')=='end' and name in ['world_ready','world_shop','world_patch523_equipment','item_register','shop_model','rules_build','rules_round_trip']:
            elapsed.setdefault(name,[]).append(int(v['ms']))
    phases=data['phases_us']
    elapsed.update({k:round(phases.get(k,0)/1000,2) for k in ['initial_finished_us','lobby_ready_us','main_ready_us','first_movement_engine_us','bag_two_frames_us']})
    note('times',tag,elapsed,'wall_ms',wall,'bag',data['bag_probe'].get('original_inventory_route'))
    note('hits',tag,dict(totals),timeline,'built',sorted(rebuild),'misses',misses[:25])
    assert phases['first_movement_engine_us']>0
    for name in models:
        if timeline.get(name)=='seed' and name not in rebuild:
            ref=(old if source==pack else new)[name]
        else:
            meta=files[0].parent/'current523_bake'/(name+'.json')
            if not meta.exists():
                note('no local or seed',tag,name)
                continue
            ref=json.loads(meta.read_bytes())
            assert ref['sha256']==file_sha(meta.parent/ref.get('file',name+'.bin'))
        assert all(entries[name][field]==ref[field] for field in ['bytes','sha256','key']), (tag,name)
    return obs, timeline, rebuild

a=work/'A2'
b=work/'refreshed'
c=work/'old-profile'
ready(a)
ready(b)
old1=trial("old-first",a,pack,True)
shutil.copytree(a,c)
old2=trial("old-next",a,pack,False)
fresh=trial("new-first",b,installed,True)
warm=trial("new-next",b,installed,False)
existing=trial("prior-profile",c,installed,False)
assert old1[0]==fresh[0] and old2[0]==warm[0]==existing[0]
assert all(fresh[1].get(k)=='seed' for k in builder.REQUIRED) and not fresh[2]
for obs,timeline,built in [warm,existing]:
    assert all(timeline.get(k) in ['seed','device'] for k in builder.REQUIRED) and not built
note("identical main outcomes, seed hits, re-entry and matching APK protocol",True)
