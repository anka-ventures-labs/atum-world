#!/usr/bin/env python3
"""Tests for tools/story/check.py on two invented, unlike story settings:
A. Glacier Relay: an alpine weather station crew (English/German, custom verbs,
   opening hours over midnight, losable step + fallback, delayed consequences,
   spoilers and concurrent-step bilocation).
B. Glasshouse Archive: a night botanical seed vault (English/Spanish, cutscenes,
   line refs, cast schedules, episodes, audio/assets, spoilers and hour bilocation).
"""

from __future__ import annotations

import copy
import json
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parent.parent
CHECK = ROOT / "tools/story/check.py"
sys.path.insert(0, str(ROOT / "tools/story"))
import check as story_check  # noqa: E402


def write_tree(base: Path, files: dict[str, object]) -> None:
    for rel, content in files.items():
        path = base / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(content, bytes):
            path.write_bytes(content)
        elif isinstance(content, str):
            path.write_text(content, encoding="utf-8")
        else:
            path.write_text(json.dumps(content, indent=2, ensure_ascii=False), encoding="utf-8")


def alpine_fixture() -> dict[str, object]:
    """Setting A: Alpine Weather Station (en/de)."""
    return {
        "manifest.json": {
            "languages": ["en", "de"],
            "placeholders": ["station", "speed"],
            "cast": ["katrin", "lukas", "pilot"],
            "places": ["base_hut", "ridge_mast", "cable_house", "snow_cave"],
            "conditions": ["near", "calibrated"],
            "results": ["give", "post", "unpost"],
            "placement_verbs": {"set": ["post"], "clear": ["unpost"]},
            "external_facts": ["mast_reached", "flare_lit", "flare_wet", "cave_dug", "solar_ok", "wind_ok", "beacon_sent"],
            "output_facts": ["shift.complete", "ice.logged"],
            "audio_dir": "audio",
            "files": {
                "stops": "stops.json",
                "dialogues": ["dialogues.json"],
                "texts": {"en": "loc/en.json", "de": "loc/de.json"},
            },
            "spoilers": [
                {
                    "until": "cable_audit",
                    "words": ["sabotage", "bolt cutters"],
                    "facts": ["cable.cut"],
                }
            ],
        },
        "audio/wind_brief.ogg": b"OggS-fake",
        "loc/en.json": {
            "hud.wind": "{station} reports {speed} km/h.",
            "hud.ready": "Clear to climb.",
        },
        "loc/de.json": {
            "hud.wind": "{station} meldet {speed} km/h.",
            "hud.ready": "Frei zum Aufstieg.",
        },
        "dialogues.json": {
            "scenes": {
                "dawn_radio": [
                    {"who": "katrin", "en": "Check the anemometer at {station}.", "de": "Pruefe den Windmesser an {station}.", "audio": "wind_brief.ogg"},
                    {"who": "lukas", "en": "Wind is steady at {speed} km/h.", "de": "Der Wind bleibt bei {speed} km/h."},
                ],
                "flare_missed": [
                    {"who": "pilot", "en": "Visibility gone, dig in until dawn.", "de": "Keine Sicht, grabt euch bis zum Morgen ein."},
                ],
                "cable_reveal": [
                    {"who": "katrin", "en": "These marks are from bolt cutters — deliberate sabotage.", "de": "Das waren Bolzenschneider — klare Sabotage."},
                ],
            }
        },
        "stops.json": {
            "stops": [
                {
                    "id": "ridge_check",
                    "name": {"en": "Ridge Check", "de": "Gratkontrolle"},
                    "open": [21, 5],
                    "beats": [
                        {"at": "start", "kind": "scene", "id": "dawn_radio"},
                        {"after_lost": "signal_chopper", "kind": "scene", "id": "flare_missed"},
                    ],
                    "steps": [
                        {
                            "id": "climb_mast",
                            "text": {"en": "Inspect the anemometer mast.", "de": "Den Windmast pruefen."},
                            "open": [22, 3],
                            "mark": {"who": "katrin", "place": "ridge_mast"},
                            "done": ["near ridge_mast 4", "fact mast_reached"],
                            "then": [
                                "fact mast.checked",
                                "in 12 unless fact relay_warm: fact ice.logged",
                            ],
                        },
                        {
                            "id": "signal_chopper",
                            "text": {"en": "Light the ridge flare.", "de": "Die Leuchtfackel zuenden."},
                            "when": ["step ridge_check/climb_mast", "fact mast.checked"],
                            "mark": {"who": "katrin", "place": "base_hut"},
                            "done": ["fact flare_lit"],
                            "lost": ["fact flare_wet"],
                            "else": ["fact need_shelter"],
                            "then": ["fact relay_warm"],
                        },
                        {
                            "id": "dig_shelter",
                            "text": {"en": "Dig an emergency snow shelter.", "de": "Eine Schneehoehle graben."},
                            "requires": ["fact need_shelter"],
                            "mark": {"who": "lukas", "place": "snow_cave"},
                            "done": ["fact cave_dug"],
                            "then": ["fact relay_warm"],
                        },
                    ],
                },
                {
                    "id": "cable_audit",
                    "name": {"en": "Cable Audit", "de": "Seilpruefung"},
                    "when": ["done ridge_check"],
                    "beats": [
                        {"at": "start", "kind": "scene", "id": "cable_reveal"},
                    ],
                    "steps": [
                        {
                            "id": "power_choice",
                            "text": {"en": "Restore backup power.", "de": "Notstrom wiederherstellen."},
                            "on": ["fact cable.cut"],
                            "any": [["fact solar_ok"], ["fact wind_ok"]],
                            "then": ["fact backup.live"],
                        },
                        {
                            "id": "send_report",
                            "text": {"en": "Transmit the audit log.", "de": "Den Pruefbericht senden."},
                            "when": ["step cable_audit/power_choice", "fact backup.live", "fact cable.cut"],
                            "done": ["fact beacon_sent"],
                            "then": ["fact shift.complete"],
                        },
                    ],
                },
            ],
            "lessons": [
                {
                    "id": "l_climb",
                    "at": ["ridge_check/climb_mast"],
                    "text": {"en": "Watch {speed} gusts on the ridge.", "de": "Achte auf {speed} Boeen am Grat."},
                    "done": ["fact mast_reached"],
                },
            ],
        },
    }


