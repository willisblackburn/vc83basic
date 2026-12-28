# Tasks

## 1. Core `ASC(s$ [, pos])` Extension

- [x] 1.1 Update `src/parser.s` (add `TOK_ASC` 1-to-2-arg rule ahead of `TOK_LEN` range), `src/dispatch.s` (change `TOK_ASC` prolog to `PROLOG_NONE`), and `src/functions.s` (`fun_asc` supporting optional 1-based `pos` with bounds checking and GC-safe string handling), plus add unit and `expect` tests for 1-arg, 2-arg, out-of-bounds, and type/syntax errors; verify with `make test && make expect_test` and confirm `apple2` remains within 8K.

## 2. VC83 Extension Tokens and Buffer Functions

- [x] 2.1 Add `TOK_LE`, `TOK_BE`, `TOK_LE_S`, `TOK_BE_S`, and `TOK_BITX` (`$AB`–`$AF`, bringing total extension keywords to an even 48) with vectors, `extension_flags`, and PVM rules in `targets/vc83_serial/vc83_serial.inc`; verify `make` assembles cleanly.
- [x] 2.2 Implement `fun_le` / `fun_be` (1-arg whole string and 3-arg `s$, pos, len` for 1..4 bytes) and `fun_le_s` / `fun_be_s` (`val, len` for 1..4 bytes, low-byte two's complement without width range check) in `targets/vc83_serial/vc83_serial_extension.s`, plus add tests covering 1–4 bytes, signed/unsigned encoding, out-of-bounds, and 2-arg syntax errors; verify with `make test && make expect_test`.
- [x] 2.3 Extend `fun_buf_s` in `targets/vc83_serial/vc83_serial_extension.s` to accept mixed byte (`0..255`) and string arguments via the BASIC value stack (GC-safe, up to 255 bytes), plus add tests covering mixed bytes/strings, empty strings, nested `LE$`/`BE$`/`STR$` calls, and >255-byte overflow; verify with `make test && make expect_test`.
- [x] 2.4 Implement `fun_bitx` (`BITX(val, mask [, signed])`) in `targets/vc83_serial/vc83_serial_extension.s` for 32-bit field-mask extraction, right-justification, and optional sign extension (`signed` = `0` or `1`), plus add tests covering 8-, 12-, 16-, and 24-bit unsigned and signed fields, zero mask, and invalid arguments; verify with `make test && make expect_test`.

## 3. Documentation and Full Verification

- [x] 3.1 Update `.agents/skills/basic/SKILL.md` with `ASC(s$ [, pos])`, `LE`, `BE`, `LE$`, `BE$`, `BITX`, and the extended `BUF$` documentation, and run full `make && make test && make expect_test` across all targets to verify everything builds and passes.
