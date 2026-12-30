#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
deb="$(realpath "${1:?usage: smoke_client_deb.sh PACKAGE.deb}")"
package=xgc-stt-client
[[ "$(dpkg-deb -f "${deb}" Package)" == "${package}" ]]
architecture="$(dpkg-deb -f "${deb}" Architecture)"
[[ "${architecture}" == amd64 || "${architecture}" == arm64 ]]
[[ -z "${TARGET_ARCH:-}" || "${architecture}" == "${TARGET_ARCH}" ]]
version="$(dpkg-deb -f "${deb}" Version)"
[[ "$(basename -- "$deb")" == "${package}_${version}_${architecture}.deb" ]] || {
  echo "Client package filename differs from its Debian controls." >&2
  exit 1
}
contents="$(mktemp)"
extract_root="$(mktemp -d)"
smoke_home="$(mktemp -d)"
cleanup() { rm -rf -- "${contents}" "${extract_root}" "${smoke_home}"; }
trap cleanup EXIT
dpkg-deb --contents "${deb}" >"${contents}"
grep -F './usr/bin/xgc-stt-client' "${contents}" >/dev/null
grep -F './usr/lib/python3/dist-packages/xgc_stt/desktop.py' "${contents}" >/dev/null
grep -F './usr/lib/python3/dist-packages/xgc_stt/desktop_cli.py' "${contents}" >/dev/null
grep -F './usr/share/applications/xgc-stt-client.desktop' "${contents}" >/dev/null
grep -F './usr/share/metainfo/com.xgroundcontrol.stt-client.metainfo.xml' "${contents}" >/dev/null
if grep -E './opt/xgc-stt-client|PySide|PyInstaller|libQt6' "${contents}" >/dev/null; then
  echo "Client package still contains a bundled Qt/Python runtime." >&2
  exit 1
fi
dpkg-deb --extract "${deb}" "${extract_root}"
binary="${extract_root}/usr/bin/xgc-stt-client"
[[ -x "${binary}" ]]
head -n 1 "${binary}" | grep -Fq '#!/usr/bin/python3'
docs_root="${extract_root}/usr/share/doc/${package}"
[[ -s "${docs_root}/THIRD_PARTY_NOTICES.md" ]]
[[ -s "${docs_root}/copyright" ]]
if grep -Eqi 'PySide6|python-build-standalone|PyInstaller' "${docs_root}/THIRD_PARTY_NOTICES.md"; then
  echo "Client package notices still describe a bundled Qt/CPython runtime." >&2
  exit 1
fi
depends="$(dpkg-deb -f "${deb}" Depends)"
for required_dependency in python3 python3-gi gir1.2-gtk-3.0 python3-websocket python3-pyaudio python3-xlib; do
  printf '%s\n' "${depends}" | grep -Eq "(^|, )${required_dependency}([ ,(]|$)" || {
    echo "Client package is missing a direct runtime dependency: ${required_dependency}" >&2
    exit 1
  }
done
printf '%s\n' "${depends}" | grep -Eq 'gir1.2-ayatanaappindicator3-0.1|gir1.2-appindicator3-0.1' || {
  echo "Client package is missing an AppIndicator runtime dependency." >&2
  exit 1
}
if printf '%s\n' "${depends}" | grep -Eq 'libqt|pyside|pyinstaller'; then
  echo "Client package still depends on Qt." >&2
  exit 1
fi
installed_size="$(dpkg-deb -f "${deb}" Installed-Size)"
[[ "${installed_size}" -lt 5000 ]] || {
  echo "Client package Installed-Size ${installed_size} KiB is too large for a system-Python GTK client." >&2
  exit 1
}

[[ -s "${docs_root}/LICENSES/LicenseRef-XGC-NonCommercial-1.0.txt" ]]
printf '%s  %s\n' 8ef0acc5959c711a21a16006d3d2d4a5bd6a99ef738a511087cbb67c9fef90e2 \
  "${docs_root}/LICENSES/LicenseRef-XGC-NonCommercial-1.0.txt" | sha256sum -c --status
cmp "${docs_root}/THIRD_PARTY_NOTICES.md" "${repo_root}/THIRD_PARTY_NOTICES.md"
grep -Fq 'usr/lib/python3/dist-packages/xgc_stt/client_config.py' "${docs_root}/copyright"
grep -Fq 'MIT License' "${docs_root}/copyright"
if grep -Eq 'usr/lib/python3/dist-packages/xgc2_stt/|usr/share/metainfo/io[.]xgc2[.]stt-client' "${contents}"; then
  echo "Retired desktop identifiers found in the package." >&2
  exit 1
fi

# The release jobs install the package. Never let an extracted copy hide a
# missing or stale installed module. Local archive checks use a private prefix.
python_root="${extract_root}/usr/lib/python3/dist-packages"
if dpkg-query -W -f='${db:Status-Abbrev}' "${package}" 2>/dev/null | grep -q '^ii'; then
  [[ "$(dpkg-query -W -f='${Version}' "${package}")" == "$version" ]]
  binary=/usr/bin/xgc-stt-client
  python_root=/usr/lib/python3/dist-packages
  [[ -x "$binary" && -f /usr/share/applications/xgc-stt-client.desktop ]]
  [[ -f /usr/share/metainfo/com.xgroundcontrol.stt-client.metainfo.xml ]]
  dpkg --verify "${package}"
fi
export HOME="${smoke_home}" PYTHONNOUSERSITE=1 PYTHONDONTWRITEBYTECODE=1
export XDG_CONFIG_HOME="$HOME/config" XDG_RUNTIME_DIR="$HOME/run"
install -d -m 0700 "$XDG_CONFIG_HOME" "$XDG_RUNTIME_DIR"
export PYTHONPATH="${python_root}${PYTHONPATH:+:${PYTHONPATH}}"
actual="$("$binary" --version)"
[[ "$actual" == "xgc-stt-client ${version%%-*}" ]]
timeout --signal=TERM --kill-after=3 30 xvfb-run -a dbus-run-session -- \
  /usr/bin/python3 - "$binary" "$python_root" <<'PY'
from pathlib import Path
import subprocess
import sys
import time

from gi.repository import Gio, GLib
from xgc_stt import desktop_cli
from xgc_stt.desktop_support import send_running_instance

assert Path(desktop_cli.__file__).resolve() == Path(sys.argv[2]) / "xgc_stt/desktop_cli.py"
app = "com.xgroundcontrol.stt-client"
bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
client = subprocess.Popen([sys.argv[1]], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
try:
    end = time.monotonic() + 20
    while time.monotonic() < end:
        if client.poll() is not None:
            raise SystemExit("Tray process exited before readiness")
        if send_running_instance("ping", timeout=0.4):
            reply = bus.call_sync(
                "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "GetConnectionUnixProcessID",
                GLib.Variant("(s)", (app,)), GLib.VariantType.new("(u)"), Gio.DBusCallFlags.NONE, 2000, None,
            )
            if reply.unpack() == (client.pid,):
                break
        time.sleep(0.1)
    else:
        raise SystemExit("Desktop application and tray did not become ready")
    subprocess.run([sys.argv[1], "--settings"], timeout=3, check=True)
    if client.poll() is not None or not send_running_instance("ping"):
        raise SystemExit("Tray did not respond after the settings command")
finally:
    if client.poll() is None:
        client.terminate()
        try:
            client.wait(timeout=2)
        except subprocess.TimeoutExpired:
            client.kill()
            client.wait()
            raise SystemExit("Tray process did not stop")
PY
echo "Client Deb smoke test passed."
