#!/usr/bin/env bash
# Copyright (C) 2026 Toit contributors.
# Use of this source code is governed by a BSD0-style license in LICENSE_BSD0.
set -euo pipefail

list_variants() {
  local root=$1 board_file variant
  for board_file in "$root"/*/board; do
    [[ -f "$board_file" ]] || continue
    variant=$(basename "$(dirname "$board_file")")
    printf '%s\n' "$variant"
  done
}

if [[ ${1:-} == --list ]]; then
  list_variants "$2"
  exit
fi

toit_root=$(cd "$1" && pwd)
build_root=$2
variants_root=$(cd "$3" && pwd)

if [[ -n ${NRF5340_VARIANTS:-} ]]; then
  read -r -a variants <<< "$NRF5340_VARIANTS"
else
  mapfile -t variants < <(list_variants "$variants_root")
fi
if [[ ${#variants[@]} -eq 0 ]]; then
  echo "No nRF5340 variants selected" >&2
  exit 1
fi
for variant in "${variants[@]}"; do
  if [[ ! "$variant" =~ ^nrf5340[a-z0-9-]*$ || ! -f "$variants_root/$variant/board" ]]; then
    echo "Unknown nRF5340 variant: $variant" >&2
    exit 1
  fi
done

if [[ ! -f "$toit_root/tools/zephyr/setup.sh" ]]; then
  echo "This Toit checkout does not support Zephyr firmware builds." >&2
  exit 1
fi

mkdir -p "$build_root"
build_root=$(cd "$build_root" && pwd)

if [[ -z ${ZEPHYR_BASE:-} && -z ${ZEPHYR_PYTHON:-} ]]; then
  bash "$toit_root/tools/zephyr/setup.sh"
fi
export ZEPHYR_BASE=${ZEPHYR_BASE:-"$toit_root/.cache/zephyr-workspace/zephyr"}
python=${ZEPHYR_PYTHON:-"$toit_root/.cache/zephyr-venv/bin/python"}
[[ -d "$ZEPHYR_BASE" && -x "$python" ]] || {
  echo "Set ZEPHYR_BASE and ZEPHYR_PYTHON to the pinned Zephyr checkout and its Python environment." >&2
  exit 1
}
ZEPHYR_BASE=$(cd "$ZEPHYR_BASE" && pwd)
python=$(cd "$(dirname "$python")" && pwd)/$(basename "$python")
export ZEPHYR_TOOLCHAIN_VARIANT=zephyr
if [[ -z ${ZEPHYR_SDK_INSTALL_DIR:-} ]]; then
  sdk_version=$(cat "$ZEPHYR_BASE/SDK_VERSION")
  export ZEPHYR_SDK_INSTALL_DIR="$build_root/zephyr-sdk/$sdk_version"
  if [[ ! -f "$ZEPHYR_SDK_INSTALL_DIR/sdk_version" ]]; then
    mkdir -p "$build_root/zephyr-sdk"
    (cd "$ZEPHYR_BASE" && "$python" -m west sdk install \
      --install-dir "$ZEPHYR_SDK_INSTALL_DIR" --gnu-toolchains arm-zephyr-eabi --no-hosttools)
  fi
fi

host=${TOIT_HOST:-"$build_root/host/sdk/bin/toit"}
if [[ -z ${TOIT_HOST:-} ]]; then
  make -C "$toit_root" BUILD="$build_root" host-tools
fi
host=$(cd "$(dirname "$host")" && pwd)/$(basename "$host")
"$host" pkg install --no-auto-sync --project-root="$toit_root/tools"

for variant in "${variants[@]}"; do
  config="$variants_root/$variant"
  output="$build_root/$variant"
  board=$(cat "$config/board")
  if [[ ! "$board" =~ ^[a-zA-Z0-9_.@-]+/nrf5340/cpuapp$ ]]; then
    echo "Expected a secure nRF5340 application-core board target in $config/board" >&2
    exit 1
  fi
  fragment=
  overlay=
  if [[ -f "$config/prj.conf" ]]; then fragment="$config/prj.conf"; fi
  if [[ -f "$config/app.overlay" ]]; then overlay="$config/app.overlay"; fi

  echo "Building $variant for $board"
  cmake -S "$toit_root/toolchains/zephyr" -B "$output" -G Ninja \
    -DBOARD="$board" -DPython3_EXECUTABLE="$python" -DTOIT_HOST="$host" \
    -DTOIT_ZEPHYR_BUILD_VM=ON -DTOIT_ZEPHYR_PROGRAM= \
    -DTOIT_ZEPHYR_PROGRAM_ASSETS= -DTOIT_ZEPHYR_BUNDLED_IMAGES= -DTOIT_ZEPHYR_STARTUP_TEST= \
    -DEXTRA_CONF_FILE="$fragment" -DDTC_OVERLAY_FILE="$overlay"
  cmake --build "$output" --target toit_envelope

  format=binary
  image=firmware.bin
  if grep -qx 'CONFIG_BT_HCI_IPC=y' "$output/zephyr/.config"; then
    format=tar
    image=firmware.tar
  fi
  "$host" tool firmware --envelope="$output/toit.envelope" extract \
    --format="$format" -o "$output/$image"
  cp "$output/toit.envelope" "$output/firmware.envelope"
done
