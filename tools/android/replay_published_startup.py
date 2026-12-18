#!/usr/bin/env python3
"""Replay reviewed startup approval metadata in the public Android builder."""
from __future__ import annotations

import argparse
import hashlib
from pathlib import Path
import json
import os
import re
import struct
import subprocess
from tempfile import TemporaryDirectory
from zipfile import BadZipFile, ZipFile

import published_startup
import startup_ota as ota
from build_startup_bake_reuse import approved_indexes
from build_startup_bakes import REQUIRED

TICKET = "tools/android/published_startup_ticket.json"
APK_PROOF = "prepared_startup/builtin_startup_proof.json"
SCHEMA = "twilight.published-startup-handoff.v1"
# This generated import is included in the runtime's global producer hash.
PRODUCER_IMPORT = "data/lineagem_base508/monster_full/monster_missing_members.csv.import"
UID_CACHE = ".godot/uid_cache.bin"
VERSION_SETTING = b"application/config/version"
NODE_IDS = struct.pack("<I9sI", 9, b"node_ids\0", 32)
ASSET_IMPORTS = {
    "assets/boot/twilight_icon.png.import", "assets/boot/twilight_icon_192.png.import",
    "assets/boot/twilight_icon_background.png.import", "assets/boot/twilight_icon_foreground.png.import",
    "assets/fonts/NotoSansKR.ttf.import",
}
EXCLUDED = (b".github/", b"docs/", b"tests/", b"tools/")


def source_tree(root):
    # The packaging files and tests are excluded from the AndroidUpdatePack
    # preset. A change to the shipped checkout supersedes this attestation.
    rows = subprocess.check_output(["git", "ls-tree", "-rz", "HEAD"], cwd=root).split(b"\0")
    return ota.digest(b"\0".join(row for row in rows if row and not row.split(b"\t", 1)[1].startswith(EXCLUDED)))


def capture(name):
    return name in {ota.PROJECT, UID_CACHE, PRODUCER_IMPORT} | ASSET_IMPORTS or bool(ota.EXPORTED_SCENE.fullmatch(name))


def read_count(data, offset):
    if offset + 4 > len(data):
        raise ValueError("truncated Godot-generated metadata")
    return ota.INT32.unpack_from(data, offset)[0]


def field(data, offset):
    size = read_count(data, offset)
    start, end = offset + 4, offset + 4 + size
    if end > len(data):
        raise ValueError("invalid Godot-generated field length")
    return data[start:end], end


def project_identity(data, label):
    if not data.startswith(b"ECFG"):
        raise ValueError("invalid compiled project settings")
    offset, keys = 8, set()
    wanted = label.encode()
    encoded = struct.pack("<II", 4, len(wanted)) + wanted + bytes(-len(wanted) % 4)
    replacement = None
    for _ in range(read_count(data, 4)):
        key, offset = field(data, offset)
        start = offset + 4
        value, offset = field(data, offset)
        if not key or key in keys:
            raise ValueError("invalid or duplicate compiled project setting")
        keys.add(key)
        if key == VERSION_SETTING:
            if value != encoded:
                raise ValueError("project version does not match the release stamp")
            # Retain every project key and all other Variant bytes as exported.
            replacement = data[:start - 4] + struct.pack("<III", 8, 4, 0) + data[offset:]
    if offset != len(data) or replacement is None:
        raise ValueError("missing version or trailing project settings")
    return replacement


def scene_identity(data):
    # Godot 4.7 gives text-scene nodes generated IDs while exporting RSRC.
    # Keep the array header, scene topology and all serialized properties.
    offset = data.find(NODE_IDS)
    if not data.startswith(b"RSRC") or offset < 0 or data.count(NODE_IDS) != 1:
        raise ValueError("unknown exported scene ID layout")
    count_offset = offset + len(NODE_IDS)
    count = read_count(data, count_offset)
    start, end = count_offset + 4, count_offset + 4 + count * 4
    if not 0 < count <= 4096 or end > len(data):
        raise ValueError("invalid exported scene ID array")
    return data[:start] + bytes(count * 4) + data[end:]


