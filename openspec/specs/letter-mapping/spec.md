# letter-mapping Specification

## Purpose

Defines which Bulgarian Cyrillic letters the Dvorak phonetic layout produces and where, so that every letter can be typed and the Linux and macOS versions behave the same.

## Requirements

### Requirement: Full Bulgarian alphabet reachable
The layout SHALL produce all 30 lowercase letters of the Bulgarian alphabet on the base level, and their uppercase forms on the Shift level, on both Linux and macOS.

#### Scenario: Every lowercase letter typeable
- **WHEN** a user types each key of the layout on the base level
- **THEN** the produced characters include every letter а–я of the Bulgarian alphabet, including `ь`

#### Scenario: Every uppercase letter typeable
- **WHEN** a user types each key of the layout with Shift held
- **THEN** the produced characters include every uppercase letter А–Я of the Bulgarian alphabet, including `Ь`

### Requirement: Soft sign on the grave key
The grave/tilde key SHALL produce `ь` on the base level and `Ь` with Shift. On ANSI keyboards this is the key left of `1`; on ISO macOS keyboards the same macOS key code is the key beside left Shift.

#### Scenario: Linux grave key
- **WHEN** a Linux user presses the grave/tilde key, alone and then with Shift
- **THEN** the system produces `ь` and then `Ь`

#### Scenario: macOS ANSI grave key
- **WHEN** a macOS user on an ANSI keyboard presses the key left of `1`, alone and then with Shift
- **THEN** the system produces `ь` and then `Ь`

#### Scenario: macOS ISO key beside left Shift
- **WHEN** a macOS user on an ISO keyboard presses the key between left Shift and the Dvorak `;` key, alone and then with Shift
- **THEN** the system produces `ь` and then `Ь`

#### Scenario: Caps Lock
- **WHEN** Caps Lock is on and the user presses the grave/tilde key
- **THEN** the system produces `Ь`

### Requirement: Grave and tilde stay reachable
The grave/tilde key SHALL produce `` ` `` on the third level (AltGr on Linux, Option on macOS) and `~` on the fourth level (AltGr+Shift, Option+Shift).

#### Scenario: Linux AltGr
- **WHEN** a Linux user presses AltGr with the grave/tilde key, and then AltGr+Shift with it
- **THEN** the system produces `` ` `` and then `~`

#### Scenario: macOS Option
- **WHEN** a macOS user presses Option with the key that produces `ь`, and then Option+Shift with it
- **THEN** the system produces `` ` `` and then `~`

### Requirement: No duplicate letter keys
No Bulgarian letter SHALL appear on the base level of more than one key on the same keyboard.

#### Scenario: Ч appears once
- **WHEN** the macOS base-level key map is inspected
- **THEN** `ч` is produced only by the Dvorak X key
