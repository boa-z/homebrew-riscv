#!/usr/bin/env bash

set -euo pipefail

uboot_source=${1:-${UBOOT_SOURCE:-"$HOME/Documents/dev/u-boot"}}
output_dir=${2:-"${TMPDIR:-/tmp}/d213ecv-uboot-linux-toolchain"}
cross_compile=${CROSS_COMPILE:-riscv64-unknown-linux-gnu-}

if [[ ! -d "$uboot_source" ]]; then
  printf 'U-Boot source directory does not exist: %s\n' "$uboot_source" >&2
  exit 1
fi

if command -v brew >/dev/null 2>&1 && [[ -z "${TOOLCHAIN_BIN:-}" ]]; then
  if formula_prefix=$(brew --prefix riscv-gnu-toolchain-linux 2>/dev/null); then
    TOOLCHAIN_BIN="$formula_prefix/bin"
  fi
fi
if [[ -n "${TOOLCHAIN_BIN:-}" && -d "$TOOLCHAIN_BIN" ]]; then
  PATH="$TOOLCHAIN_BIN:$PATH"
  export PATH
fi

for tool in gcc ld objcopy readelf; do
  if ! command -v "${cross_compile}${tool}" >/dev/null 2>&1; then
    printf 'Missing cross-tool %s\n' "${cross_compile}${tool}" >&2
    exit 1
  fi
done

if command -v gmake >/dev/null 2>&1; then
  make_command=gmake
else
  make_command=make
fi

rm -rf "$output_dir"
mkdir -p "$output_dir"

printf 'Using compiler: %s\n' "$(command -v "${cross_compile}gcc")"
printf 'Building U-Boot from: %s\n' "$uboot_source"
printf 'Build output: %s\n' "$output_dir"

"$make_command" -C "$uboot_source" O="$output_dir" d213ecv_defconfig
"$make_command" -C "$uboot_source" O="$output_dir" CROSS_COMPILE="$cross_compile" \
  -j"${JOBS:-$(sysctl -n hw.ncpu 2>/dev/null || getconf _NPROCESSORS_ONLN)}" all

test -s "$output_dir/u-boot.bin"
"${cross_compile}readelf" -h "$output_dir/u-boot" | grep -Eq 'Class:[[:space:]]+ELF64'

printf 'D213ECV U-Boot cross-build completed successfully\n'
