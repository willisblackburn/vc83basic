# Proposal

## Why

Interacting with common half-duplex SPI peripherals (such as SPI SRAM, flash, EEPROM, and sensors) from VC83 BASIC currently requires awkward workarounds: callers must construct dummy transmit strings (`BUF$(0)` or `STRING$(n, 0)`) to clock in read bytes via `SPI$`, and must manually split multi-byte addresses or integers into individual bytes for `BUF$`. Making `SPI$` accept a numeric byte count, adding configurable per-port SPI dummy bytes, supporting multi-byte integer encoding in `CHR$`, and allowing `BUF$` to mix bytes and strings makes hardware I/O scripts dramatically simpler and consistent with `I2C$`.

## What Changes

- **Polymorphic `SPI$` last argument**: Extend `SPI$(port, [cmd$,] tx_or_rxlen)` so that when the final argument is numeric (`rx_len`, `0..255`), it clocks out `rx_len` copies of the port's configured dummy byte and returns the received bytes, while preserving existing full-duplex exchange behavior when the final argument is a string (`tx$`).
- **Configurable SPI dummy byte in `SPIOPEN`**: Extend `SPIOPEN port, cs [, mode [, clk_div [, dummy]]]` with an optional 5th argument `dummy` (`0..255`, default `$FF`), stored per port in BASIC RAM and reset to `$FF` when omitted or at interpreter startup/reset.
- **Multi-byte `CHR$` in core BASIC**: Extend `CHR$(val [, n])` with an optional signed byte-count argument `n` (`-4..-1` or `1..4`, default `1`). Positive `n` emits the low `n` bytes of the 32-bit two's-complement integer in little-endian order (matching 6502 convention and existing 1-byte LSB behavior); negative `n` emits the low `|n|` bytes in big-endian order (for SPI/I2C/network protocols).
- **Mixed byte and string arguments in `BUF$`**: Extend `BUF$(x1 [, x2, ...])` so each argument may be either a byte (`0..255`) or a string, concatenating all items in order into a single binary string (up to 255 bytes total).

## Capabilities

### New Capabilities
- `spi-bus-commands`: Per-port SPI dummy byte configuration in `SPIOPEN` and polymorphic half-duplex read / full-duplex exchange in `SPI$`.
- `binary-string-packing`: Multi-byte integer-to-binary encoding in `CHR$(val [, n])` and mixed byte/string binary buffer construction in `BUF$(x1 [, x2, ...])`.

### Modified Capabilities
<!-- None: existing specs in submodules/vc83basic/openspec/specs/ do not cover SPI commands, CHR$, or BUF$. -->

## Impact

- **Core BASIC (`submodules/vc83basic/src/`)**: `parser.s`, `dispatch.s`, `functions.s` (multi-byte `CHR$` parsing, prolog/flags, and implementation; `INKEY$` continues to use a 1-byte string helper).
- **VC83 Target (`submodules/vc83basic/targets/vc83_serial/`)**: `vc83_serial.inc`, `vc83_serial_extension.s`, `vc83_serial_io.s` (per-port `spi_dummy` table, `SPIOPEN` 5th arg, polymorphic `SPI$`, mixed-type `BUF$`).
- **Tests & Docs**: Unit/integration tests in `submodules/vc83basic` and updated BASIC reference documentation (e.g., `.agents/skills/basic/SKILL.md` in the parent repo when implemented).
- **Backwards compatibility**: Fully backwards-compatible; all existing `CHR$(x)`, `BUF$(b1, ...)`, `SPIOPEN`, and string-based `SPI$` calls behave identically.
