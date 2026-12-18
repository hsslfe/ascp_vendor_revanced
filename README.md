# ReVanced Prebuilts

This repository contains prebuilt APKs and integration scripts for ReVanced and ReVanced Extended (Morphe) apps (YouTube and YouTube Music) in custom Android ROMs.

---

## How It Works

1. **System Integration:**
   - Official stock apps are installed into `/product/app/`.
   - Patched ReVanced APKs are placed into `/product/etc/rv/`.
   - At boot, if `persist.sys.revan.mod=true`, `init.rv.rc` bind-mounts the patched APK directly over the stock app, enabling full rootless/integrated ReVanced functionality without breaking Play Store signatures.

2. **Split APK Storage:**
   - GitHub limits individual file sizes to 100MB.
   - APKs are stored as split 20MB `.part*` files (`com.google.android.youtube.apk.part000`, etc.).
   - When building the ROM, `source build/envsetup.sh` automatically invokes `vendorsetup.sh`, which merges the parts back into full APKs and extracts the required `arm64-v8a` native libraries.

---

## ROM Tree Setup

1. **Clone under `vendor/revanced`:**
   ```bash
   git clone -b 17.2 --depth=1 https://github.com/hsslfe/lunaris_vendor_revanced.git vendor/revanced
   ```

2. **Inherit in your device or vendor makefile:**
   ```make
   $(call inherit-product, vendor/revanced/products/revanced.mk)
   ```

3. **Required ROM Commits (Optional but recommended):**
   - [fwb: disable auto-updates for revanced apps](https://github.com/PixelLineage/frameworks_base/commit/bc71449a25b6b0d16d2b4e611cdc9939bd89bb54)
   - [settings: allow disabling rom-side revanced apps](https://github.com/PixelLineage/packages_apps_Settings/commit/38def62c73e175bf65708137c3e9e281c476ba84)

---

## Repository Structure & File Targets

| Application | Type | Repository Path |
| :--- | :--- | :--- |
| **YouTube** | **Stock** | `common/product/app/YouTube/com.google.android.youtube.apk` |
| **YouTube** | **Patched** | `common/product/etc/rv/YTPatched.apk` |
| **YT Music** | **Stock** | `common/product/app/YTMusic/com.google.android.apps.youtube.music.apk` |
| **YT Music** | **Patched** | `common/product/etc/rv/YTMusicPatched.apk` |

---

## Updating Prebuilts

Run from this directory on Linux with Bash, curl, flock and Python 3.11+.

    bash update.sh

Choose **1** for Anddea, **2** for Morphe, or **0** to cancel.
The menu shows the latest complete stable release for each variant, its UTC
publication date, patch version when available, and both application versions.
An unavailable variant cannot be selected. Use `bash update.sh --list` to
inspect the menu without downloading modules.

Both ZIPs come from the same [builder release](https://github.com/peternmuller/revanced-morphe-builder/releases).
Online downloads are checked against GitHub SHA-256 digests. Stock and patched
APKs are checked and split into 20 MiB parts before replacing the prebuilts.
Run before sourcing the ROM build environment. Do not update during a build.

For trusted local ZIPs use `bash update.sh --local` with one matching pair in
`Update/`, or pass the two ZIP paths directly. Local files have no online
digest verification. No scheduled updater or automatic Git push is enabled.

## Acknowledgements
- [peternmuller/revanced-morphe-builder](https://github.com/peternmuller/revanced-morphe-builder)
- [j-hc/revanced-magisk-module](https://github.com/j-hc/revanced-magisk-module)
- [ReVanced Team](https://revanced.app)
