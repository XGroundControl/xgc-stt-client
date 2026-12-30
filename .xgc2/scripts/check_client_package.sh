#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${script_dir}/../.." && pwd)"
cd "${repo_root}"

product=.xgc2/product.yml
workflow_dir=.github/workflows
client=.
if [[ ! -f "$product" && -f .xgc2/release.yml ]]; then
  product=.xgc2/release.yml
  workflow_dir=.xgc2/release/workflows
  client=client
  cmp LICENSE client/LICENSE
fi
required=(
  "$product"
  .xgc2/desktop/xgc-stt-client.desktop
  .xgc2/desktop/com.xgroundcontrol.stt-client.metainfo.xml
  .xgc2/scripts/build_client_deb.sh
  .xgc2/scripts/build_client_deb_in_docker.sh
  .xgc2/scripts/check_client_package.sh
  .xgc2/scripts/check_client_privacy.sh
  .xgc2/scripts/physical_client_x11.py
  .xgc2/scripts/smoke_client_deb.sh
  .xgc2/scripts/xgc2_artifact_manifest.py
  "$client/src/xgc_stt/desktop.py"
  "$client/src/xgc_stt/client_config.py"
  "$client/THIRD_PARTY_NOTICES.md"
  "$client/src/xgc_stt/desktop_audio.py"
  "$client/src/xgc_stt/desktop_cli.py"
  "$client/src/xgc_stt/desktop_support.py"
  tests/test_artifact_manifest.py
  "$workflow_dir"/client-deb.yml
  "$workflow_dir"/client-deb-ci.yml
)
for path in "${required[@]}"; do [[ -f "${path}" ]] || { echo "Missing ${path}" >&2; exit 1; }; done
for script in .xgc2/scripts/*.sh; do bash -n "${script}"; done

[[ ! -e .xgc2/desktop.lock ]]
[[ ! -e .xgc2/desktop/xgc-stt-client.spec ]]
[[ ! -e .xgc2/desktop/launcher.py ]]
[[ ! -e .xgc2/desktop/QT_RUNTIME_PROVENANCE.md ]]
[[ ! -e .xgc2/desktop/PYTHON_STANDALONE_PROVENANCE.md ]]

[[ "$(awk -F': *' '/^id:/ {print $2; exit}' "$product")" == xgc-stt-client ]]
product_version="$(awk -F': *' '/^version:/ {print $2; exit}' "$product")"
[[ "${product_version}" =~ ^[0-9]+\.[0-9]+\.[0-9]+-[1-9][0-9]*$ ]]
python3 - "$product" <<'PY'
import sys

import yaml

with open(sys.argv[1], encoding="utf-8") as stream:
    product = yaml.safe_load(stream)
apt = product.get("apt", {})
package = "xgc-stt-client"
if apt.get("distribution") != "focal,jammy,noble":
    raise SystemExit("product.yml apt.distribution must declare focal,jammy,noble")
if apt.get("package_architectures") != {package: ["amd64", "arm64"]}:
    raise SystemExit("product.yml package_architectures must declare both architectures")
if apt.get("package_distributions") != {package: ["focal", "jammy", "noble"]}:
    raise SystemExit("product.yml package_distributions must declare all three distributions")
PY
for distro in focal jammy noble; do
  distro_version="$(awk -F': *' -v distro="${distro}" '
    /^[[:space:]]+apt_versions:/ { seen = 1; next }
    seen && $1 ~ "^[[:space:]]+" distro "$" { print $2; exit }
  ' "$product")"
  expected_distro_version="${product_version}~${distro}"
  [[ "${distro_version}" == "${expected_distro_version}" ]] || {
    echo "product.yml apt_versions.${distro} must be ${expected_distro_version}" >&2
    exit 1
  }
done
grep -Fq 'Exec=xgc-stt-client' .xgc2/desktop/xgc-stt-client.desktop
grep -Fq '<binary>xgc-stt-client</binary>' .xgc2/desktop/com.xgroundcontrol.stt-client.metainfo.xml
grep -Fq 'xgc-stt-client = "xgc_stt.desktop_cli:main"' "$client/pyproject.toml"
grep -Fq "CLIENT_VERSION = \"${product_version%-*}\"" "$client/src/xgc_stt/desktop_support.py"
grep -Fq 'sudo apt install xgc-stt-client' "$client/README.md"
if grep -Eq 'apt install [.]?/|There is no APT repository|not through an APT repository' \
  "$client/README.md" "$product"; then
  echo "Desktop installation documentation bypasses the official XGC APT repository." >&2
  exit 1
fi
grep -Fq 'BUILD_FIELDS' .xgc2/scripts/xgc2_artifact_manifest.py
grep -Fq 'set(manifest) != BUILD_FIELDS' .xgc2/scripts/xgc2_artifact_manifest.py
grep -Fq 'gi.require_version("Gtk", "3.0")' "$client/src/xgc_stt/desktop.py"
grep -Fq 'AyatanaAppIndicator3' "$client/src/xgc_stt/desktop.py"
if grep -Eq 'PySide6|pynput|PyInstaller|QT_QPA_PLATFORM' "$client/src/xgc_stt/desktop.py" "$client/src/xgc_stt/desktop_cli.py" "$client/src/xgc_stt/desktop_support.py"; then
  echo "Desktop client still imports a bundled Qt/PyInstaller stack." >&2
  exit 1
fi
grep -Fq 'python3-gi' .xgc2/scripts/build_client_deb.sh
grep -Fq 'python3-pyaudio' .xgc2/scripts/build_client_deb.sh
grep -Fq 'needs: [release-guard, source-tests]' "$workflow_dir"/client-deb.yml
for workflow in "$workflow_dir"/client-deb.yml "$workflow_dir"/client-deb-ci.yml; do
  python3 - "$workflow" <<'PYTHON'
import re
import sys
from pathlib import Path

import yaml

plan = yaml.safe_load(Path(sys.argv[1]).read_text())["jobs"]
matrix = plan["build-and-smoke"]["strategy"]["matrix"]["include"]
expected = {(suite, arch) for suite in ("focal", "jammy", "noble") for arch in ("amd64", "arm64")}
assert len(matrix) == len(expected)
assert {(row["distribution"], row["architecture"]) for row in matrix} == expected
images = [plan["source-tests"]["container"]["image"]]
for row in matrix:
    assert row["platform"] == "linux/" + row["architecture"]
    assert row["runner"] == ("ubuntu-latest" if row["architecture"] == "amd64" else "ubuntu-24.04-arm")
    assert "xgc2-build-" + row["distribution"] + "-dev@" in row["build_image"]
    images.extend((row["build_image"], row["smoke_image"]))
assert all(re.fullmatch(r"ghcr\.io/[a-z0-9/-]+@sha256:[0-9a-f]{64}", image) for image in images)
PYTHON
  grep -Fq 'deb_version="${version}~${{ matrix.distribution }}"' "${workflow}"
  grep -Fq -- '--deb-version "$deb_version"' "${workflow}"
done
if grep -Eq 'run_cpp_quality|run_source_tests|--clobber|gh release upload' \
  "$workflow_dir"/client-deb.yml; then
  echo "Desktop release workflow contains a bypass or overwrite path." >&2
  exit 1
fi
if grep -Eq 'astral-sh/setup-uv|actions/setup-node|ubuntu:20\.04|ubuntu:22\.04|ubuntu:24\.04' \
  "$workflow_dir"/client-deb.yml "$workflow_dir"/client-deb-ci.yml; then
  echo "Desktop workflows must use xgc2-build images without toolchain bootstrap." >&2
  exit 1
fi
./.xgc2/scripts/check_client_privacy.sh source
if ! git -c safe.directory="${repo_root}" -C "${repo_root}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "Workspace is not a Git checkout: ${repo_root}" >&2
  ls -la "${repo_root}/.git" >&2 || true
  if [[ -f "${repo_root}/.git" ]]; then
    cat "${repo_root}/.git" >&2
  fi
  exit 1
fi
git -c safe.directory="${repo_root}" -C "${repo_root}" diff --check
echo "Client package compliance passed."
