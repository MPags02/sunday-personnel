"""Compare lossless encodings of the completed league game-log section."""
import argparse
import ctypes
import io
import json
import lzma
import plistlib
import subprocess
from itertools import chain


FIXTURES = ("review-731", "week2-918", "week1-650", "week1-72431")
LZ4_RAW = 0x101


def plist(value, sort_keys=False):
    return plistlib.dumps(value, fmt=plistlib.FMT_BINARY, sort_keys=sort_keys)


def compression_functions():
    library = ctypes.CDLL("/usr/lib/libcompression.dylib")
    encode = library.compression_encode_buffer
    encode.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_char_p,
                       ctypes.c_size_t, ctypes.c_void_p, ctypes.c_int]
    decode = library.compression_decode_buffer
    decode.argtypes = encode.argtypes
    encode.restype = decode.restype = ctypes.c_size_t
    return encode, decode


def apple_lz4(raw, compression):
    encode, decode = compression
    if len(raw) < 4096:
        return raw, len(raw)
    destination = ctypes.create_string_buffer(len(raw) - 16)
    used = encode(destination, len(destination), raw, len(raw), None, LZ4_RAW)
    if not used:
        return raw, len(raw)
    restored = ctypes.create_string_buffer(len(raw))
    expanded = decode(restored, len(restored), destination.raw[:used], used, None, LZ4_RAW)
    if expanded != len(raw) or restored.raw != raw:
        raise ValueError("LZ4 round trip changed the section")
    return restored.raw, used


def write_uint(output, count):
    while count >= 128:
        output.append((count & 127) | 128)
        count >>= 7
    output.append(count)


def read_uint(stream):
    size = 0
    for shift in range(0, 70, 7):
        byte = stream.read(1)
        if not byte:
            raise ValueError("Truncated stat stream")
        size |= (byte[0] & 127) << shift
        if byte[0] < 128:
            return size
    raise ValueError("Stat stream integer is too large")


def encode_counts(counts, stat_indices, player_indices):
    output = bytearray()
    write_uint(output, len(counts))
    for stat, entries in sorted(counts.items()):
        write_uint(output, stat_indices[stat])
        write_uint(output, len(entries))
        ordered = sorted((player_indices[player], value) for player, value in entries.items())
        previous = 0
        for player, value in ordered:
            write_uint(output, player - previous)
            write_uint(output, 2 * value if value >= 0 else -2 * value - 1)
            previous = player
    return bytes(output)


def decode_counts(encoded, stats, players):
    stream = io.BytesIO(encoded)
    counts = {}
    for _ in range(read_uint(stream)):
        stat = stats[read_uint(stream)]
        entries = {}
        player = 0
        for _ in range(read_uint(stream)):
            player += read_uint(stream)
            raw_value = read_uint(stream)
            entries[players[player]] = raw_value // 2 if raw_value % 2 == 0 else -(raw_value // 2) - 1
        counts[stat] = entries
    if stream.read(1):
        raise ValueError("Trailing bytes in stat stream")
    return counts


def measures(archive, compression):
    variants = {layout: {} for layout in ("current", "reencoded_plist", "canonical_plist", "indexed_stat_stream")}
    formats = {layout: 0 for layout in variants}
    games = entries = negative_entries = 0
    originals = {}
    for year, page in archive.items():
        original = plistlib.loads(page["data"])
        if len(original) != page["count"]:
            raise ValueError(f"Game count mismatch in {year}")
        games += len(original)
        count_dicts = [plistlib.loads(game["counts"]) for game in original]
        originals[year] = (original, count_dicts)
        stats = sorted(set(chain.from_iterable(count_dicts)))
        stat_indices = {stat: index for index, stat in enumerate(stats)}
        canonical, compact = [], []
        for game, counts in zip(original, count_dicts):
            players = [str(player) for player in game["awayPlayers"] + game["homePlayers"]]
            player_indices = {player: index for index, player in enumerate(players)}
            if len(player_indices) != len(players):
                raise ValueError(f"Duplicate roster player in fixture {game['fixture']}")
            current_bytes = game["counts"]
            canonical_bytes = plist(counts, sort_keys=True)
            compact_bytes = encode_counts(counts, stat_indices, player_indices)
            if plistlib.loads(canonical_bytes) != counts or decode_counts(compact_bytes, stats, players) != counts:
                raise ValueError(f"Count round trip changed fixture {game['fixture']}")
            entries += sum(map(len, counts.values()))
            negative_entries += sum(value < 0 for stat in counts.values() for value in stat.values())
            for key, data in (("current", current_bytes), ("reencoded_plist", current_bytes),
                              ("canonical_plist", canonical_bytes),
                              ("indexed_stat_stream", compact_bytes)):
                formats[key] += len(data)
            canonical.append({**game, "counts": canonical_bytes})
            compact.append({**game, "counts": compact_bytes})
        variants["current"][year] = page
        variants["reencoded_plist"][year] = {**page, "data": plist(original)}
        variants["canonical_plist"][year] = {**page, "data": plist(canonical)}
        variants["indexed_stat_stream"][year] = {**page, "data": plist(compact), "stats": stats}
    sizes = {}
    for mode, pages in variants.items():
        raw, size = apple_lz4(plist({"leagueGames": pages}), compression)
        restored = plistlib.loads(raw)["leagueGames"]
        if restored.keys() != archive.keys():
            raise ValueError("Archive years changed")
        for year, page in restored.items():
            source, source_counts = originals[year]
            games_after = plistlib.loads(page["data"])
            if len(games_after) != page["count"] or len(games_after) != len(source):
                raise ValueError(f"Game count changed in {year}")
            for before, after, counts in zip(source, games_after, source_counts):
                data = after["counts"]
                if mode == "indexed_stat_stream":
                    players = [str(player) for player in after["awayPlayers"] + after["homePlayers"]]
                    decoded = decode_counts(data, page["stats"], players)
                else:
                    decoded = plistlib.loads(data)
                if decoded != counts or {**after, "counts": before["counts"]} != before:
                    raise ValueError(f"Archive round trip changed fixture {before['fixture']}")
        sizes[mode] = {"counts_bytes": formats[mode], "section_lz4_bytes": size}
    return {"seasons": len(archive), "games": games, "stat_entries": entries,
            "negative_stat_entries": negative_entries, "formats": sizes}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("revision")
    args = parser.parse_args()
    compression = compression_functions()
    rows = []
    for name in FIXTURES:
        archive_data = subprocess.check_output(
            ["git", "show", f"{args.revision}:UITests/Fixtures/{name}.career.lzma"]
        )
        save = plistlib.loads(lzma.decompress(archive_data))
        if save["version"] != 1 or not save["career"]["leagueGameSeasons"]:
            raise ValueError(f"Expected a bundled version-one save with completed logs: {name}")
        row = measures(save["career"]["leagueGameSeasons"], compression)
        rows.append({"fixture": name, **row})
    print(json.dumps({"revision": args.revision, "fixtures": rows}, indent=2))


if __name__ == "__main__":
    main()
