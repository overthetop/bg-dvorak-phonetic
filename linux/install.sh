#!/usr/bin/env bash
# Install the Bulgarian Dvorak phonetic layout system-wide for Wayland sessions.
#
# The layout is installed as libxkbcommon drop-in files under /etc/xkb, which no
# package owns, so it survives system upgrades. Every run rewrites those files
# from the sources next to this script, so running it again is always safe.
#
# Usage: sudo ./install.sh [--no-input-source] [--uninstall]

set -euo pipefail

readonly SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly SRC_SYMBOLS="$SCRIPT_DIR/symbols-bg-dv"
readonly SRC_REGISTRY="$SCRIPT_DIR/evdev.xml"

readonly VARIANT="bg-dvorak-phonetic"
readonly ETC_XKB="/etc/xkb"
readonly DROPIN_SYMBOLS="$ETC_XKB/symbols/bg"
readonly DROPIN_REGISTRY="$ETC_XKB/rules/evdev.xml"
# Text of the first-line comment that marks a file as ours. It must not contain
# "--", which is not allowed inside an XML comment.
readonly MARKER="managed by bg-dvorak-phonetic install.sh; do not edit"

opt_input_source=1
opt_uninstall=0
target_user=""

log()  { printf '%s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die()  { printf 'error: %s\n' "$*" >&2; exit 1; }

usage() {
	cat <<EOF
Usage: sudo $0 [options]

Install the Bulgarian (Dvorak phonetic) keyboard layout for all users
(Wayland sessions). Safe to run again: it repairs and updates the install.

Options:
  --no-input-source  do not add the layout to your GNOME input sources
  --uninstall        remove the layout and everything this script installed
  -h, --help         show this help
EOF
}

parse_args() {
	while (($#)); do
		case "$1" in
			--no-input-source) opt_input_source=0 ;;
			--uninstall) opt_uninstall=1 ;;
			-h | --help) usage; exit 0 ;;
			*) usage >&2; exit 2 ;;
		esac
		shift
	done
}

require_root() {
	if [[ $EUID -ne 0 ]]; then
		die "this script changes system files; run it with sudo: sudo $0${*:+ $*}"
	fi
}

# The user who ran sudo. Their GNOME settings and per-user XKB files are the
# ones we look at. Empty when run directly as root.
resolve_target_user() {
	if [[ -n "${SUDO_USER:-}" && "$SUDO_USER" != root ]] && id -u "$SUDO_USER" >/dev/null 2>&1; then
		target_user="$SUDO_USER"
	fi
}

# The real system XKB directory. /usr/share/X11/xkb is a symlink to
# /usr/share/xkeyboard-config-2 on newer distributions.
system_xkb_dir() {
	local d
	d="$(realpath -e /usr/share/X11/xkb 2>/dev/null)" ||
		die "no system XKB data found at /usr/share/X11/xkb; install your distribution's xkeyboard-config / xkb-data package"
	printf '%s\n' "$d"
}

# Name of the section marked "default" in the system bg symbols file.
system_default_section() {
	local file="$1/symbols/bg" name
	name="$(awk '
		/^[[:space:]]*\/\// { next }
		/(^|[[:space:]])default([[:space:]]|$)/ { seen = 1 }
		seen && match($0, /xkb_symbols[[:space:]]+"[^"]+"/) {
			s = substr($0, RSTART, RLENGTH); sub(/^xkb_symbols[[:space:]]+"/, "", s); sub(/"$/, "", s)
			print s; exit
		}' "$file" 2>/dev/null)"
	[[ -n "$name" ]] || die "cannot find the default section in $file"
	printf '%s\n' "$name"
}

is_ours() { head -n 1 -- "$1" 2>/dev/null | grep -qF "$MARKER"; }

