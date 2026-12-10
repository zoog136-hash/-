"""Generate the TWILIGHT runtime removal membership (user decision 2026-12-08).

"삭제된 이벤트 아이템 다 삭제해 / 미션아이템 퀘스트아이템 삭제 / 옵션각성확정권 삭제",
and the TJ coupon removal ("쿠폰 자체를 삭제해", docs/TJ_COUPON_REMOVAL.md): every
item that carries a PlayerValueReturn bonus (what the removed TJ service
consumed) and the TJ coupon viewer.
The output holds one membership bit per original ItemClass ID and the counts
of each group; no rows, names, effects or media. IDs already retired by
item_label_exclusions523 / retired_quest_items523 are left out (they are
already unusable) so the groups only name new removals.
"""

import argparse
import base64
import gzip
import hashlib
import json
import re
from pathlib import Path
from textwrap import wrap
from zipfile import ZipFile

SOURCE_SHA = "d5192c3c735ff95c6b181bf2d4d77448d8b562fdb28dbd43f897fa4eae1f4832"
ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "scripts/loot/removed_items523.gd"
# Routine missions 3198 / 3248 (ItemPay goals 88068 / 88118): the items to submit.
MISSION_ITEMS = (118702, 162523)
# Siege-only items (user decision 2026-12-10, "공성 포인트 그냥 삭제", siege is
# excluded content): the Giran siege stones "[기란][공성전] ..." and every
# item named for siege points ("[화폐] 공성 포인트", "공성 포인트 증가 주문서").
# The relic card "공성 병기" only shares the word and stays.
SIEGE = re.compile(r"\[공성전\]|공성 포인트")
# A deletion marker with its date ("-12/30 삭제", "(삭제-2/21)", "기간삭제",
# "[삭제예정]", "(삭제)", "_삭제 필요"). "삭제 일자 없음", "삭제가 안되요",
# "획득 N시간 후 삭제" (an item lifetime), the bare "[삭제일자]" tag and the
# 캐릭터 삭제 티켓 do not name a deleted item.
DATED = re.compile(r"\d[\d./월일\s-]*삭제|삭제\s*[-_]?\s*\d|기간\s*삭제|삭제\s*예정|\(삭제\)|_삭제|삭제\s*필요|출석 삭제일")
KEEP = re.compile(r"삭제\s*(일자|기한)\s*(없|안내)|삭제가\s*안|후\s*삭제|\[삭제일자\]|캐릭터 삭제")


def existing(root):
    text = (root / "scripts/loot/item_label_exclusions523.gd").read_text()
    payload = "".join(re.findall(r'"([A-Za-z0-9+/=]+)"', text.split("GZIP_BASE64 := (")[1].split(")")[0]))
    bits = gzip.decompress(base64.b64decode(payload))
    quest = {int(x) for x in re.findall(r"(\d+):true", (root / "scripts/quests/retired_quest_items523.gd").read_text())}
    audit = {int(x) for x in re.findall(r"(\d+):true", (root / "scripts/loot/retired_enhancement_items523.gd").read_text())}
    return lambda i: (i < len(bits) * 8 and bits[i >> 3] & (1 << (i & 7))) or i in quest or i in audit


