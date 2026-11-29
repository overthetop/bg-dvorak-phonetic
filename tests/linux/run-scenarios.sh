#!/usr/bin/env bash
# Runs linux/install.sh through the scenarios of the linux-install spec on the
# current machine and prints PASS/FAIL per scenario.
#
# It changes system files (/etc/xkb, the system XKB data, a test user), so run
# it as root in a disposable machine or container only: CI, or e.g.
#   docker run --rm -v "$PWD:/repo:ro" ubuntu:26.04 \
#     bash -c '/repo/tests/linux/install-deps.sh && /repo/tests/linux/run-scenarios.sh'
#
# Usage: run-scenarios.sh [scenario ...]   (default: all)

set -uo pipefail

readonly REPO="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
readonly INSTALL="$REPO/linux/install.sh"
readonly TEST_USER="bgdvp-test"
readonly VARIANT="bg-dvorak-phonetic"

[[ $EUID -eq 0 ]] || { echo "run-scenarios.sh must run as root (in a disposable machine)" >&2; exit 2; }

SYS="$(realpath -e /usr/share/X11/xkb)"
readonly SYS
WORK="$(mktemp -d)"
readonly WORK
readonly OUT="$WORK/out"
trap 'rm -rf -- "$WORK"' EXIT

id -u "$TEST_USER" >/dev/null 2>&1 || useradd -m "$TEST_USER"
TEST_HOME="$(getent passwd "$TEST_USER" | cut -d: -f6)"
readonly TEST_HOME

# Pristine copies of the package-owned files, taken before any scenario runs.
mkdir -p "$WORK/pristine"
cp -a "$SYS/symbols/bg" "$WORK/pristine/symbols-bg"
cp -a "$SYS/rules/evdev.xml" "$WORK/pristine/evdev.xml"

TEST_UID="$(id -u "$TEST_USER")"
readonly TEST_UID
readonly TEST_RUNTIME="/run/user/$TEST_UID"
session_pid=""

# A session bus for the test user at the path a real login would use.
start_session() {
	mkdir -p "$TEST_RUNTIME" && chown "$TEST_USER:" "$TEST_RUNTIME" && chmod 700 "$TEST_RUNTIME"
	session_pid="$(user_env dbus-daemon --session --address="unix:path=$TEST_RUNTIME/bus" --fork --print-pid)" ||
		fail "could not start a session bus for $TEST_USER"
}

stop_session() {
	[[ -n "$session_pid" ]] && kill "$session_pid" 2>/dev/null
	session_pid=""
	pkill -u "$TEST_USER" 2>/dev/null
	rm -rf "$TEST_RUNTIME"
}

# Run a command as the test user with a clean, login-like environment. The
# caller's HOME / XDG_CONFIG_HOME must not leak in (on GitHub's runners sudo
# keeps them), or dconf would use the wrong settings database.
user_env() {
	runuser -u "$TEST_USER" -- env -i HOME="$TEST_HOME" USER="$TEST_USER" LOGNAME="$TEST_USER" \
		PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
		XDG_RUNTIME_DIR="$TEST_RUNTIME" DBUS_SESSION_BUS_ADDRESS="unix:path=$TEST_RUNTIME/bus" "$@"
}

user_gsettings() { user_env gsettings "$@"; }
input_sources() { user_gsettings get org.gnome.desktop.input-sources sources; }

reset_state() {
	stop_session
	rm -rf /etc/xkb "$TEST_HOME/.config/xkb" "$TEST_HOME/.xkb" "$TEST_HOME/.config/dconf"
	cp -a "$WORK/pristine/symbols-bg" "$SYS/symbols/bg"
	cp -a "$WORK/pristine/evdev.xml" "$SYS/rules/evdev.xml"
}

# ---------------------------------------------------------------- helpers

fail() { printf '    %s\n' "$*"; return 1; }

# Run the installer as root on behalf of the test user (what sudo would do).
# Output goes to $OUT; returns the installer's exit status.
run_install() { SUDO_USER="$TEST_USER" "$INSTALL" "$@" >"$OUT" 2>&1; }

