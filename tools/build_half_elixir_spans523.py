"""Build only SHA/byte-offset metadata for Half-Elixir's 523 source reads."""
from __future__ import annotations

import hashlib
import json
import sys
import zipfile
from pathlib import Path

from build_current523_boot_row_spans import PIN, row_spans


def generate(path: Path) -> str:
    if hashlib.sha256(path.read_bytes()).hexdigest() != PIN:
        raise ValueError("the exact original 523 definition ZIP is required")

    lines = [
        "extends RefCounted",
        "## Byte spans only; no original cell values. Regenerate with",
        "## tools/build_half_elixir_spans523.py <verified 523 definitions ZIP>.",
        "const TABLES = {",
    ]
    with zipfile.ZipFile(path) as original:
        def raw(table: str) -> bytes:
            return original.read(f"content/{table}.json")

        def rows(table: str) -> list[dict]:
            return json.loads(raw(table))["rows"]

        def select(table: str, matches) -> list[dict]:
            data = raw(table)
            source, starts, ends = row_spans(data)
            chosen, spans = [], []
            for row, start, end in zip(source, starts, ends, strict=True):
                if matches(row):
                    if json.loads(data[start:end]) != row:
                        raise ValueError(f"row offsets do not match {table}")
                    chosen.append(row)
                    spans.extend((start, end))
            if not chosen:
                raise ValueError(f"empty source selection: {table}")
            lines.append(f'"{table}": {{"sha":"{hashlib.sha256(data).hexdigest()}", "bytes":{len(data)}, "spans":[')
            for i in range(0, len(spans), 20):
                lines.append(",".join(map(str, spans[i : i + 20])) + ",")
            lines.append("]},")
            return chosen

        half_categories = {
            row["ID"]
            for row in rows("ItemCategory")
            if row["Name"] in {"HalfElixirRecharger", "HalfElixirInitializer"}
        }
        item_units = [row for row in rows("CurrencyUnitClass") if row["UnitID"] == 4]
        item_ids = {row["ClassID"] for row in item_units}
        items = select("ItemClass", lambda row: row["CategoryID"] in half_categories or row["ID"] in item_ids)
        chosen_ids = {row["ID"] for row in items}
        links = select("ItemBonus", lambda row: row["ItemClassID"] in chosen_ids)
        bonus_ids = {row["BonusID"] for row in rows("HalfElixirBonus") + links}
        bonuses = select("Bonus", lambda row: row["ID"] in bonus_ids)
        type_ids = {row["BonusTypeID"] for row in bonuses}
        desc_ids = {row["DescID"] for row in rows("BonusType") if row["ID"] in type_ids}
        desc_ids.update(row["DescID"] for row in items)
        select("DescData_Korean", lambda row: row["ID"] in desc_ids)
        # Audited craft references are possible charger/reset categories and
        # ItemClass links of the exact expansion-cost currencies only.
        cost_currencies = {row["CurrencyID"] for row in rows("HalfElixirExtendCost")}
        supplies = {row["ClassID"] for row in item_units if row["CurrencyID"] in cost_currencies}
        supplies.update(row["ID"] for row in items if row["CategoryID"] in half_categories)
        for table in ("ItemCraftInput", "ItemCraftOutputView", "ItemCraftView"):
            select(table, lambda row: row["ItemClassID"] in supplies)
    return "\n".join(lines + ["}", ""])


if __name__ == "__main__":
    print(generate(Path(sys.argv[1])), end="")