def uid_identity(data):
    # Independently imported builds generate resource UIDs and record them
    # in a cache. Compare its exact set of exported resource paths.
    offset, paths, ids = 4, set(), set()
    for _ in range(read_count(data, 0)):
        uid = data[offset:offset + 8]
        path, offset = field(data, offset + 8)
        if uid in ids or path in paths or not path.startswith(b"res://") or b"\0" in path:
            raise ValueError("invalid or duplicate resource UID cache entry")
        ids.add(uid)
        paths.add(path)
    if offset != len(data):
        raise ValueError("trailing resource UID cache data")
    return b"\0".join(sorted(paths))


def runtime_identity(pack):
    build = ota.pack_build(pack)
    members = {name: value for name, value in pack.members.items() if name not in {ota.BUILD_INFO, ota.PROOF, ota.SEED}}
    for name in members:
        if name == ota.PROJECT:
            data = project_identity(pack.metadata[name], build["version_name"])
        elif name == UID_CACHE:
            data = uid_identity(pack.metadata[name])
        elif name == ota.ORDER_FREE[0]:
            # Godot writes the global class list in a different order on every
            # export (2026-12-10: four exports of one checkout, four orders).
            # Compare the exact set of class entries.
            data = ota.CLASS_CACHE_SEPARATOR.join(sorted(ota.class_cache_entries(pack.metadata[name]))).encode()
        elif ota.EXPORTED_SCENE.fullmatch(name):
            data = scene_identity(pack.metadata[name])
        elif name in ASSET_IMPORTS:
            data, replaced = re.subn(rb'(?m)^uid="uid://[a-z0-9]+"$', b'uid="uid://"', pack.metadata[name])
            if replaced != 1:
                raise ValueError(f"unknown generated import UID layout: {name}")
        else:
            continue
        members[name] = len(data), ota.digest(data)
    return ota.digest(ota.encode(members))


def validate_ticket(ticket):
    fields = {"schema", "source_tree_sha256", "runtime_sha256", "verified_pck_sha256", "reference", "pin", "proof", "producer_import"}
    if (not isinstance(ticket, dict) or set(ticket) != fields or ticket["schema"] != SCHEMA
            or not all(ota.is_sha(ticket[k]) for k in ("source_tree_sha256", "runtime_sha256", "verified_pck_sha256"))):
        raise ValueError("invalid published startup handoff")
    reference = ota.build_fields(ticket["reference"])
    if reference["version_name"] != f"523.{reference['version_code']}":
        raise ValueError("invalid verified release label")
    pin, proof = ticket["pin"], ticket["proof"]
    if (not isinstance(pin, dict) or set(pin) != {"schema", "source", "archives", "release_tag"}
            or not isinstance(pin["release_tag"], str) or not published_startup.TAG.fullmatch(pin["release_tag"])):
        raise ValueError("invalid published archive receipt")
    indexes = approved_indexes(ota.encode(pin), pin["source"])
    proof_fields = {"schema", "pin_sha256", "engine", "build_sha256", "sources"}
    if (not isinstance(proof, dict) or set(proof) - {published_startup.BINDINGS} != proof_fields
            or proof["schema"] != published_startup.SCHEMA or proof["pin_sha256"] != ota.digest(ota.encode(pin))
            or not ota.is_sha(proof["build_sha256"]) or not isinstance(proof["engine"], str)
            or not re.fullmatch(r"4\.7\.2[^|]+\|[a-f0-9]{40}", proof["engine"])
            or not isinstance(proof["sources"], dict) or not 1 <= len(proof["sources"]) <= 2
            or pin["source"] not in proof["sources"]):
        raise ValueError("invalid published cache proof")
    published_startup.check_proof_selections(proof)
    for source, records in proof["sources"].items():
        if not ota.is_sha(source) or not isinstance(records, dict) or not records.keys() <= indexes:
            raise ValueError("invalid proof selection or archive")
        names = set()
        total = sum(ota.check_rows(rows, names, allow_equal=True) for rows in records.values())
        if len(names) > ota.MAX_FILES or total > ota.MAX_PAYLOAD or not REQUIRED <= names:
            raise ValueError("incomplete or oversized proof selection")
    import_settings = ticket["producer_import"]
    if (len(ota.encode(proof)) > ota.MAX_INDEX or not isinstance(import_settings, str)
            or not 2 <= len(import_settings.encode()) <= 4096 or not import_settings.startswith("[remap]\n")
            or not re.search(r'(?m)^uid="uid://[a-z0-9]+"$', import_settings)):
        raise ValueError("oversized published metadata")


