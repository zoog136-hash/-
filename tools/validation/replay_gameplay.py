"""Exercise independent candidate trees without mixing their gameplay changes."""
from pathlib import Path
from replay_523 import pinned, stage, stages, launch, work, cli

pinned.update(kent='79b8897b5e53d071c926649a7845a5a2128f4649', hunt='123a023f73b965de6ad94e801773797ea9b6d0d5', sale='0ae1739457f7f98d3361b0341c8d42a298b128a3')

def exercise(tag, name, marker, extra):
    stage(tag)
    root = stages[tag]
    if tag == 'kent':
        (root/'tests'/f'{name}.gd').write_bytes(Path('tools/validation/kent_source.gd').read_bytes())
    ok,lines = launch(tag,root,cli(name)+extra,work/(tag+'-profile'))
    for i,line in enumerate(lines):
        if 'SCRIPT ERROR' in line:
            print('PAIR_JOB', tag, 'error context', line[:180],lines[i+1][:180] if i+1<len(lines) else '')
        if line.startswith((marker,'AUTO_ROUTE_BENCH ', 'AI_USERS_FAIL', 'HUNT_LIVE_FAIL', 'HERO_BUYBACK_FAIL')) or 'sale.touch' in line or 'kent.' in line:
            print('PAIR_JOB',tag,line[:820],flush=True)
    return ok and any(line.startswith(marker) for line in lines)


runs = [exercise('kent','kent_source','KENT_SOURCE_RESULT',[]),
        exercise('hunt','field_hotspot_landing_main_test','HUNT_LIVE_RESULT',['--live-hunt']),
        exercise('sale','hero_buyback523_test','HERO_BUYBACK_RESULT',['--hero-sale'])]
assert all(runs), runs
