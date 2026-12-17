"""Same-runner source-523 store replay. Test files only cross checkouts."""
from replay_523 import stage, launch, cli, stages, work, pinned
import shutil

pinned['base']='769d8d0e92f2c0f011728124c6417279ccf019d5'
pinned['candidate']='159ed37c009b1a532de21709f88f5a85294c440d'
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
pinned['aden']='8a7836b62dd9a077459cb9ddd50e954197059b82'
stage('aden')
case='clear_drops_ground_map_main_test'
rel='tests/'+case+'.gd'
prior=[]
for tag in ['base','aden']:
    original=(work/(tag+'-ref')/rel).read_text()
    print('PAIR_JOB floor',tag,pinned[tag],flush=True)
    # The old standalone test requests Adena by name only. Keep that
    # unmodified case and compare its actual findings across revisions.
    (stages[tag]/rel).write_text(original)
    profile=work/('session-floor-'+tag)
    ok,lines=launch(case,stages[tag],cli(case),profile)
    observations=[x for x in lines if x.startswith("CLEAR_DROPS_MAP")]
    print('PAIR_JOB floor legacy',tag,ok,observations,flush=True)
    assert any(x.startswith('CLEAR_DROPS_MAP_RESULT') for x in observations)
    prior.append((ok,observations))
    # Active hunting pays Adena directly. Use the real wallet metadata and
    # amount for a ground diamond. No auto-pickup while inspecting the owner.
    code=original.replace('world._clear_monsters()', '''world._clear_monsters()
	world.player.set_auto_enabled(false)
	world.set_process(false)''').replace('var at: Vector2 = world.player.global_position','''var at: Vector2 = world.player.global_position
	print("FLOOR_BY_NAME adena=",not loot.item_record("아데나").is_empty())
	var wallet: Dictionary=world.CURRENCY_DROP.wallet_record("다이아")
	check(not wallet.is_empty(),"real wallet metadata")''').replace('world._spawn_ground_drop("아데나", at, 10 + i)','''world._spawn_ground_drop("다이아", at, 1 + i,"",{"item_record":wallet})''').replace('check(_count(loot, ground_map) >= 3,','''var units: int=0
	for record: Dictionary in loot.records.values():
		if record.get("map_id")==ground_map and record.get("item_name")=="다이아":
			units+=int(record.quantity)
	check(units==6,"three real drops retain six units")
	print("FLOOR_WALLET ",units," views=",loot.views.size())
	check(_count(loot, ground_map) >= 3,''')
    (stages[tag]/'tests/floor_wallet.gd').write_text(code)
    ok,lines=launch('floor_wallet',stages[tag],cli('floor_wallet'),profile)
    for line in lines:
        if line.startswith(('CLEAR_DROPS','FLOOR_','SCRIPT ERROR','ERROR:','Parse Error')):print('PAIR_JOB',tag,line[:220],flush=True)
    results[tag+'-wallet']=ok and any(line.startswith('CLEAR_DROPS_MAP_RESULT') and 'failed=0' in line for line in lines)
results['unchanged-legacy-floor-behavior']=prior[0]==prior[1]
print('PAIR_JOB complete',pinned['candidate'],results,flush=True)
assert all(results.values())
