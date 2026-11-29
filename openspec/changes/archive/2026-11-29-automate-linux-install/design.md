# Design

## Context

See proposal.md - Why. Facts checked on Ubuntu 26.04 (GNOME 50 on Wayland, libxkbcommon 1.13.1, xkb-data 2.46):

- `/usr/share/X11/xkb` is a symlink to `/usr/share/xkeyboard-config-2`.
- libxkbcommon's compiled-in search order is `$XDG_CONFIG_HOME/xkb` (`~/.config/xkb`), then `~/.xkb`, then `/etc/xkb`, then the system XKB directory. Package managers never write to `/etc/xkb`.
- mutter and gnome-desktop both link libxkbregistry. GNOME's layout list therefore comes from the same search paths.
- These were tested by calling the libraries directly, not inside a real session:
  - A `/etc/xkb`-style `symbols/bg` that contains only our section makes plain `bg` resolve to our layout (`<AD01>` gives `Cyrillic_yu` instead of `comma`). With a first section `default xkb_symbols "basic" { include "%S/bg" };`, plain `bg` gives `comma` again.
  - Variants that are not in the drop-in file (`bg(phonetic)`) fall through to the system file.
  - A partial `rules/evdev.xml` with only `bg > variantList > bg-dvorak-phonetic` merges into the registry. The variant shows up next to the stock `bg` variants.

## Goals / Non-Goals

**Goals:**
- No file the script writes is owned by a package.
- One code path handles fresh installs, re-runs, upgrades and recovery.
- The script runs on any systemd or non-systemd distribution with a libxkbcommon-based Wayland compositor. Only the repair step depends on the package manager.

**Non-Goals:**
- X11/Xorg sessions. Xorg's `xkbcomp` does not search `/etc/xkb`.
- Selecting the layout on the GDM login screen (`localectl`). The layout is available to GDM but is not selected there.
- Registering input sources on KDE, sway or other non-GNOME desktops. The script prints instructions instead.
- A per-user install mode.
- Installing with `curl | sh`. The script runs from a clone or a release tarball.

## Decisions

### D1. libxkbcommon drop-ins in `/etc/xkb` rather than patching `/usr/share`
We install `/etc/xkb/symbols/bg` and `/etc/xkb/rules/evdev.xml`. They survive upgrades because no package owns them. No hook or watcher is needed.

Alternatives rejected:
- **Keep patching `/usr/share` and re-apply after upgrades** using package-manager hooks (apt `DPkg::Post-Invoke`, pacman `.hook`, dnf5 actions) or a systemd `.path` unit. This is only needed for X11, which is out of scope. It needs one mechanism per package manager or init system. The layout also stays broken in the window between an upgrade and the re-apply.
- **`~/.config/xkb` (per-user).** It needs no root, but GDM and other users cannot see it. Dropped by decision.

### D2. The drop-in `symbols/bg` starts with a forwarding default section
The file the script generates is:

```
// managed by bg-dvorak-phonetic -- do not edit
default partial alphanumeric_keys
xkb_symbols "basic" { include "bg(<system default>)" };

<contents of linux/symbols-bg-dv>
```

The drop-in has to be named `bg` so the layout stays a variant of `bg` (`bg+bg-dvorak-phonetic`). That name makes it shadow the system file. libxkbcommon tries the next search path when a section is missing from the first `bg` file it finds (spike, task 1.1: works on 1.6.0 through 1.13.2), so stock variants such as `bg(phonetic)` resolve to the system file. The default section keeps plain `bg` on the system's default.

`<system default>` is the name of the section marked `default` in the system `bg` file. The script reads it on every run; today it is `bds` on Ubuntu 24.04/26.04, Fedora and Arch. The drop-in has no section with that name, so the include falls through to the system file.

