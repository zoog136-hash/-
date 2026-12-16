"""Only disposable runners. Reuse the unmodified product and actual screen inputs."""
from pathlib import Path
from replay_523 import pinned, stage, stages, launch, work, cli

pinned["boxes"] = "769d8d0e92f2c0f011728124c6417279ccf019d5"
pinned["touch"] = "80abadbca517538b3856f1353707eb017d691151"
results = []


def run(tag, name, marker, profile, extra=()):
    ok, lines = launch(tag, stages[tag], cli(name) + list(extra), work/profile)
    for line in lines:
        if line.startswith(("BRIDGE_", "BODY_TARGET_RESULT ", "AUTO_ROUTE_BENCH ", "SKILL_AREA_COMBAT_MAIN_RESULT ", "SHOP_LIST_BENCH ", "WORLD_TREE_CRAFT_RESULT ")) or "_FAIL" in line or "SCRIPT ERROR" in line or "at: " in line and ".gd:" in line:
            print(tag, line[:275], flush=True)
    ok = ok and any(s.startswith(marker) for s in lines)
    print("PAIR_JOB", tag, name, ok, flush=True)
    results.append(ok)
    return ok


stage("boxes")
tests = stages["boxes"]/"tests"
case = (tests/"world_tree_craft_main_test.gd").read_text()
grant = "_seed(TICKET,expected.size()) and _stock(TICKET)==expected.size()"
assert case.count(grant) == 1 and case.count("await _one_craft(recipe)") == 1
case = case.replace(grant, grant.replace("expected.size()", "2*expected.size()"))
case = case.replace("await _one_craft(recipe)", "await _one_craft(recipe)\n\t\tif not failures.is_empty():return\n\t\tawait _one_craft(recipe)")
(tests/"craft_twice.gd").write_text(case)
(tests/"use_crafted_boxes.gd").write_bytes(Path("tools/validation/use_crafted_boxes.gd").read_bytes())
if run("boxes", "craft_twice", "WORLD_TREE_CRAFT_RESULT ", "craft-user", ["--require-ticket-ui"]):
    run("boxes", "use_crafted_boxes", "BRIDGE_RESULT ", "craft-user")
stage("touch")
run("touch", "target_body_main_test", "BODY_TARGET_RESULT ", "pointer")
run("touch", "skill_area_combat_main_test", "SKILL_AREA_COMBAT_MAIN_RESULT ", "area")
assert len(results) == 4 and all(results)
