"""Resolve TruGit frames from a copied hang or crash report on the build Mac."""
import argparse
from pathlib import Path
import re
import subprocess
import sys
from uuid import UUID

SYMBOLS = Path.home() / "Library/Application Support/TruGit/Release/Symbols"


def resolve(report, symbols=None):
    architecture = re.search(r"^macOS .* · (ARM-64|arm64|X86-64|x86_64)$", report, re.M)
    if not architecture:
        raise ValueError("Missing CPU architecture")
    arch = "arm64" if architecture[1] in ("ARM-64", "arm64") else "x86_64"
    image = re.search(r"^TruGit · ([\dA-Fa-f-]+) · base (0x[\da-f]+)$", report, re.M)
    if image:
        uuid, base = image.groups()
        frame = re.compile(r"^TruGit \+ (0x[\da-f]+).*$", re.M)
    else:
        image = re.search(r"^\[(\d+)\] TruGit  (0x[\da-f]+)  ([\dA-Fa-f-]+)$", report, re.M)
        if not image:
            raise ValueError("Missing TruGit release image")
        index, base, uuid = image.groups()
        frame = re.compile(r"^\d+  \[" + index + r"\] \+ (0x[\da-f]+)$", re.M)
    uuid = str(UUID(uuid)).upper()
    if symbols is None:
        symbols = next(SYMBOLS.glob(f"*/*{uuid}*.dSYM"), None)
    if not symbols:
        raise ValueError(f"No saved dSYM for {uuid}. Supply the matching bundle with --symbols.")
    binary = symbols / "Contents/Resources/DWARF/TruGit"
    ids = subprocess.check_output(["xcrun", "dwarfdump", "--uuid", binary], text=True)
    if f"UUID: {uuid} ({arch})" not in ids:
        raise ValueError(f"The dSYM does not match the {arch} image {uuid}")
    offsets = list(dict.fromkeys(frame.findall(report)))
    if not offsets:
        raise ValueError("No TruGit frames were captured")
    addresses = [hex(int(base, 16) + int(offset, 16)) for offset in offsets]
    names = subprocess.check_output(["xcrun", "atos", "-arch", arch, "-o", binary, "-l", base, *addresses],
                                    text=True).splitlines()
    if len(names) != len(offsets):
        raise ValueError("Unexpected number of results from atos")
    resolved = dict(zip(offsets, names))
    return frame.sub(lambda match: match[0] + "  →  " + resolved[match[1]], report)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", nargs="?", type=argparse.FileType("r"), default=sys.stdin)
    parser.add_argument("--symbols", type=Path, help="Path to a matching TruGit.app.dSYM")
    args = parser.parse_args()
    try:
        print(resolve(args.report.read(), args.symbols))
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.error(str(error))
