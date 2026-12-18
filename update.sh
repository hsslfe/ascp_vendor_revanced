#!/usr/bin/env bash
set -e

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$REPO_ROOT"

UPDATE_DIR="$REPO_ROOT/Update"
PRODUCT_APP="common/product/app"
PRODUCT_RV="common/product/etc/rv"
BUILDER_REPO="peternmuller/revanced-morphe-builder"

mkdir -p "$UPDATE_DIR"

echo "=========================================================="
echo "          ReVanced Prebuilts Updater Script               "
echo "=========================================================="

# Check if user specified --local or provided manual arguments
USE_LOCAL=false
if [ "$1" = "--local" ] || [ "$1" = "-l" ]; then
    USE_LOCAL=true
elif [ -n "$1" ] && [ -n "$2" ]; then
    echo "[*] Copying provided files to $UPDATE_DIR..."
    cp "$1" "$UPDATE_DIR/"
    cp "$2" "$UPDATE_DIR/"
    USE_LOCAL=true
fi

# 1. Download latest module zips into Update/ unless --local is used
if [ "$USE_LOCAL" = false ]; then
    echo "[*] Checking latest release from https://github.com/$BUILDER_REPO..."
    RELEASE_DATA=$(curl -s "https://api.github.com/repos/$BUILDER_REPO/releases/latest")

    YT_URL=$(echo "$RELEASE_DATA" | grep -o 'https://[^"]*youtube-morphe-module-[^"]*-all\.zip' | head -1)
    if [ -z "$YT_URL" ]; then
        YT_URL=$(echo "$RELEASE_DATA" | grep -o 'https://[^"]*youtube-morphe-module-[^"]*\.zip' | head -1)
    fi

    YTM_URL=$(echo "$RELEASE_DATA" | grep -o 'https://[^"]*yt-music-morphe-module-[^"]*-arm64-v8a\.zip' | head -1)
    if [ -z "$YTM_URL" ]; then
        YTM_URL=$(echo "$RELEASE_DATA" | grep -o 'https://[^"]*yt-music-morphe-module-[^"]*\.zip' | head -1)
    fi

    if [ -z "$YT_URL" ] || [ -z "$YTM_URL" ]; then
        echo "[-] Error: Failed to find download assets in latest release of $BUILDER_REPO."
        echo "    If you have local zips, put them in '$UPDATE_DIR' and run: $0 --local"
        exit 1
    fi

    YT_FILENAME=$(basename "$YT_URL")
    YTM_FILENAME=$(basename "$YTM_URL")

    echo "[*] Downloading to Update/:"
    echo "    -> $UPDATE_DIR/$YT_FILENAME"
    curl -L --progress-bar -o "$UPDATE_DIR/$YT_FILENAME" "$YT_URL"

    echo "    -> $UPDATE_DIR/$YTM_FILENAME"
    curl -L --progress-bar -o "$UPDATE_DIR/$YTM_FILENAME" "$YTM_URL"
fi

# 2. Locate the two zips in Update/
YT_ZIP=$(find "$UPDATE_DIR" -maxdepth 1 -iname "youtube-morphe-module-*.zip" -type f -printf '%T@ %p\n' | sort -n | tail -1 | cut -f2- -d" ")
YTM_ZIP=$(find "$UPDATE_DIR" -maxdepth 1 -iname "yt-music-morphe-module-*.zip" -type f -printf '%T@ %p\n' | sort -n | tail -1 | cut -f2- -d" ")

if [ -z "$YT_ZIP" ] || [ -z "$YTM_ZIP" ]; then
    echo "[-] Error: Missing YouTube or YT Music module zip in $UPDATE_DIR."
    exit 1
fi

echo "[*] Using archives:"
echo "    YouTube:  $(basename "$YT_ZIP")"
echo "    YT Music: $(basename "$YTM_ZIP")"

# 3. Extract APKs into common/product/
echo "[*] Extracting stock and patched APKs into repository..."
mkdir -p "$PRODUCT_APP/YouTube" "$PRODUCT_APP/YTMusic" "$PRODUCT_RV"

unzip -p "$YT_ZIP" "stock/base.apk" > "$PRODUCT_APP/YouTube/com.google.android.youtube.apk"
unzip -p "$YT_ZIP" "base.apk" > "$PRODUCT_RV/YTPatched.apk"

unzip -p "$YTM_ZIP" "stock/base.apk" > "$PRODUCT_APP/YTMusic/com.google.android.apps.youtube.music.apk"
unzip -p "$YTM_ZIP" "base.apk" > "$PRODUCT_RV/YTMusicPatched.apk"

# 4. Extract arm64 native libs
echo "[*] Extracting native ARM64 libraries..."
extract_libs() {
    local app_dir=$1
    local apk_name=$2
    if [ -f "$app_dir/$apk_name" ]; then
        rm -rf "$app_dir/lib"
        unzip -q -o "$app_dir/$apk_name" "lib/arm64-v8a/*" -d "$app_dir"
        if [ -d "$app_dir/lib/arm64-v8a" ]; then
            mv "$app_dir/lib/arm64-v8a" "$app_dir/lib/arm64"
            touch "$app_dir/lib/placeholder.txt"
        fi
    fi
}
extract_libs "$PRODUCT_APP/YouTube" "com.google.android.youtube.apk"
extract_libs "$PRODUCT_APP/YTMusic" "com.google.android.apps.youtube.music.apk"

# Determine versions from filenames or internal metadata
YT_VER=$(basename "$YT_ZIP" | grep -Po 'v[0-9]+\.[0-9]+\.[0-9]+' || echo "latest")
YTM_VER=$(basename "$YTM_ZIP" | grep -Po 'v[0-9]+\.[0-9]+\.[0-9]+' || echo "latest")

# 5. Split APKs into 20MB parts
echo "[*] Splitting APKs into 20MB parts..."
./split-apk.sh

# 6. Clean raw APKs (since Git only tracks .part* files)
echo "[*] Cleaning up raw APK files..."
find common -type f -name "*.apk" -delete

# 7. Update version.json
cat << EOF > version.json
{
  "youtube": "$YT_VER",
  "yt_music": "$YTM_VER",
  "updated_at": "$(date +%F)"
}
EOF

echo "=========================================================="
echo "[+] Successfully updated ReVanced prebuilts!"
echo "    YouTube:  $YT_VER"
echo "    YT Music: $YTM_VER"
echo "    Saved Zips preserved in: $UPDATE_DIR/"
echo ""
echo "Next steps to commit:"
echo "  git add common/ version.json"
echo "  git commit -m \"revanced: Update YouTube to $YT_VER and YT Music to $YTM_VER\""
echo "=========================================================="
