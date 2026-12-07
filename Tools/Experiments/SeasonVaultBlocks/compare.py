"""Measure raw LZ4 blocks across the current season-vault compression boundary."""
import argparse
import hashlib
import json
import lzma
from pathlib import Path
import plistlib
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "CompactLeagueGameLogs"))
from compare import FIXTURES, apple_lz4, compression_functions, plist


MIB = 1024 * 1024
SINGLE_BLOCK_LIMIT = 128 * MIB
BLOCK_SIZES = (1 * MIB, 4 * MIB, 16 * MIB)
# Model two four-byte lengths and one eight-byte checksum for each independent block.
FRAMING_BYTES = 16


def make_sample(revision):
    pages, sources = [], []
    for name in FIXTURES:
        fixture = f"UITests/Fixtures/{name}.career.lzma"
        raw = subprocess.check_output(["git", "show", f"{revision}:{fixture}"])
        saved = plistlib.loads(lzma.decompress(raw))
        if saved["version"] != 1:
            raise ValueError(f"Expected a bundled version-one career: {name}")
        career = saved["career"]
        selected = {
            "film": [entry for entry in career.get("filmArchive", []) if entry["year"] < career["year"]],
            "playoffBooks": career.get("otherPlayoffBooks", []),
            "leagueGames": career["leagueGameSeasons"],
            "transactions": career.get("market", {}).get("transactionSeasons", {}),
            "injuries": career.get("injuriesByPlayer", {}),
            "retirees": career.get("retirees", []),
            "draftClasses": career.get("draftArchive", {}),
        }
        page = plist(selected)
        if not selected["film"] or not selected["leagueGames"]:
            raise ValueError(f"Missing archived sections in {name}")
        pages.append(page)
        sources.append({"fixture": name, "fixtureSHA256": hashlib.sha256(raw).hexdigest(), "sampleBytes": len(page)})
    return pages, sources


def blocks(pages, length, block_size):
    if not pages or any(not page for page in pages):
        raise ValueError("Empty archive sample")
    page, offset, remaining = 0, 0, length
    while remaining:
        target = min(remaining, block_size)
        block = bytearray()
        while len(block) < target:
            take = min(target - len(block), len(pages[page]) - offset)
            block += memoryview(pages[page])[offset:offset + take]
            offset += take
            if offset == len(pages[page]):
                page = (page + 1) % len(pages)
                offset = 0
        remaining -= len(block)
        yield bytes(block)


def measure(pages, length, block_size, compression):
    digest = hashlib.sha256()
    actual_bytes, stored, count, raw = 0, 0, 0, 0
    for block in blocks(pages, length, block_size):
        restored, size = apple_lz4(block, compression)
        digest.update(restored)
        actual_bytes += len(restored)
        stored += size
        count += 1
        raw += int(size == len(block))
    if actual_bytes != length:
        raise ValueError("The restored stream changed length")
    return {"blockBytes": block_size, "blocks": count, "rawBlocks": raw, "storedBytes": stored,
            "withFramingBytes": stored + count * FRAMING_BYTES, "restoredSHA256": digest.hexdigest()}


def main():
    arguments = argparse.ArgumentParser(description=__doc__)
    arguments.add_argument("revision")
    args = arguments.parse_args()
    pages, sources = make_sample(args.revision)
    compressor = compression_functions()
    comparisons = []
    for length in (76_048_691, SINGLE_BLOCK_LIMIT, SINGLE_BLOCK_LIMIT + 1):
        # The digest checks the same source stream with boundaries unrelated to any candidate.
        expected = hashlib.sha256()
        for block in blocks(pages, length, 277_777):
            expected.update(block)
        observed = [measure(pages, length, block_size, compressor) for block_size in BLOCK_SIZES]
        if any(row["restoredSHA256"] != expected.hexdigest() for row in observed):
            raise ValueError("An independent block sequence changed the original bytes")
        comparisons.append({"expandedBytes": length, "currentRawFallback": length > SINGLE_BLOCK_LIMIT,
                            "restoredSHA256": expected.hexdigest(), "layouts": observed})
    print(json.dumps({"revision": args.revision, "sources": sources, "comparisons": comparisons}, indent=2))


if __name__ == "__main__":
    main()