def ticket_from(root):
    with (root / TICKET).open("rb") as file:
        raw = file.read(ota.MAX_INDEX + 8193)
    if len(raw) > ota.MAX_INDEX + 8192:
        raise ValueError("published startup handoff is too large")
    ticket = json.loads(raw)
    validate_ticket(ticket)
    return ticket


def prepare(root, ticket):
    if source_tree(root) != ticket["source_tree_sha256"]:
        return "ordinary"
    # Reuse the verified editor metadata for this one shipped CSV. Its UID is
    # inside res://data and contributes to the byte-key of the item template.
    destination = root / PRODUCER_IMPORT
    if destination.is_symlink() or not destination.resolve().is_relative_to(root.resolve()):
        raise ValueError("invalid producer import path")
    destination.write_text(ticket["producer_import"], encoding="utf-8")
    return "published"


def seal(root, verified, status):
    pack = ota.read_pack(verified, capture=capture)
    if (status.get("status") != "included" or status.get("pck_bytes") != verified.stat().st_size
            or status.get("pck_sha256") != ota.sha256(verified)
            or status.get("prepared_pin_sha256") != ota.digest(pack.metadata[ota.SEED])
            or status.get("proof_sha256") != ota.digest(pack.metadata[ota.PROOF])):
        raise ValueError("expected the verified output of published_startup.py")
    pin = json.loads(pack.metadata[ota.SEED])
    proof = json.loads(pack.metadata[ota.PROOF])
    if proof["build_sha256"] != ota.digest(pack.metadata[ota.BUILD_INFO]):
        raise ValueError("verified proof does not belong to the PCK build")
    editor_import = (root / PRODUCER_IMPORT).read_text(encoding="utf-8")
    uid_line = re.compile(r'(?m)^uid="uid://[a-z0-9]+"$')
    if len(uid_line.findall(editor_import)) != 1 or uid_line.findall(editor_import) != uid_line.findall(pack.metadata[PRODUCER_IMPORT].decode()):
        raise ValueError("editor import does not match the verified producer input")
    ticket = {"schema": SCHEMA, "source_tree_sha256": source_tree(root), "runtime_sha256": runtime_identity(pack),
              "verified_pck_sha256": status["pck_sha256"], "reference": ota.pack_build(pack),
              "pin": pin, "proof": proof, "producer_import": editor_import}
    validate_ticket(ticket)
    return ticket


def reviewed_proof(pack, ticket):
    current = ota.pack_build(pack)
    if (current["compat_key"] != ticket["reference"]["compat_key"]
            or current["version_code"] < ticket["reference"]["version_code"]
            or current["version_name"] != f"523.{current['version_code']}"):
        raise ValueError("expected a compatible, newly stamped OTA")
    if runtime_identity(pack) != ticket["runtime_sha256"]:
        raise ValueError("public export differs from the verified startup handoff")
    return ota.encode(ticket["pin"]), ota.encode({**ticket["proof"], "build_sha256": ota.digest(pack.metadata[ota.BUILD_INFO])})


def proof_for(plain, ticket):
    if not ota.is_plain_seed(plain) or ota.PROOF in plain.members:
        raise ValueError("expected a compatible, newly stamped plain OTA")
    return reviewed_proof(plain, ticket)


def export(root, godot, output, ticket):
    if source_tree(root) != ticket["source_tree_sha256"]:
        raise ValueError("this checkout does not match the reviewed startup handoff")
    with TemporaryDirectory(prefix=".startup-handoff-", dir=output.parent) as temp:
        temp = Path(temp)
        plain_path, final_path, pin_path = (temp / name for name in ("plain.pck", "sealed.pck", "pin.json"))
        ota.export_godot(root, godot, plain_path, ordinary=True)
        plain = ota.read_pack(plain_path, capture=capture)
        commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()
        if ota.pack_build(plain)["commit"] != commit or plain.metadata[ota.BUILD_INFO] != (root / ota.BUILD_INFO).read_bytes():
            raise ValueError("public export does not match the current checkout and build stamp")
        pin, proof = proof_for(plain, ticket)
        pin_path.write_bytes(pin)
        staged = root / ota.PROOF
        handle = staged.open("xb")
        try:
            with handle:
                handle.write(proof)
            ota.export_godot(root, godot, final_path, ordinary=True, seed_pin=pin_path)
        finally:
            staged.unlink(missing_ok=True)
        verified_sha = ota.sha256(final_path)
        published_startup.verify_final(plain, ota.read_pack(final_path), pin, proof)
        if ota.sha256(final_path) != verified_sha:
            raise ValueError("the verified PCK changed before sealing")
        status = {"status": "included", "release_tag": ticket["pin"]["release_tag"], "pck_sha256": verified_sha,
                  "pck_bytes": final_path.stat().st_size, "proof_sha256": ota.digest(proof),
                  "prepared_pin_sha256": ota.digest(pin), "verified_pck_sha256": ticket["verified_pck_sha256"]}
        os.replace(final_path, output)
        return status


