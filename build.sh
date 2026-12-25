#!/usr/bin/env bash
# Build unofficial OrangeFox 12.1 for Redmi Note 12 4G (tapas/topaz) and its
# Snapdragon 685 siblings.
#
#   ./build.sh baseline   official source, unchanged
#   ./build.sh patched    official source plus the patches:
#                         patches/*.patch           device/xiaomi/topaz
#                         patches/recovery/*.patch  bootable/recovery
#
# Needs x86-64 Linux, about 16 GB RAM plus swap, and 60 GB free disk.
# The source goes to $WORK (default ./work), the results to ./out/<variant>.
# If ccache is installed, compiled files are kept in $CCACHE_DIR (default
# ./ccache) and the next build is faster.
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail

VARIANT="${1:-}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="${WORK:-$ROOT/work}"
SRC="$WORK/fox_12.1"
TREE="$WORK/topaz"
RESULT="$ROOT/out/$VARIANT"
PRODUCT_OUT="$SRC/out/target/product/topaz"

# The official commit that device/xiaomi/topaz is a copy of.
TREE_URL="https://gitlab.com/OrangeFox/device/topaz.git"
TREE_COMMIT="b2bb6d11a8378205fb7fbd581c2f0b91a5063e1e"

# The launcher checks the signature of the repo code it downloads.
REPO_URL="https://storage.googleapis.com/git-repo-downloads/repo-2.75"
REPO_SHA256="d5a78beb87231cadcab6cf40a4db7ea563db70e67a21c249c99090fed6b448a7"

