# Design

## Context

See `proposal.md` for motivation.

In `targets/vc83_serial/vc83_serial_extension.s`:
- `fun_i2c_s` handles 2-arg `I2C$(port, rx_len)` and 3-arg `I2C$(port, tx$, rx_len)`.
- `fun_spi_s` handles 2-arg `SPI$(port, tx$)` and 3-arg `SPI$(port, cmd$, tx$)`.
- `exec_i2cwrite` and `exec_spiwrite` currently use `PROLOG_POP_STRING` with `pvm_arg_2`, restricting them to a single string payload `tx$`.
- `string_fill` already exists in `vc83_serial_extension.s` (used by `SPACE$` and `STRING$`).
- The `binary-buffer-functions` change introduces a GC-safe mixed byte/string packer on the BASIC value stack for `BUF$`; `I2CWRITE` and `SPIWRITE` can share that exact packing helper.

## Goals / Non-Goals

**Goals:**
- Achieve full call-pattern parity between `I2C$` and `SPI$` (`(port, n)` and `(port, out, n)` with `out` as byte or string) and between `I2CWRITE` and `SPIWRITE` (varargs mixed bytes/strings).
- Avoid heap allocation for single-byte numeric `out` in `I2C$` and `SPI$` by pointing `io_ptr` to a 1-byte zero-page scratch location.
- Reuse `string_fill` for SPI dummy-byte buffers and the `BUF$` packer for varargs `I2CWRITE`/`SPIWRITE`.

**Non-Goals:**
- Supporting payloads longer than 255 bytes (BASIC string limit).
- Changing the OS `API_I2CXFER` / `API_SPIXFER` ABI or hardware registers.
- Adding new keywords or tokens (all changes extend existing commands/functions).

## Decisions

### Decision 1: Parity by keeping `fill` as the 4th argument only in `SPI$`

**Choice:** Allow `fill` only in `SPI$(port, out, n, fill)` (4 args), NOT in a 3-arg `SPI$(port, n, fill)` form.

**Rationale:** If 3-arg `SPI$` allowed `(port, n, fill)` (two numbers), it would collide with `SPI$(port, out_byte, n)` (also two numbers), breaking parity with `I2C$(port, out_byte, n)`. Requiring `SPI$(port, "", n, fill)` for the rare commandless non-zero fill keeps `(port, out, n)` completely unambiguous and identical across both buses.

### Decision 2: Zero-allocation single-byte write phase in `I2C$` and `SPI$`

**Choice:** In both `fun_i2c_s` (3-arg) and `fun_spi_s` (3- and 4-arg):
- When `out` is numeric (`expr_type == TYPE_NUMBER`), validate `0..255` via `require_byte_fp0`, save the byte on the hardware stack (or in a scratch byte not clobbered by evaluating `n`/`fill`), and during Phase 1 store it in a zero-page byte (`tmp_l`), set `io_ptr = #tmp_l`, `io_len = 1`, and invoke `call_i2cxfer` (`I2C_NO_STOP`) or `call_spixfer` (`SPI_WRITE_ONLY | SPI_CS_HOLD`).
- When `out` is a string (`expr_type == TYPE_STRING`), push it on the BASIC value stack for GC safety across evaluation of `n`/`tx$`/`fill` and allocation of the RX buffer, then pop and transmit as today (skipping Phase 1 if empty).

### Decision 3: `SPI$` PVM grammar and dispatch

**Choice:**
- Give `TOK_SPI_S` its own 2-to-4-arg PVM rule `pvm_spi_fun` (`MATCH TOK_LPAREN`, `CALL pvm_arg_2`, optional `, pvm_1_to_2_args`, `JUMP pvm_close_paren`), while `TOK_I2C_S` keeps a 2-to-3-arg rule (`pvm_i2c_fun`).
- In `fun_spi_s`:
  - **2 args** (no comma after arg 2): if arg 2 is string -> `alloc_copy_s0` (existing full-duplex); if arg 2 is numeric -> `require_byte_fp0`, allocate `n` bytes filled with `0` via `string_fill`. Then run single full-duplex `call_spixfer`.
  - **3 or 4 args** (comma after arg 2): arg 2 is `out` (save string on value stack or numeric byte on hardware stack, with a 1-bit flag for string vs byte). Evaluate arg 3:
    - If arg 3 is **string**: reject a 4th arg (`TOK_COMMA` -> `raise_type_mismatch`), `alloc_copy_s0`.
    - If arg 3 is **numeric**: `require_byte_fp0` (`n`); if `TOK_COMMA` follows, evaluate `fill` (`0..255`), else `fill = 0`; allocate `n` bytes filled with `fill` via `string_fill`.
  - Run Phase 1 write of `out` (`SPI_WRITE_ONLY | SPI_CS_HOLD`), then run Phase 2 full-duplex `call_spixfer` on the buffer at `string_ptr`.

### Decision 4: Varargs `I2CWRITE` and `SPIWRITE` sharing the `BUF$` packer

**Choice:**
- Change `TOK_SPIWRITE` and `TOK_I2CWRITE` in `vc83_serial.inc` from `PROLOG_POP_STRING` + `pvm_arg_2` to `PROLOG_NONE` + `pvm_write_args` (`CALL pvm_expression`, `MATCH TOK_COMMA`, `JUMP pvm_arg_list`).
- Extract the mixed byte/string packing loop from `fun_buf_s` into a shared helper `pack_arg_list` (returning the packed string at `string_ptr`).
- In `exec_spiwrite` / `exec_i2cwrite`: evaluate `port` (`0..15`), skip comma, call `pack_arg_list` (with a fast path when there is only 1 string argument to avoid an unnecessary copy), set `io_ptr`/`io_len`, and call `call_spixfer` (`SPI_WRITE_ONLY`) or `call_i2cxfer` (`0`).

## Risks / Trade-offs

- **Dependency on `BUF$` mixed packer** → If implemented before `binary-buffer-functions`, `pack_arg_list` can be introduced directly here and reused by `BUF$`; if implemented after, it simply factors out `fun_buf_s`'s packer. Either order works cleanly.
- **4-arg `SPI$(port, out, tx$, extra)` error type** → Because PVM allows up to 4 args for `SPI$`, passing a 4th arg when arg 3 is a string is caught at runtime (`ERR_TYPE_MISMATCH`) rather than parse time (`ERR_SYNTAX_ERROR`).
