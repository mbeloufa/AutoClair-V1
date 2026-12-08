#!/usr/bin/env python3
"""Positive and adversarial tests of the exact verifier used by the RC pipeline."""
import struct
import tempfile
import unittest
import zipfile
from pathlib import Path
from android_rc_verify import elf_load_alignments, native_report, verify_manifest

def elf(machine=183, align=16384, offset=0, vaddr=0, filesz=120, memsz=120):
    result = bytearray(120)
    result[:16] = b"\x7fELF\x02\x01\x01" + bytes(9)
    struct.pack_into("<H", result, 18, machine)
    struct.pack_into("<Q", result, 32, 64)
    struct.pack_into("<HH", result, 54, 56, 1)
    struct.pack_into("<IIQQQQQQ", result, 64, 1, 5, offset, vaddr, 0, filesz, memsz, align)
    return bytes(result)

def manifest(target="36", debug="false", version="4", package="fr.autoclair.autoclair_app"):
    return f'''<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="{package}" android:versionCode="{version}" android:versionName="1.0.0">
    <uses-sdk android:minSdkVersion="24" android:targetSdkVersion="{target}"/>
    <application android:debuggable="{debug}"/>
    </manifest>'''

class Verification(unittest.TestCase):
    def test_alignment_positive(self):
        self.assertEqual(elf_load_alignments(elf(), "arm64-v8a"), [16384])
        self.assertEqual(elf_load_alignments(elf(machine=62, align=65536), "x86_64"), [65536])

    def test_4kb_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "alignment"):
            elf_load_alignments(elf(align=4096), "arm64-v8a")

    def test_wrong_abi_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "machine"):
            elf_load_alignments(elf(machine=62), "arm64-v8a")

    def test_incongruent_mapping_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "congruent"):
            elf_load_alignments(elf(vaddr=4096), "arm64-v8a")

    def test_truncated_elf_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "truncated"):
            elf_load_alignments(elf()[:100], "arm64-v8a")

    def test_all_required_libraries(self):
        with tempfile.TemporaryDirectory() as tmp:
            archive = Path(tmp) / "app.aab"
            with zipfile.ZipFile(archive, "w") as out:
                for abi, machine in [("arm64-v8a", 183), ("x86_64", 62)]:
                    for lib in ["libapp.so", "libflutter.so"]:
                        out.writestr(f"base/lib/{abi}/{lib}", elf(machine=machine))
            self.assertEqual(len(native_report(archive)), 4)

    def test_missing_architecture_is_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            archive = Path(tmp) / "app.aab"
            with zipfile.ZipFile(archive, "w") as out:
                out.writestr("base/lib/arm64-v8a/libapp.so", elf())
                out.writestr("base/lib/arm64-v8a/libflutter.so", elf())
            with self.assertRaisesRegex(ValueError, "missing x86_64"):
                native_report(archive)

    def test_manifest_contract(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "manifest.xml"
            p.write_text(manifest())
            self.assertEqual(verify_manifest(p, "1.0.0", 4)["target_sdk"], 36)
            for value, error in [(manifest(debug="true"), "debuggable"),
                                 (manifest(target="35"), "target SDK"),
                                 (manifest(version="3"), "versionCode"),
                                 (manifest(package="other"), "application ID")]:
                p.write_text(value)
                with self.assertRaisesRegex(ValueError, error):
                    verify_manifest(p, "1.0.0", 4)

if __name__ == "__main__":
    unittest.main()
