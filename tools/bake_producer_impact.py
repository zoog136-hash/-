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

It also warns when a PR changes a file that a bake cache key hashes
("⚠ 캐시 키 변경"): every BAKE.code_key([...]) argument under scripts/ (literal
res:// lists, constants of the same file, or Alias.CONST of a preloaded
script) and every producer's "files" list. A changed key makes the phone
discard that bake and rebuild it cold on the next start (2026-12-08: the
original UI loading scope keyed on source_pack.gd). global_code_key(), which
hashes every script, is left out on purpose.

world_initial_item_weights also hashes every item record it is built from
(world.gd _index_item_weights: catalog_db["아이템"] and item_db), and those
records are written at run time by scripts that are not in its "files" list
(#1546 renamed the tower goal item in local_tower_host.gd; the model bytes
changed and the next reseal was refused, yet this report said none). Every
script with a line that writes item_db or catalog_db (assignment or an Array
mutation, see RECORD_WRITE) is therefore reported as a record input of that
model. A write through a local alias of those arrays is not seen.

  python3 tools/bake_producer_impact.py --base <sha> [--head HEAD]
"""
import argparse
import os
import re
import subprocess
import sys

CALL = re.compile(r"\bcode_key\(")
IDENT = re.compile(r"\b([A-Z_][A-Z0-9_]*(?:\.[A-Z_][A-Z0-9_]*)?)\b")

PRODUCERS = "scripts/resources/current523_bake_producers.gd"
RULES = "scripts/crafting/patch523_rules.gd"
# Producers of the required startup models (published archive selection).
SEALED = ("native_item_templates", "player_original_profiles523", "shop_skill_book_contracts523",
          "monsterbook523", "world_initial_item_weights")


# A line whose statement writes world.item_db / catalog_db (or an element):
# an assignment, or a mutating Array/Dictionary call.
_MUTATORS = ("append|append_array|push_back|push_front|insert|erase|clear|assign|merge|remove_at|resize|"
             "sort|sort_custom|reverse|fill|pop_back|pop_front|pop_at|shuffle")
RECORD_WRITE = re.compile(
    r"^\s*(?:[A-Za-z_]\w*\.)?(?:item_db|catalog_db)\b(?:\[[^\]\n]*\]|\.(?!(?:%s)\()[A-Za-z_]\w*)*"
    r"\s*(?:\.(?:%s)\(|[-+]?=(?!=))" % (_MUTATORS, _MUTATORS), re.M)
RECORD_MODEL = "world_initial_item_weights (item records)"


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


def _argument(text, start):
    """The text inside the parentheses that open at text[start - 1]."""
    depth, index = 1, start
    while index < len(text) and depth:
        depth += {"(": 1, ")": -1}.get(text[index], 0)
        index += 1
    return text[start:index - 1]


def _const_value(text, name):
    """Right-hand side of `const NAME ... = value` (brackets balanced), or None."""
    match = re.search(r"^const\s+%s\b[^=\n]*:?=\s*" % re.escape(name), text, re.M)
    if not match:
        return None
    index, depth, out = match.end(), 0, []
    while index < len(text):
        char = text[index]
        if char in "([{":
            depth += 1
        elif char in ")]}":
            depth -= 1
        elif char == "\n" and depth <= 0:
            break
        out.append(char)
        index += 1
    return "".join(out)


def _resolve(text, expression, read, depth=0):
    """res:// paths named by a code_key argument; None when not resolvable."""
    paths = re.findall(r'"(res://[^"]+)"', expression)
    names = [n for n in IDENT.findall(expression) if n not in ("BAKE",)]
    if not names:
        return paths if paths else None
    if depth > 3:
        return None
    for name in names:
        if "." in name:
            alias, const = name.split(".", 1)
            target = re.search(r'^(?:const|var)\s+%s\b[^=\n]*=\s*preload\("(res://[^"]+)"\)' % re.escape(alias), text, re.M)
            other = read(_res(target.group(1))) if target else None
            value = _const_value(other, const) if other is not None else None
            found = _resolve(other, value, read, depth + 1) if value is not None else None
        else:
            value = _const_value(text, name)
            found = _resolve(text, value, read, depth + 1) if value is not None else None
        if found is None:
            return None
        paths += found
    return paths