Alternatives rejected:
- `include "%S/bg"`: libxkbcommon 1.6 does not expand `%S` in symbols includes, so plain `bg` stops compiling on Ubuntu 24.04 (spike, task 1.1).
- `%S` where it is supported and the section name elsewhere: a version check and a second code path, only to guard against an unlikely rename.
- Generated forwarders for every stock variant: not needed, because the per-variant fall-through works on every version tested.

The name `basic` must not collide with a real `bg` section. The spike found none on any tested system (task 1.2).

Alternative rejected: a separate symbols file such as `symbols/bg_dvorak_phonetic`. It avoids shadowing, but turns the layout into a new top-level layout instead of a variant of Bulgarian. That changes how it is selected and listed, and it breaks the `bg+bg-dvorak-phonetic` input-source id that existing users already have.

### D3. Partial registry file
`/etc/xkb/rules/evdev.xml` is a complete `xkbConfigRegistry` document. Its only content is the `bg` layout with our single variant, wrapped around the contents of `linux/evdev.xml`. There is no `rules/evdev` rules file: rule resolution falls through to the system file, and a stock variant name needs no rules entry.

### D4. Reconcile, don't patch
Every run performs the same steps:

1. Check root, and resolve `$SUDO_USER`.
2. Resolve the real system XKB directory (`realpath /usr/share/X11/xkb`).
3. **Check ownership:** stop if `/etc/xkb/symbols/bg` or `/etc/xkb/rules/evdev.xml` exists without our marker (D6). This runs first so that a refused install changes nothing.
4. **Recover the system files:** if they mention `bg-dvorak-phonetic`, any section of the `bg` symbols file fails to compile, or the registry fails to parse, restore them from their package (D5). Every section is checked because libxkbcommon parses only up to the section it needs: damage near the end of the file breaks only the sections after it.
5. **Write the drop-in files** from scratch: write to a temporary file in the same directory, then rename it into place. Mode 0644.
6. **Verify** (D7). On failure, restore the previous drop-in files and exit non-zero.
7. **Check shadowing** in `~$SUDO_USER/.config/xkb` and `~$SUDO_USER/.xkb`.
8. **Register the input source** (D8) unless `--no-input-source` is given.

Because step 5 always rewrites both files from the repository sources, re-running and upgrading the layout come for free.

### D5. Repair by package reinstall, not by editing files in place
Earlier manual installs have no markers. Removing a hand-pasted block reliably would mean brace matching in xkb syntax and element removal in XML, and both are fragile. Instead the script finds the package that owns each file and reinstalls it:

| Find the owner | Reinstall it |
|---|---|
| `dpkg -S` | `apt-get install --reinstall` |
| `rpm -qf` | `dnf reinstall` |
| `pacman -Qo` | `pacman -S --noconfirm` |
| `rpm -qf` (openSUSE) | `zypper install -f` |

Any trace of our layout, any duplicate copy and any damage all get the same remedy. If no package manager is recognized, or the reinstall fails (offline, for example), the script exits non-zero and names the file and the manual fix.

Alternative rejected: an in-place strip, with reinstall only as a fallback. It is two code paths for the same outcome.

### D6. Ownership marker; refuse rather than merge foreign files
Both drop-in files carry a first-line marker comment. A file without the marker is foreign. The script then stops with an explanation, which the spec allows ("or stop"). Merging into an administrator's own `rules/evdev.xml` or `symbols/bg` is rare and risky to do automatically. Uninstall deletes only files that carry the marker, and removes `/etc/xkb` subdirectories only when they are empty.

### D7. Verification with `xkbcli`
After writing the files, the script:
- compiles `bg(bg-dvorak-phonetic)` and checks that `<AD01>` gives `Cyrillic_yu` and `<TLDE>` gives `Cyrillic_softsign`;
- compiles plain `bg` and compares the result with a compile made without the drop-in (`XKB_CONFIG_EXTRA_PATH` pointed at an empty directory and `HOME` at an empty directory, so only the system files are used);
- lists the registry and checks the variant appears exactly once.

