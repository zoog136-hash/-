#!/usr/bin/env python3
"""Compare the candidate with the live Playtest feed before any release writes.

Phones install whatever the public feed names, so only a sealed build with a
startup ticket the feed does not have yet may replace it. An unsealed main
build made phones rebuild their startup tables on the next start (2026-12-22,
523.2006: 129 s). Such a build prints "held_...": nothing public changes and
its files stay workflow artifacts.
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass
import hashlib
import json
from pathlib import Path
import re
import subprocess

from replay_published_startup import TICKET
from startup_ota import ROOT, build_fields, is_sha

TAG = "playtest-latest"
UPDATE_NAME = re.compile(r"twilight-update-([1-9][0-9]*)\.pck")
MAX_FEED_BYTES = 16_384


@dataclass(frozen=True)
class Update:
    version: int
    name: str
    size: int
    sha: str


def read_feed(raw):
    if not 0 < len(raw) <= MAX_FEED_BYTES:
        raise ValueError("invalid update feed size")
    value = json.loads(raw)
    if not isinstance(value, dict) or value.get("schema") != "twilight-update-feed-v1":
        raise ValueError("invalid update feed schema")
    info = build_fields(value)
    code = info["version_code"]
    name = f"twilight-update-{code}.pck"
    if (info["version_name"] != f"523.{code}" or value.get("file") != name
            or type(value.get("size")) is not int or value["size"] <= 0 or not is_sha(value.get("sha256"))):
        raise ValueError("invalid update feed artifact identity")
    return Update(code, name, value["size"], value["sha256"])


def compare(candidate, published):
    if candidate.version < published.version:
        return "superseded"
    if candidate.version > published.version:
        return "advance"
    if candidate.sha != published.sha or candidate.size != published.size:
        raise ValueError(f"Playtest version {candidate.version} already uses different PCK bytes")
    return "already_current"


def artifact_identity(asset):
    digest = asset.get("digest", "")
    size = asset.get("size")
    if (asset.get("state") != "uploaded" or type(size) is not int or size <= 0
            or not isinstance(digest, str) or not digest.startswith("sha256:") or not is_sha(digest[7:])):
        raise ValueError(f"unverifiable release asset {asset['name']}")
    return size, digest[7:]


def read_release(repository):
    result = subprocess.run(["gh", "api", "--include", "-H", "Cache-Control: no-cache",
                             f"repos/{repository}/releases/tags/{TAG}"],
                            capture_output=True, timeout=30, check=False)
    headers, separator, body = result.stdout.partition(b"\r\n\r\n")
    status = headers.splitlines()[0].split() if separator and headers else []
    if len(status) < 2 or not status[0].startswith(b"HTTP/"):
        raise ValueError("could not read the current Playtest release")
    if status[1] == b"404" and result.returncode == 1:
        error = json.loads(body)
        if isinstance(error, dict) and error.get("message") == "Not Found":
            return None
    if status[1] != b"200" or result.returncode:
        raise ValueError(f"could not read the current Playtest release (HTTP {status[1].decode()})")
    return json.loads(body)


def read_asset(repository, asset_id):
    return subprocess.check_output(["gh", "api", "-H", "Accept: application/octet-stream", "-H", "Cache-Control: no-cache",
                                    f"repos/{repository}/releases/assets/{asset_id}"], timeout=30)


def advance_or_resume(candidate, assets):
    staged = assets.get(candidate.name)
    if staged is None:
        return "advance"
    if artifact_identity(staged) != (candidate.size, candidate.sha):
        raise ValueError(f"Playtest version {candidate.version} already uses different PCK bytes")
    return "resume"


def publication_order(candidate, release, get_asset):
    if release is None:
        return "create"
    if (not isinstance(release, dict) or release.get("tag_name") != TAG or release.get("draft") is not False
            or not isinstance(release.get("assets"), list)):
        raise ValueError("invalid public Playtest release")
    assets = {}
    for asset in release["assets"]:
        if not isinstance(asset, dict) or not isinstance(asset.get("name"), str) or asset["name"] in assets:
            raise ValueError("invalid or duplicate Playtest asset name")
        assets[asset["name"]] = asset
    feed = assets.get("update.json")
    if feed is None:
        # A first publication can stop between uploading the pack and the
        # feed. Finish that version or advance, while preserving a newer pack.
        staged = [(int(match[1]), asset) for name, asset in assets.items() if (match := UPDATE_NAME.fullmatch(name))]
        if staged:
            version, asset = max(staged, key=lambda entry: entry[0])
            known = Update(version, asset["name"], *artifact_identity(asset))
            if compare(candidate, known) == "superseded":
                return "superseded"
        return advance_or_resume(candidate, assets)
    size, sha = artifact_identity(feed)
    if type(feed.get("id")) is not int or feed["id"] <= 0 or size > MAX_FEED_BYTES:
        raise ValueError("invalid public Playtest feed asset")
    raw = get_asset(feed["id"])
    if len(raw) != size or hashlib.sha256(raw).hexdigest() != sha:
        raise ValueError("public Playtest feed does not match its release asset")
    published = read_feed(raw)
    if published.name not in assets or artifact_identity(assets[published.name]) != (published.size, published.sha):
        raise ValueError("public Playtest feed does not match its PCK release asset")
    action = compare(candidate, published)
    return advance_or_resume(candidate, assets) if action == "advance" else action


def read_ticket(repository, commit):
    return subprocess.check_output(["gh", "api", "-H", "Accept: application/vnd.github.raw+json",
                                    f"repos/{repository}/contents/{TICKET}?ref={commit}"], timeout=30)


def player_action(raw, ticket, release, get_asset, get_ticket):
    """publication_order(), or "held_..." for a build that must not reach players."""
    candidate = read_feed(raw)
    if json.loads(raw).get("sealed") is not True:
        return "held_unsealed"
    action = publication_order(candidate, release, get_asset)
    if action not in {"advance", "resume"}:
        return action
    feed = next((asset for asset in release["assets"] if asset["name"] == "update.json"), None)
    if feed is None:
        return action
    live = json.loads(get_asset(feed["id"]))
    # The same ticket seals the same game. A sealed build may still replace an
    # unsealed feed with it: that is a return to a sealed tree.
    if live.get("sealed") is True and get_ticket(build_fields(live)["commit"]) == ticket:
        return "held_same_ticket"
    return action


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repository", required=True)
    parser.add_argument("--candidate", type=Path, required=True)
    args = parser.parse_args()
    try:
        print(player_action(args.candidate.read_bytes(), (ROOT / TICKET).read_bytes(), read_release(args.repository),
                            lambda asset_id: read_asset(args.repository, asset_id),
                            lambda commit: read_ticket(args.repository, commit)))
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        parser.exit(1, f"Playtest version order: {error}\n")


if __name__ == "__main__":
    main()
