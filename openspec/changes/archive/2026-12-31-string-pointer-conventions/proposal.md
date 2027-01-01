# Proposal

## Why

In `vc83basic`, `S0` currently serves two incompatible roles—holding an undereferenced string header pointer (from `evaluate_expression` / `epilog_set_string`) in some places and a dereferenced data pointer (`&data[0]`, from `load_s0` / `pop_string_s0`) in others—while string helpers and call sites repeat `lday S0; jsr load_s0`, `lday string_ptr; jsr load_s0`, `mvax string_ptr, S0`, and OS path setup boilerplate, alongside unused helpers (`push_string`, `eval_next_string_arg`). Separating string header pointers from dereferenced data pointers and consolidating the string utility layer eliminates ambiguity and reclaims ~90–100 bytes of RAM across core and `vc83_serial`.

## What Changes

- Establish strict string pointer conventions across `vc83basic`:
  - `S0` exclusively holds the last evaluated string **header** pointer (or `NULL` for an uninitialized string); it is never overwritten with a dereferenced data pointer.
  - `S1` remains reserved as a secondary string header pointer if needed in the future.
  - `imul_16` (`src/name.s`) uses `FPX` / `FPX+2` directly as numeric scratch space instead of the `S0` / `S1` string aliases.
  - `string_ptr` remains the bottom-of-heap allocation pointer (pointing to the header of the most recently allocated string).
  - Dereferenced string data pointers (`&data[0]`) live exclusively in `src_ptr` and `dst_ptr`, populated via a unified `deref` core with shortcuts `deref_s0_src` (`S0 -> src_ptr`), `deref_src` (`AY -> src_ptr`), `deref_dst` (`AY -> dst_ptr`), and `string_alloc_for_copy` (allocating and dereferencing `string_ptr -> dst_ptr`).
- Replace `load_s0` / `load_s1` / `load_s` with `deref_s0_src` / `deref_src` / `deref_dst` / `deref`, replace `pop_string_s0` with `pop_string_src`, rename `print_s0` to `print_src`, and rename `push_string_s0` to `push_string` (removing the dead production `push_string` entry).
- Refactor `op_concat`, `compare_string_values`, `LEFT$`/`RIGHT$`/`MID$`, `ASC`, `ADR`, `VAL`, `PRINT`, `INPUT`/`READ`, and all target I/O/extensions (`vc83_serial`, `ac6502`, `atari`, `sim6502`, `apple2`) to use `src_ptr`/`dst_ptr` for dereferenced string access.
- Consolidate redundant string patterns:
  - Move `mvax string_ptr, S0` into `read_string` (removing duplicates in `input.s` and `read.s`).
  - Remove unused `eval_next_string_arg` (`vc83_serial_extension.s`), eliminate the redundant push/pop in `exec_dir`, add `set_io_buffer_string_ptr` in `vc83_port_io.s`, switch `fun_i2c_s` allocations to `string_alloc`, and unify OS path/channel-7 open boilerplate across `open_channel`, `save`, and `load`.

## Capabilities

### New Capabilities
- `string-pointer-conventions`: Defines the register ownership and dereferencing contract separating string header pointers (`S0`, `S1`, `string_ptr`) from dereferenced data pointers (`src_ptr`, `dst_ptr`) across core BASIC and all targets.

### Modified Capabilities
<!-- None; no existing archived spec requirements change. -->

## Impact

- **Core (`src/`)**: `string.s`, `expression.s`, `dispatch.s`, `functions.s`, `print.s`, `main.s`, `input.s`, `read.s`, `list.s`, `io.s`, `name.s`.
- **Targets (`targets/`)**: `vc83_serial/vc83_serial_extension.s`, `vc83_serial/vc83_port_io.s`, `vc83_serial/vc83_serial_io.s`, `ac6502/ac6502_io.s`, `atari/atari_extension.s`, `atari/atari_io.s`, `sim6502/sim6502_extension.s`, `sim6502/sim6502_io.s` (`apple2` verified compatible).
- **Tests (`tests/`)**: `c_wrappers.s`, `test.h`, `string_test.c`.
- **BASIC Language / ABI**: Zero external BASIC language behavior changes; internal `PROLOG_POP_STRING` and target I/O callbacks now receive dereferenced string data in `src_ptr` instead of `S0`.
