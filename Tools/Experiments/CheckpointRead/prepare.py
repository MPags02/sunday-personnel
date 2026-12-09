"""Build a mapped-read comparison without changing the product checkout."""
from pathlib import Path
import sys


def replace_one(text, old, new):
    if text.count(old) != 1:
        raise ValueError(f"Expected one benchmark anchor {old!r}")
    return text.replace(old, new, 1)


def main():
    mode, target = sys.argv[1:]
    path = Path(target)
    source = path.read_text()
    if mode == "reader":
        old = "            let data = try Data(contentsOf: url(id, suffix))"
        new = "            let data = try Data(contentsOf: url(id, suffix), options: .mappedIfSafe)"
        updated = replace_one(source, old, new)
        if replace_one(updated, new, old) != source:
            raise ValueError("Mapped trial changed more than the checkpoint read")
    elif mode == "driver":
        updated = replace_one(source, 'case "compare":\n', '''case "verify-fallback":
    precondition(arguments.count == 4)
    let expected = try load(arguments[2])
    let recovered = try CareerDisk(directory: folder(arguments[3])).resume(id)
    precondition(recovered.notice?.hasPrefix("Resumed the previous save.") == true)
    precondition(recovered.career == expected)
    print("Recovered the exact preceding career from its backup.")

case "compare":
''')
    else:
        raise ValueError(f"Unknown target {mode!r}")
    path.write_text(updated)


if __name__ == "__main__":
    main()