def reviewed_pack(root, update, ticket):
    if source_tree(root) != ticket["source_tree_sha256"]:
        raise ValueError("this checkout does not match the reviewed startup handoff")
    pack = ota.read_pack(update, capture=capture)
    if ota.PROOF not in pack.members or APK_PROOF in pack.members:
        raise ValueError("OTA is missing its reviewed startup approval")
    pin, proof = reviewed_proof(pack, ticket)
    if pack.metadata.get(ota.SEED) != pin or pack.metadata.get(ota.PROOF) != proof:
        raise ValueError("OTA startup approval does not match the reviewed handoff")
    return pack, pin, proof


def apk_startup_inputs(root, update, status):
    """The built-in APK consumes the same proof as this release's OTA."""
    pack, pin, proof = reviewed_pack(root, update, ticket_from(root))
    if (status.get("status") != "included" or status.get("pck_bytes") != update.stat().st_size
            or status.get("pck_sha256") != ota.sha256(update)
            or status.get("prepared_pin_sha256") != ota.digest(pin)
            or status.get("proof_sha256") != ota.digest(proof)
            or pack.metadata[ota.BUILD_INFO] != (root / ota.BUILD_INFO).read_bytes()):
        raise ValueError("APK input must be the exact reviewed OTA for this checkout and build")
    return pack, pin, proof


def verify_apk_startup(apk, pack, pin, proof):
    """Read back the actual APK inputs used by the game and its producer keys.

    proof None: an unsealed development APK, which must carry no approval."""
    expected = {name: row for name, row in pack.members.items() if name.startswith(("scripts/", "data/"))}
    expected.update({ota.BUILD_INFO: pack.members[ota.BUILD_INFO], ota.SEED: (len(pin), ota.digest(pin))})
    if proof is not None:
        expected[APK_PROOF] = (len(proof), ota.digest(proof))
    seen = set()
    with ZipFile(apk) as archive:
        for member in archive.infolist():
            if member.is_dir() or not member.filename.startswith("assets/"):
                continue
            name = member.filename.removeprefix("assets/")
            if name == ota.PROOF:
                raise ValueError("APK includes OTA-only startup approval")
            if name == APK_PROOF and proof is None:
                raise ValueError("unsealed APK includes a startup approval")
            if name not in expected and not name.startswith(("scripts/", "data/")):
                continue
            if name in seen or name not in expected or member.file_size != expected[name][0]:
                raise ValueError(f"APK producer member differs from the reviewed OTA: {name}")
            with archive.open(member) as stream:
                if hashlib.file_digest(stream, "sha256").hexdigest() != expected[name][1]:
                    raise ValueError(f"APK producer member differs from the reviewed OTA: {name}")
            seen.add(name)
    if seen != expected.keys():
        raise ValueError("APK is missing reviewed startup inputs")


# Public 523.1794, PCK cd64183dee7a802b9ca230a01bdde304d327d9a3b474dcb282bf531dcd1221e1.
# The private ZIP was checked when this receipt was sealed. Pin its exact
# receipt (source, release tag, ZIP SHA/size and index SHA) separately from
# the per-build ticket. A deliberate archive rotation needs separate review.
PLAYTEST_RECEIPT = "2ecec616a504ec8e8ec3e3330e7e3afeb9d7e4eaa129fa7a3196be4204073248"
PLAYTEST_REQUIRED = "fece444e23cbbb3eb01710a8cce6ed59eca34bf68b8e356fff3312c8796014f5"


