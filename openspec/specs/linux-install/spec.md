# linux-install Specification

## Purpose

Defines how the layout is installed on Linux Wayland desktops: how it is installed system-wide, kept working across system upgrades, repaired from broken earlier installs, registered with GNOME, checked automatically, and removed.

## Requirements

### Requirement: One-command system-wide install
Running the install script with root privileges SHALL make the `bg-dvorak-phonetic` variant of the `bg` layout available to every user on the machine in Wayland sessions. The script SHALL refuse to run without root privileges and SHALL exit non-zero when installation fails.

#### Scenario: Fresh install
- **WHEN** an administrator runs the install script with `sudo` on a machine that has never had the layout
- **THEN** the `bg(bg-dvorak-phonetic)` layout compiles, and its keys produce the characters defined by the `letter-mapping` capability

#### Scenario: Run without root
- **WHEN** a user runs the install script without root privileges
- **THEN** the script exits non-zero without changing any file and says that it must be run with `sudo`

#### Scenario: Available to other users
- **WHEN** the install has completed and a different user on the same machine starts a Wayland session
- **THEN** that user can select "Bulgarian (Dvorak phonetic)"

### Requirement: Install survives system upgrades
The installed layout SHALL keep working after the distribution's XKB data package is upgraded or reinstalled, without re-running the script.

#### Scenario: XKB data package reinstalled
- **WHEN** the layout is installed and the system's XKB data package is then reinstalled or upgraded
- **THEN** `bg(bg-dvorak-phonetic)` still compiles and still appears in the layout list, without the script being run again

### Requirement: Stock Bulgarian layouts are unaffected
Installing the layout SHALL NOT change what the system's own `bg` layout or any of its existing variants produce.

#### Scenario: Plain Bulgarian layout unchanged
- **WHEN** the layout is installed
- **THEN** the plain `bg` layout produces the same keysyms as it does on a system without the install

#### Scenario: Other Bulgarian variants unchanged
- **WHEN** the layout is installed
- **THEN** every variant of `bg` shipped by the system, such as `phonetic`, still compiles and produces the same keysyms as before

### Requirement: Layout listed by the desktop
The variant SHALL appear in the layout registry under the `bg` layout exactly once, with the description "Bulgarian (Dvorak phonetic)".

#### Scenario: Listed once
- **WHEN** the layout registry is queried after install
- **THEN** exactly one `bg` variant named `bg-dvorak-phonetic` is listed, described as "Bulgarian (Dvorak phonetic)"

### Requirement: Re-running is safe
Running the install script again SHALL leave the system in the same state as a single run, and SHALL also install the layout version shipped with the script being run.

#### Scenario: Second run changes nothing
- **WHEN** the install script is run twice in a row with the same version
- **THEN** after the second run every file the script manages is byte-identical to what it was after the first run

#### Scenario: Upgrade to a newer layout version
- **WHEN** an older version of the layout is installed and the script from a newer version is run
- **THEN** only the newer layout is installed and no trace of the older one remains

### Requirement: Recovers from earlier manual installs
The script SHALL remove every trace of the layout from the system's package-owned XKB files, so that layout copies left there by hand-edits do not remain. This covers a single copy, duplicate copies, older versions, and partially pasted copies.

#### Scenario: README-style manual install present
- **WHEN** the layout was earlier appended to the system `symbols/bg` file and its variant inserted into the system `rules/evdev.xml`
- **THEN** after the script runs, neither system file contains the layout, and the layout works from the new install

#### Scenario: Duplicated manual install
- **WHEN** the system files contain the layout block or variant entry more than once
- **THEN** after the script runs, none remain in the system files, and the variant is listed exactly once

#### Scenario: Old layout version present
- **WHEN** the system `symbols/bg` file contains an older version of the layout block
- **THEN** after the script runs, the grave key produces `ь`, as the current layout defines

