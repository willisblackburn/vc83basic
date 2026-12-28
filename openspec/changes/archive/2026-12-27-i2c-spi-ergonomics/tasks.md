# Tasks

## 1. PVM Rules and Dispatch Updates

- [x] 1.1 Update `targets/vc83_serial/vc83_serial.inc` so `TOK_SPI_S` accepts 2–4 args (`pvm_spi_fun`), `TOK_I2C_S` keeps 2–3 args (`pvm_i2c_fun`), and `TOK_SPIWRITE` / `TOK_I2CWRITE` use `PROLOG_NONE` with a 2+-arg varargs rule (`pvm_write_args`); verify `make` assembles cleanly.

## 2. `I2C$` and `SPI$` Read/Exchange Extensions

- [x] 2.1 Update `fun_i2c_s` in `targets/vc83_serial/vc83_serial_extension.s` so 3-arg `I2C$(port, out, n)` accepts either a numeric byte (`0..255`, zero-allocation via scratch byte) or a string for `out`; verify with `make` and `vc83_sim` / automated test covering byte and string register addresses and out-of-range errors.
- [x] 2.2 Update `fun_spi_s` in `targets/vc83_serial/vc83_serial_extension.s` to support `SPI$(port, n)`, `SPI$(port, tx$)`, `SPI$(port, out, n [, fill])`, and `SPI$(port, out, tx$)` (with `out` as byte `0..255` or string, reusing `string_fill` for dummy buffers); verify with `make` and tests covering all valid forms and type/range errors.

## 3. Varargs `I2CWRITE` and `SPIWRITE`

- [x] 3.1 Update `exec_i2cwrite` and `exec_spiwrite` in `targets/vc83_serial/vc83_serial_extension.s` to accept varargs mixed byte (`0..255`) and string payloads (sharing the GC-safe `pack_arg_list` helper with `BUF$`, with a zero-copy fast path for a single string), and verify payloads up to 255 bytes and overflow/range errors.

## 4. Documentation and Full Verification

- [x] 4.1 Update `.agents/skills/basic/SKILL.md` with the updated `I2C$`, `SPI$`, `I2CWRITE`, and `SPIWRITE` signatures and run `make && make test && make expect_test` across all targets to verify everything builds and passes.
