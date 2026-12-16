"""Disposable same-runner replay. No game pack, cache or user data is exported."""
from pathlib import Path
import os
import json
import subprocess
import tempfile

pinned = {'base': '3436f1777132919a634b36c3653d2233993c59cf',
          'shop': '90f2b9cc8d546bb31424ee3bb9e6c127e49dc75c',
          'ticket': 'ab264bbddf4eca75f18b9688369769b7dfde7998'}
temp = Path(os.environ['RUNNER_TEMP'])
work = Path(tempfile.mkdtemp(dir=temp))
engine = temp / "Godot_v4.7.2-stable_linux.x86_64"
pack = temp / "source523"
stages = {}


def launch(tag, project, options, profile):
    env = dict(os.environ, XDG_DATA_HOME=str(profile/'data'), XDG_CONFIG_HOME=str(profile/'config'),
               XDG_CACHE_HOME=str(profile/'cache'))
    cmd = [str(engine), '--headless', '--path', str(project), *options]
    p = subprocess.run(cmd, cwd=project, env=env, stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT, text=True, timeout=640)
    lines = p.stdout.splitlines()
    for line in lines:
        if line.startswith(('PAIR_JOB ', 'CURRENT523_COMPACT_RECORDS_')):
            print(tag, line, flush=True)
    errors = [s for s in lines if 'SCRIPT ERROR' in s or 'Parse Error' in s]
    if errors:
        print(tag, 'script errors', len(errors), errors[0][:160], flush=True)
    return p.returncode == 0 and not errors, lines


def stage(tag):
    ref = pinned[tag]
    src = work / (tag+'-ref')
    project = work / (tag+'-stage')
    subprocess.run(['git','fetch','--no-tags','--depth=1','--filter=blob:none','origin',ref],check=True)
    subprocess.run(['git','worktree','add','--detach',str(src),ref],check=True)
    assert subprocess.check_output(['git','rev-parse','HEAD'],cwd=src,text=True).strip() == ref
    subprocess.run(['python3','tools/ci_core.py','--stage',str(project),'--prepare-only',
                    '--godot',str(engine),'--logs',str(work/(tag+'-logs'))],cwd=src,check=True)
    assert launch(tag,project,['--editor','--import','--quit'],work/'imports')[0]
    stages[tag] = project


def cli(name):
    return ['--script','res://tests/'+name+'.gd','--','--source523-pack='+str(pack),'--pack='+str(pack/'ui')]


def compact():
    for file in ['tests/current523_compact_records_test.gd','scripts/resources/current523_compact_records.gd',
                 'scripts/resources/current523_bake_cache.gd']:
        assert (stages['base']/file).read_bytes() == (stages['shop']/file).read_bytes()
    for tag in ['base','shop']:
        path = stages[tag]/'tests/current523_compact_records_test.gd'
        src = path.read_text()
        hook = '\t\tcheck(again != null and compact_bytes'
        assert src.count(hook) == 1
        # Preserve the original assertions. The extra print follows BOTH measurements.
        path.with_name('sample_records.gd').write_text(src.replace(hook,
            '\t\tprint("PAIR_JOB memory ",compact_bytes," ",plain_bytes)\n'+hook))
    results = {'base':[], 'shop':[]}
    for n in range(10):
        for tag in (['shop','base'] if n%2 else ['base','shop']):
            for script in ['current523_compact_records_test','sample_records']:
                ok, lines = launch(tag+str(n), stages[tag],cli(script),work/tag/str(n)/script)
                results[tag].append(ok and any(l.startswith('CURRENT523_COMPACT_RECORDS_RESULT') for l in lines))
    print('PAIR_JOB repetitions', {k:[sum(v[::2]),sum(v[1::2])] for k,v in results.items()}, flush=True)
    return all(all(v) for v in results.values())


def craft():
    for tag in ('base','ticket'):
        (stages[tag]/'tests/replay_ticket.gd').write_bytes(Path('tools/validation/replay_ticket.gd').read_bytes())
    launches = []
    for n,tag in enumerate(['base','base','ticket','ticket']):
        args = cli('replay_ticket')
        if not n:
            args.append('--audit-tables')
        ok,lines = launch(tag+str(n),stages[tag],args,work/'shared')
        assert ok
        row, = [json.loads(s[9:]) for s in lines if s.startswith('PAIR_JOB {') and '"scope":"craft"' in s]
        launches.append(row)
    a,b,c,d = launches
    assert [v['hit'] for v in launches] == [False,True,False,True]
    assert [v['tickets'] for v in launches] == [0,0,2,2]
    for field in ('key','code','sha'):
        assert a[field] == b[field] != c[field] == d[field]
    print('PAIR_JOB warm -> invalidated -> rebuilt -> hit',flush=True)


if __name__ == '__main__':
    stage('base')
    stage('shop')
    compact_ok = compact()
    stage('ticket')
    craft()
    assert compact_ok
