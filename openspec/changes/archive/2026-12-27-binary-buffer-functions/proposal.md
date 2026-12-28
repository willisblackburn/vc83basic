# Proposal

## Why

Interacting with I2C, SPI, and binary file protocols in VC83 BASIC requires packing multi-byte values into strings and unpacking fixed-width little-endian, big-endian, signed, and bitfield values from received strings. Today, programs must manually slice bytes with `MID$` + `ASC` (allocating temporary strings on every byte), reconstruct multi-byte integers with `* 256`, and sign-extend values with conditional subtraction.

## What Changes

- Extend core `ASC(s$ [, pos])` to accept an optional 1-based byte index `pos` (defaulting to `1`), avoiding `MID$` allocations when reading individual bytes from a string.
- Add VC83 extension functions `LE(s$ [, pos, len])` and `BE(s$ [, pos, len])` to extract unsigned 1- to 4-byte little-endian and big-endian integers from a string (whole string in 1-arg form, or slice in 3-arg form).
- Add VC83 extension functions `LE$(val, len)` and `BE$(val, len)` to encode a 32-bit integer into 1 to 4 bytes in little-endian or big-endian order (taking the low `len` bytes without width range checks, consistent with `CHR$`).
- Extend VC83 extension function `BUF$(arg1 [, arg2, ...])` to accept string arguments mixed with numeric byte arguments (`0..255`), concatenating them into a single binary string up to 255 bytes.
- Add VC83 extension function `BITX(val, mask [, signed])` to isolate and right-justify a 32-bit bitfield defined by `mask`, optionally sign-extending from the highest set bit of `mask` when `signed = 1`.
- Add unit tests and functional (`expect`) tests covering all new and extended functions, edge cases, error handling, and `LIST` round-tripping.

## Capabilities

### New Capabilities
- `binary-buffer-functions`: Indexed byte reads (`ASC`), fixed-width little-endian/big-endian string packing and unpacking (`LE`, `BE`, `LE$`, `BE$`), mixed byte/string buffer composition (`BUF$`), and mask-based bitfield extraction with optional sign extension (`BITX`).

### Modified Capabilities
<!-- None: no existing OpenSpec capability requirements are modified. -->

## Impact

- Core VC83 BASIC (`submodules/vc83basic/src/`): `functions.s`, `parser.s`, `dispatch.s` (for `ASC(s$ [, pos])`; verify 8K `apple2` target size).
- VC83 serial target (`submodules/vc83basic/targets/vc83_serial/`): `vc83_serial.inc`, `vc83_serial_extension.s` (adds 5 extension keywords `LE`, `BE`, `LE$`, `BE$`, `BITX`; note even-keyword-count rule for `extension_flags` nybble packing).
- Tests (`submodules/vc83basic/tests/`, `submodules/vc83basic/expect_tests/`) and BASIC skill documentation (`.agents/skills/basic/SKILL.md`).