# Refuse to touch drop-in files someone else created.
check_ownership() {
	local f foreign=0
	for f in "$DROPIN_SYMBOLS" "$DROPIN_REGISTRY"; do
		if [[ -e "$f" ]] && ! is_ours "$f"; then
			warn "$f exists and was not created by this script; leaving it untouched"
			foreign=1
		fi
	done
	if ((foreign)); then
		die "cannot install without overwriting the file(s) above. Merge the layout into them by hand, or move them away and run this script again"
	fi
}

render_symbols() {
	local default_section="$1"
	printf '// %s\n' "$MARKER"
	printf '//\n// Forwards plain "bg" to the system default layout, so that this file\n'
	printf '// does not replace it. Every other bg variant falls through to the\n'
	printf '// system file because it is not defined here.\n'
	printf 'default partial alphanumeric_keys\n'
	printf 'xkb_symbols "basic" {\n    include "bg(%s)"\n};\n\n' "$default_section"
	cat -- "$SRC_SYMBOLS"
}

render_registry() {
	printf '<!-- %s -->\n' "$MARKER"
	printf '<xkbConfigRegistry version="1.1">\n'
	printf '  <layoutList>\n'
	printf '    <layout>\n'
	printf '      <configItem>\n'
	printf '        <name>bg</name>\n'
	printf '      </configItem>\n'
	printf '      <variantList>\n'
	sed 's/^/        /' -- "$SRC_REGISTRY"
	printf '      </variantList>\n'
	printf '    </layout>\n'
	printf '  </layoutList>\n'
	printf '</xkbConfigRegistry>\n'
}

# Write stdin to $1 atomically, mode 0644. Leaves the file alone when the
# content is already identical.
write_file() {
	local dest="$1" tmp
	mkdir -p -- "$(dirname -- "$dest")"
	tmp="$(mktemp -- "$dest.XXXXXX")"
	cat >"$tmp"
	if [[ -f "$dest" ]] && cmp -s -- "$tmp" "$dest"; then
		rm -f -- "$tmp"
		log "unchanged: $dest"
		return
	fi
	chmod 0644 -- "$tmp"
	mv -f -- "$tmp" "$dest"
	log "wrote: $dest"
}

install_dropins() {
	local default_section
	default_section="$(system_default_section "$sys_xkb")"
	render_symbols "$default_section" | write_file "$DROPIN_SYMBOLS"
	render_registry | write_file "$DROPIN_REGISTRY"
}

# ---------------------------------------------------------------- backup

backup_dir=""

# Keep copies of the current drop-in files, so a failed install can be undone.
backup_dropins() {
	local f
	backup_dir="$(mktemp -d)"
	for f in "$DROPIN_SYMBOLS" "$DROPIN_REGISTRY"; do
		if [[ -e "$f" ]]; then
			cp -a -- "$f" "$backup_dir/$(basename -- "$(dirname -- "$f")")"
		fi
	done
}

restore_dropins() {
	local f saved
	for f in "$DROPIN_SYMBOLS" "$DROPIN_REGISTRY"; do
		saved="$backup_dir/$(basename -- "$(dirname -- "$f")")"
		if [[ -e "$saved" ]]; then
			cp -a -- "$saved" "$f.restore" && mv -f -- "$f.restore" "$f"
		else
			rm -f -- "$f"
		fi
	done
	remove_empty_dirs
	log "restored the previous state of $ETC_XKB"
}

remove_empty_dirs() {
	rmdir -- "$ETC_XKB/symbols" "$ETC_XKB/rules" 2>/dev/null || true
	rmdir -- "$ETC_XKB" 2>/dev/null || true
}

cleanup() { [[ -n "$backup_dir" ]] && rm -rf -- "$backup_dir"; return 0; }

# ---------------------------------------------------------------- verification

