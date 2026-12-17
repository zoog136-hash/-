"""Paired travel runs on existing 523 terrain and ordinary Main."""
from replay_523 import stage, launch, cli, stages, work, pinned
import json
import shutil

pinned['base']='769d8d0e92f2c0f011728124c6417279ccf019d5'
pinned['candidate']='8a7836b62dd9a077459cb9ddd50e954197059b82'
for tag in ['base','candidate']:
    stage(tag)
case='field_population_scope_pin_test'
rel='tests/'+case+'.gd'
shutil.copyfile(stages['candidate']/rel,stages['base']/rel)
results={}
counts=[]
for tag in ['base','candidate']:
    args=['--aden-round-trip']
    if tag=='candidate':args.append('--require-aden-reuse')
    ok,log=launch(tag,stages[tag],cli(case)+args,work/('travel-'+tag))
    arrivals=[]
    for line in log:
        if line.startswith(('ADEN_RETURN ','FIELD_POPULATION_SCOPE_PIN','SCRIPT ERROR','ERROR:','Parse Error')):
            print('PAIR_JOB',tag,line[:390],flush=True)
        if line.startswith('ADEN_RETURN '):
            arrivals.append(json.loads(line.split(' ',1)[1])['counts'])
    counts.append(arrivals)
    results[tag]=ok and len(arrivals)==4 and any(x.startswith('FIELD_POPULATION_SCOPE_PIN_RESULT ') and '"pack_route_skipped":false' in x for x in log)

for case,marker,extra in [('field_hotspot_landing_main_test','HUNT_LIVE_RESULT',['--live-hunt']),
                           ('clear_drops_ground_map_main_test','CLEAR_DROPS_MAP_RESULT',[])]:
    ok,lines=launch(case,stages['candidate'],cli(case)+extra,work/('session-'+case))
    for line in lines:
        if line.startswith((marker,'AUTO_ROUTE_BENCH ')) or '_FAIL' in line:print('PAIR_JOB',case,line[:350],flush=True)
    results[case]=ok and any(line.startswith(marker) and not 'skip_reason' in line for line in lines)
print('PAIR_JOB complete',pinned['candidate'],results,flush=True)
assert all(results.values()) and counts[0]==counts[1]
