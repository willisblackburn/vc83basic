# Delta Specification: word-memory-access

## ADDED Requirements

### Requirement: 20-bit flat Wishbone bus byte write via POKE20
The `vc83_serial` target extension SHALL provide the `POKE20 addr, value` statement to write an 8-bit byte to the flat 20-bit VC83 Wishbone bus address `addr` (`$00000`–`$FFFFF`) via the bus accelerator (`DST_ADDR+2 = addr[19:12]`, `DST_ADDR[1:0] = addr[11:0]`).

#### Scenario: Write a byte to a flat 20-bit peripheral address
- **WHEN** a program executes `POKE20 $E00B7, 42` on the `vc83_serial` target
- **THEN** the bus accelerator is programmed with `DST_ADDR+2 = $E0`, `DST_ADDR+1 = $00`, `DST_ADDR+0 = $B7` and writes `42` to flat Wishbone address `$E00B7`

#### Scenario: Address out of 20-bit range
- **WHEN** a program executes `POKE20 -1, 0` or `POKE20 $100000, 0`
- **THEN** BASIC raises an out-of-range error (`ERR: OUT OF RANGE`)

### Requirement: 20-bit flat Wishbone bus byte read via PEEK20
The `vc83_serial` target extension SHALL provide the `PEEK20(addr)` function to read an 8-bit unsigned byte (`0..255`) from the flat 20-bit VC83 Wishbone bus address `addr` (`$00000`–`$FFFFF`) via the bus accelerator.

#### Scenario: Read a byte from a flat 20-bit peripheral address
- **WHEN** a program evaluates `PEEK20($E0001)` on the `vc83_serial` target
- **THEN** the bus accelerator reads flat Wishbone address `$E0001` and returns the byte value (`5`)

#### Scenario: Address out of 20-bit range
- **WHEN** a program evaluates `PEEK20(-1)` or `PEEK20($100000)`
- **THEN** BASIC raises an out-of-range error (`ERR: OUT OF RANGE`)

### Requirement: 20-bit flat Wishbone bus word write via POKEW20
The `vc83_serial` target extension SHALL provide the `POKEW20 addr, value` statement to write a 16-bit integer in little-endian byte order to flat 20-bit Wishbone bus addresses `addr` (low byte) and `addr + 1` (high byte) via the bus accelerator.

#### Scenario: Write a 16-bit word to a flat 20-bit address
- **WHEN** a program executes `POKEW20 $B0020, 296` on the `vc83_serial` target
- **THEN** the low byte (`$28`) is written to `$B0020` and the high byte (`$01`) is written to `$B0021`

#### Scenario: Write a 16-bit word across a 4 KB bank boundary
- **WHEN** a program executes `POKEW20 $80FFF, $1234` on the `vc83_serial` target
- **THEN** `$34` is written to `$80FFF` and `$12` is written to `$81000`

#### Scenario: Missing or extra arguments to POKEW20
- **WHEN** a program executes `POKEW20 $B0020` or `POKEW20 $B0020, 1, 2`
- **THEN** BASIC raises a syntax error (`ERR: SYNTAX`)

### Requirement: 20-bit flat Wishbone bus word read via PEEKW20
The `vc83_serial` target extension SHALL provide the `PEEKW20(addr)` function to read a 16-bit unsigned integer in little-endian byte order from flat 20-bit Wishbone bus addresses `addr` (low byte) and `addr + 1` (high byte) via the bus accelerator.

#### Scenario: Read a 16-bit word from a flat 20-bit address
- **WHEN** flat Wishbone addresses `$80000` and `$80001` contain `$34` and `$12` and a program evaluates `PEEKW20($80000)`
- **THEN** the function returns `$1234` (`4660`)

### Requirement: Legacy POKE24/POKEW24/PEEK24/PEEKW24 keywords are removed
BASIC SHALL NOT recognize `POKE24`, `POKEW24`, `PEEK24`, or `PEEKW24` as keywords.

#### Scenario: Legacy 24-bit statement keyword is rejected
- **WHEN** a user enters `POKE24 $E000B7, 1` or `POKEW24 $B00020, 1`
- **THEN** BASIC does not tokenize it as a bus-poke statement and raises a syntax error (`ERR: SYNTAX`)

#### Scenario: Legacy 24-bit function keyword is not tokenized as a built-in function
- **WHEN** a user enters `PRINT PEEK24($E00001)` or `PRINT PEEKW24($B00020)`
- **THEN** BASIC does not recognize `PEEK24` or `PEEKW24` as a built-in function

## REMOVED Requirements

### Requirement: 24-bit Wishbone bus word write via POKEW24
**Reason**: Replaced by `POKEW20` using flat 20-bit Wishbone addresses (`$00000`–`$FFFFF`) to match the hardware memory map.
**Migration**: Rename `POKEW24` to `POKEW20` and convert segmented 24-bit addresses (`$BB0OOO` → `$BBOOO`, e.g., `$B00020` → `$B0020`).

### Requirement: 24-bit Wishbone bus word read via PEEKW24
**Reason**: Replaced by `PEEKW20` using flat 20-bit Wishbone addresses (`$00000`–`$FFFFF`) to match the hardware memory map.
**Migration**: Rename `PEEKW24` to `PEEKW20` and convert segmented 24-bit addresses (`$BB0OOO` → `$BBOOO`, e.g., `$B00082` → `$B0082`).
