# Tasks

## 1. Linux layout

- [x] 1.1 In `linux/symbols-bg-dv`, change `<TLDE>` to `[ Cyrillic_softsign, Cyrillic_SOFTSIGN, grave, asciitilde ]` (design D1, D2). Verify `xkbcomp` compiles the variant without errors, e.g. `setxkbmap -layout bg -variant bg-dvorak-phonetic -print | xkbcomp -I<dir with patched symbols> - /dev/null`.
- [ ] 1.2 Install the patched symbols locally and check the grave key in a text field: `ь` alone, `Ь` with Shift, `Ь` with Caps Lock, `` ` `` with AltGr, `~` with AltGr+Shift. Also check that AltGr+9 still gives dead grave and AltGr+`]` still gives dead tilde.
  - Offline only (2026-11-29): `xkbcomp` compiles `<TLDE>` to `FOUR_LEVEL_SEMIALPHABETIC [ ь, Ь, `, ~ ]`, so Caps gives `Ь`; `<AE09>`/`<AE12>` dead keys unchanged. **Manual typing test pending.**
- [ ] 1.3 If AltGr levels don't work in 1.2, add `include "level3(ralt_switch)"` to the symbols block and repeat 1.2. Also confirm `©`, `®` and `™` now work.
  - Pending 1.2. Note: the system `symbols/bg` header asks layouts not to include `level3(ralt_switch)`; prefer documenting the `lv3:ralt_switch` option instead.
- [x] 1.4 Verify that every Bulgarian letter а–я appears as a keysym in `linux/symbols-bg-dv`, and that each appears on only one key at level 1 (e.g. a grep for each `Cyrillic_*` keysym).

## 2. macOS layout

- [x] 2.1 In `bg-dvorak-phonetic.keylayout`, key code 50: change map 0 `ч` to `ь`, map 1 `Ч` to `Ь`, map 2 `Ч` to `Ь`, and map 5 `ч` to `ь` (design D3). Verify with `xmllint --noout` and by grepping that code 50 no longer outputs `ч`/`Ч` in any map.
- [x] 2.2 Key code 50: replace `action="a13"` in map 3 with `` output="`" `` and `action="a22"` in map 4 with `output="~"` (design D2). Verify with `xmllint --noout`.
- [x] 2.3 Delete the `<key code="6" output="ь"/>` entry from map 9 (design D4). Verify `ь` now appears only on code 50 (grep).
- [ ] 2.4 Install the bundle in `~/Library/Keyboard Layouts`, log out/in, and check with Keyboard Viewer and a text field. On an ANSI keyboard, the key left of `1` should give `ь`, `Ь` (Shift), `Ь` (Caps), `` ` `` (Option) and `~` (Option+Shift). On an ISO keyboard, the key beside left Shift should give the same; record it as not tested if no ISO keyboard is available. Also check that the Dvorak X key still gives `ч`.
  - Offline only (2026-11-29): file parses (XML 1.1 refs neutralised; `xmllint` not installed), `ь`/`Ь` only on code 50 (maps 0, 1, 2, 5), `` ` ``/`~` on maps 3/4, Dvorak X still `ч`. **Manual test on a Mac pending.**

## 3. Images and docs

- [x] 3.1 Regenerate `linux/layout.jpg` so the grave key shows `ь`/`Ь` plus `` ` ``/`~` on AltGr. Verify by comparing the image with `linux/symbols-bg-dv`.
  - Patched the existing JPG in Python (Ubuntu Regular 44px, matched to the neighbouring glyphs); the right-hand `~`/`` ` `` legends were already correct.
- [x] 3.2 Regenerate `mac-os/layout.jpg` so it shows `ь` where the duplicate `ч` was. Verify by comparing the image with Keyboard Viewer.
  - Patched the existing JPG in Python (background rebuilt from neighbouring tiles, DejaVu Sans matched to stem width). Compared against the `.keylayout` file, not Keyboard Viewer.
- [x] 3.3 Update `README.md`:
  - point the clone commands at the new tag `v1.2.0`;
  - add a "Changes in v1.2.0" note about `ь` and `` ` ``/`~` moving to AltGr/Option;
  - correct the reload command to `setxkbmap -layout bg -variant bg-dvorak-phonetic`;
  - add upgrade instructions (replace the previously appended block).

  Verify each command works as written on Linux.
  - Verified: `setxkbmap ... -print` resolves to `bg(bg-dvorak-phonetic)` and compiles; `git clone --branch v1.2.0` works against the local repo. The GitHub URL works once the tag is pushed.

## 4. Release

- [ ] 4.1 Run `openspec validate add-soft-sign --strict` and confirm it passes, and that all scenarios in `specs/letter-mapping/spec.md` were checked in 1.2 and 2.4.
- [x] 4.2 Create the `v1.2.0` tag on the release commit, and verify that `git clone --depth 1 --branch v1.2.0` fetches the updated files.
  - Tagged locally; a local `git clone --depth 1 --branch v1.2.0` contains the new symbols, keylayout, images and README. **Push of branch and tag pending.**

## Workflow follow-up

- Archive the change after release to create `openspec/specs/letter-mapping/spec.md`.
