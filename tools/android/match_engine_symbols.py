#!/usr/bin/env python3
"""Match the public Android Godot release to its upstream native symbols.

Use hexadecimal library-relative PCs locally only. With --index, generate a
public engine-only address map so matching can also be done offline without
sharing a bug report. No device, profile or crash file is used by CI.
"""
import argparse
import pathlib
import re
import shutil
import subprocess
import tempfile
import zipfile


def build_id(path):
    notes = subprocess.check_output(["readelf", "-n", path], text=True)
    return re.search(r"Build ID: ([a-f0-9]+)", notes)[1]


def match(apk, symbols, work):
    release = work / "release.so"
    with zipfile.ZipFile(apk) as files:
        with files.open("lib/arm64-v8a/libgodot_android.so") as src, release.open("wb") as dst:
            shutil.copyfileobj(src, dst)
    target = build_id(release)
    print("Release build ID", target, flush=True)
    with zipfile.ZipFile(symbols) as files:
        for name in files.namelist():
            if name.endswith("/"):
                continue
            print("Checking upstream member", name, flush=True)
            with files.open(name) as src:
                header = src.read(20)
                if header[:6] != b"\x7fELF\x02\x01" or header[18:20] != b"\xb7\x00":
                    continue
                candidate = work / "engine.debug"
                with candidate.open("wb") as dst:
                    dst.write(header)
                    shutil.copyfileobj(src, dst, 1024 * 1024)
            found = build_id(candidate)
            print("ARM64 symbol build ID", found, flush=True)
            if target == found:
                return candidate
    raise ValueError("No exact ARM64 engine match")


def index(engine):
    # Compact names, preserving overload ranges. Full names and inline frames
    # can be obtained locally with --pc. Only defined text intervals count.
    batch = []
    count = 0
    with subprocess.Popen(["nm", "-nSC", "--defined-only", engine],
                          text=True, errors="replace", stdout=subprocess.PIPE) as nm:
        for line in nm.stdout:
            entry = line.rstrip().split(None, 3)
            if len(entry) != 4 or entry[2] not in ("t", "T", "W", "w"):
                continue
            start, length = int(entry[0], 16), int(entry[1], 16)
            if not length:
                continue
            name = re.sub(r"<.*>", "<>", entry[3].split("(")[0])[:128]
            batch.append(f"{start:x} {length:x} {name}")
            count += 1
            if len(batch) == 40:
                print("SYMBOLS", "\t".join(batch))
                batch = []
        if nm.wait():
            raise RuntimeError("nm failed")
    if batch:
        print("SYMBOLS", "\t".join(batch))
    print("Defined functions", count)
    if not count:
        raise ValueError("No symbols found")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk")
    parser.add_argument("symbols")
    parser.add_argument("--index", action="store_true")
    parser.add_argument("--pc", nargs="+", type=lambda v: int(v, 16))
    parser.add_argument("--build-id", help="Required for local PC lookup")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as directory:
        engine = match(args.apk, args.symbols, pathlib.Path(directory))
        if args.pc:
            if not args.build_id or args.build_id.lower() != build_id(engine):
                parser.error("A matching --build-id is required for symbolication")
            subprocess.run(["addr2line", "-aCfi", "-e", engine, *map(hex, args.pc)], check=True)
        if args.index:
            index(engine)


if __name__ == "__main__":
    main()