def generate(archive: Path) -> str:
    with archive.open("rb") as data:
        if hashlib.file_digest(data, "sha256").hexdigest() != SOURCE_SHA:
            raise ValueError("523 definition ZIP does not match the runtime pin")
    with ZipFile(archive) as source:
        rows = lambda name: json.loads(source.read(f"content/{name}.json"))["rows"]
        text_rows, item_rows = rows("DescData_Korean"), rows("ItemClass")
        categories = {row["ID"]: row["Name"] for row in rows("ItemCategory")}
        bonus_types = {row["ID"]: row["Name"] for row in rows("BonusType")}
        bonuses = {row["ID"]: row for row in rows("Bonus")}
        item_bonus = rows("ItemBonus")
    edge_space = "".join(map(chr, range(33)))
    labels = {row["ID"]: row["Description"].strip(edge_space) for row in text_rows}
    retired = existing(ROOT)
    value_return = set()
    for row in item_bonus:
        bonus = bonuses.get(row.get("BonusID"))
        if row.get("IsPossession") is False and bonus and bonus_types.get(bonus.get("BonusTypeID")) == "PlayerValueReturn":
            value_return.add(row["ItemClassID"])
    groups = {"deleted_event": set(), "mission": set(), "scroll_quest": set(), "awaken_confirm": set(), "tj_coupon": set(), "siege": set()}
    for item in item_rows:
        item_id = item["ID"]
        if retired(item_id):
            continue
        name = labels.get(item["IdentifiedDescID"]) or labels.get(item["DescID"], "")
        category = categories.get(item["CategoryID"], "")
        if any(DATED.search(text) and not KEEP.search(text) for text in (item["Name"], name)):
            groups["deleted_event"].add(item_id)
        if item_id in MISSION_ITEMS:
            groups["mission"].add(item_id)
        if category == "ScrollQuest":
            groups["scroll_quest"].add(item_id)
        # TJ coupons (PlayerValueReturn) share the category; they are their own group.
        if category == "ScrollBuffCardAwakenRetry" and item_id not in value_return:
            groups["awaken_confirm"].add(item_id)
        if item_id in value_return or category == "TJCouponViewer":
            groups["tj_coupon"].add(item_id)
        if any(SIEGE.search(text) for text in (item["Name"], name)):
            groups["siege"].add(item_id)
    removed = set().union(*groups.values())
    last_id = max(row["ID"] for row in item_rows)
    bitmap = bytearray(last_id // 8 + 1)
    for item_id in removed:
        bitmap[item_id // 8] |= 1 << (item_id % 8)
    payload = base64.b64encode(gzip.compress(bytes(bitmap), mtime=0)).decode("ascii")
    parts = " +\n".join(f'\t"{part}"' for part in wrap(payload, 104))
    tj_ids = ",".join(f"{item_id}:true" for item_id in sorted(groups["tj_coupon"]))
    counts = "".join(f'"{key}":{len(value)},' for key, value in groups.items())
    return (
        "extends RefCounted\n"
        "## Generated by tools/build_removed_items523.py from the pinned 523 archive.\n"
        "## 사용자 결정 2026-12-08 (docs/ITEMS523_REMOVAL.md): deleted event items,\n"
        "## routine ItemPay mission items, ScrollQuest items, option-awakening\n"
        "## confirm tickets and TJ coupons; 2026-12-10: siege-only items.\n"
        "## Membership bits only, no original rows.\n"
        f'const SOURCE_SHA := "{SOURCE_SHA}"\n'
        f"const MAX_SOURCE_ID := {last_id}\n"
        f"const GROUP_COUNTS := {{{counts.rstrip(',')}}}\n"
        f"const UNION_COUNT := {len(removed)}\n"
        f"const BITMAP_BYTES := {len(bitmap)}\n"
        f"const GZIP_BASE64 := (\n{parts}\n)\n"
        "static var _bits: PackedByteArray = Marshalls.base64_to_raw(GZIP_BASE64).decompress(BITMAP_BYTES, FileAccess.COMPRESSION_GZIP)\n"
        "## The tj_coupon group alone: held coupons are deleted once on load\n"
        "## (tj_coupon_items523.gd); other removed items stay in a bag.\n"
        f"const TJ_COUPON_IDS := {{{tj_ids}}}\n"
        "\nstatic func tj_coupon(value: Variant) -> bool:\n"
        "\treturn (value is int or (value is float and value == floorf(value))) and TJ_COUPON_IDS.has(int(value))\n"
        "\nstatic func item(value: Variant) -> bool:\n"
        "\tvar id: int\n"
        "\tif value is int:\n\t\tid = value\n"
        "\telif value is float and value >= 1.0 and value <= MAX_SOURCE_ID and value == floorf(value):\n\t\tid = int(value)\n"
        "\telse:\n\t\treturn false\n"
        "\treturn id > 0 and id <= MAX_SOURCE_ID and _bits.size() == BITMAP_BYTES and (_bits[id >> 3] & (1 << (id & 7))) != 0\n"
    )


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("archive", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    text = generate(args.archive)
    if args.check:
        raise SystemExit(0 if OUTPUT.read_text() == text else 1)
    OUTPUT.write_text(text)


if __name__ == "__main__":
    main()
