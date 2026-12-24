# Tasks

## 1. Multi-Byte `CHR$` in Core BASIC

- [ ] 1.1 Update `src/parser.s` and `src/dispatch.s` so `TOK_CHR_S` accepts 1 or 2 arguments (`pvm_fun_1_to_2`) and uses `PROLOG_NONE | EPILOG_PUSH_STRING`; verify the `sim6502` and `vc83_serial` targets assemble cleanly.
- [ ] 1.2 Extract a 1-byte string helper for `fun_inkey_s` and implement `CHR$(val [, n])` in `src/functions.s` using `truncate_fp_to_int32` (little-endian for `n` in `1..4`, big-endian for `n` in `-1..-4`, default `n = 1`, `ERR: RANGE` for `n = 0` or `|n| > 4`, `ERR: TYPE` for non-numeric args, no range check on `val`); verify via `sim6502` tests covering 1-arg, positive/negative `n`, negative `val`, `INKEY$` regression, and error cases.

## 2. Mixed Byte and String `BUF$`

- [ ] 2.1 Rewrite `fun_buf_s` in `targets/vc83_serial/vc83_serial_extension.s` to accept mixed numeric bytes (`0..255`) and strings (using GC-safe value-stack storage to support nested calls and up to 255 total bytes, raising `ERR: RANGE` on out-of-range bytes or total length > 255); verify `vc83_serial` builds and test `BUF$` with bytes, strings, empty strings, nested `BUF$`/`CHR$`, and error cases.

## 3. Per-Port `SPIOPEN` Dummy Byte and Polymorphic `SPI$`

- [ ] 3.1 Add `spi_dummy: .res 16` in `targets/vc83_serial/vc83_serial_extension.s`, initialize all 16 entries to `$FF` on startup/reset in `targets/vc83_serial/vc83_serial_io.s`, extend `pvm_spiopen` in `targets/vc83_serial/vc83_serial.inc` to accept 2..5 arguments, and update `exec_spiopen` to store the optional 5th `dummy` byte (defaulting to `$FF`, raising `ERR: RANGE` outside `0..255`); verify `vc83_serial` builds and `SPIOPEN` accepts 2..5 args and rejects out-of-range dummy values.
- [ ] 3.2 Update `fun_spi_s` in `targets/vc83_serial/vc83_serial_extension.s` to dispatch on the final argument's `expr_type` (numeric `rx_len` `0..255` allocates and fills an `rx_len`-byte buffer with `spi_dummy[port]`; string `tx$` keeps existing full-duplex exchange), handling 2-arg, 3-arg, `rx_len = 0`, GC safety for `cmd$`, and range/type errors; verify with tests covering 2-arg and 3-arg numeric reads, custom dummy bytes, `rx_len = 0`, and string full-duplex exchanges.

## 4. Integration Verification & Documentation

- [ ] 4.1 Run the full `vc83basic` build and test suite across targets (`sim6502` and `vc83_serial`) and verify an end-to-end SPI command-and-read expression (e.g., `SPIWRITE 2, BUF$(2, CHR$(ADDR, -3), $7F)` and `SPI$(2, BUF$(3, CHR$(ADDR, -3)), 1)`) passes without regressions.
- [ ] 4.2 Update VC83 BASIC documentation/reference for `SPIOPEN`, `SPI$`, `CHR$`, and `BUF$` to reflect the new signatures and behavior, and verify examples match the implemented syntax.
