# binary-buffer-functions Specification

## Purpose

Provides binary buffer and bitfield functions in VC83 BASIC: indexed byte access via `ASC`, fixed-width little-endian and big-endian packing/unpacking (`LE`, `BE`, `LE$`, `BE$`), mixed byte/string buffer composition (`BUF$`), and 32-bit mask-based bitfield extraction with optional sign extension (`BITX`).

## Requirements

### Requirement: Indexed byte access in `ASC`
The core `ASC` function SHALL accept an optional second numeric argument `pos` (`ASC(s$ [, pos])`) specifying a 1-based byte index into `s$`, returning the unsigned byte value (`0`–`255`) at that position without allocating a substring.

#### Scenario: Single-argument ASC preserves existing behavior
- **WHEN** `ASC("ABC")` is evaluated
- **THEN** the result SHALL be `65`

#### Scenario: Two-argument ASC reads byte at 1-based position
- **WHEN** `ASC("ABC", 3)` is evaluated
- **THEN** the result SHALL be `67`

#### Scenario: Out-of-bounds position raises out of range
- **WHEN** `ASC("ABC", 0)` or `ASC("ABC", 4)` is evaluated
- **THEN** the interpreter SHALL raise `ERR_OUT_OF_RANGE`

#### Scenario: Wrong argument type or count
- **WHEN** `ASC(123)` or `ASC("A", "1")` is evaluated
- **THEN** the interpreter SHALL raise `ERR_TYPE_MISMATCH`
- **AND** when `ASC()` or `ASC("A", 1, 2)` is parsed
- **THEN** the parser SHALL raise `ERR_SYNTAX_ERROR`

### Requirement: Little-endian and big-endian integer extraction (`LE`, `BE`)
The VC83 BASIC interpreter SHALL provide extension functions `LE(s$)` / `LE(s$, pos, len)` and `BE(s$)` / `BE(s$, pos, len)` that decode `len` (`1`–`4`) bytes from `s$` starting at 1-based index `pos` as an unsigned integer in little-endian or big-endian byte order. In the 1-argument form, `pos` defaults to `1` and `len` defaults to `LEN(s$)`.

#### Scenario: Extract 2-byte little-endian and big-endian integers
- **WHEN** `LE(BUF$($34, $12))` is evaluated
- **THEN** the result SHALL be `$1234` (`4660`)
- **AND** when `BE(BUF$($12, $34))` is evaluated
- **THEN** the result SHALL be `$1234` (`4660`)

#### Scenario: Extract slice at offset with 1, 2, 3, or 4 bytes
- **WHEN** `M$ = BUF$($AA, $01, $02, $03, $04)`
- **THEN** `LE(M$, 2, 3)` SHALL return `$030201`
- **AND** `BE(M$, 2, 3)` SHALL return `$010203`
- **AND** `BE(M$, 2, 4)` SHALL return `$01020304`
- **AND** `LE(M$, 1, 1)` SHALL return `$AA`

#### Scenario: Invalid length or out-of-bounds slice raises out of range
- **WHEN** `LE("")`, `LE("ABCDE")`, `LE("AB", 1, 0)`, `LE("AB", 1, 5)`, `LE("AB", 0, 1)`, or `LE("AB", 2, 2)` is evaluated
- **THEN** the interpreter SHALL raise `ERR_OUT_OF_RANGE`

#### Scenario: Two-argument call is a syntax error
- **WHEN** `LE("AB", 1)` or `BE("AB", 1)` is parsed
- **THEN** the parser SHALL raise `ERR_SYNTAX_ERROR`

### Requirement: Little-endian and big-endian integer encoding (`LE$`, `BE$`)
The VC83 BASIC interpreter SHALL provide extension functions `LE$(val, len)` and `BE$(val, len)` that truncate `val` to a 32-bit two's-complement integer and return a string of `len` (`1`–`4`) bytes containing its low `len` bytes in little-endian or big-endian order without rejecting values wider than `len` bytes.

