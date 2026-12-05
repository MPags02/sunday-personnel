"""Measure lossless compression on real archive bytes from normal CareerDisk checkpoints."""

from ctypes import CDLL, c_char_p, c_int, c_void_p, create_string_buffer
from ctypes.util import find_library
import json
from pathlib import Path
import plistlib
import sys
from time import perf_counter
import zlib


class LZ4:
    def __init__(self):
        library = find_library("lz4")
        if library is None:
            raise RuntimeError("The standard liblz4 shared library is required.")
        self.library = CDLL(library)
        self.library.LZ4_compressBound.argtypes = [c_int]
        self.library.LZ4_compressBound.restype = c_int
        for name in ("LZ4_compress_default", "LZ4_decompress_safe"):
            function = getattr(self.library, name)
            function.argtypes = [c_char_p, c_void_p, c_int, c_int]
            function.restype = c_int

    def compress(self, data):
        bound = self.library.LZ4_compressBound(len(data))
        if bound <= 0:
            raise ValueError("Raw block exceeds the standard LZ4 limit.")
        output = create_string_buffer(bound)
        size = self.library.LZ4_compress_default(data, output, len(data), bound)
        if size <= 0:
            raise ValueError("LZ4 could not compress the block.")
        return output.raw[:size]

    def decompress(self, data, size):
        output = create_string_buffer(size)
        decoded = self.library.LZ4_decompress_safe(data, output, len(data), size)
        if decoded != size:
            raise ValueError("LZ4 returned the wrong decoded block size.")
        return output.raw


def measure(raw, encode, decode):
    start = perf_counter()
    packed = encode(raw)
    encoded_seconds = perf_counter() - start
    start = perf_counter()
    restored = decode(packed, len(raw))
    decoded_seconds = perf_counter() - start
    assert restored == raw
    return packed, {"rawBytes": len(raw), "packedBytes": len(packed),
                    "encodeSeconds": encoded_seconds, "decodeSeconds": decoded_seconds}


def compare(save):
    lz4 = LZ4()
    algorithms = {
        "lz4-raw": (lz4.compress, lz4.decompress),
        "zlib-1": (lambda data: zlib.compress(data, 1), lambda data, _: zlib.decompress(data)),
        "zlib-6": (lambda data: zlib.compress(data, 6), lambda data, _: zlib.decompress(data)),
    }
    raw = save.read_bytes()
    envelope = plistlib.loads(raw)
    candidates = {}
    if envelope.get("dynasty"):
        vault = envelope["dynasty"].get("vault")
        if vault:
            candidates["vault"] = [vault]
        candidates["playerPages"] = envelope["dynasty"]["pages"]
    candidates["wholeFile"] = [raw]
    results = {"checkpoint": int(save.parent.name), "careerBytes": len(raw), "format": envelope["version"],
               "groups": {}, "archiveOnlyEstimatedBytes": {}}
    for name, parts in candidates.items():
        combined = {}
        for codec, (encode, decode) in algorithms.items():
            sizes = []
            for part in parts:
                packed, cost = measure(part, encode, decode)
                # An uncompressible archive block can stay raw. Include the original byte count on packed blocks.
                sizes.append(dict(cost, effectiveBytes=min(len(part), len(packed) + 8)))
            combined[codec] = {field: sum(row[field] for row in sizes) for field in sizes[0]}
        results["groups"][name] = combined
    for codec in algorithms:
        saving = sum(group[codec]["rawBytes"] - group[codec]["effectiveBytes"]
                     for name, group in results["groups"].items() if name != "wholeFile")
        results["archiveOnlyEstimatedBytes"][codec] = len(raw) - saving
    return results


for argument in sys.argv[1:]:
    print(json.dumps(compare(Path(argument)), sort_keys=True), flush=True)