require_xkbcli() {
	command -v xkbcli >/dev/null && return
	local id="" pkg="the package that provides the xkbcli command"
	[[ -r /etc/os-release ]] && id="$(sed -n 's/^\(ID\|ID_LIKE\)=//p' /etc/os-release | tr -d '"' | tr '\n' ' ')"
	case " $id " in
		*" debian "* | *" ubuntu "*) pkg="libxkbcommon-tools (sudo apt install libxkbcommon-tools)" ;;
		*" fedora "* | *" rhel "*) pkg="libxkbcommon-utils (sudo dnf install libxkbcommon-utils)" ;;
		*" arch "*) pkg="libxkbcommon (sudo pacman -S libxkbcommon)" ;;
	esac
	die "xkbcli is needed to check the install; install $pkg and run this script again"
}

# keymap <with-dropins:0|1> [variant]: the compiled keymap for bg(variant).
# Uses only /etc/xkb and the system directory, never anyone's ~/.config/xkb.
keymap() {
	local args=(--rules evdev --model pc105 --layout bg)
	[[ -n "${2:-}" ]] && args+=(--variant "$2")
	(($1)) && args+=(--include "$ETC_XKB")
	args+=(--include "$sys_xkb")
	xkbcli compile-keymap "${args[@]}" 2>/dev/null
}

first_keysym() { grep -m1 "key <$1>" | sed -E 's/.*\[[[:space:]]*([^,[:space:]]+).*/\1/'; }

# Section names in the system bg file, other than ours.
system_bg_variants() {
	grep -o 'xkb_symbols[[:space:]]*"[^"]*"' "$sys_xkb/symbols/bg" | cut -d'"' -f2 | grep -vxF "$VARIANT" || true
}

# Checks the installed drop-ins the way a Wayland session will see them.
# Prints every problem it finds and returns non-zero if there is any.
verify() {
	local km ok=1 v a b count
	if ! km="$(keymap 1 "$VARIANT")"; then
		warn "bg($VARIANT) does not compile"
		return 1
	fi
	a="$(first_keysym AD01 <<<"$km")"
	b="$(first_keysym TLDE <<<"$km")"
	if [[ "$a" != Cyrillic_yu || "$b" != Cyrillic_softsign ]]; then
		warn "bg($VARIANT) compiles to the wrong keys (<AD01>=$a, <TLDE>=$b)"
		ok=0
	fi

	# Plain bg and every stock variant must be exactly what the system provides.
	for v in "" $(system_bg_variants); do
		if ! a="$(keymap 0 "$v")"; then
			continue # broken without us too; not ours to judge here
		fi
		if ! b="$(keymap 1 "$v")" || [[ "$a" != "$b" ]]; then
			warn "the install changes the stock layout bg${v:+($v)}"
			ok=0
		fi
	done

	if ! a="$(xkbcli list --skip-default-paths "$ETC_XKB" "$sys_xkb" 2>/dev/null)"; then
		warn "the layout registry does not parse"
		ok=0
	else
		count="$(grep -c "variant: '$VARIANT'" <<<"$a" || true)"
		if [[ "$count" != 1 ]]; then
			warn "the layout registry lists $VARIANT $count times, expected once"
			ok=0
		fi
	fi
	((ok))
}

# ---------------------------------------------------------------- recovery

# Package-owned files we check. Earlier manual installs (README up to v1.2)
# edited these by hand.
system_files() { printf '%s\n' "$sys_xkb/symbols/bg" "$sys_xkb/rules/evdev.xml"; }

# Prints "<file>: <reason>" for each system file that has traces of a manual
# install or is damaged. Prints nothing when the system files are clean.
system_file_problems() {
	local f v
	f="$sys_xkb/symbols/bg"
	if grep -qF "$VARIANT" "$f" 2>/dev/null; then
		echo "$f: contains a manually installed copy of the layout"
	else
		# libxkbcommon only parses up to the section it needs, so damage near
		# the end of the file breaks only some sections: check all of them.
		for v in "" $(system_bg_variants); do
			if ! keymap 0 "$v" >/dev/null; then
				echo "$f: section ${v:-<default>} does not compile"
				break
			fi
		done
	fi
	f="$sys_xkb/rules/evdev.xml"
	if grep -qF "<name>$VARIANT</name>" "$f" 2>/dev/null; then
		echo "$f: contains a manually added entry for the layout"
	elif command -v xmllint >/dev/null && ! xmllint --noout "$f" 2>/dev/null; then
		echo "$f: is not well-formed XML"
	elif ! xkbcli list --skip-default-paths "$sys_xkb" >/dev/null 2>&1; then
		echo "$f: the layout registry does not parse"
	fi
}

