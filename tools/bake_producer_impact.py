#!/usr/bin/env python3
"""Flag a change that can alter a startup model the sealed OTA is proven on.

The published startup archive is matched byte for byte (published_startup.py
selection_proof). A PR that changes an input of one of those producers can
change a model and make the next reseal impossible against the same archive
(#1376 changed the item template projection). This only reports: it never
fails a build, and a reported file may still leave the bytes unchanged. The
deciding check is a cold boot from the original pack comparing the model
SHA256s.

Inputs: the generated "files" lists of the sealed producers in
scripts/resources/current523_bake_producers.gd and the equipment rules
BAKE_CODE list in scripts/crafting/patch523_rules.gd.

  python3 tools/bake_producer_impact.py --base <sha> [--head HEAD]
"""
import argparse
import os
import re
import subprocess
import sys

PRODUCERS = "scripts/resources/current523_bake_producers.gd"
RULES = "scripts/crafting/patch523_rules.gd"
# Producers of the required startup models (published archive selection).
SEALED = ("native_item_templates", "player_original_profiles523", "shop_skill_book_contracts523",
          "monsterbook523", "world_initial_item_weights")


def _res(path):
    return path[len("res://"):] if path.startswith("res://") else path


def sealed_inputs(producers_text, rules_text):
    """{repository path: [model names]} of the sealed producers' inputs."""
    inputs = {}
    for name in SEALED:
        match = re.search(r'"%s": \{.*?"files": \[(.*?)\]' % re.escape(name), producers_text, re.S)
        if not match:
            raise ValueError("producer %s not declared in %s" % (name, PRODUCERS))
        for path in re.findall(r'"(res://[^"]+)"', match.group(1)):
            inputs.setdefault(_res(path), []).append(name)
    match = re.search(r"const BAKE_CODE: Array\[String\] = \[(.*?)\]", rules_text, re.S)
    if not match:
        raise ValueError("BAKE_CODE not found in %s" % RULES)
    for path in re.findall(r'"(res://[^"]+)"', match.group(1)):
        inputs.setdefault(_res(path), []).append("equipment_rules")
    # The declarations themselves decide what is an input.
    inputs.setdefault(PRODUCERS, []).append("producer declarations")
    return inputs


def impact(changed, inputs):
    return {path: sorted(set(inputs[path])) for path in changed if path in inputs}


def main(argv=None):
    parser = argparse.ArgumentParser()
    parser.add_argument("--base", required=True)
    parser.add_argument("--head", default="HEAD")
    args = parser.parse_args(argv)
    changed = subprocess.check_output(["git", "diff", "--name-only", args.base, args.head], text=True).split()
    with open(PRODUCERS, encoding="utf-8") as stream:
        producers = stream.read()
    with open(RULES, encoding="utf-8") as stream:
        rules = stream.read()
    hits = impact(changed, sealed_inputs(producers, rules))
    if not hits:
        print("BAKE_PRODUCER_IMPACT none (%d changed files)" % len(changed))
        return 0
    lines = ["%s -> %s" % (path, ", ".join(models)) for path, models in sorted(hits.items())]
    print("BAKE_PRODUCER_IMPACT %d" % len(hits))
    for line in lines:
        print("  " + line)
    message = ("This PR changes inputs of sealed startup models (%d files). Compare the 9 required model "
               "SHA256s from a cold boot with the original pack before the next reseal." % len(hits))
    print("::warning title=Bake producer change::" + message)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as stream:
            stream.write("## ⚠ 베이크 생산자 변경\n\n" + message + "\n\n")
            stream.write("".join("- `%s`\n" % line for line in lines) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
