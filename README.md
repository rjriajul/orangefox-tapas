# OrangeFox for Redmi Note 12 4G (unofficial build)

This repo builds [OrangeFox Recovery](https://orangefox.tech) from its public source for the Redmi Note 12 4G. It is **unofficial**: the OrangeFox team did not make or check these files.

**Not tested on a phone.** For a build the maintainer supports, use the [official download](https://orangefox.download/device/65a5a3287ac2a93129dc9543).

> **Never use `fastboot boot` with this recovery.** The OrangeFox maintainer warns that it will brick the phone.

## Phones

The device tree covers these phones. The builds here are meant for the first row.

| Phone | Codename |
|---|---|
| Redmi Note 12 4G | tapas, topaz (NFC) |
| Redmi Note 13 4G | sapphire, sapphiren |
| Redmi 15 4G, POCO M7 4G | creek |

## Two versions

| Version | Source |
|---|---|
| `baseline` | Official source, unchanged |
| `patched` | Official source plus the files in [`patches`](patches) |

Each patch says why it is there and links to its source.

## Build

**On GitHub:** Actions > Build OrangeFox > Run workflow, then pick a version. The files appear at the bottom of the finished run.

**On your own server:** x86-64 Ubuntu with 16 GB RAM plus swap, and 60 GB free disk. Install the packages listed in [`build.yml`](.github/workflows/build.yml) and Java, then run:

```bash
./build.sh baseline
```

Every build comes with:

| File | Contents |
|---|---|
| `OrangeFox-*.zip` | The installer, flashed from recovery |
| `recovery.img` | The recovery image, the same one as in the zip |
| `SHA256SUMS` | Checksums |
| `source-commits.txt` | The exact commit of every source repo used |
| `build-info.txt` | Version, patches and Magisk file |

`uv run tools/compare.py OLD.zip NEW.zip` lists the differences between two OrangeFox zips.

## Source and credits

- OrangeFox Recovery Project: [recovery](https://gitlab.com/OrangeFox/bootable/Recovery), [build files](https://gitlab.com/OrangeFox/vendor/recovery), [sync script](https://gitlab.com/OrangeFox/sync)
- [Device tree](https://gitlab.com/OrangeFox/device/topaz) by DarthJabba9, based on [chickendrop89's tapas tree](https://github.com/chickendrop89/orangefox_device_xiaomi_tapas)
- [TeamWin](https://twrp.me) for TWRP, and [Magisk](https://github.com/topjohnwu/Magisk) by topjohnwu

## Licence

[GPL-3.0-or-later](LICENSE), like OrangeFox. All changes to the official source are in [`patches`](patches). The source also contains parts under other licences, and closed files from Xiaomi and Qualcomm.