All of this uses `xkbcli` (`compile-keymap`, `list`). If `xkbcli` is missing, the script names the package to install (`libxkbcommon-tools` on Debian/Ubuntu, `libxkbcommon-utils` on Fedora, part of `libxkbcommon` on Arch). Verification is mandatory, not optional: without it, a broken install would only show up at the next login.

### D8. GNOME input source as `$SUDO_USER`
The script reads `org.gnome.desktop.input-sources sources` as the invoking user, using `sudo -u "$SUDO_USER"` with `DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/<uid>/bus`. It appends `('xkb','bg+bg-dvorak-phonetic')` if missing and writes the list back. If there is no session bus, no `gsettings`, or no GNOME schema, it prints the manual `gsettings` command or the Settings path and continues; the install still succeeds. Uninstall removes that entry only.

### D9. Bash script with a small dependency set
`linux/install.sh` (with `--uninstall` and `--no-input-source`) uses bash, coreutils, `xkbcli`, and optionally `xmllint` for the registry parse check. `xkbcli list` failing also counts as a parse failure. It has no Python dependency, because minimal Arch and Fedora installs may lack Python. The script finds its sources relative to its own location.

### D10. CI: a scenario runner, run on a distribution matrix
`.github/workflows/linux-install.yml` runs `tests/linux/run-scenarios.sh` on every push and pull request:

| Job | libxkbcommon | Why |
|---|---|---|
| `ubuntu-24.04` runner | ~1.6 | older release (tests the D2 fall-through) |
| `ubuntu:26.04` container | 1.13 | the reference system above |
| `fedora:latest` container | current | rpm/dnf path in D5 |
| `archlinux:latest` container | latest | pacman path in D5 |

Each job installs `xkbcli` and creates an unprivileged test user to act as `$SUDO_USER`. It then runs each spec scenario against a freshly restored system XKB package: fresh, legacy, duplicate, old-version, truncated, malformed XML, re-run (checksums), package reinstall, foreign `/etc/xkb` file, shadow warning, input source (via `dbus-run-session` with the GNOME schemas installed), and uninstall. The truncated and malformed scenarios seed damage first and then expect a reinstall. The runner prints a pass/fail line per scenario and exits non-zero if any fail.

## Risks / Trade-offs

- [A future xkb-data release renames the default `bg` section and drops the old name, so the D2 shim's include no longer resolves and plain `bg` fails to compile until the script runs again] → the script re-reads the name on every run, and verification (D7) fails loudly when plain `bg` does not compile. Renames of this section are rare.
- [The per-variant fall-through D2 relies on could change in a future libxkbcommon] → the CI matrix includes the 24.04 runner and `latest` images, so a change shows up as a failing stock-variant scenario.
- [A future libxkbcommon might change how search paths or `%S` resolve] → the CI matrix tracks `latest` images, and the verify step fails loudly on the machine instead of at the next login.
- [Repairs need the package manager and usually the network] → the script runs this only when the system files show traces or damage, and exits non-zero with a manual fix when it cannot.
- [Tested only by calling the libraries directly, not a real GNOME login] → add a manual pre-release check (task) on a GNOME Wayland machine: log in, find the layout in Settings, type with it.
- [X11 users lose the documented install] → the README says plainly that X11 is unsupported, and keeps a short note pointing to the pre-1.3 manual method.
- [An existing manual install is removed by the reinstall in step 3] → intended. The README explains that the script replaces it.

## Migration Plan

1. Existing manual installers run `sudo linux/install.sh`. Step 3 restores the stock system files, and the drop-in takes over. Their `bg+bg-dvorak-phonetic` input source keeps working, because the id is unchanged.
2. Rollback: `sudo linux/install.sh --uninstall`.
3. Release as v1.3.0 and update the clone command in the README.

## Open Questions

- Login-screen selection through `localectl`, and whether it accepts a variant defined only in `/etc/xkb`. This is deferred; it does not affect this design.
