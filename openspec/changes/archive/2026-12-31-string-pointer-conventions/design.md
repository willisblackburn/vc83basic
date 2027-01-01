# Design

## Context

See `proposal.md` for motivation. Currently, `S0` holds either a string header pointer (`&String` or `$0000`) or a dereferenced data pointer (`&String.data[0]`), depending on whether `load_s0` / `pop_string_s0` has been called. Meanwhile, `src_ptr` and `dst_ptr` are already zero-page pointers dedicated to memory copying and heap compaction (and never conflict with any live dereferenced string across `src/` or `targets/`).

## Goals / Non-Goals

**Goals:**
- Strictly partition string pointer registers:
  - `S0` = last evaluated string header pointer (never dereferenced).
  - `S1` = reserved secondary string header pointer (remains aliased to `FPX+2`).
  - `imul_16` (`src/name.s`) uses `FPX` / `FPX+2` directly as scratch space instead of referencing the `S0`/`S1` string aliases.
  - `string_ptr` = bottom-of-heap allocation pointer (header of most recently allocated string).
  - `src_ptr` / `dst_ptr` = dereferenced string data pointers (`header + 1`).
- Provide a minimal, compact set of dereferencing and stack helpers with shortcuts for the highest-frequency cases (`S0 -> src_ptr`, `string_ptr -> dst_ptr` via `string_alloc_for_copy`, `string_ptr -> io_ptr` via `set_io_buffer_string_ptr`).
- Eliminate identified dead code (`push_string` prod entry, `eval_next_string_arg`) and redundant idioms (`lday S0; jsr load_s0`, `mvax string_ptr, S0` in `input.s`/`read.s`, `exec_dir` push/pop, duplicate `save`/`load` channel-7 path setup) to reclaim ~90–100 bytes of RAM.
- Keep all build targets (`vc83_serial`, `sim6502`, `atari`, `ac6502`, `apple2`, `apple1`) assembling and passing tests cleanly.

**Non-Goals:**
- Changing the on-heap string format (`[length, data..., reloc_lo, reloc_hi]`) or `compact` algorithm.
- Removing the `S1` alias from `src/basic.s` (explicitly retained for future string use).
- Changing any user-visible BASIC syntax or runtime behavior.

## Decisions

### Decision 1: Unified dereference core (`deref_s0_src`, `deref_src`, `deref_dst`, `deref`)
- **Choice**: Replace `load_s1` / `load_s0` / `load_s` in `src/string.s` with:
  - `deref_s0_src`: `lday S0` falling directly into `deref_src` (4-byte shortcut for `S0 -> src_ptr`, replacing 7-byte `lday S0; jsr load_s0` across 6 callers).
  - `deref_src`: `ldx #src_ptr; bne deref` (dereferences `AY -> src_ptr`).
  - `deref_dst`: `ldx #dst_ptr` falling directly into `deref` (dereferences `AY -> dst_ptr`).
  - `deref`: same `NULL`-safe body as `load_s` (sets `BC = header`, `(0,x) = header + 1`, returns length in `A`, `DE SAFE`).
- **Shortcut for `string_ptr -> dst_ptr`**: `string_alloc` already returns `string_ptr` in `AY`, so `string_alloc_for_copy` becomes `jsr string_alloc; jsr deref_dst; tay; rts` (2 bytes smaller than before). No standalone `deref_string_dst` entry is needed because no other caller dereferences `string_ptr` into `dst_ptr`.
- **Shortcut for `string_ptr -> io_ptr` (`vc83_port_io.s`)**: Add `set_io_buffer_string_ptr: lday string_ptr; jsr deref_src` falling directly into `set_io_buffer_src` (replaces 10-byte `lday string_ptr; jsr load_s0; jsr set_io_buffer_s0` at 3 call sites in `vc83_port_io.s`, saving 14 bytes).

