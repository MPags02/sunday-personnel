"""Measure an indexed, lossless representation of filed retired-player seasons."""

import argparse
from collections import Counter
import ctypes
import hashlib
import io
import json
import lzma
import plistlib
import struct
import subprocess


FIXTURES = ("review-731", "camp-731", "week2-918")
LZ4_RAW = 0x101


def plist(value, *, sort_keys=False):
    return plistlib.dumps(value, fmt=plistlib.FMT_BINARY, sort_keys=sort_keys)


def compression_functions():
    library = ctypes.CDLL("/usr/lib/libcompression.dylib")
    encode = library.compression_encode_buffer
    decode = library.compression_decode_buffer
    encode.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_char_p,
                       ctypes.c_size_t, ctypes.c_void_p, ctypes.c_int]
    decode.argtypes = encode.argtypes
    encode.restype = decode.restype = ctypes.c_size_t
    return encode, decode


def compressed_size(raw, compression):
    encode, decode = compression
    if len(raw) < 4096:
        return len(raw)
    destination = ctypes.create_string_buffer(len(raw) - 16)
    size = encode(destination, len(destination), raw, len(raw), None, LZ4_RAW)
    if not size:
        return len(raw)
    restored = ctypes.create_string_buffer(len(raw))
    expanded = decode(restored, len(restored), destination.raw[:size], size, None, LZ4_RAW)
    if expanded != len(raw) or restored.raw != raw:
        raise ValueError("Invalid LZ4 round trip")
    return size


def write_uint(buffer, number):
    while number >= 128:
        buffer.append((number & 127) | 128)
        number >>= 7
    buffer.append(number)


def exact(stream, size):
    if size > len(stream.getbuffer()) - stream.tell():
        raise ValueError("Truncated player record")
    return stream.read(size)


def read_uint(stream):
    number = 0
    for shift in range(0, 70, 7):
        byte = exact(stream, 1)[0]
        number |= (byte & 127) << shift
        if byte < 128:
            return number
    raise ValueError("Oversized integer")


def walk(value, keys, data_types):
    data_types[type(value).__name__] += 1
    if type(value) is dict:
        keys.update(value.keys())
        for child in value.values():
            walk(child, keys, data_types)
    elif type(value) is list:
        for child in value:
            walk(child, keys, data_types)


def encode_value(value, buffer, key_indices):
    kind = type(value)
    if kind is bool:
        buffer.append(1 if value else 0)
    elif kind is int:
        buffer.append(2)
        write_uint(buffer, value * 2 if value >= 0 else -value * 2 - 1)
    elif kind is float:
        buffer.append(3)
        buffer.extend(struct.pack("<d", value))
    elif kind in (str, bytes):
        buffer.append(4 if kind is str else 5)
        data = value.encode() if kind is str else value
        write_uint(buffer, len(data))
        buffer.extend(data)
    elif kind is list:
        buffer.append(6)
        write_uint(buffer, len(value))
        for child in value:
            encode_value(child, buffer, key_indices)
    elif kind is dict:
        buffer.append(7)
        write_uint(buffer, len(value))
        for key, child in value.items():
            write_uint(buffer, key_indices[key])
            encode_value(child, buffer, key_indices)
    else:
        raise ValueError(f"Unsupported plist value: {kind.__name__}")