# keysym <variant|""> <key> [system]: first keysym of <key>.
# With "system", only the system XKB directory is used (no drop-ins).
keysym() {
	local args=(--rules evdev --model pc105 --layout bg) km
	[[ -n "$1" ]] && args+=(--variant "$1")
	[[ "${3:-}" == system ]] && args+=(--include "$SYS")
	km="$(xkbcli compile-keymap "${args[@]}" 2>/dev/null)" || { echo COMPILE-FAILED; return; }
	grep -m1 "key <$2>" <<<"$km" | sed -E 's/.*\[ *([^, ]+).*/\1/'
}

# Whole compiled keymap, for exact comparisons.
keymap() {
	local args=(--rules evdev --model pc105 --layout bg)
	[[ -n "$1" ]] && args+=(--variant "$1")
	[[ "${2:-}" == system ]] && args+=(--include "$SYS")
	xkbcli compile-keymap "${args[@]}" 2>&1
}

expect_eq() { [[ "$1" == "$2" ]] || fail "$3: expected '$2', got '$1'"; }
expect_status() { [[ "$1" -eq "$2" ]] || { fail "$3: exit status $1, expected $2"; sed 's/^/      | /' "$OUT"; return 1; }; }
expect_ok() { expect_status "$1" 0 "${2:-install.sh}"; }

expect_layout_works() {
	expect_eq "$(keysym "$VARIANT" AD01)" Cyrillic_yu "<AD01> in $VARIANT" &&
		expect_eq "$(keysym "$VARIANT" TLDE)" Cyrillic_softsign "<TLDE> in $VARIANT"
}

managed_checksums() { find /etc/xkb -type f -print0 2>/dev/null | sort -z | xargs -0r sha256sum; }

# ---------------------------------------------------------------- scenarios

scenario_fresh_install() {
	run_install; expect_ok $? || return 1
	expect_layout_works
}

scenario_requires_root() {
	# Run a world-readable copy: the checkout may live in a directory the
	# test user cannot enter (as on GitHub's runners).
	local copy
	copy="$(mktemp -d /tmp/bgdvp-nonroot.XXXXXX)" && chmod 755 "$copy" && cp -a "$REPO/linux" "$copy/" && chmod -R a+rX "$copy"
	runuser -u "$TEST_USER" -- env HOME="$TEST_HOME" "$copy/linux/install.sh" >"$OUT" 2>&1
	local st=$?
	rm -rf "$copy"
	[[ $st -ne 0 ]] || fail "exit status 0 without root" || return 1
	grep -q sudo "$OUT" || fail "message does not mention sudo" || return 1
	[[ ! -e /etc/xkb ]] || fail "/etc/xkb was created"
}

scenario_rerun_identical() {
	run_install; expect_ok $? "first run" || return 1
	managed_checksums >"$WORK/sum1"
	run_install; expect_ok $? "second run" || return 1
	managed_checksums >"$WORK/sum2"
	cmp -s "$WORK/sum1" "$WORK/sum2" || fail "managed files changed on the second run"
}

scenario_foreign_registry_untouched() {
	mkdir -p /etc/xkb/rules
	printf '<xkbConfigRegistry version="1.1"><layoutList/></xkbConfigRegistry>\n' >/etc/xkb/rules/evdev.xml
	sha256sum /etc/xkb/rules/evdev.xml >"$WORK/foreign"
	run_install; local st=$?
	[[ $st -ne 0 ]] || fail "exit status 0 with a foreign rules/evdev.xml" || return 1
	sha256sum -c --quiet "$WORK/foreign" || fail "foreign rules/evdev.xml was modified" || return 1
	[[ ! -e /etc/xkb/symbols/bg ]] || fail "symbols/bg was written despite the refusal"
}

scenario_foreign_symbols_untouched() {
	mkdir -p /etc/xkb/symbols
	printf 'xkb_symbols "mine" { };\n' >/etc/xkb/symbols/bg
	sha256sum /etc/xkb/symbols/bg >"$WORK/foreign"
	run_install; local st=$?
	[[ $st -ne 0 ]] || fail "exit status 0 with a foreign symbols/bg" || return 1
	sha256sum -c --quiet "$WORK/foreign" || fail "foreign symbols/bg was modified"
}

stock_variants() { grep -o 'xkb_symbols[[:space:]]*"[^"]*"' "$SYS/symbols/bg" | cut -d'"' -f2 | grep -vxF "$VARIANT"; }

