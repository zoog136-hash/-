"""Same-runner source-523 store replay. Test files only cross checkouts."""
from replay_523 import stage, launch, cli, stages, work, pinned
import shutil

pinned['base']='769d8d0e92f2c0f011728124c6417279ccf019d5'
pinned['candidate']='08487b9f3c7066d230faf49187a206e802dc5bae'
for tag in pinned.keys() & {'candidate','base'}:
    stage(tag)
name='store_bag_line_reuse_main_test'
for tag in ['base','candidate']:
    if tag=='base':
        rel='tests/'+name+'.gd'
        shutil.copyfile(stages['candidate']/rel,stages['base']/rel)
    ok,log=launch(tag,stages[tag],cli(name)+['--cold-store-names'],work/('names-'+tag))
    for line in log:
        if line.startswith(('SHOP_NAME_BENCH','STORE_LINE_REUSE_','SCRIPT ERROR','ERROR:','Parse Error')):
            print('PAIR_JOB',tag,line[:370],flush=True)
    print('PAIR_JOB complete',tag,ok,flush=True)
    if tag=='base':control=ok
assert control and ok