def decode_value(stream, keys):
    tag = exact(stream, 1)[0]
    if tag in (0, 1):
        return tag == 1
    if tag == 2:
        number = read_uint(stream)
        return -(number // 2) - 1 if number % 2 else number // 2
    if tag == 3:
        return struct.unpack("<d", exact(stream, 8))[0]
    if tag in (4, 5):
        data = exact(stream, read_uint(stream))
        return data.decode() if tag == 4 else data
    if tag == 6:
        return [decode_value(stream, keys) for _ in range(read_uint(stream))]
    if tag == 7:
        result = {}
        for _ in range(read_uint(stream)):
            index = read_uint(stream)
            if index >= len(keys) or keys[index] in result:
                raise ValueError("Invalid player field index")
            result[keys[index]] = decode_value(stream, keys)
        return result
    raise ValueError(f"Unknown value tag: {tag}")


def active_ids(career):
    market = career.get("market", {})
    reserve = market.get("reserves", {})
    active = {player["id"] for club in career["clubs"] for player in club["players"]}
    active.update(player["id"] for player in market.get("freeAgents", []))
    active.update(waiver["athlete"]["id"] for waiver in reserve.get("waivers", []))
    for kind in ("injured", "practice"):
        active.update(player["id"] for group in reserve.get(kind, {}).values() for player in group)
    return active


def compare_pages(current, original, compression):
    if not current:
        raise ValueError("Expected filed player histories")
    histories = {player: plistlib.loads(entry["data"]) for player, entry in current.items()}
    if any(not isinstance(rows, list) or not rows for rows in histories.values()):
        raise ValueError("Expected season rows for every filed player")
    counts = Counter()
    data_types = Counter()
    for seasons in histories.values():
        walk(seasons, counts, data_types)
    keys = sorted(counts, key=lambda key: (-counts[key], key))
    key_indices = {key: idx for idx, key in enumerate(keys)}
    indexed = {}
    for player, seasons in histories.items():
        encoded = bytearray()
        encode_value(seasons, encoded, key_indices)
        indexed[player] = {**current[player], "data": bytes(encoded)}

    stored = plist({"fields": keys, "players": indexed})
    reopened = plistlib.loads(stored)
    if reopened["fields"] != keys or set(reopened["players"]) != set(current):
        raise ValueError("The field table or player index changed")
    restored = {}
    for player, entry in reopened["players"].items():
        stream = io.BytesIO(entry["data"])
        rows = decode_value(stream, reopened["fields"])
        if stream.read(1) or plist(rows) != plist(histories[player]):
            raise ValueError(f"Player {player} did not round-trip")
        restored[player] = {**entry, "data": plist(rows)}
        if {**restored[player], "data": current[player]["data"]} != current[player]:
            raise ValueError(f"Player {player}'s archive metadata changed")
    metrics = {"players": len(histories), "seasons": sum(map(len, histories.values())),
               "fieldCount": len(keys), "values": data_types,
               "currentRawBytes": len(original), "indexedRawBytes": len(stored),
               "currentLZ4Bytes": compressed_size(original, compression),
               "indexedLZ4Bytes": compressed_size(stored, compression)}
    return metrics, plist(restored)


def measure(career, compression):
    active = active_ids(career)
    eligible = sorted({row["athlete"]["id"] for row in career.get("retirees", [])} - active)
    histories = career["playerHistory"]
    histories = {str(player): histories[str(player)] for player in eligible if histories.get(str(player))}
    current = {}
    for player, seasons in histories.items():
        names = [row for row in seasons if "name" in row]
        entry = {"firstYear": min(row["year"] for row in seasons),
                 "lastYear": max(row["year"] for row in seasons)}
        if names:
            entry["lastName"] = names[-1]["name"]
            if "position" in names[-1]:
                entry["lastNamedPosition"] = names[-1]["position"]
        current[player] = {**entry, "data": plist(seasons)}
    metrics, _ = compare_pages(current, plist(current), compression)
    return metrics

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("revision")
    args = parser.parse_args()
    compression = compression_functions()
    measures = {}
    for name in FIXTURES:
        path = f"UITests/Fixtures/{name}.career.lzma"
        data = subprocess.check_output(["git", "show", f"{args.revision}:{path}"])
        fixture = plistlib.loads(lzma.decompress(data))
        if fixture["version"] != 1:
            raise ValueError("Expected the bundled full-career format")
        metrics = measure(fixture["career"], compression)
        measures[name] = {"sha256": hashlib.sha256(data).hexdigest(), **metrics}
    print(json.dumps(measures, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
