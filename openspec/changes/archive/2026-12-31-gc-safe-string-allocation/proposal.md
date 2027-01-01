# Proposal

## Why

When `string_alloc` / `string_alloc_for_copy` triggers string heap compaction (`compact`), the garbage collector only marks and relocates string pointers stored in variables, arrays, and the expression value stack—not raw pointers cached in `S0` or `S1`. Two core string operations (`op_concat` and `LEFT$`/`RIGHT$`/`MID$`) currently dereference `S0`/`S1` across a string allocation, causing silent string corruption (including stray newlines and overwritten data) whenever compaction runs mid-expression.

## What Changes

- Define a formal specification for GC-safe string allocation in `vc83basic`, requiring that all live source strings remain rooted (in variables/arrays or on the expression value stack) across any call to the string allocator, that callers inspect stacked values directly in place rather than popping before allocation, and that raw `S0`/`S1` pointers are never trusted across an allocation boundary.
- Fix `op_concat` (`src/expression.s`) to reload the (potentially relocated) LHS and RHS string pointers from the expression stack after `string_alloc_for_copy` before copying, rather than copying from pre-allocation `S0`/`S1` pointers.
- Fix `fun_left_s`, `fun_right_s`, and `fun_mid_s` (`src/functions.s`) to inspect the source string directly on the expression stack to validate/clamp lengths before calling `string_alloc_for_copy`, then pop the relocated string into `S0` only after allocation succeeds.
- Add regression tests in `tests/string_test.c` (or `tests/expression_test.c`) that force compaction during `&`, `LEFT$`, `RIGHT$`, and `MID$` with live temporary strings and verify exact output integrity.

## Capabilities

### New Capabilities
- `string-gc-safety`: Rules and guarantees governing string heap allocation and compaction safety across operators, built-in functions, and platform extensions.

### Modified Capabilities
<!-- None; no existing spec requirements change. -->

## Impact

- **Code**: `src/expression.s` (`op_concat`), `src/functions.s` (`fun_left_s`, `fun_right_s`, `fun_mid_s`, `fun_mid_s_finish`, `fun_mid_s_pop_string` / peek helper).
- **Tests**: `tests/string_test.c` / `tests/expression_test.c` (new GC-triggering regression tests for `&`, `LEFT$`, `RIGHT$`, `MID$`).
- **APIs / Compatibility**: No BASIC language or ABI changes; strictly fixes memory-corruption bugs under heap compaction.
