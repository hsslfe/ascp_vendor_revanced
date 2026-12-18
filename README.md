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
   git clone https://github.com/pos-staging/vendor_revanced.git vendor/revanced -b 17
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

Module releases are sourced from [peternmuller/revanced-morphe-builder](https://github.com/peternmuller/revanced-morphe-builder/releases). Each module zip contains both `stock/base.apk` and `base.apk` (patched).

The repository includes a dedicated `Update/` folder (git-ignored) where downloaded module zips are stored before being processed into split parts.

### Option 1: Automatic 1-Click Script (`./update.sh`)
From the root of this repository, simply run:
```bash
./update.sh
```
**What this does:**
1. Automatically checks GitHub for the latest release from `peternmuller/revanced-morphe-builder`.
2. Downloads the 2 updated module `.zip` files (YouTube & YouTube Music) into `Update/`.
3. Extracts both stock and patched APKs into `common/product/...`.
4. Extracts native `arm64-v8a` libraries.
5. Runs `./split-apk.sh` to generate 20MB `.part*` files.
6. Cleans up raw APKs and updates `version.json`.
7. Preserves the downloaded `.zip` files in `Update/` for your reference or manual phone flashing (ignored by Git).

*To use zips already placed in `Update/` without re-downloading:*
```bash
./update.sh --local
```

### Option 2: Automatic GitHub Actions Bot
This repository includes a GitHub Actions workflow (`.github/workflows/update-revanced.yml`):
- **Schedule:** Checks upstream releases automatically every Sunday at 03:00 UTC.
- **Manual Trigger:** Go to **Actions** $\rightarrow$ **Auto-update ReVanced Prebuilts** $\rightarrow$ **Run workflow**.
- When a new version is detected, the bot downloads the zips, extracts both stock and patched APKs, splits them, and commits directly.

### Option 3: Manual Extraction & Split
1. Place the 2 module `.zip` files into `Update/`.
2. Extract `stock/base.apk` and `base.apk` into their target paths.
3. Run `./split-apk.sh`.
4. Remove raw `.apk` files:
   ```bash
   find common -type f -name "*.apk" -delete
   ```
5. Commit the new `.part*` files.

---

## Acknowledgements

- [peternmuller/revanced-morphe-builder](https://github.com/peternmuller/revanced-morphe-builder)
- [j-hc/revanced-magisk-module](https://github.com/j-hc/revanced-magisk-module)
- [ReVanced Team](https://revanced.app)
