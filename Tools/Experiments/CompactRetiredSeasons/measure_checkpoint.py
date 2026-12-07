"""Measure the indexed retired history against a checkpoint from CareerDisk."""

import argparse
import ctypes
from hashlib import sha256
import json
from pathlib import Path
import plistlib

from compare import LZ4_RAW, compare_pages, compression_functions


def checksum(data):
    value = 14695981039346656037
    for byte in data:
        value = ((value ^ byte) * 1099511628211) & 0xFFFFFFFFFFFFFFFF
    return value


def open_page(page, compression):
    payload = page["payload"]
    if checksum(payload) != page["checksum"]:
        raise ValueError("The released player history checksum did not match")
    size = page.get("expandedSize")
    if size is None:
        return payload
    if not len(payload) < size <= min(128 * 1024 * 1024, len(payload) * 255):
        raise ValueError("Invalid decoded player history size")
    _, decode = compression
    restored = ctypes.create_string_buffer(size)
    expanded = decode(restored, size, payload, len(payload), None, LZ4_RAW)
    if expanded != size:
        raise ValueError("The released player history did not expand exactly")
    return restored.raw


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("career", type=Path)
    parser.add_argument("age", type=int)
    parser.add_argument("restored", type=Path)
    args = parser.parse_args()

    checkpoint = args.career.read_bytes()
    envelope = plistlib.loads(checkpoint)
    version = envelope["version"]
    if version not in range(4, 9):
        raise ValueError("Expected a released packed career")
    page = envelope["dynasty"]["retiredHistory"]
    compression = compression_functions()
    original = open_page(page, compression)
    metrics, restored = compare_pages(plistlib.loads(original), original, compression)
    if metrics["currentRawBytes"] != len(original):
        raise ValueError("The reported raw size differs from the released archive")
    args.restored.write_bytes(restored)
    print(json.dumps({
        **metrics, "age": args.age, "version": version,
        "careerBytes": len(checkpoint), "careerSHA256": sha256(checkpoint).hexdigest(),
        "releasedRetiredPageBytes": len(page["payload"]),
    }, sort_keys=True))


if __name__ == "__main__":
    main()