scenario_stock_variants_unchanged() {
	run_install; expect_ok $? || return 1
	local v
	for v in "" $(stock_variants); do
		[[ "$(keymap "$v")" == "$(keymap "$v" system)" ]] ||
			fail "bg${v:+($v)} differs from the system layout" || return 1
	done
	expect_eq "$(keysym "" AD01)" "$(keysym "" AD01 system)" "plain bg <AD01>"
}

scenario_registry_listed_once() {
	run_install; expect_ok $? || return 1
	local listing
	listing="$(xkbcli list 2>/dev/null)" || fail "xkbcli list failed" || return 1
	expect_eq "$(grep -c "variant: '$VARIANT'" <<<"$listing")" 1 "registry entries for $VARIANT" || return 1
	grep -A2 "variant: '$VARIANT'" <<<"$listing" | grep -q "Bulgarian (Dvorak phonetic)" ||
		fail "description is not 'Bulgarian (Dvorak phonetic)'"
}

# A copy of linux/ whose install.sh points the default shim at the wrong
# section, so that plain bg changes. Verification must catch it.
# (Just dropping the shim is not enough: libxkbcommon 1.13.2 already falls
# through to the system default when a drop-in has no default section.)
make_hijacking_copy() {
	rm -rf "$WORK/broken" && mkdir -p "$WORK/broken"
	cp -a "$REPO/linux" "$WORK/broken/"
	sed -i 's/render_symbols "\$default_section"/render_symbols phonetic/' "$WORK/broken/linux/install.sh"
	grep -q 'render_symbols phonetic' "$WORK/broken/linux/install.sh" || fail "could not break the copy"
}

scenario_verify_rejects_hijack() {
	make_hijacking_copy || return 1
	SUDO_USER="$TEST_USER" "$WORK/broken/linux/install.sh" >"$OUT" 2>&1; local st=$?
	[[ $st -ne 0 ]] || fail "hijacking install exited 0" || return 1
	grep -q "changes the stock layout bg" "$OUT" || fail "no message about the changed stock layout" || return 1
	[[ ! -e /etc/xkb ]] || fail "/etc/xkb left behind after a failed fresh install"
}

scenario_failed_verify_restores() {
	run_install; expect_ok $? "good install" || return 1
	managed_checksums >"$WORK/sum1"
	make_hijacking_copy || return 1
	SUDO_USER="$TEST_USER" "$WORK/broken/linux/install.sh" >"$OUT" 2>&1; local st=$?
	[[ $st -ne 0 ]] || fail "hijacking install exited 0" || return 1
	managed_checksums >"$WORK/sum2"
	cmp -s "$WORK/sum1" "$WORK/sum2" || fail "/etc/xkb differs from before the failed run" || return 1
	expect_layout_works
}

# ---- recovery from earlier manual installs (README up to v1.2)

# Append a symbols block to the system bg file, like the old README said.
legacy_append_symbols() { { echo; cat "${1:-$REPO/linux/symbols-bg-dv}"; } >>"$SYS/symbols/bg"; }

# Insert linux/evdev.xml under bg > variantList of the system evdev.xml.
legacy_insert_variant() {
	awk -v snippet="$REPO/linux/evdev.xml" '
		{ print }
		/<name>bg<\/name>/ { inbg = 1 }
		inbg && /<variantList>/ { while ((getline l < snippet) > 0) print l; close(snippet); inbg = 0 }
	' "$SYS/rules/evdev.xml" >"$WORK/evdev.new" && cat "$WORK/evdev.new" >"$SYS/rules/evdev.xml"
	grep -qF "<name>$VARIANT</name>" "$SYS/rules/evdev.xml" || fail "could not seed the legacy evdev.xml entry"
}

# After any recovery: the system files carry no trace of the layout, every
# stock bg variant compiles from them, and the layout works from /etc/xkb.
expect_recovered() {
	! grep -qF "$VARIANT" "$SYS/symbols/bg" || fail "system symbols/bg still mentions $VARIANT" || return 1
	! grep -qF "$VARIANT" "$SYS/rules/evdev.xml" || fail "system evdev.xml still mentions $VARIANT" || return 1
	local v
	for v in "" $(stock_variants); do
		keymap "$v" system >/dev/null || fail "stock bg${v:+($v)} does not compile from the system files" || return 1
	done
	expect_eq "$(xkbcli list 2>/dev/null | grep -c "variant: '$VARIANT'")" 1 "registry entries for $VARIANT" || return 1
	expect_layout_works
}

