#!/usr/bin/env python3
"""Builds data/skills/linked_effect_rows523.json from the original 523 definition ZIP.

Some admitted 523 skill rows ("#메인", "#OFF", "#SpellCastAll" ...) carry no
effect sprite field themselves: the original client plays the sprites of the
spells they run (SpellBonus NextSpellClassID, SpellClassID, ToggleOnSpellClassID,
ActiveComboSpell ..., buff BuffBonus links and invoke options that cast a spell).
For each bound skill whose own row has no SpellClass effect field, this walks
those original links breadth first and records the first linked non-test rows
that have one (row SHA-256 pinned). Nothing is drawn or inferred: the runtime
only selects the listed original rows' own sprites.

usage: build_linked_effect_rows523.py <source.zip> [--out data/skills/linked_effect_rows523.json]
"""
import hashlib, json, re, sys, zipfile

STAGE_FIELDS = ("CasterEffectSpriteID", "EffectSpriteID", "EffectExplosionSpriteID", "SuccessEffectSpriteID", "FailEffectSpriteID", "CriticalEffectSpriteID")
# Forward links: the linked spell runs because this spell (or its buff) ran.
FOLLOW = ("SpellClassID", "NextSpellClassID", "ToggleOnSpellClassID", "ChangeSpecialSpellClassID", "ActiveComboSpell",
          "BuffPeriodicCastSpellClassID", "BuffPeriodSpell", "OnBuffAppliedSpell", "SpellAttackWeaponInvokeSpell",
          "AdditionalSpellClassID", "PassiveCastSpellClassID", "SuccessChangeSpellClassID", "FinalSpell",
          "RepeatingSpellBehavior", "SpellPlateMaintainSpell", "AbsorbDamageNextSpell", "BladeWaltzSpellClassID",
          "ActiveSpellPassiveSpellClassID", "BuffCasterMoveChaseSpellClassID")
SELECTED = ("SelectedSpellClassID",)
BUFF_LINKS = ("BuffClassID", "ChainBuffClassID", "SideEffectBuffClassID", "SuccessedBuffClassID", "HoldingSpellPassiveBuff")
# Spells the rows do not link: composition nodes 563 / 443 have no rows and a
# cast count is held by the counted spell (original_procs523*.json "rows").
UNLINKED = {69251: (69931, 107513), 69481: (69961, 107523), 17264: (47702,)}
# The same for conditions 1012, 972 and the two weapon forms of 피닉스
# (ConditionChangeSpellID); SpellMoveEffectSet 872 names its two sprites too.
UNLINKED_NODES = {58012: (58022,), 88: (120302,), 119742: (119732,)}
MAX_DEPTH = 4
MAX_ROWS = 3


def rows(archive, name):
    data = json.loads(archive.read("content/%s.json" % name).decode("utf-8-sig"))
    return data["rows"] if isinstance(data, dict) and "rows" in data else data


def base_name(name):
    """The skill name without class/tag decorations: "[기사] 데몰리션 #메인 #1타" -> "데몰리션"."""
    text = re.sub(r"^(\[[^\]]*\]\s*)+", "", str(name)).split("#")[0].split(" - ")[0]
    return re.sub(r"\(.*?\)", "", text).strip()


