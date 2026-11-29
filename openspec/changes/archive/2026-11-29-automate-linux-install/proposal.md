# Proposal

## Why

The Linux install is a manual copy-paste into `/usr/share/X11/xkb/symbols/bg` and `rules/evdev.xml`. Both files belong to the `xkb-data` package, so every package upgrade silently erases the layout. Hand edits also leave broken states behind: duplicated or half-pasted blocks, and stale v1.1 blocks. A half-pasted block leaves a system file that no longer compiles cleanly. Recent xkeyboard-config releases also moved the directory (`/usr/share/X11/xkb` is now a symlink to `/usr/share/xkeyboard-config-2`), which makes the README instructions even more fragile.

## What Changes

- Add a Linux install script, run with `sudo`, that installs the layout system-wide as libxkbcommon drop-in files under `/etc/xkb`. Packages never write there, so the install survives system upgrades with no hooks or re-apply step.
- On every run the script reconciles: it rewrites its own drop-in files, cleans up any earlier manual install in `/usr/share`, and verifies that the result compiles. It repairs package files it cannot parse by reinstalling them from the package manager.
- The drop-in keeps every stock Bulgarian layout working, plain `bg` included.
- The script adds the layout to the invoking user's GNOME input sources by default. A flag skips this. Other desktops get printed instructions.
- The script warns when a per-user XKB directory (`~/.config/xkb`, `~/.xkb`) would shadow the system install.
- The script offers an uninstall mode.
- Only Wayland sessions are supported. **BREAKING** for X11/Xorg users: the documented install no longer targets them.
- Rewrite the Linux section of the README around the script, including how to migrate from a manual install.
- Add a GitHub Actions workflow that runs the script on real Linux, across several distributions and libxkbcommon versions, through fresh, legacy, corrupted, repeated, upgrade and uninstall scenarios.

## Capabilities

### New Capabilities
- `linux-install`: how the layout is installed on Linux, kept installed across system upgrades, repaired from broken earlier installs, registered with the desktop, and removed.

### Modified Capabilities
- None. `letter-mapping` describes which characters the layout produces; that does not change.

## Impact

- New: the install script under `linux/`, and a workflow under `.github/workflows/`.
- `linux/symbols-bg-dv` and `linux/evdev.xml` stay the layout sources. The script builds the drop-in files from them.
- `README.md`: the Linux installation and upgrade sections.
- System files touched at install time: `/etc/xkb/symbols/bg` and `/etc/xkb/rules/evdev.xml` (created), plus a one-time cleanup of earlier manual edits in the system XKB directory.
- Runtime dependency: a Wayland compositor that uses libxkbcommon (GNOME, KDE Plasma, sway and others). The verification step uses the `xkbcli` tool from `libxkbcommon-tools` (Debian/Ubuntu package name).