scenario_legacy_readme_install() {
	legacy_append_symbols && legacy_insert_variant || return 1
	run_install; expect_ok $? || return 1
	expect_recovered
}

scenario_legacy_duplicated() {
	legacy_append_symbols && legacy_append_symbols && legacy_insert_variant && legacy_insert_variant || return 1
	run_install; expect_ok $? || return 1
	expect_recovered
}

scenario_legacy_old_version() {
	# v1.1 had grave/asciitilde on <TLDE> and no soft sign.
	sed 's/Cyrillic_softsign, Cyrillic_SOFTSIGN, grave, asciitilde/grave, asciitilde, dead_grave, dead_tilde/' \
		"$REPO/linux/symbols-bg-dv" >"$WORK/v1.1"
	legacy_append_symbols "$WORK/v1.1" && legacy_insert_variant || return 1
	run_install; expect_ok $? || return 1
	expect_recovered
}

scenario_legacy_truncated_block() {
	head -n 15 "$REPO/linux/symbols-bg-dv" >"$WORK/half"
	legacy_append_symbols "$WORK/half"
	# Only the truncated section breaks: libxkbcommon stops parsing at the
	# section it is looking for, so the stock sections before it still compile.
	if keymap "$VARIANT" system >/dev/null 2>&1; then fail "seeding did not break the appended section"; return 1; fi
	run_install; expect_ok $? || return 1
	expect_recovered
}

scenario_damaged_symbols_no_trace() {
	printf '\nxkb_symbols "oops" {\n    key <AD01> { [ a\n' >>"$SYS/symbols/bg"
	if keymap oops system >/dev/null 2>&1; then fail "seeding did not break the file"; return 1; fi
	run_install; expect_ok $? || return 1
	expect_recovered
}

scenario_malformed_registry() {
	head -c 20000 "$WORK/pristine/evdev.xml" >"$SYS/rules/evdev.xml"
	run_install; expect_ok $? || return 1
	expect_recovered
}

# ---- upgrades

reinstall_xkb_package() {
	local f pkg
	f="$(realpath "$SYS/symbols/bg")"
	if command -v dpkg >/dev/null; then
		pkg="$(dpkg -S "$f" | cut -d: -f1)"; DEBIAN_FRONTEND=noninteractive apt-get install -y -q --reinstall "$pkg"
	elif command -v dnf >/dev/null; then
		pkg="$(rpm -qf --qf '%{NAME}' "$f")"; dnf reinstall -y -q "$pkg"
	elif command -v pacman >/dev/null; then
		pkg="$(pacman -Qqo "$f")"; pacman -S --noconfirm "$pkg"
	fi
}

scenario_survives_package_reinstall() {
	run_install; expect_ok $? || return 1
	reinstall_xkb_package >"$OUT" 2>&1 || { fail "package reinstall failed"; sed 's/^/      | /' "$OUT"; return 1; }
	expect_layout_works || return 1
	expect_eq "$(xkbcli list 2>/dev/null | grep -c "variant: '$VARIANT'")" 1 "registry entries for $VARIANT"
}

# ---- per-user shadowing and GNOME input sources

scenario_shadow_warning() {
	mkdir -p "$TEST_HOME/.config/xkb/symbols"
	cp "$REPO/linux/symbols-bg-dv" "$TEST_HOME/.config/xkb/symbols/bg"
	run_install; expect_ok $? || return 1
	grep -q "warning: $TEST_HOME/.config/xkb/symbols/bg overrides" "$OUT" || fail "no warning naming the per-user file"
}

scenario_input_source_added() {
	start_session || return 1
	user_gsettings set org.gnome.desktop.input-sources sources "[('xkb', 'us+dvp'), ('xkb', 'bg+phonetic')]"
	run_install; expect_ok $? || return 1
	expect_eq "$(input_sources)" "[('xkb', 'us+dvp'), ('xkb', 'bg+phonetic'), ('xkb', 'bg+$VARIANT')]" "input sources"
}

