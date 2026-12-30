# Speech-to-text desktop client

Linux tray client for a streaming speech-to-text service. It supports a
configurable keyboard shortcut, live text preview and insertion at the cursor.

The client includes one noncommercial module for settings and migration.
Read the [license scope](#licensing) before using or distributing it.

## Installation

With the XGroundControl APT repository configured on Ubuntu 20.04, 22.04 or 24.04, run

~~~sh
sudo apt update
sudo apt install xgc-stt-client
xgc-stt-client --version
~~~

Launch the client from the desktop menu. Open Settings to enter the endpoint
and API key for a service you operate or trust. The client transmits microphone
audio to that endpoint during recording. Autostart is off by default.
On Wayland, use the clipboard when automatic insertion is unavailable.

## Settings and upgrades

The client stores settings and the service key in
`$XDG_CONFIG_HOME/xgc-stt/client.json` (normally `~/.config/xgc-stt/client.json`).
The directory must be owned by you with mode `0700`. The file must be a
private regular file with mode `0600` and a single link.

On first use, the client moves a valid older `xgc2-stt/client.json` on
the same filesystem without replacing any existing file. Close all instances
before upgrading. If both files exist, back them up privately, choose the
settings you want, and keep only that file under `xgc-stt`. Check ownership
and permissions before retrying. Never upload either file to a support ticket.

The desktop command, shortcut and autostart filename are unchanged. A desktop
environment that stores permissions by application ID may request confirmation
again for `com.xgroundcontrol.stt-client`. Rerun the source installer if your
user launcher still refers to an earlier source checkout.

## Licensing

The existing client code retains the [MIT license](LICENSE). Only
[`src/xgc_stt/client_config.py`](src/xgc_stt/client_config.py) is covered by
[LicenseRef-XGC-NonCommercial-1.0](THIRD_PARTY_NOTICES.md#settings-module-terms).
It handles private settings and migration. The package includes both texts.
System libraries keep their own terms. See [dependency notices](THIRD_PARTY_NOTICES.md).

## Build

On an amd64 or arm64 Linux machine with Git and Docker, select the Ubuntu release.

~~~sh
./.xgc2/scripts/build_client_deb_in_docker.sh --distribution noble
~~~

The package uses Ubuntu's Python and GTK packages. See LICENSE and
THIRD_PARTY_NOTICES.md for attribution.