def verify_playtest_archive(pin, proof):
    """Check the exact final PCK metadata after the per-build proof check."""
    if ota.digest(pin) != PLAYTEST_RECEIPT:
        raise ValueError("Playtest requires the approved startup ZIP receipt")
    for indexes in json.loads(proof)["sources"].values():
        # Bind the ZIP-side rows for every selection. A reviewed producer
        # may have a new key for these exact same bytes.
        rows = {name: [index, row["previous_key"], row["bytes"], row["sha256"]]
                for index, entries in indexes.items() for name, row in entries.items() if name in REQUIRED}
        if rows.keys() != REQUIRED or ota.digest(ota.encode(rows)) != PLAYTEST_REQUIRED:
            raise ValueError("Playtest requires the approved startup ZIP models")


def verify_publication(root, update, feed_path, commit, base_url, apks):
    """Protect playtest-latest using the files actually about to be uploaded."""
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()
    if head != commit:
        raise ValueError("publication checkout does not match the workflow commit")
    ticket = ticket_from(root)
    published_startup.check_proof_selections(ticket["proof"])
    pack, pin, proof = reviewed_pack(root, update, ticket)
    verify_playtest_archive(pack.metadata[ota.SEED], pack.metadata[ota.PROOF])
    build = ota.pack_build(pack)
    feed = json.loads(feed_path.read_bytes())
    filename = f"twilight-update-{build['version_code']}.pck"
    if (build["commit"] != commit or not isinstance(feed, dict) or feed.get("schema") != "twilight-update-feed-v1"
            or ota.build_fields(feed) != build or feed.get("file") != filename
            or feed.get("url") != f"{base_url.rstrip('/')}/{filename}"
            or type(feed.get("size")) is not int or feed["size"] != update.stat().st_size
            or feed.get("sha256") != ota.sha256(update)):
        raise ValueError("publication feed does not match the exact reviewed OTA")
    if feed.get("sealed") is not True:
        raise ValueError("publication feed must mark the reviewed OTA as sealed")
    for apk in apks:
        verify_apk_startup(apk, pack, pin, proof)
    print(f"Verified public startup approval for {filename}: {feed['sha256']}")


def verify_unsealed(root, update, feed_path, commit, base_url, apks):
    """Inspect a development artifact. This cannot authorize playtest-latest.

    The OTA is the ordinary export of this commit (no startup receipt or proof);
    phones rebuild startup data whose producer changed and keep the rest. Every
    check of the sealed path that does not need the private originals stays:
    commit, compatibility line, version order, feed size/SHA and APK inputs."""
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()
    if head != commit:
        raise ValueError("publication checkout does not match the workflow commit")
    ticket = ticket_from(root)
    pack = ota.read_pack(update, capture=capture)
    if ota.PROOF in pack.members or APK_PROOF in pack.members or not ota.is_plain_seed(pack):
        raise ValueError("an unsealed OTA must be the ordinary export without startup approval")
    ota.runtime_identity(pack)
    build = ota.pack_build(pack)
    reference = ticket["reference"]
    # A changed compatibility key starts a new APK line: installed APKs of the
    # prepared line are told to install the new APK (updater.gd "apk") and get
    # no OTA. The feed must say so, so the change is never silent.
    new_line = build["compat_key"] != reference["compat_key"]
    if build["version_code"] < reference["version_code"] or build["version_name"] != f"523.{build['version_code']}":
        raise ValueError("expected a compatible, newly stamped OTA")
    if build["commit"] != commit:
        raise ValueError("OTA was not built from the workflow commit")
    feed = json.loads(feed_path.read_bytes())
    filename = f"twilight-update-{build['version_code']}.pck"
    if (not isinstance(feed, dict) or feed.get("schema") != "twilight-update-feed-v1"
            or ota.build_fields(feed) != build or feed.get("file") != filename
            or feed.get("url") != f"{base_url.rstrip('/')}/{filename}"
            or type(feed.get("size")) is not int or feed["size"] != update.stat().st_size
            or feed.get("sha256") != ota.sha256(update) or feed.get("sealed") is not False):
        raise ValueError("publication feed does not match the exact unsealed OTA")
    if feed.get("new_apk_line", False) is not new_line:
        raise ValueError("publication feed must mark a new APK line exactly when the compatibility key changes")
    if new_line and not (isinstance(feed.get("apk_url"), str) and feed["apk_url"].startswith("https://")):
        raise ValueError("a new APK line must link its APK")
    for apk in apks:
        verify_apk_startup(apk, pack, pack.metadata[ota.SEED], None)
    kind = "new APK line (no OTA for the prepared line)" if new_line else "unsealed development OTA"
    print(f"Verified {kind} {filename}: {feed['sha256']}")


