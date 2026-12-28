# Design

## Context

See `proposal.md` for motivation.

VC83 BASIC represents all numbers as 5-byte floats with a 32-bit significand (`1` implied + 31 explicit bits) and a separate sign bit (`FP0s`), so every signed and unsigned integer from 1 to 4 bytes (`-2^31..2^32-1`) is represented exactly. `src/fp.s` already provides `truncate_fp_to_int32` and `int32_to_fp`.

Core functions (`src/functions.s`) are shared with the 8K `apple2` build, so core additions must be kept minimal. Target-specific extensions live in `targets/vc83_serial/vc83_serial.inc` and `targets/vc83_serial/vc83_serial_extension.s`, where tokens `$80`–`$FF` currently use `$80`–`$AA` (43 of 128 slots).

## Goals / Non-Goals

**Goals:**
- Provide compact, zero-temp-allocation binary extraction (`ASC`, `LE`, `BE`, `BITX`) and composition (`LE$`, `BE$`, `BUF$`).
- Share assembly code between `LE`/`BE` and between `LE$`/`BE$` via a direction flag.
- Keep `ASC(s$ [, pos])` tiny in core so the 8K `apple2` target stays within budget.
- Keep `BUF$` GC-safe when evaluating arbitrary string expressions (such as nested `LE$`/`BE$` calls) in its argument list.

**Non-Goals:**
- Modifying `I2C$`, `I2CWRITE`, `SPI$`, or `SPIWRITE` signatures.
- Supporting buffers larger than BASIC's 255-byte string limit.
- Adding format-string `PACK$`/`UNPACK` mini-languages.

## Decisions

### Decision 1: Core `ASC(s$ [, pos])` via `PROLOG_NONE | EPILOG_PUSH_INT`

**Choice:** Add a `BRANCH_IF TOK_ASC, pvm_fun_1_to_2` rule ahead of `BRANCH_IF_RANGE TOK_LEN, 15, pvm_fun_1` in `src/parser.s` (avoiding any token renumbering), change `TOK_ASC`'s dispatch flag in `src/dispatch.s` from `PROLOG_POP_STRING` to `PROLOG_NONE`, and evaluate `s$` and optional `pos` directly inside `fun_asc`.

**Details:**
- Evaluate `s$` (verify `TYPE_STRING`, push on value stack if `pos` is present for GC safety).
- If a comma follows, evaluate `pos` (`truncate_fp_to_int`), verify `1 <= pos <= len` (`ERR_OUT_OF_RANGE` otherwise), and read byte at offset `pos - 1`.
- If no comma follows, default `pos = 1` (preserving existing 1-arg behavior; check `len >= 1` or retain existing empty-string behavior per existing unit tests).

### Decision 2: Shared `LE`/`BE` and `LE$`/`BE$` implementations in `targets/vc83_serial`

**Choice:**
- **`LE` / `BE`:** `PROLOG_NONE | EPILOG_PUSH_FP` (since 3- and 4-byte results exceed 16-bit `int_to_fp` and use `int32_to_fp`). PVM rule `pvm_le_be`: `MATCH TOK_LPAREN`, `CALL pvm_expression`, optional `TOK_COMMA` + `pvm_arg_2`, `JUMP pvm_close_paren` (accepts 1 or 3 args, rejects 2 args as syntax error).
  - Shared helper takes a direction flag (0 = LE, 1 = BE).
  - Evaluates `s$` (pushes on value stack if 3 args for GC safety), evaluates `pos` and `len` (or defaults `pos = 1, len = strlen`).
  - Validates `1 <= len <= 4`, `pos >= 1`, and `pos - 1 + len <= strlen` (`ERR_OUT_OF_RANGE` otherwise).
  - Clears `FP0t+0..FP0t+3` and `FP0s`, copies `len` bytes into `FP0t` in forward (LE) or reverse (BE) order, and tail-calls `int32_to_fp`.
- **`LE$` / `BE$`:** `PROLOG_NONE | EPILOG_PUSH_STRING` (or `PROLOG_POP_INT` for `len` with `val` on stack, using `pvm_fun_2`).
  - Evaluates `val` and `len`. Validates `1 <= len <= 4` (`ERR_OUT_OF_RANGE` otherwise).
  - Converts `val` via `truncate_fp_to_int32`; if `FP0s` is negative, calls `negate_significand` to obtain two's-complement bytes in `FP0t+0..FP0t+3`. No range check against `len` (matching `CHR$`).
  - Allocates a `len`-byte string via `string_alloc_for_copy` and writes `FP0t[0..len-1]` in forward (LE) or reverse (BE) order.

### Decision 3: GC-safe `BUF$` supporting mixed bytes and strings

