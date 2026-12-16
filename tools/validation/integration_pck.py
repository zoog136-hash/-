"""Runner-only replay using the two already pinned Twm parts. No release commands."""
import subprocess
import os
import sys
from pathlib import Path
import hashlib
import json
from replay_523 import stage, engine, stages, work, temp, pack, pinned
pinned['ticket']='aa473c18db26f4e4efedc7707108cae8b775678e'

sys.path[:0] = [str(Path('tools/boot').resolve()),str(Path('tools/android').resolve())]
from published_startup import selection_bindings
import startup_ota

plain = temp/'twilight-update-1777.pck'
assert hashlib.sha256(plain.read_bytes()).hexdigest() == '5e1153cb2624a48aa3faf4d71baf7e2a82489edd1bd5cd118baa57e0bfdf1f1e'
ticket = json.loads(Path('tools/android/published_startup_ticket.json').read_bytes())
pins = ticket['pin']
assert pins['release_tag'] == 'startup-523.1709'
print('PAIR_JOB seed source binding',selection_bindings(pack)['pack_with_addons']==pins['source'],flush=True)
env = os.environ.copy()


def stage_indexes():
    # Read only matching, shipped startup payloads. Never unpack the add-on over
    # the source tree or substitute its ordinary table, UI or actor contents.
    import zipfile
    import re
    addon = temp / 'addon-private.zip'
    assert hashlib.sha256(addon.read_bytes()).hexdigest() == 'aec16e19eafaca02e08ac4d261022074c46cf00e28feffe696469d0d52f7e1fe'
    allowed = {x["index_sha256"] for x in pins["archives"]}
    with zipfile.ZipFile(addon) as z:
        entries = z.namelist()
        keys = [name.split('/')[2] for name in entries if re.fullmatch(
            'source523/startup_bakes/[0-9a-f]{64}/startup_bakes.json', name)]
        print('PAIR_JOB A2 verified indexes',keys,flush=True)
        assert keys and set(keys) <= allowed
        for key in keys:
            prefix = 'source523/startup_bakes/'+key+'/'
            index = z.read(prefix+'startup_bakes.json')
            assert hashlib.sha256(index).hexdigest() == key
            dest = pack / 'startup_bakes' / key
            dest.mkdir(parents=True)
            files = json.loads(index)['files']
            for name,meta in files.items():
                assert re.fullmatch('[A-Za-z_][A-Za-z0-9_]{0,179}',name)
                data = z.read(prefix+name+'.bin')
                assert len(data) == meta.get('stored_bytes',meta['bytes'])
                assert hashlib.sha256(data).hexdigest() == meta.get('stored_sha256',meta['sha256'])
                (dest/(name+'.bin')).write_bytes(data)
            (dest/'startup_bakes.json').write_bytes(index)
            print('PAIR_JOB A2 entries',len(files),'rules',files.get('equipment_rules',{}).get('key'),flush=True)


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


stage_indexes()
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
body = body.replace('var t:=Time.get_ticks_msec()', f'''if not ProjectSettings.load_resource_pack("{support}",false):
		quit(4)
		return
	var t:=Time.get_ticks_msec()''')
script.write_text(body.replace('const QA=preload("res://tests/qa_class_selection.gd")','').replace('QA.', '')+'\n'+qa)
profile = work/'compare'


def launch(tag,runtime,extra=()):
    rows = play(tag,runtime,script,profile,extra)
    found = {row['scope']:row for row in rows}
    if not found['cache']['old_key']:
        print('PAIR_JOB no rules in carried subset', flush=True)
    from build_startup_bakes import REQUIRED
    rows = {}
    for path in profile.rglob("boot_progress.log"):
        for line in path.read_text().splitlines():
            values = dict(seg.split('=',1) for seg in line.split() if '=' in seg)
            if values.get('ev')=='cache' and values.get('stage') in REQUIRED:
                rows.setdefault(values['stage'],[values.get('result'),values.get('reason'),values.get('seed')])
    print(tag,'PAIR_JOB observed',rows, flush=True)
    return found['craft']


a = launch('1777-1',plain,['--audit-tables'])
b = launch('1777-2',plain)
assert b['hit'] and a['key']==b['key']
stage('ticket')
root = work/'ticket-ref'
import shutil
shutil.copytree(stages['ticket']/'assets',root/'assets',dirs_exist_ok=True,ignore=shutil.ignore_patterns('*.import'))
# No proof or replacement receipt. Use the ordinary AndroidUpdatePack export.
candidate = work/'local-only.pck'
subprocess.run([str(engine),'--headless','--editor','--import','--path',str(root),'--quit'],
               stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,check=True,timeout=900)
ver=subprocess.check_output([str(engine),'--version'],text=True).strip()
next_code=int(startup_ota.pack_build(startup_ota.read_pack(plain))['version_code'])+1
subprocess.run(['python3','tools/android/update_pack.py','build-info','--version-code',str(next_code),'--version-name',f'523.{next_code}','--commit',pinned['ticket'],'--godot-version',ver],cwd=root,check=True)
startup_ota.export_godot(root,str(engine),candidate,ordinary=True)
assert startup_ota.is_plain_seed(startup_ota.read_pack(candidate))
line=subprocess.check_output(['python3','tools/android/replay_published_startup.py','apk-line','--update',str(candidate)],cwd=root,text=True).strip()
print('PAIR_JOB apk-line',line,'combined',pinned['ticket'],flush=True)
c = launch('candidate-1',candidate)
d = launch('candidate-2',candidate)
assert not c['hit'] and d['hit']
assert any('equipment_rules.bin' in str(p) for p in (pack/'startup_bakes').rglob('equipment_rules.bin'))
assert [x['tickets'] for x in (a,b,c,d)] == [0,0,2,2]
for k in ('key','sha','code'):
    assert a[k]==b[k]!=c[k]==d[k]
print('PAIR_JOB published and local ordinary pack compared',flush=True)

assert line=='same'
