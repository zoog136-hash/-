"""Run unmodified integrated scenario checks from a single pinned code tree."""
import json
from pathlib import Path
from replay_523 import pinned, stage, stages, launch, work, cli

pinned['combined']='aa473c18db26f4e4efedc7707108cae8b775678e'
stage('combined')
root=stages['combined']
(root/'tests/kent_source.gd').write_bytes(Path('tools/validation/kent_source.gd').read_bytes())
checks=json.loads((work/'combined-ref/tools/ci_source523_pack_checks.json').read_bytes())['checks']
results={}
for name,marker in {
    'merchant_cart_weight_main_test':'MERCHANT_CART_WEIGHT_RESULT',
    'hero_buyback523_test':'HERO_BUYBACK_RESULT',
    'world_tree_craft_main_test':'WORLD_TREE_CRAFT_RESULT',
    'bag_box_quantity_main_test':'BAG_BOX_QUANTITY_RESULT',
    'shop_bag_openings_main_test':'BAG_BOX_QUANTITY_RESULT',
    'field_hotspot_landing_main_test':'HUNT_LIVE_RESULT',
    'kent_source':'KENT_SOURCE_RESULT',
    'order_equipment_main_test':'ORDER_EQUIPMENT_RESULT',
}.items():
    args=checks[name]['args'] if name!='kent_source' else []
    ok,lines=launch(name,root,cli(name)+args,work/('session-'+name))
    for line in lines:
        if line.startswith((marker,'AUTO_ROUTE_BENCH ')) or 'sale.touch' in line or '_FAIL' in line or 'kent.' in line:
            print('REPLAY',name,line[:400],flush=True)
    results[name]=ok and any(line.startswith(marker) and not 'skip_reason' in line for line in lines)
print('REPLAY integrated',pinned['combined'],results,flush=True)
assert all(results.values())
