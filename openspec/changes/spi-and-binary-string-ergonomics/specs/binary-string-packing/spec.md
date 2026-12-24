# Spec Delta

## Purpose

Defines binary integer-to-string encoding via `CHR$(val [, n])` in core BASIC and mixed byte/string binary buffer construction via `BUF$(x1 [, x2, ...])` in VC83 BASIC.

## ADDED Requirements

### Requirement: CHR$ encodes an integer into 1 to 4 bytes with selectable endianness
The BASIC interpreter SHALL support `CHR$(val [, n])`, truncating `val` to a 32-bit two's-complement integer without range-checking `val`, with optional signed byte count `n` (`-4..-1` or `1..4`, default `1`). Positive `n` SHALL return the low `n` bytes in little-endian order (LSB first); negative `n` SHALL return the low `|n|` bytes in big-endian order (MSB first).

#### Scenario: Single-argument CHR$ preserves existing behavior
- **WHEN** the user evaluates `CHR$(65)` and `CHR$($1234)`
- **THEN** the interpreter returns `"A"` (`$41`) and a 1-byte string containing `$34`, respectively

#### Scenario: Multi-byte little-endian encoding (positive n)
- **WHEN** the user evaluates `CHR$($010203, 3)` and `CHR$($1234, 2)`
- **THEN** the interpreter returns the 3-byte string `$03, $02, $01` and the 2-byte string `$34, $12`, respectively

#### Scenario: Multi-byte big-endian encoding (negative n)
- **WHEN** the user evaluates `CHR$($010203, -3)` and `CHR$($1234, -2)`
- **THEN** the interpreter returns the 3-byte string `$01, $02, $03` and the 2-byte string `$12, $34`, respectively

#### Scenario: Negative values use two's-complement bytes
- **WHEN** the user evaluates `CHR$(-1, 2)` and `CHR$(-2, -2)`
- **THEN** the interpreter returns `$FF, $FF` and `$FF, $FE`, respectively

#### Scenario: Reject invalid byte count n
- **WHEN** the user evaluates `CHR$(1, 0)`, `CHR$(1, 5)`, or `CHR$(1, -5)`
- **THEN** the interpreter raises an out-of-range error (`ERR: RANGE`)

#### Scenario: Enforce numeric argument types
- **WHEN** the user evaluates `CHR$("A")` or `CHR$(1, "2")`
- **THEN** the interpreter raises a type mismatch error (`ERR: TYPE`)

### Requirement: BUF$ packs mixed byte values and strings into a binary string
The VC83 BASIC interpreter SHALL allow each argument of `BUF$(x1 [, x2, ...])` to be either a numeric byte (`0..255`) or a string, concatenating all arguments in left-to-right order into a single newly allocated string of length `0..255`.

#### Scenario: Pack byte literals (existing behavior)
- **WHEN** the user evaluates `BUF$(2, 0, 0, 0, $7F)`
- **THEN** the interpreter returns the 5-byte string `$02, $00, $00, $00, $7F`

#### Scenario: Mix bytes, multi-byte CHR$, and string literals
- **WHEN** the user evaluates `BUF$(2, CHR$($001234, -3), "HI")`
- **THEN** the interpreter returns the 6-byte string `$02, $00, $12, $34, $48, $49`

#### Scenario: Empty string arguments contribute zero bytes
- **WHEN** the user evaluates `BUF$(1, "", 2)` and `BUF$("")`
- **THEN** the interpreter returns the 2-byte string `$01, $02` and the empty string `""`, respectively

#### Scenario: Reject out-of-range numeric byte arguments
- **WHEN** the user evaluates `BUF$(256)` or `BUF$(1, -1)`
- **THEN** the interpreter raises an out-of-range error (`ERR: RANGE`)

#### Scenario: Reject total length exceeding 255 bytes
- **WHEN** the user evaluates `BUF$` with arguments whose combined byte length exceeds 255 bytes (e.g., `BUF$(STRING$(200, 0), STRING$(100, 0))`)
- **THEN** the interpreter raises an out-of-range error (`ERR: RANGE`)