# Prints the name of the package that owns file $1, or nothing.
owning_package() {
	local f
	f="$(realpath -e -- "$1" 2>/dev/null)" || return 0
	if command -v dpkg >/dev/null && dpkg -S "$f" >/dev/null 2>&1; then
		dpkg -S "$f" 2>/dev/null | head -n 1 | cut -d: -f1
	elif command -v rpm >/dev/null && rpm -qf "$f" >/dev/null 2>&1; then
		rpm -qf --qf '%{NAME}\n' "$f" 2>/dev/null | head -n 1
	elif command -v pacman >/dev/null && pacman -Qqo "$f" >/dev/null 2>&1; then
		pacman -Qqo "$f" 2>/dev/null | head -n 1
	fi
}

reinstall_package() {
	local pkg="$1"
	if command -v apt-get >/dev/null; then
		DEBIAN_FRONTEND=noninteractive apt-get install -y -q --reinstall "$pkg"
	elif command -v dnf >/dev/null; then
		dnf reinstall -y -q "$pkg"
	elif command -v zypper >/dev/null; then
		zypper --non-interactive install -f "$pkg"
	elif command -v pacman >/dev/null; then
		pacman -S --noconfirm "$pkg"
	else
		return 1
	fi
}

# Restores package-owned XKB files that carry traces of a manual install or
# are damaged, by reinstalling the package that owns them.
recover_system_files() {
	local problems f pkg pkgs=() p
	problems="$(system_file_problems)"
	[[ -z "$problems" ]] && return
	warn "the system XKB files need repair:"
	printf '  %s\n' "$problems" >&2
	while IFS= read -r f; do
		pkg="$(owning_package "$f")"
		if [[ -z "$pkg" ]]; then
			die "cannot tell which package owns $f, so it cannot be restored automatically. Reinstall your distribution's xkeyboard-config / xkb-data package, then run this script again"
		fi
		[[ " ${pkgs[*]} " == *" $pkg "* ]] || pkgs+=("$pkg")
	done < <(system_files)
	for p in "${pkgs[@]}"; do
		log "reinstalling package $p to restore its files"
		reinstall_package "$p" ||
			die "reinstalling $p failed. Fix the package manager (or connect to the network), reinstall $p, then run this script again"
	done
	problems="$(system_file_problems)"
	if [[ -n "$problems" ]]; then
		printf '  %s\n' "$problems" >&2
		die "the system XKB files are still damaged after reinstalling ${pkgs[*]}"
	fi
	log "restored the stock system XKB files"
}

# ---------------------------------------------------------------- the invoking user

user_home() { getent passwd "$target_user" | cut -d: -f6; }

# Per-user XKB directories are searched before /etc/xkb, so a bg file there
# hides the system-wide install for that user.
warn_shadowing() {
	[[ -n "$target_user" ]] || return 0
	local home f
	home="$(user_home)"
	for f in "$home/.config/xkb/symbols/bg" "$home/.xkb/symbols/bg"; do
		if [[ -e "$f" ]]; then
			warn "$f overrides the system-wide install for $target_user. Remove it (or merge it with $DROPIN_SYMBOLS) to use the installed layout"
		fi
	done
}

readonly INPUT_SOURCE="('xkb', 'bg+$VARIANT')"
readonly GNOME_SCHEMA="org.gnome.desktop.input-sources"

# Run gsettings as the invoking user, on their session bus.
user_gsettings() {
	local uid
	uid="$(id -u "$target_user")"
	# Start from an empty environment: runuser keeps the caller's, and an
	# inherited HOME or XDG_CONFIG_HOME would point dconf at someone else's
	# settings database.
	runuser -u "$target_user" -- env -i \
		HOME="$(user_home)" USER="$target_user" LOGNAME="$target_user" \
		PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
		DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
		XDG_RUNTIME_DIR="/run/user/$uid" \
		gsettings "$@"
}

