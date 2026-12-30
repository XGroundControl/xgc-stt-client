#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "${script_dir}/../.." && pwd)"
output_dir="${OUTPUT_DIR:-${repo_root}/debs}"
distribution="${PACKAGE_DISTRIBUTION:-focal}"
architecture="${TARGET_ARCH:-$(dpkg --print-architecture)}"
package_name=xgc-stt-client
maintainer='XGroundControl Maintainers <apt@xgroundcontrol.com>'

[[ -f "$repo_root/.xgc2/product.yml" ]] || { echo "Build from a reviewed client snapshot." >&2; exit 2; }
for command_name in dpkg-deb python3; do
  command -v "${command_name}" >/dev/null 2>&1 || {
    echo "Required build command is unavailable: ${command_name}" >&2
    exit 1
  }
done

case "${distribution}" in
  focal|jammy|noble) ;;
  *)
    echo "Supported distributions: focal, jammy, noble." >&2
    exit 2
    ;;
esac
case "${architecture}" in amd64|arm64) ;; *) echo "Only amd64 and arm64 are supported." >&2; exit 2 ;; esac
[[ "$(dpkg --print-architecture)" == "${architecture}" ]] || {
  echo "Build host architecture does not match ${architecture}." >&2
  exit 1
}

product_version="$(awk -F': *' '/^version:/ {print $2; exit}' "${repo_root}/.xgc2/product.yml")"
package_version="$(awk -F': *' -v distro="${distribution}" '
  /^[[:space:]]+apt_versions:/ { seen = 1; next }
  seen && $1 ~ "^[[:space:]]+" distro "$" { print $2; exit }
' "${repo_root}/.xgc2/product.yml")"
expected_package_version="${product_version}~${distribution}"
if [[ "${package_version}" != "${expected_package_version}" ]]; then
  echo "release.apt_versions.${distribution} must be ${expected_package_version}; found ${package_version:-<missing>}." >&2
  exit 1
fi
work_dir="$(mktemp -d)"
cleanup() { rm -rf -- "${work_dir}"; }
trap cleanup EXIT

case "${1:-}" in
  "") "${script_dir}/check_client_privacy.sh" source ;;
  --tracked-export)
    [[ "${SOURCE_DATE_EPOCH:-}" =~ ^[0-9]+$ ]] || exit 2
    "${script_dir}/check_client_privacy.sh" exported-source
    ;;
  *) echo "unexpected build mode" >&2; exit 2 ;;
esac
install -d "${output_dir}"
find "${output_dir}" -maxdepth 1 -type f -name "${package_name}_*.deb" -delete

source_date_epoch="${SOURCE_DATE_EPOCH:-$(git -C "${repo_root}" show -s --format=%ct HEAD)}"
export SOURCE_DATE_EPOCH="${source_date_epoch}"

pkg_root="${work_dir}/package"
python_pkg="${pkg_root}/usr/lib/python3/dist-packages/xgc_stt"
install -d \
  "${pkg_root}/DEBIAN" \
  "${pkg_root}/usr/bin" \
  "${python_pkg}" \
  "${pkg_root}/usr/share/applications" \
  "${pkg_root}/usr/share/metainfo" \
  "${pkg_root}/usr/share/doc/${package_name}"

install -m 0644 "${repo_root}/src/xgc_stt/__init__.py" "${python_pkg}/__init__.py"
install -m 0644 "${repo_root}/src/xgc_stt/client_config.py" "${python_pkg}/client_config.py"
install -m 0644 "${repo_root}/src/xgc_stt/desktop.py" "${python_pkg}/desktop.py"
install -m 0644 "${repo_root}/src/xgc_stt/desktop_audio.py" "${python_pkg}/desktop_audio.py"
install -m 0644 "${repo_root}/src/xgc_stt/desktop_cli.py" "${python_pkg}/desktop_cli.py"
install -m 0644 "${repo_root}/src/xgc_stt/desktop_support.py" "${python_pkg}/desktop_support.py"

