# Proposal

## Why

Common I2C and SPI register operations in VC83 BASIC currently require verbose string-construction boilerplate: wrapping every single-byte register address in `BUF$($24)`, wrapping every literal write in `BUF$($10, 0)`, and constructing `STRING$(n, 0)` or `STRING$(n, $FF)` dummy buffers just to read `n` bytes over SPI. Extending `I2C$`, `SPI$`, `I2CWRITE`, and `SPIWRITE` with byte-or-string arguments and SPI dummy-byte read counts eliminates this boilerplate while keeping full parity between both buses.

## What Changes

- Extend 3-argument `I2C$(port, out, n)` so `out` accepts either a single numeric byte (`0..255`, sent without heap allocation) or a string.
- Extend `SPI$` with full parity to `I2C$`:
  - `SPI$(port, n)` clocks `n` (`0..255`) `$00` dummy bytes and returns the received bytes.
  - `SPI$(port, out, n [, fill])` writes `out` (a single byte `0..255` or a string, holding CS low and ignoring RX) and then clocks `n` dummy bytes filled with `fill` (`0..255`, default `0`; pass `""` for `out` for a commandless non-zero fill).
  - `SPI$(port, out, tx$)` allows `out` to be either a single byte (`0..255`) or a string before the full-duplex exchange of `tx$`.
  - Existing `SPI$(port, tx$)` and `SPI$(port, cmd$, tx$)` behavior is preserved.
- Extend `I2CWRITE port, arg1 [, arg2, ...]` and `SPIWRITE port, arg1 [, arg2, ...]` to accept any mix of numeric byte arguments (`0..255`) and string arguments (up to 255 total bytes), sharing the packing logic with `BUF$`.
- Update tests and `.agents/skills/basic/SKILL.md`.

## Capabilities

### New Capabilities
- `i2c-spi-ergonomics`: Byte-or-string write phases in `I2C$` and `SPI$`, dummy-byte read counts and fill bytes in `SPI$`, and varargs mixed byte/string payloads in `I2CWRITE` and `SPIWRITE`.

### Modified Capabilities
<!-- None: no existing OpenSpec capability requirements are modified. -->

## Impact

- VC83 serial target (`submodules/vc83basic/targets/vc83_serial/`): `vc83_serial.inc` (PVM rules for `SPI$`, `I2CWRITE`, `SPIWRITE`; dispatch flags for `I2CWRITE`/`SPIWRITE`), `vc83_serial_extension.s`.
- Core VC83 BASIC and other targets (`apple2`, `sim6502`, etc.): unaffected.
- Documentation: `.agents/skills/basic/SKILL.md`.