def row_sha(row):
    return hashlib.sha256(json.dumps(row, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()).hexdigest()


def main(argv):
    out = argv[argv.index("--out") + 1] if "--out" in argv else "data/skills/linked_effect_rows523.json"
    archive = zipfile.ZipFile(argv[1])
    spells = {r["ID"]: r for r in rows(archive, "SpellClass")}
    units = {r["ID"]: r["Name"] for r in rows(archive, "Unit")}
    types = {r["ID"]: (r["Name"], units.get(r["UnitID"])) for r in rows(archive, "BonusType")}
    bonuses = {r["ID"]: r for r in rows(archive, "Bonus")}
    spell_bonus, buff_bonus = {}, {}
    for r in rows(archive, "SpellBonus"): spell_bonus.setdefault(r["SpellClassID"], []).append(r)
    for r in rows(archive, "BuffBonus"): buff_bonus.setdefault(r["BuffClassID"], []).append(r)
    options = {r["ID"]: r for r in rows(archive, "InvokeOption")}
    option_types = {r["ID"]: r for r in rows(archive, "InvokeOptionType")}

    def links(entries):
        for entry in entries:
            bonus = bonuses.get(entry["BonusID"])
            if bonus is None: continue
            name, unit = types.get(bonus["BonusTypeID"], ("", ""))
            value = int(bonus["Value"])
            if (name in FOLLOW and unit == "SpellClassID") or name in SELECTED: yield ("spell", name, value)
            elif name in BUFF_LINKS and unit == "BuffClassID": yield ("buff", name, value)
            elif name == "InvokeOption" and bonus["BonusApplicationTypeID"] == 10:
                option = options.get(int(bonus["BonusApplicationTargetID"]))
                if option and option_types.get(option["InvokeOptionTypeID"], {}).get("Param1Unit") == 12:
                    yield ("spell", "InvokeOption", int(option["Param1"]))

    def has_sprite(row):
        return any(int(row.get(field) or 0) > 0 for field in STAGE_FIELDS)

    def walk(root):
        # Only rows of the same original skill (its name in the linked row's
        # name): a link that casts another skill (어스 그랩 -> 플레임 소드) is
        # followed but never shown as this skill's effect.
        own = base_name(spells[root]["Name"])
        seen, queue, found = {root}, [(root, 0, [])], []
        while queue:
            spell_id, depth, path = queue.pop(0)
            row = spells.get(spell_id)
            if row is None: continue
            if spell_id != root and row.get("TestSpell") is False and has_sprite(row) and own and own in str(row.get("Name", "")):
                found.append({"spell_id": spell_id, "row_sha256": row_sha(row), "via": path})
                if len(found) >= MAX_ROWS: break
            if depth >= MAX_DEPTH: continue
            for kind, name, value in links(spell_bonus.get(spell_id, [])):
                targets = [(name, value)] if kind == "spell" else [("%s %d > %s" % (name, value, n2), v2) for k2, n2, v2 in links(buff_bonus.get(value, [])) if k2 == "spell"]
                for label, target in targets:
                    if target not in seen:
                        seen.add(target)
                        queue.append((target, depth + 1, path + [label]))
        return found

    bindings = json.load(open("data/skills/player_skills523_bindings.json", encoding="utf-8"))["skills"]
    result = {}
    for skill_id in sorted(bindings):
        root = int(bindings[skill_id]["spell_id"])
        row = spells.get(root)
        if row is None or has_sprite(row): continue
        found = walk(root) or [{"spell_id": s, "row_sha256": row_sha(spells[s]), "via": ["original_procs523"]} for s in UNLINKED.get(root, ())]
        found = found or [{"spell_id": s, "row_sha256": row_sha(spells[s]), "via": ["SpellCompositionNode" if row["ID"] != 119742 else "ConditionChangeSpellID"]} for s in UNLINKED_NODES.get(root, ())]
        if found: result[skill_id] = {"spell_id": root, "row_sha256": bindings[skill_id]["row_sha256"], "rows": found}
    document = {"schema": 1,
                "basis": "원본 523 스킬 행 자체에 이펙트 스프라이트 필드(Caster/Effect/EffectExplosion/Success/Fail/CriticalEffectSpriteID)가 없을 때, 원본이 그 스킬로 실행하는 연결 행(SpellBonus·버프 BuffBonus의 후속·묶음·토글·연계 주문, 주문 발동 InvokeOption)을 너비 우선으로 따라가 처음 나오는 스프라이트 있는 비테스트 행 중 이름에 같은 스킬 이름이 들어 있는 행(최대 3개, 행 SHA-256 고정)을 기록한다. 런타임은 그중 원본 이펙트를 고를 수 있는 첫 행의 원본 스프라이트만 쓴다. 습득·비용·효과·쿨타임은 바꾸지 않는다.",
                "source_zip_sha256": hashlib.sha256(open(argv[1], "rb").read()).hexdigest(),
                "skills": result}
    with open(out, "w", encoding="utf-8") as handle:
        json.dump(document, handle, ensure_ascii=False, indent=1)
        handle.write("\n")
    print(len(result), "skills", out)


if __name__ == "__main__":
    main(sys.argv)
