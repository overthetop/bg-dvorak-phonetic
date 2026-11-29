# Tasks

## 1. Spike: fall-through across libxkbcommon versions

- [x] 1.1 Using a scratch `/etc/xkb`-style directory with the D2 shim and the layout, compile `bg`, `bg(phonetic)` and `bg(bg-dvorak-phonetic)` with `xkbcli compile-keymap --include <dir> --include-defaults` on Ubuntu 24.04 (libxkbcommon ~1.6), Ubuntu 26.04, Fedora and Arch (containers are fine). Record the `<AD01>` keysym for each in this task. Verify: `bg(phonetic)` gives `Cyrillic_ya` everywhere, and plain `bg` matches the result without the drop-in. If any system fails, switch D2 to generated forwarders and note the decision in design.md before starting group 2.
  - Results (2026-11-29, containers). The systems tested were Ubuntu 24.04 (libxkbcommon 1.6.0), Ubuntu 26.04 (1.13.1), Fedora 45 (1.13.1) and Arch (1.13.2). All have default section `bds` and 5 named `bg` variants.
  - Our layout: `<AD01>`=`Cyrillic_yu` and `<TLDE>`=`Cyrillic_softsign` on all four systems.
  - Per-variant fall-through works on all four, 1.6 included. Every stock variant compiles to the same `<AD01>` with and without the drop-in. (`<AD01>` in `bg(phonetic)` is `Cyrillic_ya`, as in the ctypes probe; the probe script's first parser was buggy.)
  - **The `include "%S/bg"` shim fails on 1.6.** That version does not expand `%S` in symbols includes ("Couldn't find file symbols/%S/bg"), so plain `bg` stops compiling.
  - **A shim with `include "bg(bds)"` works on all four.** The section is missing from the drop-in, so lookup falls through to the system file, and plain `bg` gives the same result as without the drop-in.
  - Generated forwarders are therefore not needed. D2 was updated instead (approved 2026-11-29): the shim names the system default section, read at install time.
- [x] 1.2 Confirm that no system `bg` file defines a section called `basic` (`grep -n 'xkb_symbols "basic"'` on each system above). Verify: no match. Otherwise pick an unused name and update D2.
  - 0 matches on all four systems.

## 2. Install script core and CI harness

- [x] 2.1 Create `linux/install.sh` (bash, `set -euo pipefail`) with argument parsing for `--uninstall`, `--no-input-source` and `--help`, a root check, and `$SUDO_USER` resolution. Verify: running it without root exits non-zero and changes nothing, and `--help` lists all options.
- [x] 2.2 Generate `/etc/xkb/symbols/bg` (marker line, D2 shim, then `linux/symbols-bg-dv`) and `/etc/xkb/rules/evdev.xml` (marker, a registry wrapper around `linux/evdev.xml`). Write each to a temporary file and rename it into place, mode 0644 (D2, D3, D4 step 5). Verify: both files exist with the marker, and `xkbcli compile-keymap --layout bg --variant bg-dvorak-phonetic` succeeds.
- [x] 2.3 Add the ownership check (D6): if either drop-in file exists without the marker, exit non-zero, print the path, and leave it untouched. Verify: a pre-seeded unmarked `/etc/xkb/rules/evdev.xml` is byte-identical after the run, and the exit status is non-zero.
- [x] 2.4 Create `tests/linux/run-scenarios.sh`. It creates a test user, runs scenario functions, and prints PASS/FAIL per scenario, with a non-zero exit on any failure. Add the scenarios fresh install, run without root, re-run (checksums identical after two runs), and foreign `/etc/xkb` file. Verify: it passes locally in an `ubuntu:26.04` container.
- [x] 2.5 Add `.github/workflows/linux-install.yml`. It triggers on push and pull_request and has the four-system matrix from D10 (ubuntu-24.04 runner plus ubuntu:26.04, fedora:latest and archlinux:latest containers). Each job installs bash, sudo, `xkbcli` and `xmllint`, then runs `tests/linux/run-scenarios.sh`. Verify: the workflow is green on a pushed branch, and a deliberately broken shim makes it red.
  - Locally (2026-11-29): `run-scenarios.sh` passes 5/5 in ubuntu:24.04, ubuntu:26.04, fedora:latest and archlinux:latest containers. A copy with a broken `<TLDE>` fails `fresh_install` with exit 1. On GitHub (branch `automate-linux-install`), runs 46250454378 and 46250738250 went red on the ubuntu-24.04 runner. The cause was a real bug: an inherited HOME/XDG_CONFIG_HOME pointed dconf at the caller's database. Fixed with a clean `env -i` environment for the user's processes. Run 46251022691 (`5b1ae4b`) is green on all four jobs. The red runs stand in for the deliberately broken push.

## 3. Verification step

- [x] 3.1 Implement D7: compile `bg(bg-dvorak-phonetic)` and check that `<AD01>` gives `Cyrillic_yu` and `<TLDE>` gives `Cyrillic_softsign`. Compile plain `bg` and every stock `bg` variant, with and without the drop-in, and compare the results. Check that `xkbcli list` shows our variant exactly once. If `xkbcli` is missing, exit with the package name for the detected distribution. Verify: the CI scenario "stock bg variants unchanged" passes, and a scenario with a hijacking shim (no default section) fails verification.
  - Done (2026-11-29): scenarios `stock_variants_unchanged`, `registry_listed_once` and `verify_rejects_hijack` pass on all four systems. Finding: on libxkbcommon 1.13.2 (Arch), a drop-in *without* a default section no longer hijacks plain `bg`; lookup falls through to the system default. The test therefore breaks the shim by pointing it at `bg(phonetic)` instead. The D2 shim is still needed for 1.6 through 1.13.1. The missing-`xkbcli` message is implemented but has no CI scenario, because `xkbcli` cannot be hidden from PATH cleanly in the test images.
- [x] 3.2 Restore the previous drop-in files when verification fails. Verify: a CI scenario that forces a verification failure leaves `/etc/xkb` as it was before the run, and the exit status is non-zero.
  - Done: `failed_verify_restores` passes on all four systems, and `verify_rejects_hijack` confirms a failed fresh install leaves no `/etc/xkb`.

## 4. Recovery from earlier manual installs

- [x] 4.1 Detect traces and damage in the resolved system XKB directory (`realpath /usr/share/X11/xkb`). That means `bg-dvorak-phonetic` in `symbols/bg` or `rules/evdev.xml`, a `bg` that fails to compile without the drop-in, or an `evdev.xml` that fails `xmllint --noout` (D4 step 3). Verify: CI scenarios for each seeded state report the detection in the script output.
- [x] 4.2 Find the owning package and reinstall it with dpkg/apt, rpm/dnf, pacman or zypper (D5). Exit non-zero, naming the file and the manual fix, when no manager is recognized or the reinstall fails. Verify: the CI scenarios README-style legacy install, duplicated install, old v1.1 block, truncated block and malformed `evdev.xml` all end with clean system files, working stock variants and a working layout, on every matrix system.
- [x] 4.3 Add the package-upgrade scenario: install, reinstall the XKB data package, and do not re-run the script. Verify: the layout still compiles and is listed exactly once.

## 5. Shadow warning and GNOME input source

- [x] 5.1 Warn when `~$SUDO_USER/.config/xkb/symbols/bg` or `~$SUDO_USER/.xkb/symbols/bg` exists (D4 step 7). Verify: a CI scenario seeds the file and finds the warning naming it.
- [x] 5.2 Implement D8: read the input sources as `$SUDO_USER` over their session bus, append `('xkb','bg+bg-dvorak-phonetic')` if missing, and keep the existing order. Skip this with `--no-input-source`. Print manual instructions when GNOME settings cannot be reached. Verify: CI scenarios run under `dbus-run-session` with `gsettings-desktop-schemas` installed for added, already present, opted out, and no session (install still succeeds, instructions printed).

## 6. Uninstall

- [x] 6.1 Implement `--uninstall`. It deletes only drop-in files that carry the marker, removes empty `/etc/xkb` subdirectories, and removes the `bg+bg-dvorak-phonetic` input source for `$SUDO_USER`. Verify: CI scenarios for uninstall after install (variant gone from compile and from the list, plain `bg` unchanged, input source removed) and for foreign files kept.

## 7. Documentation

- [x] 7.1 Rewrite the Linux sections of `README.md`. Cover: requirements (Wayland, `xkbcli` package per distribution), install (`sudo linux/install.sh`), the options, what the script changes on the system, uninstall, migrating from a manual install (the script restores the stock files automatically), the per-user shadow warning, and that X11 is not supported, with a pointer to the pre-1.3 manual method. Add a "Changes in v1.3.0" note and update the clone tag. Verify: every command in the README runs as written in an `ubuntu:26.04` container.
  - Done (2026-11-29): in `ubuntu:26.04`, an unprivileged user with real `sudo` ran the commands: the install without `xkbcli` (it names `libxkbcommon-tools`), then `apt install libxkbcommon-tools`, install, `--no-input-source` and `--uninstall`. All worked as documented. The `git clone --branch v1.3.0` line cannot run until the tag exists.
- [x] 7.2 Add a CI status badge for the `linux-install` workflow to the README. Verify: the badge renders on the branch's README on GitHub.
  - Done (2026-11-29): the badge endpoint returns "linux-install - passing", both with and without `?branch=automate-linux-install`.

## 8. Integration check

- [x] 8.1 Manual test on a GNOME Wayland machine (this repo's reference machine is Ubuntu 26.04). Run `sudo linux/install.sh`, log out and in, and confirm "Bulgarian (Dvorak phonetic)" shows in Settings and in the input-source switcher. Type `ь`/`Ь` on the grave key and a few letters. Switch to `bg+phonetic` and confirm it is unchanged. Then run `--uninstall`, log out and in, and confirm the layout is gone. Record the results in this task.
  - Done (2026-11-29, reported by the maintainer): all checks passed on Ubuntu 26.04 / GNOME 50 Wayland: install, the layout in Settings and the switcher, `ь`/`Ь` on the grave key, `bg+phonetic` unchanged, and uninstall.

## Workflow follow-up

- Tag the release `v1.3.0` once CI is green and 8.1 is done.
- Archive the change after review.
