# Design

## Context

See proposal.md - Why. The layout exists as two hand-maintained files with nothing keeping them in sync:

- `linux/symbols-bg-dv`: an xkb symbols block. `<TLDE>` is `[ grave, asciitilde, dead_grave, dead_tilde ]`. The block has no `include` lines, so AltGr (level 3/4) works only if the user's xkb setup provides a level-3 switch. The existing `©`, `®` and `™` entries already rely on this.
- `mac-os/.../bg-dvorak-phonetic.keylayout`: a Ukelele-generated XML file. Key code 50 per key map:

  | map | selected by | code 50 today |
  |-----|-------------|---------------|
  | 0 | none | `ч` |
  | 1 | Shift | `Ч` |
  | 2 | Caps | `Ч` |
  | 3 | Option | action `a13` (dead-key state, Latin Dvorak layer) |
  | 4 | Shift+Option, Caps+Option | action `a22` (dead-key state) |
  | 5 | Caps+right Option, Shift+Caps | `ч` |
  | 9 | nothing (unreachable) | `` ` ``; `ь` sits on code 6 here |

  Key code 50 is the grave key on ANSI Mac keyboards and the key beside left Shift on ISO Mac keyboards. Key code 10 is the ISO-only `§` key at top-left.

## Goals / Non-Goals

**Goals:**
- The same logical key produces `ь`/`Ь` on both platforms.
- Change as few lines as possible in each file, so the edit can be reviewed by reading a diff.

**Non-Goals:**
- A single generated source of truth for both platforms, or an automated check that they match. That is worth its own change.
- Re-assigning macOS key code 10 (`§`), or the Linux `<LSGT>` key on ISO keyboards.
- Re-opening the layout in Ukelele or cleaning up other unused key maps.

## Decisions

### D1. Soft sign on the grave key
`ь`/`Ь` go on the grave key. This mirrors the traditional Bulgarian phonetic layout, which puts Ч on `` ` `` and Ь on X; this layout already moved Ч to the Dvorak X key. The grave key exists on ANSI and ISO keyboards alike.

Alternatives rejected:
- **ISO key beside left Shift only**: missing on ANSI keyboards.
- **AltGr+ъ**: a chord for a letter used in everyday words.
- **Dvorak `;` key** (what map 9 seems to have intended): loses `;` and `:`, which Bulgarian text needs.
- **Dvorak `]` key**: a long pinky reach, and loses `]` and `}`.

### D2. Plain `` ` `` and `~` replace the dead keys at levels 3/4
The spec requires `` ` `` and `~` to stay reachable. Putting them as plain characters on AltGr/Option of the same key keeps the key's legend readable. The cost is losing the dead grave and dead tilde on that key:
- **Linux:** `dead_grave` is still on AltGr+`9` (`<AE09>`) and `dead_tilde` on AltGr+`]` (`<AE12>`), so nothing is actually lost.
- **macOS:** the Option layer is a Latin Dvorak layer. Its dead-key actions `a13`/`a22` on code 50 are replaced by direct output. Accented Latin input through those two dead keys goes away on this key (see Risks).

Alternative rejected: keep the dead keys and give up `` ` ``/`~` entirely. Markdown and shell work in Bulgarian mode needs the plain characters more than the dead keys.

### D3. Mac edits keyed to code 50, not to a physical position
Edit only key code 50, in maps 0, 1, 2 and 5: wherever `ч`/`Ч` is output there, output `ь`/`Ь` instead. In maps 3 and 4, replace the action references with `output="`"` and `output="~"`.

Because macOS reports the ANSI grave key and the ISO key beside Shift as the same code, this one edit covers both keyboard types. It also removes the duplicate `ч` (spec: No duplicate letter keys).

### D4. Delete the stray `ь` from map 9 rather than wiring map 9 up
Map 9 is not selected by any modifier. Deleting its `ь` entry removes the false impression that the letter is mapped. The rest of map 9 is left alone (Non-Goals).

### D5. Hand-edit the `.keylayout` XML
The file is plain XML, and the change touches about 7 attributes. Round-tripping through Ukelele could rewrite unrelated parts of the file and produce a noisy diff. After editing, the file must load without errors: macOS silently ignores a malformed keylayout.

## Risks / Trade-offs

- **[Breaking] Users who type `` ` ``/`~` without modifiers in Bulgarian mode** must now use AltGr/Option. → Mitigation: a release note in the README.
- **[AltGr missing on some Linux setups]** Levels 3/4 need a level-3 switch, which the symbols block doesn't include. → Mitigation: a task checks AltGr after installing. If it doesn't work, add `include "level3(ralt_switch)"` to the block; that also fixes `©`, `®` and `™`.
- **[macOS ignores a malformed bundle]** → Mitigation: run `xmllint --noout` before installing, then check by logging out/in and using Keyboard Viewer.
- **[Dead grave/tilde lost on the macOS Option layer]** for accented Latin text. → Accepted. Latin accented typing belongs in a Latin layout. If anyone misses it, a later change can add the dead keys to another Option-layer key.
- **[Images drift from the files]** → Mitigation: the images are regenerated in the same change, and a task compares them with the files.

## Migration Plan

1. Release as a new tag (v1.2.0) and point the README clone commands at it.
2. **Linux:** replace the previously appended `bg-dvorak-phonetic` block in `/usr/share/X11/xkb/symbols/bg` with the new one, then run `setxkbmap -layout bg -variant bg-dvorak-phonetic` or log out/in.
3. **macOS:** overwrite the bundle in `~/Library/Keyboard Layouts`, then log out/in.
4. **Rollback:** reinstall from the v1.1.0 tag in the same way.
