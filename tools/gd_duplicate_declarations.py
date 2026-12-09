#!/usr/bin/env python3
"""Find GDScript files that declare the same top-level name twice.

Two pull requests can each add the same top-level `const` (or var, func,
signal, enum, class) to one file at different places; each passes CI alone
and the merged file no longer parses (2026-12-08: PRESENCE in
tests/source_option_awakening_main_test.gd after #1435 and #1442). This
static scan finds that in well under a second, before any engine starts.

Only column-0 declarations count (inner-class members are indented). A file
may declare at most one class_name. Exit status 1 lists every duplicate.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import subprocess

DECLARATION = re.compile(
    r'^(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?(const|var|func|signal|enum|class)\s+([A-Za-z_]\w*)')
CLASS_NAME = re.compile(r'^class_name\s+([A-Za-z_]\w*)')


def declarations(text: str) -> list[tuple[str, str, int]]:
    found = []
    in_string = False
    for number, line in enumerate(text.splitlines(), 1):
        # Skip lines inside a triple-quoted string block.
        if line.count('"""') % 2:
            in_string = not in_string
            continue
        if in_string or not line or line[0] in ' \t#':
            continue
        match = DECLARATION.match(line)
        if match:
            found.append((match.group(1), match.group(2), number))
            continue
        match = CLASS_NAME.match(line)
        if match:
            found.append(('class_name', match.group(1), number))
    return found


def duplicates(text: str) -> list[dict]:
    seen: dict[str, tuple[str, int]] = {}
    problems = []
    class_names = []
    for kind, name, line in declarations(text):
        if kind == 'class_name':
            class_names.append(line)
            continue
        if name in seen:
            problems.append({'name': name, 'kind': kind, 'line': line, 'first_kind': seen[name][0], 'first_line': seen[name][1]})
        else:
            seen[name] = (kind, line)
    if len(class_names) > 1:
        problems.append({'name': 'class_name', 'kind': 'class_name', 'line': class_names[1], 'first_kind': 'class_name', 'first_line': class_names[0]})
    return problems


def tracked_gd(root: Path) -> list[Path]:
    out = subprocess.run(['git', '-C', str(root), 'ls-files', '-z', '--', '*.gd'], capture_output=True, check=True).stdout
    return [root / p for p in out.decode().split('\0') if p]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--root', type=Path, default=Path('.'))
    args = parser.parse_args()
    root = args.root.resolve()
    files = tracked_gd(root)
    report = {}
    for path in files:
        if not path.is_file():
            continue
        found = duplicates(path.read_text(encoding='utf-8', errors='replace'))
        if found:
            report[str(path.relative_to(root))] = found
    for name, problems in sorted(report.items()):
        for p in problems:
            print(f"::error file={name},line={p['line']}::{p['kind']} {p['name']} is already declared at line {p['first_line']} ({p['first_kind']})", flush=True)
    print('GD_DUPLICATE_DECLARATIONS', json.dumps({'files': len(files), 'duplicates': sum(len(v) for v in report.values())}), flush=True)
    if report:
        raise SystemExit(1)


if __name__ == '__main__':
    main()
