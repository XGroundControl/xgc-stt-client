# Speech-to-text desktop client

Linux tray client for a streaming speech-to-text service. It supports a
configurable keyboard shortcut, live text preview and insertion at the cursor.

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

## Build

On an amd64 or arm64 Linux machine with Git and Docker, select the Ubuntu release.

~~~sh
./.xgc2/scripts/build_client_deb_in_docker.sh --distribution noble
~~~

The package uses Ubuntu's Python and GTK packages. See LICENSE and
THIRD_PARTY_NOTICES.md for attribution.