scenario_input_source_added_to_empty() {
	start_session || return 1
	run_install; expect_ok $? || return 1
	expect_eq "$(input_sources)" "[('xkb', 'bg+$VARIANT')]" "input sources"
}

scenario_input_source_already_present() {
	start_session || return 1
	local before="[('xkb', 'bg+$VARIANT'), ('xkb', 'us')]"
	user_gsettings set org.gnome.desktop.input-sources sources "$before"
	run_install; expect_ok $? || return 1
	expect_eq "$(input_sources)" "$before" "input sources"
}

scenario_input_source_opt_out() {
	start_session || return 1
	user_gsettings set org.gnome.desktop.input-sources sources "[('xkb', 'us')]"
	run_install --no-input-source; expect_ok $? || return 1
	expect_eq "$(input_sources)" "[('xkb', 'us')]" "input sources"
}

scenario_input_source_no_session() {
	run_install; expect_ok $? || return 1
	grep -q "gsettings set" "$OUT" || fail "no manual instructions printed" || return 1
	expect_layout_works
}

# ---- uninstall

scenario_uninstall() {
	start_session || return 1
	user_gsettings set org.gnome.desktop.input-sources sources "[('xkb', 'us'), ('xkb', 'bg+phonetic')]"
	run_install; expect_ok $? "install" || return 1
	run_install --uninstall; expect_ok $? "uninstall" || return 1
	[[ ! -e /etc/xkb ]] || fail "/etc/xkb left behind: $(find /etc/xkb)" || return 1
	expect_eq "$(keysym "$VARIANT" AD01)" COMPILE-FAILED "bg($VARIANT) after uninstall" || return 1
	! xkbcli list 2>/dev/null | grep -q "variant: '$VARIANT'" || fail "still in the registry" || return 1
	[[ "$(keymap "")" == "$(keymap "" system)" ]] || fail "plain bg differs from the system layout" || return 1
	expect_eq "$(input_sources)" "[('xkb', 'us'), ('xkb', 'bg+phonetic')]" "input sources after uninstall"
}

scenario_uninstall_only_source() {
	start_session || return 1
	run_install; expect_ok $? "install" || return 1
	run_install --uninstall; expect_ok $? "uninstall" || return 1
	expect_eq "$(input_sources)" "@a(ss) []" "input sources after uninstall"
}

scenario_uninstall_keeps_foreign() {
	run_install; expect_ok $? "install" || return 1
	printf 'xkb_symbols "mine" { };\n' >/etc/xkb/symbols/us
	mkdir -p /etc/xkb/keycodes && printf '// admin file\n' >/etc/xkb/keycodes/local
	run_install --uninstall; expect_ok $? "uninstall" || return 1
	[[ -f /etc/xkb/symbols/us && -f /etc/xkb/keycodes/local ]] || fail "foreign files were removed" || return 1
	[[ ! -e /etc/xkb/symbols/bg && ! -e /etc/xkb/rules/evdev.xml ]] || fail "our files were not removed"
}

scenario_uninstall_keeps_foreign_dropin() {
	mkdir -p /etc/xkb/rules
	printf '<xkbConfigRegistry version="1.1"><layoutList/></xkbConfigRegistry>\n' >/etc/xkb/rules/evdev.xml
	run_install --uninstall; expect_ok $? "uninstall" || return 1
	[[ -f /etc/xkb/rules/evdev.xml ]] || fail "a foreign rules/evdev.xml was removed"
}

# ---------------------------------------------------------------- runner

all_scenarios() { declare -F | awk '{print $3}' | sed -n 's/^scenario_//p'; }

main() {
	local scenarios=("$@") name failed=0 passed=0
	((${#scenarios[@]})) || mapfile -t scenarios < <(all_scenarios)
	echo "== $(sed -n 's/^PRETTY_NAME="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' /etc/os-release) | libxkbcommon $(xkbcli --version 2>/dev/null || echo '?') | $SYS"
	for name in "${scenarios[@]}"; do
		declare -F "scenario_$name" >/dev/null || { echo "unknown scenario: $name" >&2; exit 2; }
		reset_state
		if "scenario_$name"; then
			echo "PASS $name"; ((passed++))
		else
			echo "FAIL $name"; ((failed++))
		fi
	done
	reset_state
	echo "== $passed passed, $failed failed"
	((failed == 0))
}

main "$@"
