# /// script
# requires-python = ">=3.10"
# dependencies = ["lz4"]
# ///
"""Compare two OrangeFox zips: uv run tools/compare.py OLD.zip NEW.zip

Reads the files only. It cannot tell whether a recovery starts on a phone.
SPDX-License-Identifier: GPL-3.0-or-later
"""

import hashlib
import re
import struct
import sys
import zipfile

import lz4.block

PARTITION_SIZE = 104857600  # BOARD_RECOVERYIMAGE_PARTITION_SIZE in the device tree
PROPS = re.compile(
    r"^(ro\.(build|system\.build|vendor\.build)\.(version\.(release|sdk|security_patch)|security_patch|type|date)"
    r"|ro\.build\.fox\w*|ro\.board\.first_api_level|ro\.product\.first_api_level"
    r"|ro\.crypto\.\S+|fbe\.\S+|vendor\.gatekeeper\S+)="
)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def unpack_lz4_legacy(data):
    if data[:4] != b"\x02\x21\x4c\x18":
        sys.exit("ramdisk is not in lz4 legacy format")
    out, pos = [], 4
    while pos + 4 <= len(data):
        size = struct.unpack_from("<I", data, pos)[0]
        pos += 4
        if size == 0x184C2102:
            continue
        if size == 0:
            break
        out.append(lz4.block.decompress(data[pos : pos + size], uncompressed_size=8 << 20))
        pos += size
    return b"".join(out)


def read_cpio(data):
    """Return {name: (mode, content)}."""
    files, pos = {}, 0
    while data[pos : pos + 6] == b"070701":
        field = [int(data[pos + 6 + 8 * i : pos + 14 + 8 * i], 16) for i in range(13)]
        name = data[pos + 110 : pos + 110 + field[11] - 1].decode()
        start = (pos + 110 + field[11] + 3) & ~3
        pos = (start + field[6] + 3) & ~3
        if name == "TRAILER!!!":
            break
        files[name] = (field[1], data[start : start + field[6]])
    return files


def os_version(value):
    version, patch = value >> 11, value & 0x7FF
    return f"{version >> 14}.{version >> 7 & 127}.{version & 127} / {2000 + (patch >> 4)}-{patch & 15:02d}"


def load(path):
    archive = zipfile.ZipFile(path)
    image = archive.read("recovery.img")
    kernel, ramdisk, version, header = struct.unpack_from("<4I", image, 8)
    page = 4096
    files = read_cpio(unpack_lz4_legacy(image[page : page + ramdisk]))
    code = b"".join(content for name, (mode, content) in files.items() if name.startswith(("system/bin/recovery", "system/lib64/libvold")))
    facts = {
        "zip size": len(open(path, "rb").read()),
        "recovery.img size": len(image),
        "fits the partition": len(image) <= PARTITION_SIZE,
        "magic": image[:8].decode(),
        "header version": struct.unpack_from("<I", image, 40)[0],
        "header size": header,
        "header OS version / patch": os_version(version),
        "kernel size": kernel,
        "ramdisk size (lz4)": ramdisk,
        "free for ramdisk": PARTITION_SIZE - page - ramdisk,
        "command line": image[44 : 44 + 1536].rstrip(b"\0").decode(),
        "AVB footer": image[-64:-60] == b"AVBf",
        "files in ramdisk": len(files),
        "PIN format v4 code": b"spblob v%u" in code,
        "PIN format v3 code": b"spblob v2 / v3" in code or b"spblob v%u" in code,
    }
    if facts["AVB footer"]:
        offset, size = struct.unpack_from(">QQ", image, len(image) - 64 + 20)
        vbmeta = image[offset : offset + size]
        facts["AVB algorithm"] = struct.unpack_from(">I", vbmeta, 28)[0]
        facts["AVB rollback index"] = struct.unpack_from(">Q", vbmeta, 112)[0]
        facts["AVB flags"] = struct.unpack_from(">I", vbmeta, 120)[0]
    props = {}
    for line in files["prop.default"][1].decode().splitlines():
        if PROPS.match(line):
            key, value = line.split("=", 1)
            props[key] = value
    return archive, files, facts, props


def show(title, old, new):
    print(f"\n## {title}\n")
    for key in dict.fromkeys([*old, *new]):
        a, b = old.get(key, "-"), new.get(key, "-")
        print(f"{'  ' if a == b else '* '}{key}: {a}" + ("" if a == b else f"  ->  {b}"))


def show_files(title, old, new):
    print(f"\n## {title}\n")
    added = sorted(new.keys() - old.keys())
    removed = sorted(old.keys() - new.keys())
    changed = sorted(name for name in old.keys() & new.keys() if old[name] != new[name])
    print(f"same: {len(old.keys() & new.keys()) - len(changed)}, changed: {len(changed)}, added: {len(added)}, removed: {len(removed)}")
    for name in added:
        print(f"+ {name} ({len(new[name][1])})")
    for name in removed:
        print(f"- {name} ({len(old[name][1])})")
    for name in changed:
        mode = "" if old[name][0] == new[name][0] else f" mode {old[name][0]:o} -> {new[name][0]:o}"
        print(f"* {name} ({len(old[name][1])} -> {len(new[name][1])}){mode}")


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    sys.stdout.reconfigure(encoding="utf-8", newline="\n")
    (zip_a, files_a, facts_a, props_a), (zip_b, files_b, facts_b, props_b) = map(load, sys.argv[1:])
    show("Image", facts_a, facts_b)
    show("Properties", props_a, props_b)

    modules = lambda files: {n: f for n, f in files.items() if n.endswith(".ko")}
    show_files("Kernel modules", modules(files_a), modules(files_b))

    crypto = ("system/etc/recovery.fstab", "system/etc/twrp.flags")
    print("\n## Encryption settings\n")
    for name in crypto:
        print(f"{name}: {'same' if files_a[name] == files_b[name] else 'DIFFERENT'}")
    vendor = lambda files: {n: f for n, f in files.items() if n.startswith("vendor/") and not n.endswith(".ko")}
    show_files("Vendor files (key services)", vendor(files_a), vendor(files_b))

    rest = lambda files: {n: f for n, f in files.items() if not n.startswith("vendor/") and not n.endswith(".ko")}
    show_files("Other ramdisk files", rest(files_a), rest(files_b))

    entries = lambda archive: {n: (0, archive.read(n)) for n in archive.namelist() if n != "recovery.img"}
    show_files("Zip files", entries(zip_a), entries(zip_b))


main()
