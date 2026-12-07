"""Compare lossless archived GameBook layouts on bundled careers."""
import argparse
import hashlib
import io
import json
import lzma
import math
from pathlib import Path
import plistlib
import struct
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "CompactLeagueGameLogs"))
from compare import FIXTURES, apple_lz4, compression_functions, plist, read_uint, write_uint


ARCHIVES = (("featured", "filmArchive", "gameBook"), ("playoff", "otherPlayoffBooks", "book"))
TEAMS = ("away", "home")
FORMATS = ("current", "canonical_plist", "inline_plist", "indexed_player_lines")


def encode_line(line, fields):
    presence = nonzero = floats = 0
    remaining = {}
    values = bytearray()
    for name, value in line.items():
        if type(value) not in (int, float):
            remaining[name] = value
    for index, name in enumerate(fields):
        value = line.get(name)
        if type(value) not in (int, float):
            continue
        bit = 1 << index
        presence |= bit
        if type(value) is float:
            floats |= bit
            if value != 0 or math.copysign(1, value) < 0:
                nonzero |= bit
                values.extend(struct.pack(">d", value))
        elif value:
            nonzero |= bit
            write_uint(values, value * 2 if value >= 0 else -2 * value - 1)

    payload = bytearray()
    for mask in (presence, nonzero, floats):
        write_uint(payload, mask)
    payload.extend(values)
    return {"numeric": bytes(payload), "other": remaining} if remaining else {"numeric": bytes(payload)}


def decode_line(line, fields):
    stream = io.BytesIO(line["numeric"])
    present, nonzero, floats = (read_uint(stream) for _ in range(3))
    if present >> len(fields) or (nonzero | floats) & ~present:
        raise ValueError("Invalid player-line field mask")
    rebuilt = dict(line.get("other", {}))
    for index, field in enumerate(fields):
        bit = 1 << index
        if not present & bit:
            continue
        if field in rebuilt:
            raise ValueError("Repeated player-line field")
        if floats & bit:
            value = struct.unpack(">d", stream.read(8))[0] if nonzero & bit else 0.0
        elif nonzero & bit:
            signed = read_uint(stream)
            value = signed // 2 if signed % 2 == 0 else -signed // 2
        else:
            value = 0
        rebuilt[field] = value
    if stream.read(1):
        raise ValueError("Trailing player-line bytes")
    return rebuilt


def transform(book, convert_line, fields):
    return {
        **book,
        **{
            team: [{**player, "line": convert_line(player["line"], fields)} for player in book[team]]
            for team in TEAMS
        },
    }


def measure(career, compression):
    records = {name: [] for name, _, _ in ARCHIVES}
    for name, collection, payload in ARCHIVES:
        seen = set()
        for entry in career.get(collection, []):
            if name == "featured" and entry["year"] >= career["year"]:
                continue
            if payload not in entry:
                continue
            identity = (entry["year"], entry["fixture"])
            if identity in seen:
                raise ValueError(f"Repeated game identity {identity} in {name}")
            seen.add(identity)
            box = entry[payload]
            source = plistlib.loads(box["data"])
            metadata = {key: value for key, value in entry.items() if key not in (payload, "plays")}
            records[name].append((metadata, box, source))
    books = [book for games in records.values() for _, _, book in games]
    lines = [player["line"] for book in books for team in TEAMS for player in book[team]]
    fields = sorted({name for line in lines for name, value in line.items() if type(value) in (int, float)})
    if not 0 < len(fields) <= 64 or not books:
        raise ValueError("Expected a nonempty finite field table and archived boxes")
    numeric = [value for line in lines for value in line.values() if type(value) in (int, float)]

    sizes = {}
    for mode in FORMATS:
        document = {}
        for category, games in records.items():
            encoded = []
            for metadata, wrapper, book in games:
                if mode == "current":
                    payload = wrapper["data"]
                elif mode == "canonical_plist":
                    payload = plist(book, sort_keys=True)
                elif mode == "inline_plist":
                    payload = book
                else:
                    payload = plist(transform(book, encode_line, fields))
                encoded.append([metadata, {**wrapper, "data": payload}])
            document[category] = encoded
        if mode == "indexed_player_lines":
            document["playerLineFields"] = fields

        expanded, size = apple_lz4(plist(document), compression)
        returned = plistlib.loads(expanded)
        if mode == "indexed_player_lines" and returned["playerLineFields"] != fields:
            raise ValueError("The field table changed during the round trip")
        for category, games in records.items():
            if len(returned[category]) != len(games):
                raise ValueError("The number of game books changed")
            for (expected_header, expected_wrapper, expected_book), (header, wrapper) in zip(games, returned[category]):
                if header != expected_header or {**wrapper, "data": expected_wrapper["data"]} != expected_wrapper:
                    raise ValueError(f"Game metadata changed in {category}")
                restored = wrapper["data"] if mode == "inline_plist" else plistlib.loads(wrapper["data"])
                if mode == "indexed_player_lines":
                    restored = transform(restored, decode_line, returned["playerLineFields"])
                if plist(restored, sort_keys=True) != plist(expected_book, sort_keys=True):
                    raise ValueError(f"Game book changed in {category} {header['year']} fixture {header['fixture']}")
        sizes[mode] = size

    return {
        "games": {category: len(games) for category, games in records.items()},
        "player_lines": len(lines),
        "negative_values": sum(value < 0 for value in numeric),
        "fractional_values": sum(type(value) is float and value % 1 != 0 for value in numeric),
        "sack_plays": sum(len(book.get("sackPlays", [])) for book in books),
        "line_fields": fields,
        "section_lz4_bytes": sizes,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("revision")
    args = parser.parse_args()
    compressor = compression_functions()
    rows = []
    for name in FIXTURES:
        fixture = f"UITests/Fixtures/{name}.career.lzma"
        raw = subprocess.check_output(["git", "show", f"{args.revision}:{fixture}"])
        save = plistlib.loads(lzma.decompress(raw))
        if save["version"] != 1:
            raise ValueError(f"Expected bundled version-one save: {name}")
        rows.append({"fixture": name, "fixture_sha256": hashlib.sha256(raw).hexdigest(),
                     **measure(save["career"], compressor)})
    print(json.dumps({"revision": args.revision, "fixtures": rows}, indent=2))


if __name__ == "__main__":
    main()