def code_key_inputs(files, read, producers_text):
    """{repository path: [cache keys that hash it]} and [unresolved call sites]."""
    inputs, unresolved = {}, []
    for path in files:
        text = read(path)
        if text is None or "code_key(" not in text:
            continue
        for match in CALL.finditer(text):
            line_start = text.rfind("\n", 0, match.start()) + 1
            line = text[line_start:text.find("\n", match.start())]
            stripped = line.lstrip()
            if stripped.startswith("#") or stripped.startswith("static func code_key"):
                continue
            argument = _argument(text, match.end())
            if not IDENT.search(argument) and "res://" not in argument:
                continue  # code_key(Array(files)): the global key or a producer list, handled below
            number = text.count("\n", 0, match.start()) + 1
            where = "%s:%d" % (path, number)
            found = _resolve(text, argument, read)
            if found is None:
                unresolved.append(where)
                continue
            for target in found:
                inputs.setdefault(_res(target), []).append(where)
    for name, body in re.findall(r'"([a-z0-9_]+)": \{(.*?)\}', producers_text, re.S):
        listed = re.search(r'"files": \[(.*?)\]', body, re.S)
        for target in re.findall(r'"(res://[^"]+)"', listed.group(1)) if listed else []:
            inputs.setdefault(_res(target), []).append("producer " + name)
    return {path: sorted(set(keys)) for path, keys in inputs.items()}, sorted(unresolved)


def record_writers(files, read):
    """{repository path: [first write lines]} of scripts that write item records."""
    writers = {}
    for path in files:
        text = read(path)
        if text is None or ("item_db" not in text and "catalog_db" not in text):
            continue
        lines = [text.count("\n", 0, match.start()) + 1 for match in RECORD_WRITE.finditer(text)]
        if lines:
            writers[path] = lines
    return writers


def record_inputs(files, read):
    """{repository path: [RECORD_MODEL]} for record_writers(files, read)."""
    return {path: [RECORD_MODEL] for path in record_writers(files, read)}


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
    report_code_keys(changed)
    inputs = sealed_inputs(producers, rules)
    scripts = [f for f in subprocess.check_output(["git", "ls-files", "scripts"], text=True).split() if f.endswith(".gd")]
    for path, models in record_inputs(scripts, _read).items():
        inputs.setdefault(path, []).extend(models)
    hits = impact(changed, inputs)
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


def _read(path):
    try:
        with open(path, encoding="utf-8") as stream:
            return stream.read()
    except OSError:
        return None


def report_code_keys(changed):
    """Warn (never fail) when the PR changes a file a bake cache key hashes."""
    files = subprocess.check_output(["git", "ls-files", "scripts"], text=True).split()
    keys, unresolved = code_key_inputs([f for f in files if f.endswith(".gd")], _read, _read(PRODUCERS) or "")
    hits = impact(changed, keys)
    print("BAKE_CODE_KEY_INPUTS %d files, %d unresolved call sites" % (len(keys), len(unresolved)))
    for where in unresolved:
        print("  unresolved code_key argument: " + where)
    if not hits:
        print("BAKE_CODE_KEY_IMPACT none")
        return hits
    lines = ["%s -> %s" % (path, ", ".join(where)) for path, where in sorted(hits.items())]
    print("BAKE_CODE_KEY_IMPACT %d" % len(hits))
    for line in lines:
        print("  " + line)
    message = ("⚠ 캐시 키 변경(%s): these files are hashed into bake cache keys; the phone discards those bakes "
               "and rebuilds them cold on the next start." % ", ".join(sorted(hits)))
    print("::warning title=Bake cache key change::" + message)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as stream:
            stream.write("## ⚠ 캐시 키 변경\n\n" + message + "\n\n")
            stream.write("".join("- `%s`\n" % line for line in lines) + "\n")
    return hits


if __name__ == "__main__":
    sys.exit(main())