# Prints the user's GNOME input sources, or fails if they cannot be reached.
read_input_sources() {
	[[ -n "$target_user" ]] || return 1
	command -v gsettings >/dev/null || return 1
	[[ -S "/run/user/$(id -u "$target_user")/bus" ]] || return 1
	user_gsettings get "$GNOME_SCHEMA" sources 2>/dev/null
}

print_input_source_help() {
	log "To add the layout to your keyboard layouts yourself:"
	log "  GNOME: Settings > Keyboard > Input Sources > Add > Bulgarian > Bulgarian (Dvorak phonetic)"
	log "         or: gsettings set $GNOME_SCHEMA sources \"[..., $INPUT_SOURCE]\""
	log "  Other desktops: add \"Bulgarian (Dvorak phonetic)\" in the keyboard settings"
}

add_input_source() {
	local current new
	if ! current="$(read_input_sources)"; then
		log "could not reach the GNOME settings of ${target_user:-the invoking user} (no GNOME session?)"
		print_input_source_help
		return 0
	fi
	if [[ "$current" == *"'bg+$VARIANT'"* ]]; then
		log "input source already present for $target_user"
		return 0
	fi
	if [[ "$current" =~ \[\]$ ]]; then
		new="[$INPUT_SOURCE]"
	else
		new="${current%]}, $INPUT_SOURCE]"
	fi
	if user_gsettings set "$GNOME_SCHEMA" sources "$new"; then
		log "added \"Bulgarian (Dvorak phonetic)\" to the input sources of $target_user"
	else
		warn "could not update the GNOME input sources of $target_user"
		print_input_source_help
	fi
}

remove_input_source() {
	local current new
	current="$(read_input_sources)" || return 0
	[[ "$current" == *"'bg+$VARIANT'"* ]] || return 0
	new="${current//", $INPUT_SOURCE"/}"
	new="${new//"$INPUT_SOURCE, "/}"
	new="${new//"$INPUT_SOURCE"/}"
	[[ "$new" =~ \[\]$ ]] && new="@a(ss) []"
	if user_gsettings set "$GNOME_SCHEMA" sources "$new"; then
		log "removed the input source from $target_user"
	else
		warn "could not update the GNOME input sources of $target_user"
	fi
}

# ---------------------------------------------------------------- actions

sys_xkb=""

do_install() {
	[[ -r "$SRC_SYMBOLS" && -r "$SRC_REGISTRY" ]] ||
		die "layout sources not found next to this script ($SCRIPT_DIR)"
	require_xkbcli
	sys_xkb="$(system_xkb_dir)"
	check_ownership
	recover_system_files
	backup_dropins
	install_dropins
	if ! verify; then
		restore_dropins
		die "the installed layout failed its checks; nothing was changed"
	fi
	log "checked: bg($VARIANT) works and the stock Bulgarian layouts are unchanged"
	warn_shadowing
	if ((opt_input_source)); then
		add_input_source
	fi
	log "Installed. Log out and back in to use \"Bulgarian (Dvorak phonetic)\"."
}

do_uninstall() {
	local f
	for f in "$DROPIN_SYMBOLS" "$DROPIN_REGISTRY"; do
		if [[ ! -e "$f" ]]; then
			continue
		elif is_ours "$f"; then
			rm -f -- "$f"
			log "removed: $f"
		else
			warn "$f was not created by this script; leaving it in place"
		fi
	done
	remove_empty_dirs
	remove_input_source
	log "Uninstalled. Log out and back in for the change to take effect."
}

main() {
	trap cleanup EXIT
	parse_args "$@"
	require_root "$@"
	resolve_target_user
	if ((opt_uninstall)); then
		do_uninstall
	else
		do_install
	fi
}

main "$@"