def apk_line(root, update):
    """same: the export fits the prepared APK line; new: it starts a new APK line."""
    build = ota.pack_build(ota.read_pack(update, capture=capture))
    return "same" if build["compat_key"] == ticket_from(root)["reference"]["compat_key"] else "new"


def seal_state(root):
    """published: this checkout has a reviewed handoff; otherwise the reason it does not."""
    ticket = ticket_from(root)
    if source_tree(root) == ticket["source_tree_sha256"]:
        return "published"
    return (f"unsealed: tools/android/published_startup_ticket.json was sealed for {ticket['reference']['commit']} "
            f"(523.{ticket['reference']['version_code']}, {ticket['pin']['release_tag']}), not this tree")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ota.ROOT)
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("prepare")
    create = sub.add_parser("seal")
    create.add_argument("--verified", type=Path, required=True)
    create.add_argument("--status", type=Path, required=True)
    create.add_argument("--output", type=Path, required=True)
    replay = sub.add_parser("export")
    replay.add_argument("--godot", default="godot")
    replay.add_argument("--output", type=Path, required=True)
    replay.add_argument("--status", type=Path, required=True)
    apk_inputs = sub.add_parser("stage-apk")
    apk_inputs.add_argument("--update", type=Path, required=True)
    apk_inputs.add_argument("--status", type=Path, required=True)
    apk_inputs.add_argument("--pin-out", type=Path, required=True)
    verify_apk = sub.add_parser("verify-apk")
    verify_apk.add_argument("--update", type=Path, required=True)
    verify_apk.add_argument("--status", type=Path, required=True)
    verify_apk.add_argument("--apk", type=Path, action="append", required=True)
    publication = sub.add_parser("verify-publication")
    publication.add_argument("--update", type=Path, required=True)
    publication.add_argument("--feed", type=Path, required=True)
    publication.add_argument("--commit", required=True)
    publication.add_argument("--base-url", required=True)
    publication.add_argument("--apk", type=Path, action="append", default=[])
    unsealed = sub.add_parser("verify-unsealed")
    unsealed.add_argument("--update", type=Path, required=True)
    unsealed.add_argument("--feed", type=Path, required=True)
    unsealed.add_argument("--commit", required=True)
    unsealed.add_argument("--base-url", required=True)
    unsealed.add_argument("--apk", type=Path, action="append", default=[])
    sub.add_parser("seal-state")
    line = sub.add_parser("apk-line")
    line.add_argument("--update", type=Path, required=True)
    args = parser.parse_args()
    if args.command == "export" and args.output.resolve() == args.status.resolve():
        parser.error("use distinct PCK and status paths")
    try:
        root = args.root.resolve()
        if args.command == "prepare":
            print(prepare(root, ticket_from(root)))
        elif args.command == "seal":
            args.output.write_bytes(ota.encode(seal(root, args.verified, json.loads(args.status.read_bytes()))) + b"\n")
        elif args.command == "stage-apk":
            _, pin, proof = apk_startup_inputs(root, args.update, json.loads(args.status.read_bytes()))
            with args.pin_out.open("xb") as target:
                target.write(pin)
            destination = root / APK_PROOF
            destination.parent.mkdir(exist_ok=True)
            with destination.open("xb") as target:
                target.write(proof)
        elif args.command == "verify-apk":
            pack, pin, proof = apk_startup_inputs(root, args.update, json.loads(args.status.read_bytes()))
            for name in args.apk:
                verify_apk_startup(name, pack, pin, proof)
                print(f"Verified built-in startup approval in {name.name}")
        elif args.command == "verify-publication":
            verify_publication(root, args.update, args.feed, args.commit, args.base_url, args.apk)
        elif args.command == "verify-unsealed":
            verify_unsealed(root, args.update, args.feed, args.commit, args.base_url, args.apk)
        elif args.command == "seal-state":
            print(seal_state(root))
        elif args.command == "apk-line":
            print(apk_line(root, args.update))
        else:
            status = export(root, args.godot, args.output.resolve(), ticket_from(root))
            args.status.write_bytes(ota.encode(status) + b"\n")
            print(json.dumps(status))
    except (ValueError, OSError, BadZipFile, subprocess.SubprocessError) as error:
        parser.exit(1, f"published startup handoff: {error}\n")


if __name__ == "__main__":
    main()