cat >"${pkg_root}/usr/bin/${package_name}" <<'EOF'
#!/usr/bin/python3
import sys

from xgc_stt.desktop_cli import main

if __name__ == "__main__":
    sys.exit(main())
EOF
chmod 0755 "${pkg_root}/usr/bin/${package_name}"

install -m 0644 "${repo_root}/.xgc2/desktop/xgc-stt-client.desktop" \
  "${pkg_root}/usr/share/applications/xgc-stt-client.desktop"
install -m 0644 "${repo_root}/.xgc2/desktop/com.xgroundcontrol.stt-client.metainfo.xml" \
  "${pkg_root}/usr/share/metainfo/com.xgroundcontrol.stt-client.metainfo.xml"
docs="${pkg_root}/usr/share/doc/${package_name}"
terms=LicenseRef-XGC-NonCommercial-1.0.txt
install -d -m 0755 "$docs/LICENSES"
python3 - "$repo_root/THIRD_PARTY_NOTICES.md" "$docs/LICENSES/$terms" <<'PYTHON'
import hashlib
import sys
from pathlib import Path

_, license_text = Path(sys.argv[1]).read_bytes().split(b"\n## Settings module terms\n\n")
if hashlib.sha256(license_text).hexdigest() != "8ef0acc5959c711a21a16006d3d2d4a5bd6a99ef738a511087cbb67c9fef90e2":
    raise SystemExit("Unexpected settings module license")
target = Path(sys.argv[2])
target.write_bytes(license_text)
target.chmod(0o644)
PYTHON
{
  printf 'Files: usr/lib/python3/dist-packages/xgc_stt/client_config.py\n'
  printf 'License: LicenseRef-XGC-NonCommercial-1.0\n\n'
  cat "$docs/LICENSES/$terms"
  printf '\nAll other client files are covered by the following MIT license.\n\n'
  cat "${repo_root}/LICENSE"
} > "$docs/copyright"
chmod 0644 "$docs/copyright"
install -m 0644 "${repo_root}/README.md" "${pkg_root}/usr/share/doc/${package_name}/README.md"
install -m 0644 "${repo_root}/THIRD_PARTY_NOTICES.md" \
  "${pkg_root}/usr/share/doc/${package_name}/THIRD_PARTY_NOTICES.md"

installed_size="$(du -sk "${pkg_root}" | awk '{print $1}')"
cat >"${pkg_root}/DEBIAN/control" <<EOF
Package: ${package_name}
Version: ${package_version}
Section: sound
Priority: optional
Architecture: ${architecture}
Installed-Size: ${installed_size}
Maintainer: ${maintainer}
Depends: python3 (>= 3.8), python3-gi, python3-gi-cairo, gir1.2-gtk-3.0, gir1.2-ayatanaappindicator3-0.1 | gir1.2-appindicator3-0.1, python3-websocket, python3-pyaudio, python3-xlib
Recommends: gir1.2-notify-0.7, python3-sounddevice, wl-clipboard, xclip, xdotool
Suggests: wtype, ydotool
Description: Desktop client for a self-hosted streaming STT API
 Provides a status-area client with microphone capture, a configurable
 global shortcut, live transcript preview, and focused text insertion.
 On Wayland, insertion falls back to the clipboard when a paste keystroke
 cannot be synthesized. The service URL and API key are supplied by the
 user after installation. Autostart is optional and off by default.
 This package uses the distribution Python and GTK 3 stack.
EOF
chmod 0644 "${pkg_root}/DEBIAN/control"

find "${pkg_root}" -exec touch --no-dereference --date="@${SOURCE_DATE_EPOCH}" {} +

deb="${output_dir}/${package_name}_${package_version}_${architecture}.deb"
dpkg-deb --root-owner-group --build "${pkg_root}" "${deb}" >/dev/null
"${script_dir}/check_client_privacy.sh" deb "${deb}"
echo "${deb}"
