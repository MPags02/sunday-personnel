"""Measure where signing reports are retained in two verified V8 warm saves."""

import argparse
from collections import Counter
from hashlib import sha256
import json
from pathlib import Path
import plistlib
import struct

from live_fields import read_live_fields


REFERENCES = {
    1: ("ea3319049ca339fa8bb1f9dfab283e9bb61516c273d411324c8c20b1642a4014", 4_902_996, 381),
    30: ("4c0adae56c99089cc55d791cffce63c9b9b21ca914e5ae3ff8bc114a246c31d6", 6_884_505, 5_010),
}


def calendar_checkpoint(path: Path, trace_path: Path, age: int) -> dict:
    original_bytes, career = read_live_fields(path, age)
    trace = json.loads(trace_path.read_text())
    expected_career, expected_bytes, expected_reports = REFERENCES[age]
    if (trace["age"], trace["version"], trace["arm"], trace["careerHash"]) != (age, 8, "plain", expected_career):
        raise ValueError(f"Unexpected measured career at season {age}")
    if trace["currentHash"] != sha256(path.read_bytes()).hexdigest() or trace["priorHash"] != trace["backupHash"]:
        raise ValueError(f"Save and backup do not match the measurement at season {age}")
    if original_bytes != expected_bytes or len(career["market"]["signings"]) != expected_reports:
        raise ValueError(f"Live payload size or signing count changed at season {age}")
    return career


def live_players(career: dict) -> set[int]:
    market = career["market"]
    reserves = market.get("reserves", {})
    return (
        {player["id"] for club in career["clubs"] for player in club["players"]}
        | {player["id"] for side in ("injured", "practice")
           for club in reserves.get(side, {}).values() for player in club}
        | {row["athlete"]["id"] for row in reserves.get("waivers", [])}
        | {player["id"] for player in market["freeAgents"]}
    )


def encoded(value: dict) -> dict[str, int]:
    data = plistlib.dumps(value, fmt=plistlib.FMT_BINARY)
    offset_width, reference_width, objects, _, offset_table_start = struct.unpack(
        ">6xBBQQQ", data[-32:]
    )
    if offset_table_start + offset_width * objects != len(data) - 32:
        raise ValueError("Unexpected binary plist offset table")
    return {
        "bytes": len(data),
        "objects": objects,
        "offsetWidth": offset_width,
        "referenceWidth": reference_width,
    }


def size_with_reports(career: dict, reports: dict) -> dict:
    market = {**career["market"], "signings": reports}
    return {
        "reportCount": len(reports),
        "market": encoded({"market": market}),
        "wholeLivePayload": encoded({**career, "market": market}),
    }


def measure(career: dict) -> dict:
    reports = career["market"]["signings"]
    present = live_players(career)
    current_year = career["year"]
    older = {key: entry for key, entry in reports.items() if entry["year"] < current_year - 1}
    outside = {key: entry for key, entry in reports.items() if int(key) not in present}
    older_outside = {key: entry for key, entry in older.items() if key in outside}
    inside = reports.keys() - outside.keys()

    retained = {key: entry for key, entry in reports.items() if key not in older_outside}
    if (retained.keys() & older_outside.keys()) or (retained | older_outside) != reports:
        raise ValueError("Signing report partition failed to reassemble exactly")

    return {
        "calendarYear": current_year,
        "livePlayerCount": len(present),
        "reportsForLivePlayersByYear": dict(Counter(reports[key]["year"] for key in inside)),
        "reportsOutsideLivePoolByYear": dict(Counter(entry["year"] for entry in outside.values())),
        "olderThanPreviousYear": len(older),
        "baseline": size_with_reports(career, reports),
        "excludingOlderOutsideLivePool": size_with_reports(career, retained),
        "olderOutsideLivePoolSeparately": encoded({"signings": older_outside}),
        "excludingAllSigningReports": size_with_reports(career, {}),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("season_one", type=Path)
    parser.add_argument("trace_one", type=Path)
    parser.add_argument("season_thirty", type=Path)
    parser.add_argument("trace_thirty", type=Path)
    args = parser.parse_args()
    summary = {
        "1": measure(calendar_checkpoint(args.season_one, args.trace_one, 1)),
        "30": measure(calendar_checkpoint(args.season_thirty, args.trace_thirty, 30)),
    }
    print(json.dumps(summary, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
