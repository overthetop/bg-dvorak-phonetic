# What is that?

[![linux-install](https://github.com/overthetop/bg-dvorak-phonetic/actions/workflows/linux-install.yml/badge.svg)](https://github.com/overthetop/bg-dvorak-phonetic/actions/workflows/linux-install.yml)

`Bulgarian Dvorak Phonetic Keyboard Layout`

If you wonder what Dvorak is you can read more here https://en.wikipedia.org/wiki/Dvorak_keyboard_layout
This one is a traditional `Bulgarian Dvorak Keyboard Layout` that maps the `US Dvorak` keys to the `Bulgarian Cyrillic` alphabet.

Dvorak is an alternative typing layout for English based languages. It is one of the most popular alternative layouts and if you have invested into Dvorak and haven't maintained your Qwerty touchtyping it can be quite awkward to go back.

Cyrillic Phonetic is a keyboard layout that is designed to make typing Cyrillic for native english speakers easier, by transliterating (finding similar sounds and letters across both languages) the keys. This often makes learning to type Cyrillic easier for English speakers because it doesn't require memorizing a completly new layout that is the typical Cyrillic layout.

Linux Layout
![alt text](https://github.com/overthetop/bg-dvorak-phonetic/blob/main/linux/layout.jpg?raw=true)

Mac OS Layout
![alt text](https://github.com/overthetop/bg-dvorak-phonetic/blob/main/mac-os/layout.jpg?raw=true)

# Changes in v1.3.0

 - Linux: a new install script, `linux/install.sh`, installs the layout for all users. The install survives system upgrades, and running the script again repairs a broken or outdated install.
 - **Breaking:** only Wayland sessions are supported on Linux. See [X11 / Xorg](#x11--xorg) below.

# Changes in v1.2.0

 - Added the soft sign `ь` / `Ь`. It is on the grave/tilde key (left of `1`); on ISO Mac keyboards it is the key beside left Shift. This replaces the duplicate `ч` on Mac OS.
 - **Breaking:** `` ` `` and `~` moved from that key's plain/Shift levels to `AltGr` / `AltGr + Shift` on Linux and `Option` / `Option + Shift` on Mac OS.

# Upgrading from an earlier version

 - Mac OS: replace `~/Library/Keyboard Layouts/bg-dvorak-phonetic.bundle` with the new one, then log out and back in.
 - Linux: run the install script from the new version (see below). It also cleans up an install made by hand with the old instructions, so there is nothing to undo first.

# Instalation Mac OS
 
 - Clone this git repository on your local computer `git clone --depth 1 --branch v1.3.0 https://github.com/overthetop/bg-dvorak-phonetic.git`
 - The layout is created with `Ukelele` `v.3.5.7` https://software.sil.org/ukelele/, but you don't need to install it
 - Copy `/mac-os/bg-dvorak-phonetic.bundle` dir into `~/Library/Keyboard Layouts`
 - Go to System Settings -> Keyboard on your Mac machine and hit the + button
 - Select your layout `bg-dvorak-phonetic` from the list and add it
 - You should be able to switch layouts with `^ + Space` shortcut and use it right away 

# Installation Linux

## Requirements

 - A Wayland session: GNOME, KDE Plasma, sway, or any other compositor built on libxkbcommon.
 - `xkbcli`, which the script uses to check the install:

   | Distribution | Install with |
   |---|---|
   | Debian, Ubuntu | `sudo apt install libxkbcommon-tools` |
   | Fedora | `sudo dnf install libxkbcommon-utils` |
   | Arch | `sudo pacman -S libxkbcommon` (usually already installed) |

## Install

```sh
git clone --depth 1 --branch v1.3.0 https://github.com/overthetop/bg-dvorak-phonetic.git
cd bg-dvorak-phonetic
sudo linux/install.sh
```

Then log out and back in. On GNOME, the script has already added "Bulgarian (Dvorak phonetic)" to your input sources (`Super + Space` switches layouts). On other desktops, add it in the keyboard settings: it is listed under Bulgarian.

Options:

 - `--no-input-source`: do not add the layout to your GNOME input sources.
 - `--uninstall`: remove the layout again (see below).

You can run the script again at any time, for example after pulling a newer version. It updates the install, and leaves it as it is when nothing changed.

## What the script changes

 - It creates `/etc/xkb/symbols/bg` and `/etc/xkb/rules/evdev.xml`. No package owns these files, so system upgrades do not remove the layout. The first file also forwards plain "Bulgarian" and every other Bulgarian layout to the system's own definitions, so they keep working as before.
 - It does not overwrite files in `/etc/xkb` that it did not create. If one is in the way, it stops and tells you which.
 - If your system XKB files contain an install made by hand with the old instructions, or are damaged, it restores them by reinstalling their package (`xkb-data` or `xkeyboard-config`). This needs the package manager and usually a network connection.
 - It checks the result before finishing. If the check fails, it puts `/etc/xkb` back the way it was.
 - On GNOME it appends the layout to the input sources of the user who ran `sudo`. Your existing layouts and their order stay the same.

If you have your own `~/.config/xkb/symbols/bg` or `~/.xkb/symbols/bg`, it takes precedence over the system-wide install. The script warns you about it.

## Uninstall

```sh
sudo linux/install.sh --uninstall
```

This removes the two files in `/etc/xkb`, and the GNOME input source. Then log out and back in.

## X11 / Xorg

X11 sessions are not supported. Xorg does not read `/etc/xkb`, so the layout installed by the script is not visible there. If you need X11, you can still install the layout by hand as described in [v1.2.0](https://github.com/overthetop/bg-dvorak-phonetic/tree/v1.2.0#installation-linux). That install is lost on every upgrade of the `xkb-data` / `xkeyboard-config` package.