def botanical_fixture() -> dict[str, object]:
    """Setting B: Night Botanical Seed Vault (en/es)."""
    return {
        "manifest.json": {
            "languages": ["en", "es"],
            "placeholders": ["curator", "credits"],
            "cast": ["elena", "mateo", "dr_sol"],
            "places": ["conservatory", "cold_vault", "herbarium", "loading_bay"],
            "conditions": ["near", "has"],
            "results": ["give", "scene"],
            "external_facts": ["humid_ok", "crate_checked", "ledger_read", "vault_sealed", "report_filed"],
            "output_facts": ["ending.sealed", "ending.public", "chiller.alarm"],
            "audio_dir": "voices",
            "asset_dir": "media",
            "files": {
                "stops": "stops.json",
                "dialogues": ["dialogues.json"],
                "cutscenes": "cutscenes.json",
                "episodes": "episodes.json",
                "schedules": "schedules.json",
                "artifacts": "artifacts.json",
                "texts": {"en": "loc/en.json", "es": "loc/es.json"},
            },
        },
        "voices/elena_01.ogg": b"OggS-elena",
        "media/orchid_plate.png": b"\x89PNG-fake",
        "loc/en.json": {
            "pay.note": "{curator} earned {credits} credits.",
        },
        "loc/es.json": {
            "pay.note": "{curator} recibio {credits} creditos.",
        },
        "schedules.json": {
            "elena": [
                {"from": 8, "to": 14, "place": "conservatory"},
                {"from": 14, "to": 20, "place": "herbarium"},
            ],
            "mateo": [
                {"from": 22, "to": 4, "place": "loading_bay"},
            ],
        },
        "artifacts.json": [
            {
                "id": "seed_ledger",
                "title": {"en": "Seed Ledger", "es": "Libro de semillas"},
                "gives": ["fact ledger.inspected"],
                "asset": "orchid_plate.png",
            }
        ],
        "dialogues.json": {
            "scenes": {
                "intake_talk": [
                    {"id": "open_0", "who": "elena", "en": "Welcome {curator}, check the glasshouse seals.", "es": "Bienvenido {curator}, revisa los sellos del invernadero.", "audio": "elena_01.ogg"},
                    {"id": "open_1", "who": "mateo", "en": "Cold vault stayed at four degrees all night.", "es": "La camara fria siguio a cuatro grados toda la noche."},
                ],
                "audit_talk": [
                    {"id": "aud_0", "who": "dr_sol", "en": "The orchid theft used a forged label from the bay.", "es": "El robo de orquideas uso una etiqueta falsa del muelle."},
                ],
            }
        },
        "cutscenes.json": {
            "cutscenes": [
                {
                    "id": "cs_intake",
                    "place": "conservatory",
                    "hour": 9.5,
                    "cast": {
                        "lead": {"role": "elena"},
                        "tech": {"role": "mateo"},
                    },
                    "shots": [
                        {
                            "id": "s1",
                            "duration": 3.0,
                            "says": [["lead", "intake_talk:0", 1.5], ["tech", "intake_talk:1", 1.5]],
                        }
                    ],
                },
                {
                    "id": "cs_audit",
                    "place": "herbarium",
                    "hour": 16.0,
                    "override_schedule": True,
                    "cast": {
                        "chief": {"role": "dr_sol"},
                    },
                    "shots": [
                        {
                            "id": "s1",
                            "duration": 3.0,
                            "says": [["chief", "audit_talk:0", 2.0]],
                        }
                    ],
                },
            ]
        },
        "episodes.json": {
            "episodes": [
                {
                    "id": "ep1_intake",
                    "stops": ["intake"],
                    "cutscenes": ["cs_intake"],
                    "voiced_audio_refs": ["elena_01.ogg"],
                    "must_not_spoil": ["orchid theft", "forged label"],
                },
                {
                    "id": "ep2_audit",
                    "stops": ["audit"],
                    "cutscenes": ["cs_audit"],
                },
            ]
        },
        "stops.json": {
            "stops": [
                {
                    "id": "intake",
                    "name": {"en": "Night Intake", "es": "Recepcion nocturna"},
                    "open": [8, 13],
                    "beats": [
                        {"at": "start", "kind": "scene", "id": "cs_intake"},
                        {"at": "end", "kind": "reward", "id": "intake_pay", "then": ["give credits 250", "fact intake.paid"]},
                    ],
                    "steps": [
                        {
                            "id": "check_humidity",
                            "text": {"en": "Check conservatory humidity.", "es": "Comprobar humedad del invernadero."},
                            "mark": {"who": "elena", "place": "conservatory"},
                            "done": ["fact humid_ok"],
                            "then": ["in 6 fact chiller.alarm"],
                        },
                        {
                            "id": "log_crate",
                            "text": {"en": "Clear the alarm and log crates.", "es": "Apagar alarma y registrar cajas."},
                            "when": ["step intake/check_humidity"],
                            "done": ["fact crate_checked"],
                            "then": ["drop fact chiller.alarm"],
                        },
                    ],
                },
                {
                    "id": "audit",
                    "name": {"en": "Vault Audit", "es": "Auditoria de camara"},
                    "when": ["done intake", "fact intake.paid"],
                    "open": [14, 19],
                    "beats": [
                        {"at": "start", "kind": "scene", "id": "cs_audit"},
                    ],
                    "steps": [
                        {
                            "id": "inspect_book",
                            "text": {"en": "Inspect the ledger.", "es": "Inspeccionar el libro."},
                            "done": ["fact ledger_read", "fact ledger.inspected"],
                        },
                        {
                            "id": "decide",
                            "text": {"en": "Seal the vault or publish.", "es": "Sellar la camara o publicar."},
                            "when": ["step audit/inspect_book"],
                            "any": [["fact vault_sealed"], ["fact report_filed"]],
                            "then": ["if fact vault_sealed: fact ending.sealed", "if fact report_filed: fact ending.public"],
                        },
                    ],
                },
            ]
        },
    }


