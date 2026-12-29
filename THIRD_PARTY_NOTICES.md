# Desktop client dependencies

The `xgc-stt-client` Debian package does not bundle a Python interpreter or Qt.
It depends on distribution packages and keeps original XGC2 client code under
the repository MIT license.

| Component | Source | License |
| --- | --- | --- |
| CPython | Ubuntu `python3` | Python-2.0 and CNRI-Python |
| GTK 3 / PyGObject | Ubuntu `python3-gi`, `gir1.2-gtk-3.0` | LGPL-2.1-or-later |
| Ayatana AppIndicator or AppIndicator3 | Ubuntu `gir1.2-ayatanaappindicator3-0.1` or `gir1.2-appindicator3-0.1` | GPL-3.0-or-later / LGPL-2.1-or-later |
| websocket-client | Ubuntu `python3-websocket` | Apache-2.0 |
| PyAudio / PortAudio | Ubuntu `python3-pyaudio` | MIT |
| python-sounddevice / PortAudio | Ubuntu `python3-sounddevice` (22.04+, optional) | MIT |
| python-xlib | Ubuntu `python3-xlib` | LGPL-2.1-or-later |

Debian systems also provide the GNU license texts under
`/usr/share/common-licenses`.

- https://gitlab.gnome.org/GNOME/gtk
- https://github.com/AyatanaIndicators/libayatana-appindicator
- https://github.com/websocket-client/websocket-client
- https://github.com/python-xlib/python-xlib
- https://github.com/PortAudio/portaudio
