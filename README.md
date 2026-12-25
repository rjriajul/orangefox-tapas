# OrangeFox for Redmi Note 12 4G (unofficial)

[OrangeFox Recovery](https://orangefox.tech) for the Redmi Note 12 4G. It is **unofficial**: the OrangeFox team did not make or check it.

**Not tested on a phone.** For a version the maintainer supports, use the [official download](https://orangefox.download/device/65a5a3287ac2a93129dc9543).

> **Never use `fastboot boot` with this recovery.** The OrangeFox maintainer warns that it will brick the phone.

## Phones

The device tree covers these phones. This repo is meant for the first row.

| Phone | Codename |
|---|---|
| Redmi Note 12 4G | tapas, topaz (NFC) |
| Redmi Note 13 4G | sapphire, sapphiren |
| Redmi 15 4G, POCO M7 4G | creek |

## Source and credits

- OrangeFox Recovery Project: [recovery](https://gitlab.com/OrangeFox/bootable/Recovery), [vendor files](https://gitlab.com/OrangeFox/vendor/recovery), [sync script](https://gitlab.com/OrangeFox/sync)
- [Device tree](https://gitlab.com/OrangeFox/device/topaz) by DarthJabba9, based on [chickendrop89's tapas tree](https://github.com/chickendrop89/orangefox_device_xiaomi_tapas)
- [TeamWin](https://twrp.me) for TWRP, and [Magisk](https://github.com/topjohnwu/Magisk) by topjohnwu

## Licence

[GPL-3.0-or-later](LICENSE), like OrangeFox. All changes to the official source are in [`patches`](patches). The source also contains parts under other licences, and closed files from Xiaomi and Qualcomm.