def run_fixture(files: dict[str, object], *, cli_args: list[str] | None = None) -> tuple[dict, int | None, str]:
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        write_tree(root, files)
        rep = story_check.check_story(root / "manifest.json")
        if cli_args is None:
            return rep, None, ""
        proc = subprocess.run(
            [sys.executable, str(CHECK), str(root / "manifest.json"), *cli_args],
            capture_output=True,
            text=True,
            check=False,
        )
        return rep, proc.returncode, proc.stdout + proc.stderr


def codes(items: list[dict]) -> set[str]:
    return {x["code"] for x in items}


def expect_error(name: str, files: dict[str, object], expected_code: str) -> None:
    rep, rc, out = run_fixture(files, cli_args=["--json"])
    assert not rep["ok"], f"{name}: expected failure, got ok ({rep})"
    assert rc == 1, f"{name}: expected CLI exit 1, got {rc} ({out})"
    parsed = json.loads(out)
    assert not parsed["ok"] and expected_code in codes(parsed["errors"]), (
        f"{name}: expected error {expected_code!r}, got errors={parsed['errors']} warnings={parsed['warnings']}"
    )


def expect_warning_only(name: str, files: dict[str, object], expected_code: str) -> None:
    rep, rc, out = run_fixture(files, cli_args=["--json"])
    assert rep["ok"], f"{name}: expected ok=True (warnings only), got errors={rep['errors']}"
    assert rc == 0, f"{name}: expected CLI exit 0 for warning only, got {rc}"
    parsed = json.loads(out)
    assert expected_code in codes(parsed["warnings"]), (
        f"{name}: expected warning {expected_code!r}, got warnings={parsed['warnings']}"
    )
    _, rc_strict, _ = run_fixture(files, cli_args=["--strict"])
    assert rc_strict == 1, f"{name}: expected --strict to exit 1 on warning {expected_code!r}"


def test_clean_settings() -> int:
    # Setting A (Alpine, plain text & --json)
    rep_a, rc_a, out_a = run_fixture(alpine_fixture(), cli_args=[])
    assert rep_a["ok"] and rc_a == 0, f"Alpine clean failed: {out_a}"
    assert not rep_a["errors"] and not rep_a["warnings"], f"Alpine clean had issues: {rep_a}"
    assert out_a.strip().startswith("OK:"), f"Unexpected plain output: {out_a}"
    deadline = alpine_fixture()
    deadline["stops.json"]["stops"][0]["steps"][1]["lost"].append("hour 5")
    report, _, _ = run_fixture(deadline)
    assert report["ok"], f"A step can be lost at closing time: {report['errors']}"

    # Setting B (Botanical, --json & directory auto-discovery)
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        write_tree(root, botanical_fixture())
        proc = subprocess.run([sys.executable, str(CHECK), str(root), "--json"], capture_output=True, text=True, check=False)
        assert proc.returncode == 0, f"Botanical clean failed: {proc.stdout} {proc.stderr}"
        rep_b = json.loads(proc.stdout)
        assert rep_b["ok"] and not rep_b["errors"] and not rep_b["warnings"], f"Botanical clean had issues: {rep_b}"
        assert rep_b["stats"]["stops"] == 2 and rep_b["stats"]["cutscenes"] == 2
    return 3


