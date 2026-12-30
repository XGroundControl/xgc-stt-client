# Desktop client dependencies

The `xgc-stt-client` package uses the distribution Python and GTK libraries.
Existing client code remains under [MIT](LICENSE). Only
`src/xgc_stt/client_config.py`, the settings storage and migration module,
uses [LicenseRef-XGC-NonCommercial-1.0](#settings-module-terms).
The Debian copy is installed under `/usr/lib/python3/dist-packages/xgc_stt/`.
Both licenses accompany the client. No external library is included in the
client payload. Consult each installed system package's copyright file for
the exact notices applying to that version.

| Component | Source | License |
| --- | --- | --- |
| CPython | Ubuntu `python3` | Python-2.0 and CNRI-Python |
| GTK 3 / PyGObject | Ubuntu `python3-gi`, `gir1.2-gtk-3.0` | LGPL-2.1-or-later |
| Ayatana AppIndicator or AppIndicator3 | Ubuntu `gir1.2-ayatanaappindicator3-0.1` or `gir1.2-appindicator3-0.1` | For Ubuntu Noble, Ayatana src/app-indicator.c and .h are LGPL-2.1 or LGPL-3. See /usr/share/doc/libayatana-appindicator3-1/copyright for the distribution’s GPL and LGPL file scopes. The fallback uses its own package terms. |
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

## Settings module terms

XGC Noncommercial Research and Education License 1.0
SPDX-License-Identifier: LicenseRef-XGC-NonCommercial-1.0

1. Scope

This license applies only to material expressly identified as covered by
this license by its copyright holder. It does not change any license on
third-party material, any rights previously granted, or any rights that
cannot be limited under applicable law.

2. Permission

Each holder of copyright in the covered material grants you a nonexclusive,
worldwide, royalty-free copyright license to use, copy, study, modify,
and redistribute the covered material in source or executable form solely
for noncommercial research, teaching, learning, evaluation and reproduction
of research results. All permission is subject to the conditions below.

3. Noncommercial purposes only

Use for commercial advantage or monetary compensation requires separate
prior written authorization from the relevant rights holders. This includes
commercial product development, commercial production or operations,
integration in a commercial offering, paid services and research performed
under a commercial development contract. These conditions apply to modified
and unmodified versions regardless of the type of organization using them.

4. Redistribution

Preserve the copyright and attribution notices, provide this license with
every copy you redistribute, identify your changes, and keep the covered
material under these terms. Do not imply endorsement by the rights holders.
No trademark rights are granted. Material licensed separately remains under
its own terms.

5. Reservation and disclaimer

All other rights are reserved. To the extent permitted by law, the material
is provided as is, without express or implied warranties, including fitness
for a particular purpose, merchantability and noninfringement. To the extent
permitted by law, the rights holders are not liable for claims or damages
arising from use of the material.
