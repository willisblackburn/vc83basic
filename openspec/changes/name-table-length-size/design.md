# Design

## Context

See `proposal.md` for motivation. Currently, all four tables traversed by `src/name.s` (`keywords`, `error_message_table`, `variable_name_table`, and `array_name_table`) start every entry with a 1- or 2-byte length prefix and terminate the table with a single `$00` byte. Three codebase constraints shape the design:

1. **NMOS 6502 compatibility in `src/`**: Core interpreter files assemble for NMOS 6502 targets (`basic_apple2`, `basic_apple2_lc`, `basic_apple1`, `basic_atari`, `basic_ac6502`, `basic_sim6502`) as well as 65C02 (`basic_vc83_serial`), ruling out `stz`, `bra`, and `phy`/`ply` in `src/*.s`.
2. **`initialize_name_ptr` exit flag contract**: `for_all_referenced_strings` in `src/string.s` branches unconditionally via `bne` immediately after `jsr initialize_name_ptr`, relying on `initialize_name_ptr` returning with `Z = 0`.
3. **Target `putch` register clobbers**: Platform `putch` implementations (notably Apple II `COUT`) clobber `Y` and status flags, so character-printing loops in `src/main.s` cannot keep a loop index in `Y` or carry an `EOT` flag in `C`/`N` across `jsr putch`.

## Goals / Non-Goals

**Goals:**
- Support `0`-, `1`-, and `2`-byte entry length prefixes in `advance_name_ptr` with minimal NMOS 6502 code (`+32` bytes net across `src/`).
- Preserve the existing 1-byte `$00` table terminator and RAM layout of `variable_name_table` and `array_name_table` so `reset_program`, `add_variable`, `dimension_array`, and `for_all_referenced_strings` need no structural changes.
- Keep zero-page consumption unchanged by reusing the unused `string_flag` slot.

**Non-Goals:**
- Introducing separate keyword-only or error-only lookup functions.
- Modifying variable/array value payloads, token values, or PVM rules.

## Decisions

### 1. Pass Length-Field Width (`0`, `1`, `2`) in `Y` and Save in `name_length_size`
- **Choice**: Replace unused `byte(string_flag)` in `src/zeropage.m4` with `byte(name_length_size)`. `initialize_name_ptr` (and `find_name`, which calls it first) accepts `AX` = table start and `Y` = length-field byte width (`0`, `1`, or `2`). Inside `initialize_name_ptr`, execute `sty name_length_size` *before* `mva #$FF, name_index` so `lda #$FF` still guarantees `Z = 0` on return even when `Y = 0`. Add a 2-instruction `find_array` entry point (`ldax array_name_table_ptr` / `ldy #2` falling into `find_name`) shared by `find_or_add_variable` (`src/name.s`) and `exec_dim` (`src/dim.s`). Keep `lookup_name`'s `(AX = table, Y = index)` signature and clear `name_length_size` to `0` (`lda #0 / sta name_length_size`) inside `lookup_name`, since its only callers (`expand_tokenized_name` in `src/list.s` and `handle_error` in `src/main.s`) operate on `0`-width tables.
- **Alternatives considered**:
  - *1-byte width header at offset `0` of each table*: Rejected (`~20+` bytes larger). `variable_name_table` and `array_name_table` sit back-to-back in RAM and are reset by `reset_program` (`src/program.s`) using `inxy` across single `$00` terminators; adding header bytes makes empty tables 2 bytes (`[1, 0]` and `[2, 0]`) and adds pointer-offset logic to `initialize_name_ptr` and `lookup_name`.
  - *Separate `find_keyword` / `lookup_string` functions*: Rejected (`11` bytes larger on `basic_apple2`: `53` B saved vs. `64` B saved) because duplicating traversal and matching costs more than sharing `advance_name_ptr`.
  - *Inferring table format from pointer address (`next_name_ptr < program_ptr`)*: Rejected because `basic_apple2_lc` (`$D000–$F201`) and `basic_ac6502` (`$C000–$E55D`) place `CODE`/`PARSER` above RAM variables.