**Choice:** Replace the current hardware-stack byte accumulator in `fun_buf_s` (which only holds ~120 single bytes and cannot hold strings safely across GC) with an accumulator using the BASIC value stack (or two-pass / `buffer` staging):
- Staging into `buffer` (`256` bytes, already page-aligned and unused during expression evaluation unless `STR$`/`VAL` runs — note `STR$`/`VAL` *do* use `buffer`!).
- **Safer approach:** Push each evaluated argument onto the BASIC value stack (using `push_pending`, which is GC-safe for strings!), counting arguments (`arg_count`) and tracking total byte length (each number contributes 1 byte after `require_byte_fp0`, each string contributes its length, raising `ERR_OUT_OF_RANGE` if sum > 255). After all arguments are evaluated (no further allocations/GC possible except the single output allocation!), call `string_alloc_for_copy` for total length, then pop the `arg_count` items in reverse order and copy each byte or string into `dst_ptr` from end to start.
- **Why this is clean:** Fully GC-safe even for `BUF$(STR$(X), BE$(Y, 2), $01)`, supports the full 255-byte string limit, and doesn't touch `buffer` or risk overflowing the 6502 hardware stack. (Note: `PRIMARY_STACK_SIZE` is 192 bytes / ~32 `Value` entries; if `stack_alloc_value` runs out of space, it raises `ERR_STACK` cleanly.)

### Decision 4: `BITX(val, mask [, signed])` algorithm (32-bit)

**Choice:** `PROLOG_NONE | EPILOG_PUSH_FP` with 2-to-3-arg PVM rule (`pvm_spi_fun`).
1. Evaluate `val` -> truncate to 32-bit two's complement (handle negative `val` via `negate_significand`) -> save 4 bytes (`val[0..3]`).
2. Evaluate `mask` -> validate non-negative (`FP0s >= 0`) and `e < 32` -> truncate to 32-bit unsigned (`mask[0..3]`).
3. If a 3rd arg is present, evaluate `signed` (`0` or `1`; `ERR_OUT_OF_RANGE` otherwise); default `0`.
4. If `mask == 0`, call `clear_fp0` and return `0`.
5. Compute `FP0t[0..3] = val[0..3] & mask[0..3]`.
6. Right-justify loop: while bit 0 of `mask[0]` is `0`, shift both 32-bit `mask` and 32-bit `FP0t` right by 1 bit.
7. If `signed == 1`:
   - Find the highest set bit of the shifted `mask`: shift a copy of `mask` (or scan from byte 3 down to 0) to locate its MSB, or equivalently compute `sign_mask` by finding the highest 1-bit of `mask`.
   - Test that bit in `FP0t`. If set:
     - Convert `FP0t` to magnitude of the negative value by setting `FP0s = $80` and subtracting `FP0t` from `2 * sign_bit` (equivalently: OR all bits above `sign_bit` in `FP0t` with 1 to form 32-bit two's-complement negative, then call `negate_significand`!).
     - Even simpler: build `ext_mask = ~(mask_fill)` where `mask_fill` has 1s from bit 0 up to the MSB of shifted `mask` (easy: shift a 1-bit left from bit 0 while shifting a copy of `mask` right until zero -> `sign_bit` is `1 << (width - 1)`, `ext_mask` is `~( (1 << width) - 1 )`). If `FP0t & sign_bit != 0`, `FP0t |= ext_mask`, `negate_significand`, `FP0s = $80`.
8. Call `int32_to_fp` to normalize `FP0t` with `FP0s` into `FP0`.

### Decision 5: Even extension keyword count

**Choice:** Adding 5 extension keywords (`LE`, `BE`, `LE$`, `BE$`, `BITX`) to the existing 43 extension keywords (`$80`–`$AA`) yields **48** extension keywords (`$80`–`$AF`), which is **even** — filling the existing padded high nybble of `HEX$` cleanly with zero wasted padding!

## Risks / Trade-offs

- **Value stack capacity in `BUF$`** → Pushing each `BUF$` argument onto the BASIC value stack limits a single `BUF$(...)` call to ~30 arguments (each `Value` is 6 bytes out of 192 bytes). Practical calls have far fewer arguments, and overflow fails fast with `ERR_STACK`.
- **8K `apple2` code size for `ASC(s$ [, pos])`** → Modifying `ASC` in core adds ~20–25 bytes. Verify `apple2` stays within 8K during `make`.
- **Non-contiguous masks in `BITX`** → Shifting right until `mask` bit 0 is 1 and sign-extending from the MSB of the shifted mask is well-defined and deterministic even for non-contiguous masks, with no extra validation code needed.
