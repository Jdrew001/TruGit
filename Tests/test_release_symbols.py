"""Run from the repository root with python3 -B -m unittest Tests.test_release_symbols."""
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from Release import publish, symbolicate


class PrivateSymbolsTest(unittest.TestCase):
    def test_universal_symbols_preserved_and_verified(self):
        with tempfile.TemporaryDirectory() as work:
            root = Path(work)
            archive = root / "TruGit.xcarchive"
            app = root / "TruGit.app"
            executable = app / "Contents/MacOS/TruGit"
            executable.parent.mkdir(parents=True)
            symbols = archive / "dSYMs/TruGit.app.dSYM"
            symbols.parent.mkdir(parents=True)
            source = root / "probe.c"
            source.write_text("int main(void) { return 0; }\n")
            build = ["xcrun", "clang", "-arch", "arm64", "-arch", "x86_64", "-g", source, "-o", executable]
            subprocess.run(build, check=True)
            executable.with_suffix(".dSYM").rename(symbols)
            with patch.object(publish, "STATE", root / "private"):
                publish.retain_symbols(archive, app, "v1.0.0", 1)
                publish.retain_symbols(archive, app, "v1.0.0", 1)
                folder = root / "private/Symbols/v1.0.0-1"
                self.assertEqual(folder.stat().st_mode & 0o777, 0o700)
                saved, = folder.glob("*.dSYM")
                self.assertEqual(publish.binary_uuids(saved), publish.binary_uuids(executable))
                for arch in ["arm64", "x86_64"]:
                    debug = publish.output("xcrun", "dwarfdump", "--arch", arch, "--debug-info", saved)
                    self.assertIn("DW_TAG_subprogram", debug)
                    uuid = publish.binary_uuids(saved)[arch]
                    names = publish.output("xcrun", "nm", "-arch", arch, executable)
                    main = next(line for line in names.splitlines() if line.endswith(" T _main"))
                    offset = hex(int(main.split()[0], 16) - 0x100000000)
                    header = f"macOS 14.0 · {arch}\n"
                    crash = header + f"0  [1] + {offset}\n[1] TruGit  0x100000000  {uuid}"
                    hang = header + f"TruGit · {uuid} · base 0x100000000\nTruGit + {offset}"
                    with patch.object(symbolicate, "SYMBOLS", root / "private/Symbols"):
                        for report in (crash, hang):
                            self.assertIn("probe.c:1", symbolicate.resolve(report))

                source.write_text("int main(void) { return 1; }\n")
                subprocess.run(build, check=True)
                with self.assertRaisesRegex(ValueError, "does not match"):
                    symbolicate.resolve(hang, executable.with_suffix(".dSYM"))
                with self.assertRaisesRegex(ValueError, "does not match"):
                    publish.retain_symbols(archive, app, "v1.0.0", 1)
                self.assertEqual(list(folder.glob("*.dSYM")), [saved])