#### Scenario: Encode unsigned and signed values
- **WHEN** `LE$($1234, 2)` is evaluated
- **THEN** it SHALL return the 2-byte string `[$34, $12]`
- **AND** when `BE$($1234, 2)` is evaluated
- **THEN** it SHALL return the 2-byte string `[$12, $34]`
- **AND** when `LE$(-1, 2)` is evaluated
- **THEN** it SHALL return the 2-byte string `[$FF, $FF]`

#### Scenario: Encode 3-byte and 4-byte values and mask excess high bits
- **WHEN** `BE$($010203, 3)` is evaluated
- **THEN** it SHALL return the 3-byte string `[$01, $02, $03]`
- **AND** when `LE$($1234, 1)` is evaluated
- **THEN** it SHALL return the 1-byte string `[$34]`

#### Scenario: Invalid byte length raises out of range
- **WHEN** `LE$(0, 0)` or `BE$(0, 5)` is evaluated
- **THEN** the interpreter SHALL raise `ERR_OUT_OF_RANGE`

### Requirement: Mixed byte and string composition in `BUF$`
The VC83 BASIC extension function `BUF$(arg1 [, arg2, ...])` SHALL accept any mix of numeric byte arguments (`0`–`255`) and string arguments, concatenating all bytes and string contents in argument order into a single string of up to 255 bytes.

#### Scenario: Mix literal bytes with strings and encoded integers
- **WHEN** `BUF$($20, BE$($03E8, 2), $01)` is evaluated
- **THEN** it SHALL return the 4-byte string `[$20, $03, $E8, $01]`
- **AND** when `BUF$("AB", $0D, $0A)` is evaluated
- **THEN** it SHALL return the 4-byte string `[$41, $42, $0D, $0A]`

#### Scenario: Empty string arguments contribute zero bytes
- **WHEN** `BUF$("", $42, "")` is evaluated
- **THEN** it SHALL return the 1-byte string `[$42]`

#### Scenario: Total length exceeding 255 bytes raises out of range
- **WHEN** `BUF$(STRING$(200, 1), STRING$(100, 2))` is evaluated
- **THEN** the interpreter SHALL raise `ERR_OUT_OF_RANGE`

#### Scenario: Numeric byte argument outside 0..255 raises out of range
- **WHEN** `BUF$(-1)` or `BUF$(256)` is evaluated
- **THEN** the interpreter SHALL raise `ERR_OUT_OF_RANGE`

### Requirement: Mask-based bitfield extraction (`BITX`)
The VC83 BASIC interpreter SHALL provide extension function `BITX(val, mask [, signed])` operating on 32-bit integers. It SHALL mask `val` with `mask` (`val AND mask`), shift the result right by the number of trailing zero bits in `mask`, and—when the optional `signed` flag is `1`—sign-extend the result from the highest set bit of `mask`. When `signed` is omitted or `0`, the result SHALL be unsigned.

#### Scenario: Unsigned bitfield extraction
- **WHEN** `BITX($F5, $FE)` is evaluated
- **THEN** the result SHALL be `$7A` (`122`, bits 7:1 shifted right by 1)
- **AND** when `BITX($123456, $0FF000)` is evaluated
- **THEN** the result SHALL be `$23` (`35`)

#### Scenario: Signed bitfield extraction across 8, 12, 16, and 24 bits
- **WHEN** `BITX($80, $FF, 1)` is evaluated
- **THEN** the result SHALL be `-128`
- **AND** when `BITX($FF60, $FFF0, 1)` is evaluated
- **THEN** the result SHALL be `-10` (12-bit signed field in bits 15:4)
- **AND** when `BITX($FFFF, $FFFF, 1)` is evaluated
- **THEN** the result SHALL be `-1`
- **AND** when `BITX($800000, $FFFFFF, 1)` is evaluated
- **THEN** the result SHALL be `-8388608`

#### Scenario: Zero mask returns zero
- **WHEN** `BITX($1234, 0)` or `BITX($1234, 0, 1)` is evaluated
- **THEN** the result SHALL be `0`

#### Scenario: Invalid signed flag or negative mask raises out of range
- **WHEN** `BITX($FF, $0F, 2)` or `BITX($FF, $0F, -1)` or `BITX($FF, -1)` is evaluated
- **THEN** the interpreter SHALL raise `ERR_OUT_OF_RANGE`
