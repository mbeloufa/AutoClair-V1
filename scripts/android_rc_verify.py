#!/usr/bin/env python3
"""Fail-closed checks for an Android RC archive. No extraction of untrusted ZIP paths."""
import argparse
import hashlib
import json
import re
import struct
import sys
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

PAGE = 16384
ABIS = {"arm64-v8a": 183, "x86_64": 62}
ANDROID = "{http://schemas.android.com/apk/res/android}"
PACKAGE = "fr.autoclair.autoclair_app"

def require(condition, message):
    if not condition:
        raise ValueError(message)

def elf_load_alignments(blob, abi):
    require(len(blob) >= 64 and blob[:4] == b"\x7fELF", "not ELF")
    require(blob[4] == 2 and blob[5] == 1, "expected little-endian ELF64")
    require(struct.unpack_from("<H", blob, 18)[0] == ABIS[abi], "wrong ELF machine")
    phoff = struct.unpack_from("<Q", blob, 32)[0]
    entsize, count = struct.unpack_from("<HH", blob, 54)
    require(entsize >= 56 and 0 < count < 65535, "invalid ELF program headers")
    require(phoff >= 64 and phoff + entsize * count <= len(blob), "truncated program headers")
    alignments = []
    for i in range(count):
        kind, _, offset, vaddr, _, filesz, memsz, align = struct.unpack_from("<IIQQQQQQ", blob, phoff + i * entsize)
        if kind != 1:  # PT_LOAD
            continue
        require(offset + filesz <= len(blob) and filesz <= memsz, "truncated LOAD segment")
        require(align >= PAGE and align & (align - 1) == 0, f"LOAD alignment {align}, expected >= {PAGE}")
        require(offset % PAGE == vaddr % PAGE, "LOAD offset / virtual address not 16 KiB congruent")
        alignments.append(align)
    require(alignments, "no LOAD segment")
    return alignments

def native_report(path):
    report = []
    seen = set()
    with zipfile.ZipFile(path) as archive:
        require(archive.testzip() is None, "corrupt ZIP entry")
        names = archive.namelist()
        require(len(names) == len(set(names)), "duplicate ZIP entries")
        for entry in archive.infolist():
            match = re.search(r"(?:^|/)lib/(arm64-v8a|x86_64)/([^/]+\.so)$", entry.filename)
            if not match:
                continue
            abi, library = match.groups()
            try:
                require(entry.file_size <= 256 * 1024 * 1024, "native library unusually large")
                alignment = elf_load_alignments(archive.read(entry), abi)
            except ValueError as exc:
                raise ValueError(f"{path.name}:{entry.filename}: {exc}") from exc
            seen.add((abi, library))
            report.append({"entry": entry.filename, "abi": abi, "library": library, "load_alignments": alignment})
    for abi in ABIS:
        for lib in ("libflutter.so", "libapp.so"):
            require((abi, lib) in seen, f"{path.name}: missing {abi}/{lib}")
    return sorted(report, key=lambda x: x["entry"])

def verify_manifest(path, version_name, version_code):
    root = ET.parse(path).getroot()
    require(root.tag == "manifest", "manifest root invalid")
    require(root.get("package") == PACKAGE, "application ID changed")
    require(root.get(ANDROID + "versionCode") == str(version_code), "versionCode mismatch")
    require(root.get(ANDROID + "versionName") == version_name, "versionName mismatch")
    sdk = root.find("uses-sdk")
    require(sdk is not None, "uses-sdk missing")
    minimum = int(sdk.get(ANDROID + "minSdkVersion", "0"))
    target = int(sdk.get(ANDROID + "targetSdkVersion", "0"))
    require(minimum == 24, f"minimum SDK changed: {minimum}")
    require(target == 36, f"target SDK changed: {target}")
    app = root.find("application")
    require(app is not None, "application missing")
    require(app.get(ANDROID + "debuggable", "false").lower() == "false", "release is debuggable")
    require(app.get(ANDROID + "testOnly", "false").lower() == "false", "testOnly manifest")
    return {"package": PACKAGE, "version_name": version_name, "version_code": version_code,
            "min_sdk": minimum, "target_sdk": target, "debuggable": False,
            "permissions": sorted({x.get(ANDROID + "name", "") for x in root.findall("uses-permission")})}

def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as file:
        for data in iter(lambda: file.read(1024 * 1024), b""):
            digest.update(data)
    return digest.hexdigest()

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--aab", type=Path, required=True)
    parser.add_argument("--apk", type=Path, required=True)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--bundle-config", type=Path, required=True)
    parser.add_argument("--version-name", required=True)
    parser.add_argument("--version-code", type=int, required=True)
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()
    require("PAGE_ALIGNMENT_16K" in args.bundle_config.read_text(), "bundle does not request 16 KB ZIP alignment")
    manifest = verify_manifest(args.manifest, args.version_name, args.version_code)
    aab_libs = native_report(args.aab)
    apk_libs = native_report(args.apk)
    require({(x["abi"], x["library"]) for x in aab_libs} == {(x["abi"], x["library"]) for x in apk_libs},
            "native library sets differ between AAB and APK")
    report = {"manifest": manifest, "page_alignment": PAGE,
              "aab": {"sha256": sha256(args.aab), "bytes": args.aab.stat().st_size, "native_libraries": aab_libs},
              "apk": {"sha256": sha256(args.apk), "bytes": args.apk.stat().st_size, "native_libraries": apk_libs}}
    args.report.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
    print(f"PASS: manifest; {len(aab_libs)} AAB and {len(apk_libs)} APK native libraries; 16 KB ELF alignment.")
    return 0

if __name__ == "__main__":
    try:
        sys.exit(main())
    except (ValueError, OSError, zipfile.BadZipFile, ET.ParseError, struct.error) as error:
        print(f"RC VERIFY FAILED: {error}", file=sys.stderr)
        sys.exit(1)