### Requirement: Repairs damaged system XKB files
When a package-owned XKB file the script needs cannot be parsed or compiled, the script SHALL restore the file from the distribution's package manager and then complete the install. If the script cannot restore the file, it SHALL exit non-zero and say which file is damaged.

#### Scenario: Half-pasted block
- **WHEN** the system `symbols/bg` file contains a truncated layout block
- **THEN** after the script runs, the system file is restored, every stock `bg` variant compiles, and `bg(bg-dvorak-phonetic)` works

#### Scenario: Damaged section without a trace of the layout
- **WHEN** a section of the system `symbols/bg` file does not compile, and the file does not mention the layout
- **THEN** after the script runs, the system file is restored, and every stock `bg` variant compiles

#### Scenario: Malformed registry file
- **WHEN** the system `rules/evdev.xml` is not well-formed XML
- **THEN** after the script runs, the file is restored and the layout registry parses

### Requirement: Does not overwrite foreign configuration
The script SHALL NOT overwrite or delete files in the system-wide XKB configuration directory that it did not create. When such a file is in its way, the script SHALL either preserve that file's existing content alongside its own or stop with a non-zero exit and an explanation.

#### Scenario: Existing administrator rules file
- **WHEN** `/etc/xkb/rules/evdev.xml` already exists and was not written by the script
- **THEN** after the script runs, every layout and variant that file defined is still defined, or the script exits non-zero without having modified it

### Requirement: Warns about shadowing per-user configuration
The script SHALL warn when the invoking user's per-user XKB directory contains a `bg` symbols file, because that file takes precedence over the system-wide install.

#### Scenario: Per-user symbols file present
- **WHEN** the invoking user has `~/.config/xkb/symbols/bg` or `~/.xkb/symbols/bg`
- **THEN** the script prints a warning naming that file and explaining that it overrides the system-wide install

### Requirement: Adds the GNOME input source by default
By default, the script SHALL add `bg+bg-dvorak-phonetic` to the end of the invoking user's GNOME input sources, unless it is already present. A command-line option SHALL turn this off. Existing input sources and their order SHALL NOT change.

#### Scenario: Added to GNOME input sources
- **WHEN** the invoking user runs GNOME and does not have the layout in their input sources
- **THEN** after the script runs, their input sources list the existing entries in the same order, followed by `bg+bg-dvorak-phonetic`

#### Scenario: Already present
- **WHEN** the invoking user's input sources already contain `bg+bg-dvorak-phonetic`
- **THEN** the input sources are unchanged

#### Scenario: Opted out
- **WHEN** the script is run with the option that turns off input-source registration
- **THEN** the user's input sources are unchanged

#### Scenario: No GNOME session available
- **WHEN** the invoking user's GNOME settings cannot be reached, for example when the user is not on GNOME or has no session
- **THEN** the install still succeeds, and the script prints how to add the layout by hand

### Requirement: Uninstall
The script SHALL provide an uninstall mode that removes everything it installed, including the GNOME input source it added. Stock Bulgarian layouts SHALL keep working afterwards.

#### Scenario: Uninstall after install
- **WHEN** the layout is installed and the script is run in uninstall mode
- **THEN** `bg(bg-dvorak-phonetic)` no longer compiles or appears in the layout registry, the invoking user's input sources no longer contain it, and plain `bg` produces the same keysyms as on a system that never had the install

#### Scenario: Foreign configuration kept
- **WHEN** the script is run in uninstall mode and `/etc/xkb` contains files or definitions the script did not create
- **THEN** those files and definitions remain

### Requirement: Install verified on every change
The repository SHALL run an automated check, on every push and pull request, that runs the install script on real Linux systems. The check SHALL cover at least one older and one current libxkbcommon release, and the fresh install, manual-install recovery, damaged-file repair, re-run, package-upgrade, foreign-configuration and uninstall scenarios of this capability. It SHALL fail when any of them fails.

#### Scenario: Regression caught
- **WHEN** a change makes any covered scenario fail on any covered system
- **THEN** the check fails for that push or pull request