### Decision 2: Stack helper naming and cleanup (`src/expression.s`)
- **Choice**:
  - Remove the unused production `push_string` (`mvax string_ptr, S0`, 8 bytes; 0 production callers) and rename `push_string_s0` to `push_string` (pushes `S0`, the last evaluated string header). Update the 2 calls in `tests/string_test.c` / `tests/c_wrappers.s` accordingly.
  - Rename `pop_string_s0` to `pop_string_src` (`jsr pop_string; jmp deref_src`) and update `PROLOG_POP_STRING` in `src/dispatch.s` to point to `pop_string_src-1`.
  - Keep `peek_string` sharing `load_stack_string_ptr` with `pop_string` (and `op_concat`), and have `fun_mid_s_peek_string` call `jsr peek_string; jsr deref_src`.

### Decision 3: `op_concat` and `compare_string_values` without `S1`
- **Choice**:
  - `compare_string_values`: dereference RHS (`S0`) into `dst_ptr` (`lday S0; jsr deref_dst`), pop LHS into `src_ptr` (`jsr pop_string_src`), and compare `(src_ptr),y` against `(dst_ptr),y`.
  - `op_concat`: compute `LHS len + RHS len` before allocation (`jsr load_stack_string_ptr; jsr deref_src; sta E; jsr push_string; jsr deref_s0_src; clc; adc E`), call `string_alloc_for_copy` (`dst_ptr = new buffer`), then copy LHS directly from `src_ptr` (peeking `stack + .sizeof(Value)` → `deref_src` → `copy_a`), pop RHS into `src_ptr` (`pop_string_src` → `copy_a`), and free LHS (`stack_free_value`).
- **Rationale**: Eliminates `load_s1` and `ldax S0; jsr copy_y_from` overhead, saving 5 bytes in `op_concat` alone (and 9 bytes in `alloc_copy_s0` for the same reason).

### Decision 4: Publish `S0` inside `read_string` and unify VC83 OS path opening
- **Choice**:
  - Move `mvax string_ptr, S0` into the end of `read_string` (before `ldy D; rts`; `mvax` preserves Carry = 0 and `ldy D` sets `Y` afterward), eliminating duplicates in `input.s` and `read.s` (−8 bytes).
  - Delete unused `eval_next_string_arg` in `vc83_serial_extension.s` (−10 bytes).
  - In `exec_dir`, check `lda expr_type; beq @type_err; jsr deref_s0_src` directly instead of `push_pending` + `pop_string_src`.
  - Have `open_channel` read length from `A` (instead of `(BC),y`) or have `save` and `load` share a common channel-7 check + `open_channel` helper (passing `src_ptr` + `A = length`, avoiding duplicate `path_ptr`/`path_len`/`API_OPEN` code in `vc83_serial_io.s`).
  - Switch `fun_i2c_s`'s 3 `string_alloc_for_copy` calls (which never use `dst_ptr` or `Y`) to `string_alloc`.

## Risks / Trade-offs

- **Cross-target `PROLOG_POP_STRING` contract change** → `ac6502`, `atari`, `sim6502`, and `vc83_serial` I/O routines expect dereferenced filename pointers from `PROLOG_POP_STRING` (and `apple2` expects the header pointer in `BC`). All targets will be updated to read `(src_ptr),y` instead of `(S0),y`, `deref` continues to leave the header pointer in `BC` (preserving `apple2_io.s`), and every target will be assembled with `make -C submodules/vc83basic all` to verify zero breakage.
- **`src_ptr` lifetime across calls** → `src_ptr` is overwritten by `copy`, `compact`, `fpoly`, and `load` (post-`API_OPEN`). Audited every caller: no routine holds a live dereferenced string in `src_ptr` across any of those calls.
- **Unit test symbol renames** → `tests/c_wrappers.s`, `tests/test.h`, and `tests/string_test.c` export `_load_s0`/`_load_s1`/`_push_string`; updating them to test `deref_s0_src`/`deref_src`/`deref_dst` keeps test coverage intact and validates the new helpers directly.