step() { printf '\n=== %s [%s] ===\n' "$*" "$(date -u +%H:%M:%S)"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

fetch() {
  curl --fail --silent --show-error --location --proto '=https' \
    --retry 5 --retry-all-errors --retry-delay 15 "$@"
}

clone() { # url branch destination
  local try
  for try in 1 2 3; do
    git clone --quiet --depth 1 --branch "$2" "$1" "$3" && return 0
    echo "Clone of $1 failed (try $try of 3)"
    rm -rf "$3"
    sleep 10
  done
  die "could not clone $1"
}

check_host() {
  local tool free_kb
  [ "$(uname -s)-$(uname -m)" = "Linux-x86_64" ] || die "needs x86-64 Linux"
  for tool in git curl python3 java jq patch rsync zip unzip bc bison flex \
    gperf xsltproc m4 make gcc g++ sha256sum; do
    command -v "$tool" >/dev/null || die "missing tool: $tool (package list: .github/workflows/build.yml)"
  done
  [ ! -e "$SRC" ] || die "$SRC exists already; delete it or set WORK"
  [ ! -e "$TREE" ] || die "$TREE exists already; delete it or set WORK"
  mkdir -p "$WORK"
  free_kb="$(df -Pk "$WORK" | awk 'NR == 2 {print $4}')"
  [ "$free_kb" -ge $((60 * 1024 * 1024)) ] ||
    die "needs 60 GB free in $WORK, found $((free_kb / 1024 / 1024)) GB"
}

get_repo_tool() {
  mkdir -p "$WORK/bin"
  fetch "$REPO_URL" -o "$WORK/bin/repo"
  echo "$REPO_SHA256  $WORK/bin/repo" | sha256sum --check --quiet ||
    die "the repo launcher has the wrong SHA256"
  chmod +x "$WORK/bin/repo"
  export PATH="$WORK/bin:$PATH"
}

apply_patches() { # source, patches...
  local dir="$1" file
  shift
  [ "$VARIANT" = patched ] || return 0
  for file in "$@"; do
    echo "Applying ${file#"$ROOT"/patches/}"
    patch -d "$dir" -p1 --fuzz=0 --no-backup-if-mismatch <"$file" || die "${file##*/} no longer applies"
  done
}

get_device_tree() {
  cp -a "$ROOT/device/xiaomi/topaz" "$TREE"
  apply_patches "$TREE" "$ROOT"/patches/*.patch
}

# The device tree names the Magisk file it wants in ~/Magisk.
get_magisk() {
  local name tag asset digest
  name="$(sed -n 's|.*FOX_USE_SPECIFIC_MAGISK_ZIP=~/Magisk/\(Magisk-v[0-9.]*\)\.zip.*|\1|p' "$TREE/vendorsetup.sh")"
  [ -n "$name" ] || die "vendorsetup.sh does not name a Magisk file"
  tag="${name#Magisk-}"
  asset="$(fetch "https://api.github.com/repos/topjohnwu/Magisk/releases/tags/$tag" |
    jq -er --arg name "$name.apk" '.assets[] | select(.name == $name) | .digest + " " + .browser_download_url')" ||
    die "GitHub lists no $name.apk"
  digest="${asset%% *}"
  [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]] || die "GitHub publishes no SHA256 for $name.apk"
  MAGISK_SHA256="${digest#sha256:}"
  MAGISK_NAME="$name"
  mkdir -p ~/Magisk
  fetch "${asset#* }" -o ~/Magisk/"$name.zip"
  echo "$MAGISK_SHA256  $HOME/Magisk/$name.zip" | sha256sum --check || die "$name has the wrong SHA256"
}

sync_source() {
  local try log="$WORK/sync.log"
  clone https://gitlab.com/OrangeFox/sync.git master "$WORK/sync"
  export GIT_AUTHOR_NAME=builder GIT_AUTHOR_EMAIL=builder@localhost
  export GIT_COMMITTER_NAME=builder GIT_COMMITTER_EMAIL=builder@localhost
  for try in 1 2 3; do
    # The script reports a failed patch or clone as text only.
    if (cd "$WORK/sync" && bash ./orangefox_sync.sh --branch 12.1 --path "$SRC" </dev/null) 2>&1 | tee "$log" &&
      ! grep -qE '^-- (Error|Failed)|^Hunk .* FAILED' "$log"; then
      break
    fi
    [ "$try" -lt 3 ] || die "OrangeFox sync failed 3 times"
    echo "Sync failed (try $try of 3), starting again"
    rm -rf "$SRC"
    sleep 30
  done

  grep -q VERSION_V4 "$SRC/system/vold/Decrypt.cpp" ||
    die "system/vold/Decrypt.cpp has no VERSION_V4: this source cannot read Android 17 QPR2 PINs"
  grep -q FOX_VENDOR_CMD "$SRC/build/make/core/Makefile" ||
    die "the build system is not patched for OrangeFox"
  [ -f "$SRC/bootable/recovery/orangefox.mk" ] || die "the OrangeFox recovery source is missing"
  apply_patches "$SRC/bootable/recovery" "$ROOT"/patches/recovery/*.patch

  mkdir -p "$SRC/device/xiaomi"
  mv "$TREE" "$SRC/device/xiaomi/topaz"
}

# One line for every git checkout in the source: path, commit, address.
list_commits() {
  local git_dir dir
  echo "device/xiaomi/topaz $TREE_COMMIT $TREE_URL"
  echo "sync $(git -C "$WORK/sync" rev-parse HEAD) https://gitlab.com/OrangeFox/sync.git"
  (
    cd "$SRC"
    find . -path ./.repo -prune -o -path ./out -prune -o -name .git -print | sort | while read -r git_dir; do
      dir="${git_dir%/.git}"
      echo "${dir#./} $(git -C "$dir" rev-parse HEAD) $(git -C "$dir" config --get-regexp '^remote\..*\.url$' | head -n 1 | cut -d ' ' -f 2-)"
    done
  )
}

compile() {
  export FOX_BUILD_DEVICE=topaz
  export FOX_BUILD_TYPE=Unofficial
  if [ "$VARIANT" = patched ]; then
    export FOX_VARIANT=patched
  fi
  if command -v ccache >/dev/null; then
    export USE_CCACHE=1
    CCACHE_EXEC="$(command -v ccache)"
    export CCACHE_EXEC CCACHE_DIR="${CCACHE_DIR:-$ROOT/ccache}"
    ccache --max-size=5G --zero-stats
  fi
  cd "$SRC"
  # The Android build functions do not work with these shell options.
  set +eu
  # shellcheck disable=SC1091
  source build/envsetup.sh
  lunch twrp_topaz-eng || die "lunch twrp_topaz-eng failed"
  mka adbd recoveryimage || die "the build failed"
  set -eu
  if [ -n "${CCACHE_EXEC:-}" ]; then ccache --show-stats; fi
  cd "$ROOT"
}

collect() {
  local zips file
  shopt -s nullglob
  zips=("$PRODUCT_OUT"/OrangeFox-*-Unofficial-topaz.zip)
  [ "${#zips[@]}" -eq 1 ] || die "expected one OrangeFox zip in $PRODUCT_OUT, found ${#zips[@]}"
  mkdir -p "$RESULT"
  cp "${zips[0]}" "$RESULT/"
  cp "${zips[0]%.zip}.img" "$RESULT/recovery.img"
  list_commits >"$RESULT/source-commits.txt"

  unzip -p "${zips[0]}" recovery.img | cmp - "$RESULT/recovery.img" ||
    die "the zip holds a different recovery.img"
  [ "$(unzip -p "${zips[0]}" sdcard/Fox/FoxFiles/Magisk.zip | sha256sum | cut -d ' ' -f 1)" = "$MAGISK_SHA256" ] ||
    die "the zip does not hold $MAGISK_NAME"

  {
    echo "variant: $VARIANT"
    echo "build files: $(git -C "$ROOT" rev-parse HEAD 2>/dev/null || echo unknown)"
    echo "magisk: $MAGISK_NAME sha256:$MAGISK_SHA256"
    if [ "$VARIANT" = patched ]; then
      for file in "$ROOT"/patches/*.patch "$ROOT"/patches/recovery/*.patch; do echo "patch: ${file#"$ROOT"/patches/}"; done
    fi
  } >"$RESULT/build-info.txt"
  (cd "$RESULT" && sha256sum -- *.zip recovery.img source-commits.txt build-info.txt >SHA256SUMS && cat SHA256SUMS)
}

case "$VARIANT" in
  baseline | patched) ;;
  *) die "usage: $0 baseline|patched" ;;
esac

step "Checking this machine"
check_host
step "Getting the repo tool"
get_repo_tool
step "Getting the device tree ($VARIANT)"
get_device_tree
step "Getting Magisk"
get_magisk
step "Downloading the OrangeFox source"
sync_source
df -h "$WORK"
step "Building"
compile
step "Collecting the results"
collect
df -h "$WORK"
step "Done: $RESULT"
