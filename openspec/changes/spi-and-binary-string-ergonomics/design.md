# Design

## Context

See `proposal.md` for motivation. This change touches two layers of `submodules/vc83basic`:
1. **Core BASIC (`src/`)**: `CHR$` is currently a 1-arg core function (`PROLOG_POP_INT | EPILOG_PUSH_STRING`) in `src/functions.s`, parsed via `BRANCH_IF_RANGE TOK_LEN, 15, pvm_fun_1` in `src/parser.s`. `fun_inkey_s` also jumps directly into `fun_chr_s` with a byte in `A` to construct a 1-character string. `src/fp.s` already provides `truncate_fp_to_int32`, which writes the 32-bit two's-complement integer into `FP0t` (4 bytes, little-endian in memory: `FP0t+0` = LSB .. `FP0t+3` = MSB).
2. **VC83 target (`targets/vc83_serial/`)**:
   - `SPIOPEN`, `SPI$`, and `BUF$` live in `vc83_serial.inc` (parser VM rules + dispatch flags) and `vc83_serial_extension.s` (execution).
   - Hardware SPI registers (`IO_SPI_*`) have no dummy-byte register; `API_SPIXFER` transmits whatever bytes are in the caller's buffer and overwrites them in place with received bytes.
   - `fun_buf_s` currently pushes evaluated bytes onto the 6502 hardware stack (limiting it to ~128 bytes and numeric-only args).

## Goals / Non-Goals

**Goals:**
- Make half-duplex SPI reads as concise as `I2C$` while keeping full-duplex `SPI$` intact.
- Provide clean 1–4 byte integer packing in `CHR$` across all `vc83basic` targets with 6502-native little-endian default and negative-count big-endian option.
- Allow `BUF$` to assemble arbitrary binary packets up to 255 bytes from mixed bytes and strings safely across string garbage collection.

**Non-Goals:**
- Changing OS `API_SPIXFER` or FPGA SPI controller RTL.
- Adding new BASIC keywords/tokens (`SPIDUMMY`, `SPIREAD$`, etc.).
- Adding a multi-byte binary unpacking function (e.g., multi-byte `ASC`).

## Decisions

### 1. Per-port `spi_dummy` table in `vc83_serial` BSS
- **Decision:** Add `spi_dummy: .res 16` in `vc83_serial_extension.s` (`BSS`), initialized to `$FF` during `on_reset` (and set to `$FF` by `exec_spiopen` whenever the 5th argument is omitted, or to the explicit byte when provided).
- **Rationale:** Matches `SPIOPEN` per-port state without requiring RTL/OS changes or a new BASIC keyword. Defaulting to `$FF` is safe for SD cards, SPI flash, SRAM, and sensors.
- **Alternatives considered:** Separate `SPIDUMMY` statement (adds a token for a rarely changed knob); hardware register (unnecessary RTL churn).

### 2. Polymorphic final argument in `fun_spi_s`
- **Decision:** In `fun_spi_s`, evaluate the final argument (`tx_or_rxlen`) using `evaluate_expression` and inspect `expr_type`:
  - `expr_type != 0` (string): keep existing `alloc_copy_s0` full-duplex path.
  - `expr_type == 0` (numeric): validate `0..255` via `require_byte_fp0`, allocate an `rx_len`-byte string at `string_ptr`, fill it with `spi_dummy[port]`, and proceed to the shared `@exchange` path.
  - In the 3-arg form (`SPI$(port, cmd$, rx_len)`), push `cmd$` onto the BASIC value stack before evaluating the 3rd arg and allocating the RX buffer so GC stays safe, then pop `cmd$` and run Phase 1 (`SPI_WRITE_ONLY | SPI_CS_HOLD`), followed by Phase 2 (`@exchange`).
  - When `rx_len == 0` in the 3-arg form, Phase 2 still invokes `call_spixfer` with `io_len = 0` and `arg1 = 0`, which releases CS cleanly via `API_SPIXFER`'s `@check_hold` path.
