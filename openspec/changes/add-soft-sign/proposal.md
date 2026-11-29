# Proposal

## Why

The layout cannot type the Bulgarian soft sign `ь`/`Ь`, which appears in common words such as шофьор, синьо and бульон. On Linux it is not mapped at all. On macOS it sits only in key map 9, which no modifier combination selects, so it is unreachable as well. That leaves only 29 of the 30 letters typeable.

## What Changes

- Map `ь` (base) and `Ь` (Shift) to the grave/tilde key on both platforms. This is the slot the traditional Bulgarian phonetic layout gives to Ч; Ч already lives on the Dvorak X key here.
- Move `` ` `` and `~` to the third/fourth level (AltGr on Linux, Option on macOS) of the same key, so they stay reachable. **BREAKING** for anyone who types `` ` ``/`~` on the base or Shift level in Bulgarian mode.
- macOS: replace the duplicate `ч`/`Ч` on key code 50 with `ь`/`Ь`. Key code 50 is the grave key on ANSI keyboards and the extra key beside left Shift on ISO keyboards.
- macOS: remove the unreachable `ь` entry from key map 9.
- Update both `layout.jpg` images to show the new key.

## Capabilities

### New Capabilities
- `letter-mapping`: which Bulgarian letters the layout produces, on which keys, and how that stays the same across Linux and macOS.

### Modified Capabilities
- None. No specs exist yet.

## Impact

- `linux/symbols-bg-dv`: the `<TLDE>` key definition.
- `mac-os/bg-dvorak-phonetic.bundle/Contents/Resources/bg-dvorak-phonetic.keylayout`: key code 50 in the base, Shift, Caps and Option maps; the map 9 entry.
- `linux/layout.jpg`, `mac-os/layout.jpg`: regenerated images.
- Users must reinstall the layout (Linux: re-append the symbols; macOS: re-copy the bundle and log out/in).
