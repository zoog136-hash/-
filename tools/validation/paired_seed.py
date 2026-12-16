"""Runner-only replay using the two already pinned Twm parts. No release commands."""
import subprocess
import os
import sys
from pathlib import Path
import hashlib
import json
from replay_523 import stage, engine, stages, work, temp, pack

sys.path[:0] = [str(Path('tools/boot').resolve()),str(Path('tools/android').resolve())]
from build_startup_bake_reuse import read_pinned_archive
from published_startup import selection_bindings
import startup_ota

plain = temp/'twilight-update-1777.pck'
assert hashlib.sha256(plain.read_bytes()).hexdigest() == '5e1153cb2624a48aa3faf4d71baf7e2a82489edd1bd5cd118baa57e0bfdf1f1e'
ticket = json.loads(Path('tools/android/published_startup_ticket.json').read_bytes())
pins = ticket['pin']
assert pins['release_tag'] == 'startup-523.1709'
print('PAIR_JOB seed source binding',selection_bindings(pack)['pack_with_addons']==pins['source'],flush=True)
pin_path = work/'receipt.json'
pin_path.write_text(json.dumps(pins))
env = dict(os.environ, CHECK_PIN=str(pin_path),CHECK_ROOT=str(pack))
for part,pin in enumerate(pins['archives']):
    path = temp/f'twilight523-startup-{part+1:02d}.zip'
    read_pinned_archive(path,pin)
    env[f'CHECK_PART_{part}'] = str(path)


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
    if errors or p.returncode:
        print(tag,'exit',p.returncode,errors[:3],flush=True)
        raise ValueError('private replay failed')
    return [json.loads(x[9:]) for x in lines if x.startswith('PAIR_JOB {')]


play('install',plain,Path('tools/validation/verified_parts.gd'),work/'install')
qa = Path('tests/qa_class_selection.gd').read_text().split('extends RefCounted',1)[1]
script = work/'ticket.gd'
body = Path('tools/validation/replay_ticket.gd').read_text()
script.write_text(body.replace('const QA=preload("res://tests/qa_class_selection.gd")','').replace('QA.', '')+'\n'+qa)
profile = work/'compare'


def launch(tag,runtime,extra=()):
    rows = play(tag,runtime,script,profile,extra)
    found = {row['scope']:row for row in rows}
    assert found['cache']['seed_entries']>0 and found['cache']['old_key']
    return found['craft']


a = launch('1777-1',plain,['--audit-tables'])
b = launch('1777-2',plain)
assert b['hit'] and a['key']==b['key']
stage('ticket')
root = work/'ticket-ref'
# No proof or replacement receipt. Use the ordinary AndroidUpdatePack export.
candidate = work/'local-only.pck'
subprocess.run([str(engine),'--headless','--editor','--import','--path',str(root),'--quit'],
               stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,check=True,timeout=900)
startup_ota.export_godot(root,str(engine),candidate,ordinary=True)
assert startup_ota.is_plain_seed(startup_ota.read_pack(candidate))
c = launch('candidate-1',candidate)
d = launch('candidate-2',candidate)
assert not c['hit'] and d['hit']
assert [x['tickets'] for x in (a,b,c,d)] == [0,0,2,2]
for k in ('key','sha','code'):
    assert a[k]==b[k]!=c[k]==d[k]
print('PAIR_JOB published and local ordinary pack compared',flush=True)