- **Rationale:** Zero new tokens, full backwards compatibility, and mirrors `fun_i2c_s`'s existing `expr_type` dispatch.

### 3. Multi-byte `CHR$(val [, n])` in core `vc83basic`
- **Decision:**
  - In `src/parser.s`: intercept `TOK_CHR_S` before `BRANCH_IF_RANGE TOK_LEN, 15, pvm_fun_1` and route it to a 1-to-2-arg rule (`pvm_fun_1_to_2`).
  - In `src/dispatch.s`: change `TOK_CHR_S` flags from `PROLOG_POP_INT | EPILOG_PUSH_STRING` to `PROLOG_NONE | EPILOG_PUSH_STRING`.
  - In `src/functions.s`: split out a small `make_1char_string` helper for `fun_inkey_s` (takes byte in `A`), and implement `fun_chr_s` to:
    1. Evaluate `val` (require numeric), call `truncate_fp_to_int32`, and save the 4 bytes of `FP0t` (e.g., on the 6502 stack).
    2. Check `peek_byte` for `TOK_COMMA`; if absent, `n = 1`. Otherwise skip comma, evaluate `n` (require numeric), convert to signed 16-bit int, and reject `n == 0` or `|n| > 4` with `raise_out_of_range`.
    3. Allocate `|n|` bytes via `string_alloc`.
    4. Copy `|n|` bytes from the saved 32-bit value: indices `0 .. n-1` for positive `n` (little-endian), or indices `|n|-1 .. 0` for negative `n` (big-endian).
- **Rationale:** Little-endian default matches 6502 conventions and existing 1-byte `CHR$` (which emits the LSB). No value range check avoids signed/unsigned edge cases and preserves existing `CHR$(x)` behavior for `x > 255`.

### 4. Mixed byte/string `BUF$` using a 256-byte staging buffer
- **Decision:** Replace `fun_buf_s`'s hardware-stack byte accumulation with a 256-byte BSS staging buffer (e.g., `buf_staging: .res 256`, or reuse `dir_record` if non-overlapping — a dedicated or shared non-reentrant staging buffer is simpler, though note `BUF$` can be nested like `BUF$(1, BUF$(2, 3))`!).
- **Nesting / Reentrancy note:** Because a user can write `BUF$(1, BUF$(2, 3))` or `BUF$(1, CHR$(X, -2))`, a single static staging buffer would be clobbered by nested `BUF$` calls! Instead, `fun_buf_s` should evaluate arguments and push each result onto the **BASIC value stack** (as a string — or keep a count of pushed items on the hardware stack and push either 1-byte ints or strings onto the value stack), sum their lengths (checking `<= 255`), allocate the output string once via `string_alloc_for_copy`, and pop/copy items in reverse order into `(dst_ptr)`.
- **Rationale:** Pushing onto the BASIC value stack is GC-safe (string compaction updates pointers on the value stack), supports nested `BUF$(...)` calls cleanly, and supports up to 255-byte results without overflowing the 6502 hardware stack.

## Risks / Trade-offs

- **[Risk] `fun_inkey_s` previously branched directly to `fun_chr_s`** → **Mitigation:** Extract a dedicated `make_1char_string` label for `fun_inkey_s` so changing `fun_chr_s`'s calling convention cannot break `INKEY$`.
- **[Risk] `CHR$` parser change affects all `vc83basic` targets (`apple2`, `atari`, `sim6502`, `vc83_serial`)** → **Mitigation:** The change is strictly backwards-compatible for 1-arg `CHR$`; verify `sim6502` and `vc83_serial` builds/tests pass.
- **[Risk] Value stack depth for `BUF$` with many arguments** → **Mitigation:** Each value stack entry is small (same as normal expression evaluation), and `push_*` already checks stack bounds; `BUF$` with `<= 255` total bytes will behave predictably.
