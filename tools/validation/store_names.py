"""Same-runner source-523 store replay. Test files only cross checkouts."""
from replay_523 import stage, launch, cli, stages, work, pinned
import shutil

pinned['base']='769d8d0e92f2c0f011728124c6417279ccf019d5'
pinned['candidate']='639e7b883ee4422d60be0c55b040e105830c8098'
for tag in pinned.keys() & {'candidate','base'}:
    stage(tag)
name='store_bag_line_reuse_main_test'
import json
checks=json.loads((work/'candidate-ref/tools/ci_source523_pack_checks.json').read_bytes())['checks']
rel='tests/'+name+'.gd'
shutil.copyfile(stages['candidate']/rel,stages['base']/rel)
results={}
for tag,trim in [('base',False),('candidate',False),('candidate',True),('base',True)]:
    profile=tag+('-trim' if trim else '')
    args=['--cold-store-names']
    if trim:args.append('--trim-names')
    if tag=='candidate':args.append('--require-async-names')
    ok,log=launch(tag,stages[tag],cli(name)+args,work/('names-'+profile))
    for line in log:
        if line.startswith(('SHOP_NAME_','STORE_LINE_REUSE_','SCRIPT ERROR','ERROR:','Parse Error')):
            print('PAIR_JOB',profile,line[:370],flush=True)
    results[profile]=ok and any(x.startswith('STORE_LINE_REUSE_RESULT ') and '"mounted":true' in x for x in log)

for case,marker in [('merchant_cart_weight_main_test','MERCHANT_CART_WEIGHT_RESULT'),
                    ('hero_buyback523_test','HERO_BUYBACK_RESULT')]:
    ok,lines=launch(case,stages['candidate'],cli(case)+checks[case]['args'],work/('session-'+case))
    for line in lines:
        if line.startswith(marker) or '_FAIL' in line: print('PAIR_JOB',case,line[:280],flush=True)
    results[case]=ok and any(line.startswith(marker) and not 'skip_reason' in line for line in lines)
print('PAIR_JOB complete',pinned['candidate'],results,flush=True)
assert all(results.values())
