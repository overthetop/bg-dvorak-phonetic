#!/usr/bin/env bash
# Install what tests/linux/run-scenarios.sh needs, on Debian/Ubuntu, Fedora or Arch.
# Run as root. Used by CI; also handy in a throwaway container.
set -euo pipefail

if command -v apt-get >/dev/null; then
	export DEBIAN_FRONTEND=noninteractive
	apt-get update -q
	apt-get install -y -q libxkbcommon-tools xkb-data libxml2-utils passwd util-linux \
		libglib2.0-bin gsettings-desktop-schemas dconf-gsettings-backend dconf-service dbus-daemon
elif command -v dnf >/dev/null; then
	dnf install -y -q libxkbcommon-utils xkeyboard-config libxml2 shadow-utils util-linux diffutils \
		glib2 gsettings-desktop-schemas dconf dbus-daemon
elif command -v pacman >/dev/null; then
	pacman -Sy --noconfirm --needed libxkbcommon xkeyboard-config libxml2 shadow util-linux diffutils \
		glib2 gsettings-desktop-schemas dconf dbus
else
	echo "unsupported distribution: no apt-get, dnf or pacman" >&2
	exit 1
fi