def test_faults() -> int:
    tested = 0

    f = alpine_fixture()
    f["stops.json"]["stops"][0]["steps"][0].update(when=["hour 22"], requires=["hour 1"])
    expect_error("disjoint gates inside a midnight window", f, "open_hours_disjoint")
    tested += 1

    # 1. Dangling stop id
    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][1]["when"] = ["done nonexistent_stop"]
    expect_error("dangling stop", f, "dangling_stop")
    tested += 1

    # 2. Dangling step id (in condition and in beat)
    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["steps"][1]["when"] = ["step ridge_check/no_such_step"]
    expect_error("dangling step in when", f, "dangling_step")
    tested += 1

    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["beats"].append({"after": "ghost_step", "kind": "card", "id": "c1"})
    expect_error("dangling step in beat", f, "dangling_step")
    tested += 1

    # 3. Dangling scene id
    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["beats"][0]["id"] = "missing_scene"
    expect_error("dangling scene", f, "dangling_scene")
    tested += 1

    # 4. Dangling cast id
    f = copy.deepcopy(alpine_fixture())
    f["dialogues.json"]["scenes"]["dawn_radio"][0]["who"] = "stranger"
    expect_error("dangling cast", f, "dangling_cast")
    tested += 1

    # 5. Dangling place id
    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["steps"][0]["done"] = ["near phantom_peak 4", "fact mast_reached"]
    expect_error("dangling place", f, "dangling_place")
    tested += 1

    # 6. Dangling line reference + speaker mismatch
    f = copy.deepcopy(botanical_fixture())
    f["cutscenes.json"]["cutscenes"][0]["shots"][0]["says"][0][1] = "intake_talk:9"
    expect_error("dangling line ref", f, "dangling_line")
    tested += 1

    f = copy.deepcopy(botanical_fixture())
    f["cutscenes.json"]["cutscenes"][0]["shots"][0]["says"][0][0] = "tech"  # mateo vs elena
    expect_error("speaker mismatch", f, "speaker_mismatch")
    tested += 1

    # 7. Unknown condition and result words
    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["steps"][0]["done"].append("teleport ridge_mast")
    expect_error("unknown condition", f, "unknown_condition")
    tested += 1

    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["steps"][0]["then"].append("explode mast")
    expect_error("unknown result", f, "unknown_result")
    tested += 1

    # 8. Circular when/step conditions (step cycle + stop cycle)
    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["steps"][0]["when"] = ["step ridge_check/signal_chopper"]
    expect_error("circular step when", f, "circular_condition")
    tested += 1

    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["when"] = ["done cable_audit"]
    expect_error("circular stop when", f, "circular_condition")
    tested += 1

    # 9. Unreachable step (impossible lost + contradictory conditions)
    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["steps"][1]["when"] = ["lost ridge_check/climb_mast"]
    expect_error("unreachable impossible lost", f, "unreachable_step")
    tested += 1

    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][1]["steps"][1]["when"].append("!fact backup.live")
    expect_error("unreachable contradictory", f, "unreachable_step")
    tested += 1

    # 10. Fact read and never set (error) vs fact set and never read (warning)
    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][1]["steps"][1]["when"].append("fact typo_never_set")
    expect_error("fact never set", f, "fact_never_set")
    tested += 1

    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["steps"][0]["then"].append("fact orphan.flag")
    expect_warning_only("fact never read warning", f, "fact_never_read")
    tested += 1

    # 11. Missing text per language + placeholder mismatch + unknown placeholder
    f = copy.deepcopy(alpine_fixture())
    del f["loc/de.json"]["hud.ready"]
    expect_error("missing language in text table", f, "missing_language")
    tested += 1

    f = copy.deepcopy(alpine_fixture())
    del f["stops.json"]["stops"][0]["steps"][0]["text"]["de"]
    expect_error("missing language in step text", f, "missing_language")
    tested += 1

    f = copy.deepcopy(alpine_fixture())
    f["loc/de.json"]["hud.wind"] = "{station} meldet Sturm."
    expect_error("placeholder mismatch between languages", f, "placeholder_mismatch")
    tested += 1

    f = copy.deepcopy(alpine_fixture())
    f["loc/en.json"]["hud.ready"] = "Press {unknown_var}."
    f["loc/de.json"]["hud.ready"] = "Druecke {unknown_var}."
    expect_error("unknown placeholder", f, "unknown_placeholder")
    tested += 1

    # 12. Disjoint opening hours (normal + midnight wrap + half-open boundary touching)
    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["steps"][0]["open"] = [9, 17]  # stop is [21, 5]
    expect_error("disjoint open hours over midnight", f, "open_hours_disjoint")
    tested += 1

    f = copy.deepcopy(botanical_fixture())
    f["stops.json"]["stops"][0]["steps"][0]["open"] = [13, 18]  # stop is [8, 13) half-open
    expect_error("disjoint open hours half-open boundary", f, "open_hours_disjoint")
    tested += 1

    # 13. Delayed `in` consequences: dropped by nothing (warning) & self-rescheduling `in 0` (error)
    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["steps"][0]["then"] = ["fact mast.checked", "in 12 fact ice.logged"]
    expect_warning_only("undropped delayed consequence", f, "undropped_delay")
    tested += 1

    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["steps"][0]["then"].append("in 0 in 0 fact ice.logged")
    expect_error("nested in 0 self-reschedule", f, "reschedule_zero")
    tested += 1

    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["then"] = ["in 0 complete ridge_check"]
    expect_error("stop complete in 0 self-reschedule", f, "reschedule_zero")
    tested += 1

    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["then"] = ["in 0 complete cable_audit"]
    f["stops.json"]["stops"][1]["then"] = ["in 0 complete ridge_check"]
    expect_error("two-stop in 0 reschedule loop", f, "reschedule_zero")
    tested += 1

    # 14. Missing audio / asset files
    f = copy.deepcopy(alpine_fixture())
    del f["audio/wind_brief.ogg"]
    expect_error("missing audio file", f, "missing_asset")
    tested += 1

    f = copy.deepcopy(botanical_fixture())
    del f["media/orchid_plate.png"]
    expect_error("missing asset file", f, "missing_asset")
    tested += 1

    # 15. SPOILERS: early word in dialogue (until stop), early fact (until stop), episode must_not_spoil
    f = copy.deepcopy(alpine_fixture())
    f["dialogues.json"]["scenes"]["dawn_radio"][0]["en"] = "Check {station} for signs of sabotage."
    expect_error("spoiler word before until stop", f, "spoiler")
    tested += 1

    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["steps"][0]["then"].append("fact cable.cut")
    expect_error("spoiler fact before until stop", f, "spoiler")
    tested += 1

    f = copy.deepcopy(botanical_fixture())
    f["dialogues.json"]["scenes"]["intake_talk"][1]["en"] = "Rumour says there was an orchid theft last week."
    expect_error("episode must_not_spoil violation", f, "spoiler")
    tested += 1

    # Non-spoiler word boundary check: "sabotage" forbidden, but "sabotages" or unrelated text should not false-positive
    f = copy.deepcopy(alpine_fixture())
    f["manifest.json"]["spoilers"][0]["words"] = ["cut", "bolt cutters"]
    f["dialogues.json"]["scenes"]["dawn_radio"][1]["en"] = "Wind is acute at {speed} km/h."
    rep_wb, _, _ = run_fixture(f)
    assert rep_wb["ok"], f"Word boundary false positive on 'acute' vs 'cut': {rep_wb}"
    tested += 1

    # 16. BILOCATION: same step, concurrent steps in same stop, overlapping schedules, timed step vs schedule
    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["steps"][0]["presence"] = [{"who": "katrin", "place": "cable_house"}]
    expect_error("bilocation same step", f, "bilocation")
    tested += 1

    f = copy.deepcopy(alpine_fixture())
    # Remove sequential dependency between climb_mast (katrin at ridge_mast) and signal_chopper (katrin at base_hut)
    f["stops.json"]["stops"][0]["steps"][1]["when"] = []
    expect_error("bilocation concurrent steps same stop", f, "bilocation")
    tested += 1

    f = copy.deepcopy(botanical_fixture())
    f["schedules.json"]["mateo"].append({"from": 2, "to": 6, "place": "cold_vault"})  # overlaps [22, 4)
    expect_error("bilocation overlapping over-midnight schedule", f, "bilocation")
    tested += 1

    f = copy.deepcopy(botanical_fixture())
    # During intake open [8, 13), elena's schedule is conservatory [8, 14); moving her to loading_bay without override_schedule is bilocation
    f["stops.json"]["stops"][0]["steps"][0]["mark"] = {"who": "elena", "place": "loading_bay"}
    expect_error("bilocation timed step vs schedule", f, "bilocation")
    tested += 1

    # 17. Duplicate JSON key
    f = copy.deepcopy(alpine_fixture())
    f["loc/en.json"] = '{"hud.wind": "{station} {speed}", "hud.wind": "{station} {speed}", "hud.ready": "Ok"}'
    expect_error("duplicate json key", f, "duplicate_key")
    tested += 1

    # 18. Indirect fact cycle across two stops (unreachable_stop)
    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["when"] = ["fact cable.cut"]
    expect_error("indirect fact cycle", f, "unreachable_stop")
    tested += 1

    # 19. Unused dialogue scene warning + dangling drop warning
    f = copy.deepcopy(alpine_fixture())
    f["dialogues.json"]["scenes"]["orphan_scene"] = [{"who": "katrin", "en": "Hello.", "de": "Hallo."}]
    expect_warning_only("unused dialogue scene", f, "unused_scene")
    tested += 1

    f = copy.deepcopy(botanical_fixture())
    f["stops.json"]["stops"][0]["steps"][1]["then"].append("drop fact nonexistent.alarm")
    expect_warning_only("dangling drop", f, "dangling_drop")
    tested += 1

    # 20. Delayed unless referencing never-set fact
    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["steps"][0]["then"] = ["fact mast.checked", "in 12 unless fact never_set_drop: fact ice.logged"]
    expect_error("delayed unless never set", f, "fact_never_set")
    tested += 1

    # 21. Bilocation via placement_verbs + across two unordered timed stops
    f = copy.deepcopy(alpine_fixture())
    f["stops.json"]["stops"][0]["steps"][0]["on"] = ["post katrin cable_house"]
    expect_error("bilocation via placement_verbs", f, "bilocation")
    tested += 1

    f = copy.deepcopy(botanical_fixture())
    # Remove done intake prerequisite and make audit overlap intake hours [8, 13) with elena at herbarium
    f["stops.json"]["stops"][1]["when"] = []
    f["stops.json"]["stops"][1]["open"] = [10, 15]
    f["stops.json"]["stops"][1]["steps"][0]["mark"] = {"who": "elena", "place": "herbarium"}
    f["stops.json"]["stops"][1]["steps"][0]["override_schedule"] = True
    expect_error("bilocation across two unordered timed stops", f, "bilocation")
    tested += 1

    # 22. Spoiler in secondary language (German)
    f = copy.deepcopy(alpine_fixture())
    f["manifest.json"]["spoilers"][0]["words"].append("Bolzenschneider")
    f["dialogues.json"]["scenes"]["dawn_radio"][0]["de"] = "Pruefe {station} auf Bolzenschneider."
    expect_error("spoiler in secondary language", f, "spoiler")
    tested += 1

    # 23. Schedule days, overnight spillover, mutually exclusive `when`, conditional priority, and `{days_per_cycle, people}` format
    f = copy.deepcopy(botanical_fixture())
    f["schedules.json"] = {
        "days_per_cycle": 7,
        "people": {
            "elena": {
                "schedule": [
                    {"from": 8, "to": 14, "place": "conservatory"},
                    {"from": 14, "to": 20, "place": "herbarium", "days": [1, 2, 4, 5, 7]},
                    {"from": 14, "to": 20, "place": "cold_vault", "days": [3, 6]},
                    {"from": 20, "to": 22, "place": "herbarium", "when": ["!fact vault_sealed"]},
                    {"from": 20, "to": 22, "place": "cold_vault", "when": ["fact vault_sealed"]},
                ]
            },
            "mateo": [
                {"from": 22, "to": 4, "place": "loading_bay", "days": [1, 4]},
                {"from": 22, "to": 4, "place": "cold_vault", "days": [2, 5]},
            ],
        },
    }
    rep_sched, _, _ = run_fixture(f)
    assert rep_sched["ok"], f"Valid day/when schedule failed: {rep_sched}"
    tested += 1

    # Overnight spillover into the next day's early shift MUST be caught as bilocation!
    f = copy.deepcopy(botanical_fixture())
    f["schedules.json"] = {
        "days_per_cycle": 7,
        "people": {
            "mateo": [
                {"from": 22, "to": 4, "place": "loading_bay", "days": [1]},
                {"from": 2, "to": 6, "place": "cold_vault", "days": [2]},
            ],
        },
    }
    expect_error("bilocation overnight spillover across days", f, "bilocation")
    tested += 1

    # Overlapping market-day slot with same day MUST fail unless conditional priority override
    f = copy.deepcopy(botanical_fixture())
    f["schedules.json"] = {
        "days_per_cycle": 7,
        "people": {
            "elena": [
                {"from": 14, "to": 18, "place": "herbarium", "days": [1, 3]},
                {"from": 16, "to": 20, "place": "cold_vault", "days": [3, 6]},
            ],
        },
    }
    expect_error("bilocation overlapping same day in schedule", f, "bilocation")
    tested += 1

    # Higher-priority conditional override (market day over everyday default) is clean
    f = copy.deepcopy(botanical_fixture())
    f["schedules.json"] = {
        "days_per_cycle": 7,
        "people": {
            "elena": [
                {"from": 8, "to": 14, "place": "conservatory"},
                {"from": 14, "to": 20, "place": "herbarium"},
                {"from": 14, "to": 20, "place": "cold_vault", "days": [3, 6], "priority": 1},
            ],
        },
    }
    rep_pri, _, _ = run_fixture(f)
    assert rep_pri["ok"], f"Conditional priority override failed: {rep_pri}"
    tested += 1

    # Invalid `days` in schedule and dangling fact in schedule `when`
    f = copy.deepcopy(botanical_fixture())
    f["schedules.json"]["mateo"] = [{"from": 22, "to": 4, "place": "loading_bay", "days": [0]}]
    expect_error("invalid schedule days", f, "invalid_schedule")
    tested += 1

    f = copy.deepcopy(botanical_fixture())
    f["schedules.json"]["mateo"] = [{"from": 22, "to": 4, "place": "loading_bay", "when": ["fact never_set_shift"]}]
    expect_error("dangling fact in schedule when", f, "fact_never_set")
    tested += 1

    # 24. Dialogue mood & act validation (built-in and custom manifest moods/acts)
    f = copy.deepcopy(alpine_fixture())
    f["dialogues.json"]["scenes"]["dawn_radio"][0]["mood"] = "smile"
    f["dialogues.json"]["scenes"]["dawn_radio"][0]["act"] = "wave"
    rep_ma, _, _ = run_fixture(f)
    assert rep_ma["ok"], f"Valid mood/act failed: {rep_ma}"
    tested += 1

    f = copy.deepcopy(alpine_fixture())
    f["dialogues.json"]["scenes"]["dawn_radio"][0]["mood"] = "ecstatic"
    expect_error("unknown dialogue mood", f, "unknown_mood")
    tested += 1

    f = copy.deepcopy(alpine_fixture())
    f["dialogues.json"]["scenes"]["dawn_radio"][0]["act"] = "backflip"
    expect_error("unknown dialogue act", f, "unknown_act")
    tested += 1

    f = copy.deepcopy(alpine_fixture())
    f["manifest.json"]["moods"] = ["frosty"]
    f["manifest.json"]["acts"] = ["salute"]
    f["dialogues.json"]["scenes"]["dawn_radio"][0]["mood"] = "frosty"
    f["dialogues.json"]["scenes"]["dawn_radio"][0]["act"] = "salute"
    rep_cm, _, _ = run_fixture(f)
    assert rep_cm["ok"], f"Custom manifest mood/act failed: {rep_cm}"
    tested += 1

    # 25. Dynamic card rows (standing & first), fact notices, place wait & map pins, choices, people & language_names
    f = copy.deepcopy(alpine_fixture())
    f["manifest.json"]["language_names"] = {"en": "English", "de": "Deutsch"}
    f["manifest.json"]["files"].update({"place": "place.json", "choices": "choices.json", "people": "people.json", "regard": "regard.json"})
    f["place.json"] = {
        "places": {"base_hut": {"at": [0, 0, 0]}, "ridge_mast": {"at": [4, 0, 0]}, "cable_house": {"at": [0, 0, 4]}, "snow_cave": {"at": [-4, 0, 0]}},
        "wait": {"place": "base_hut", "label": "hud.ready", "radius": 2.5},
        "map": {"pins": [{"id": "ridge_check", "place": "ridge_mast", "says": "hud.ready"}]},
    }
    f["choices.json"] = {
        "power_pick": {
            "ask": "hud.ready",
            "options": [
                {"id": "sol", "text": "hud.ready", "then": ["fact solar_ok"]},
                {"id": "wnd", "text": "hud.ready", "then": ["fact wind_ok"]},
            ],
        }
    }
    f["people.json"] = {
        "cast": {"katrin": {"name": "hud.ready", "knows": [{"text": "hud.ready", "when": ["fact mast.checked"]}]}}
    }
    f["regard.json"] = {"katrin": {"min": -2, "max": 5, "steps": [{"id": "known", "from": 0}]}}
    f["stops.json"]["notices"] = [{"fact": "ice.logged", "text": "hud.ready"}]
    f["stops.json"]["stops"][1]["steps"][0]["choice"] = "power_pick"
    f["stops.json"]["stops"][1]["beats"].append({
        "at": "end", "kind": "card", "id": "audit_card",
        "data": {"title": "hud.ready", "rows": [
            ["hud.ready", {"standing": "katrin"}],
            ["hud.ready", {"first": [[["fact solar_ok"], "hud.ready"], [["fact wind_ok"], "hud.ready"]], "else": "hud.ready"}],
        ]},
    })
    rep_full, _, _ = run_fixture(f)
    assert rep_full["ok"], f"Full story-host data fixture failed: {rep_full}"
    tested += 1

    # Faults on every new data kind
    bad = copy.deepcopy(f)
    bad["stops.json"]["stops"][1]["beats"][-1]["data"]["rows"][0][1] = {"standing": "ghost_person"}
    expect_error("card standing dangling cast", bad, "dangling_cast")
    tested += 1

    bad = copy.deepcopy(f)
    bad["stops.json"]["stops"][1]["beats"][-1]["data"]["rows"][0][1] = {"standing": "lukas"}
    expect_error("card standing missing from regard", bad, "dangling_regard")
    tested += 1

    bad = copy.deepcopy(f)
    bad["stops.json"]["stops"][1]["beats"][-1]["data"]["rows"][1][1]["first"][0][0] = ["fact ghost_fact"]
    expect_error("card first never-set fact", bad, "fact_never_set")
    tested += 1

    bad = copy.deepcopy(f)
    bad["stops.json"]["stops"][1]["beats"][-1]["data"]["rows"][1][1] = {"bogus": 1}
    expect_error("invalid card row expr", bad, "invalid_card_row")
    tested += 1

    bad = copy.deepcopy(f)
    bad["stops.json"]["notices"] = [{"fact": "no_such_notice_fact", "text": "hud.ready"}]
    expect_error("notice never-set fact", bad, "fact_never_set")
    tested += 1

    bad = copy.deepcopy(f)
    bad["stops.json"]["notices"] = [{"fact": "ice.logged", "text": "hud.missing_key"}]
    expect_error("notice missing text key", bad, "missing_text_key")
    tested += 1

    bad = copy.deepcopy(f)
    bad["place.json"]["wait"]["place"] = "missing_hut"
    expect_error("place wait dangling place", bad, "dangling_place")
    tested += 1

    bad = copy.deepcopy(f)
    bad["place.json"]["map"]["pins"][0]["place"] = "missing_pin_spot"
    expect_error("map pin dangling place", bad, "dangling_place")
    tested += 1

    bad = copy.deepcopy(f)
    bad["stops.json"]["stops"][1]["steps"][0]["choice"] = "missing_choice"
    expect_error("step dangling choice", bad, "dangling_choice")
    tested += 1

    bad = copy.deepcopy(f)
    bad["choices.json"]["power_pick"]["options"] = [{"id": "only_one", "text": "hud.ready"}]
    expect_error("choice too few options", bad, "invalid_choice")
    tested += 1

    for fields, closed in [
        ({"seconds": 5}, ()),
        ({"seconds": 5, "otherwise": "sol"}, ("sol",)),
        ({"first": "sol"}, ("sol",)),
        ({"leave": "sol"}, ("sol",)),
        ({}, ("sol", "wnd")),
        ({"seconds": "5", "otherwise": "sol"}, ()),
        ({"way_out": "hud.ready", "leave": "sol"}, ()),
    ]:
        bad = copy.deepcopy(f)
        pick = bad["choices.json"]["power_pick"]
        pick.update(fields)
        for option in pick["options"]:
            if option["id"] in closed:
                option["shut"] = True
        expect_error(f"unplayable choice {fields} {closed}", bad, "invalid_choice")
        tested += 1

    bad = copy.deepcopy(f)
    bad["choices.json"]["power_pick"]["options"][0]["id"] = "way_out"
    expect_error("an answer with the id of the way out", bad, "invalid_choice")
    tested += 1

    bad = copy.deepcopy(f)
    bad["choices.json"]["power_pick"]["way_out"] = "no.such.words"
    expect_error("a way out without words", bad, "missing_text_key")
    tested += 1

    for fields in [{"way_out": {"text": "hud.ready", "then": ["nonsense"]}}, {"late": ["nonsense"]}]:
        bad = copy.deepcopy(f)
        bad["choices.json"]["power_pick"].update(fields)
        expect_error(f"results that nobody knows {fields}", bad, "unknown_result")
        tested += 1

    # Six answers and a row that is none of them, a limit that gives no answer, and nothing open but the way out.
    for fields in [{"way_out": {"text": "hud.ready", "then": []}}, {"way_out": "hud.ready", "seconds": 5, "otherwise": "", "late": []}, {"seconds": 5, "otherwise": ""}]:
        good = copy.deepcopy(f)
        pick = good["choices.json"]["power_pick"]
        pick.update(fields)
        pick["options"] += [{"id": f"more{i}", "text": "hud.ready"} for i in range(4)]
        report, _, _ = run_fixture(good)
        assert report["ok"], report
        tested += 1
    alone = copy.deepcopy(f)
    pick = alone["choices.json"]["power_pick"]
    pick.update(way_out="hud.ready", options=pick["options"][:1])
    pick["options"][0]["shut"] = True
    report, _, _ = run_fixture(alone)
    assert not [e for e in report["errors"] if "invalid_choice" in str(e)], report
    tested += 1

    timed = copy.deepcopy(f)
    pick = timed["choices.json"]["power_pick"]
    pick.update(seconds=5, otherwise="sol")
    pick["options"][0]["shut"] = False
    pick["options"][1]["shut"] = "hud.ready"
    report, _, _ = run_fixture(timed)
    assert report["ok"], report
    tested += 1

    bad = copy.deepcopy(f)
    bad["manifest.json"]["language_names"]["fr"] = "Français"
    expect_error("language_names undeclared language", bad, "unknown_language")
    tested += 1

    bad = copy.deepcopy(f)
    del bad["manifest.json"]["language_names"]["de"]
    expect_error("language_names missing declared language", bad, "missing_language")
    tested += 1

    # Mechanics table, place holds/vehicles/horses, and step references
    good = copy.deepcopy(f)
    good["manifest.json"]["mechanics"] = {"climb": True}
    good["place.json"] = {
        "places": {"base_hut": {"at": [0, 0, 0]}, "ridge_mast": {"at": [0, 3.2, -4]}, "cable_house": {"at": [4, 0, 0]}, "snow_cave": {"at": [-4, 0, 0]}},
        "climbs": [{"id": "mast_ladder", "kind": "ladder", "at": [0, 0, -3], "height": 3.2, "normal": [0, 0, 1], "land": [0, 3.2, -4]}],
    }
    good["manifest.json"]["files"]["place"] = "place.json"
    good["stops.json"]["stops"][0]["steps"][0]["kind"] = "climb"
    good["stops.json"]["stops"][0]["steps"][0]["hold"] = "mast_ladder"
    good["stops.json"]["stops"][0]["steps"][0]["way"] = {"place": "base_hut", "action": "climb", "until": ["above 2.5"]}
    report, _, _ = run_fixture(good)
    assert report["ok"], report
    tested += 1

    bad = copy.deepcopy(good)
    bad["manifest.json"]["mechanics"] = {"jetpack": True}
    expect_error("unknown mechanic", bad, "unknown_mechanic")
    tested += 1

    bad = copy.deepcopy(good)
    bad["stops.json"]["stops"][0]["steps"][0]["hold"] = "missing_ladder"
    expect_error("dangling climb hold", bad, "dangling_hold")
    tested += 1

    bad = copy.deepcopy(good)
    bad["stops.json"]["stops"][0]["steps"][0]["vehicle"] = "ghost_car"
    expect_error("dangling vehicle", bad, "dangling_vehicle")
    tested += 1

    bad = copy.deepcopy(good)
    bad["stops.json"]["stops"][0]["steps"][0]["horse"] = "ghost_mare"
    expect_error("dangling horse", bad, "dangling_horse")
    tested += 1

    bad = copy.deepcopy(good)
    bad["stops.json"]["stops"][0]["steps"][0]["kind"] = "drive"
    expect_error("step kind missing mechanic", bad, "missing_mechanic")
    tested += 1

    for field in ("rivals", "guards", "hides", "outfits"):
        bad = copy.deepcopy(good)
        bad["manifest.json"]["mechanics"].update(fight=True, stealth=True)
        if field == "rivals":
            bad["place.json"]["fights"] = {"duel": {"rivals": None}}
        else:
            bad["place.json"]["stealth"] = {field: 4}
        expect_error(f"invalid {field} list", bad, "invalid_place")
        tested += 1

    return tested


def main() -> int:
    clean_n = test_clean_settings()
    fault_n = test_faults()
    print(f"PASS story_check: {clean_n} clean settings, {fault_n} fault cases verified")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