### 2. Unified `0` / `1` / `2` Dispatch in `advance_name_ptr`
After copying `next_name_ptr` to `name_ptr` and loading byte `0` (`lda (name_ptr),y` with `Y = 0`, `X = 0`, `C = 1`), an entry byte of `$00` returns immediately with `C = 1` for all three formats. Otherwise `ldy name_length_size` dispatches:
- **`0` (`beq @scan_eot`)**: `A` already holds the first character and `Y = 0`. `@scan_eot` increments `Y` and compares `A` against `EOT` (`$80`), looping via `@scan_eot_next: lda (name_ptr),y` immediately above `@scan_eot` when `A < EOT`. Single-character `EOT` entries (`+`, `,`, or empty `""` encoded as `$80`) exit on the first pass without reloading byte `0`. Moving `Y` to `A` (`tya`) and setting `ldy #$FF` before branching to `@add_length` lets `@add_length`'s trailing `iny` wrap `Y` to `0` so `rebase_name_ptr` leaves `name_ptr` at offset `0`.
- **`1` (`dey / beq @add_length`)**: `A` holds the full unsigned `1..255` entry length, `X = 0`, and `Y = 0` (`iny` → `1` for `rebase_name_ptr`).
- **`2` (fall-through after `dey`, with `Y = 1`)**: `and #$7F / tax / lda (name_ptr),y` moves the high byte into `X` and loads the low byte at `Y = 1` into `A` without an extra `iny`; `@add_length`'s `iny` sets `Y = 2` for `rebase_name_ptr`.

### 3. Retain Bit 7 (`$80`) on Byte 0 of 2-Byte Array Lengths
- **Choice**: Keep `ora #$80` in `dimension_array` (`src/name.s`) and `and #$7F` in the width-`2` branch of `advance_name_ptr` (`4` bytes total).
- **Rationale**: `array_name_table` terminates with a single `$00` byte. Without `$80` on byte 0, arrays smaller than `256` bytes (`$00xx`) have high byte `$00` and `256`-byte-aligned arrays (`$xx00`) have low byte `$00`, so neither byte alone can distinguish a valid entry from a 1-byte `$00` terminator. Retaining bit 7 on byte 0 is smaller than switching `array_name_table` to a 2-byte `$00, $00` terminator (`~9` bytes).

### 4. `EOT`-Terminated `error_message_table` and `putch` Loop in `handle_error`
- **Choice**: Encode `error_message_table` in `src/tables.s` with `name "..."` entries followed by `.byte 0`. In `handle_error` (`src/main.s`), replace the `14`-byte `next_name_ptr - name_ptr` + `print_s0` sequence with a `19`-byte loop over `(name_ptr),0` (`pha`, `and #<~EOT`, `jsr putch`, 16-bit `inc name_ptr`, `pla`, `bpl`), saving `15` bytes net once the `20` length bytes in `error_message_table` are removed.
- **Rationale**: Reloading `ldy #0` and saving the unmasked byte on the stack protects the loop against `putch` clobbering `Y` and flags on Apple II while avoiding high-ASCII output on 7-bit serial/simulator targets.

### 5. Macro and Unnamed-Label Cleanup Across `keywords`
- **Choice**: Remove `.byte :+ - *` from `name_table_entry` in `src/lexer.s` and delete the leading unnamed `:` labels from `name_table_entry` and `name_table_end` lines in `src/lexer.s` and `targets/{sim6502/sim6502,atari/atari,ac6502/ac6502,vc83_serial/vc83_serial,apple2/apple2_lc}.inc`.
- **Rationale**: Those unnamed labels existed solely to compute `:+ - *` entry lengths and are unused once static length bytes are removed.

### 6. C Test Wrapper Signatures
- **Choice**: Update `find_name` and `initialize_name_ptr` in `tests/test.h` and `tests/c_wrappers.s` to accept `char length_size` as a second parameter (`sta B / jsr popax / ldy B`, matching `_lookup_name` and `_clear_memory`), and update `tests/name_test.c`, `tests/string_test.c`, and `tests/list_test.c`.

## Risks / Trade-offs

- **[Nested name-table scans overwriting `name_length_size`]** → Verified all callers (`lexer.s`, `list.s`, `main.s`, `name.s`, `dim.s`, `string.s`): no name-table traversal invokes another name-table traversal before completing (`for_all_referenced_strings` finishes scanning `variable_name_table` with `Y = 1` before initializing `array_name_table` with `Y = 2`).
- **[Empty placeholder entries (`""`) in `keywords`]** → `name ""` emits `.byte EOT` (`$80`), which is non-zero (not mistaken for the `$00` table terminator), advances `1` byte on the first `@scan_eot` pass, and cannot match valid 7-bit ASCII input tokens in `match_name`.
- **[Scalar variable entry size `128..255`]** → Previously broken due to bit-7 length disambiguation; now supported cleanly up to `255` bytes without extra code.
