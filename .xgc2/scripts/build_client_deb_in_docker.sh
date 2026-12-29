#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${script_dir}/../.." && pwd)"
architecture="${TARGET_ARCH:-$(dpkg --print-architecture)}"
distribution="${PACKAGE_DISTRIBUTION:-focal}"
output_dir="${OUTPUT_DIR:-${repo_root}/debs}"
[[ -f "$repo_root/.xgc2/product.yml" ]] || { echo "Build from a reviewed client snapshot." >&2; exit 2; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --architecture) architecture="$2"; shift 2 ;;
    --distribution) distribution="$2"; shift 2 ;;
    --output-dir) output_dir="$2"; shift 2 ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
  esac
done
case "${architecture}" in amd64) platform=linux/amd64 ;; arm64) platform=linux/arm64 ;; *) exit 2 ;; esac
case "${distribution}" in
  focal) build_image="${XGC2_CLIENT_BUILD_IMAGE:-ghcr.io/xgc-team/xgc2-images/xgc2-build-focal-dev@sha256:d41236a6f40b6da579558d0d28ff6065eb1b796b043b29d1baafc3f1f6ab4208}" ;;
  jammy) build_image="${XGC2_CLIENT_BUILD_IMAGE:-ghcr.io/xgc-team/xgc2-images/xgc2-build-jammy-dev@sha256:e55e8ec7adf1429e8c7bff8c5ea3ed27e24870b8d72acf01bde76628547b74d6}" ;;
  noble) build_image="${XGC2_CLIENT_BUILD_IMAGE:-ghcr.io/xgc-team/xgc2-images/xgc2-build-noble-dev@sha256:c6d65f38a18bf53c3c8826e3bb852775cc7e14d437ec20ec59f4064f83f49f0e}" ;;
  *) echo "Supported distributions: focal, jammy, noble." >&2; exit 2 ;;
esac
command -v docker >/dev/null
mkdir -p "${output_dir}"
output_dir="$(cd "${output_dir}" && pwd -P)"
source_date_epoch="$(git -C "${repo_root}" show -s --format=%ct HEAD)"
# Only the host knows how to read this checkout (including worktrees, LFS
# and newer Git formats). Never mount Git metadata or local untracked files.
snapshot="$(mktemp -d)"
trap 'rm -rf -- "$snapshot"' EXIT
git -C "$repo_root" ls-files --cached -z | \
  tar -C "$repo_root" --null --no-recursion -cf - -T - | \
  tar -C "$snapshot" --no-same-owner -xf -
docker run --rm --platform "${platform}" --network none \
  -e DEBIAN_FRONTEND=noninteractive \
  -e PACKAGE_DISTRIBUTION="${distribution}" \
  -e TARGET_ARCH="${architecture}" \
  -e OUTPUT_DIR=/out \
  -e SOURCE_DATE_EPOCH="${source_date_epoch}" \
  -e HOST_UID="$(id -u)" \
  -e HOST_GID="$(id -g)" \
  -v "${snapshot}:/workspace:ro" \
  -v "${output_dir}:/out" \
  "${build_image}" bash -lc '
    set -euo pipefail
    restore_host_ownership() { chown -R "${HOST_UID}:${HOST_GID}" /out || true; }
    trap restore_host_ownership EXIT
    /workspace/.xgc2/scripts/build_client_deb.sh --tracked-export
  '
