# Tasks

## 1. Fix String Concatenation (`op_concat`)

- [x] 1.1 Update `op_concat` in `src/expression.s` so that after pushing RHS (`push_string_s0`), computing `D` (LHS length) and `E` (RHS length) directly from the expression stack, and calling `string_alloc_for_copy`, it pops the post-GC RHS and LHS pointers from the expression stack (`pop_string` + `load_s1` and `pop_string_s0`) before copying into `dst_ptr`, removing the stale pre-allocation `S0`/`S1` copy and redundant `stack_free`. Verify `make test` in `submodules/vc83basic` builds and passes existing tests.
- [x] 1.2 Add a unit test in `tests/string_test.c` (or `tests/expression_test.c`) that fills the string heap to just below compaction threshold with live variables and dead temporaries, evaluates `"A" & STR$(N)` / `A$ & B$` so `op_concat`'s `string_alloc_for_copy` triggers `compact`, and verifies the concatenated result matches byte-for-byte with `make test`.

## 2. Fix Substring Functions (`LEFT$`, `RIGHT$`, `MID$`)

- [x] 2.1 Refactor `fun_mid_s_pop_string` and `fun_mid_s_finish` in `src/functions.s` so that pre-allocation validation and length clamping inspect the source string directly at `stack + stack_pos` (verifying `TYPE_STRING` and reading its length byte without modifying `stack_pos`), keep the source string on the expression stack across `string_alloc_for_copy`, and call `pop_string_s0` only after `string_alloc_for_copy` before reloading `Y = D` and copying from `S0 + E`. Verify `make test` builds and passes existing tests.
- [x] 2.2 Add unit tests in `tests/string_test.c` (or `tests/expression_test.c`) that force `compact` inside `LEFT$`, `RIGHT$`, and `MID$` on unstored temporary strings (including nested `RIGHT$("     " & STR$(N), 6)` with live 10-byte array strings present) and verify exact output and type-mismatch error handling with `make test`.

## 3. Integration Verification

- [x] 3.1 Rebuild `BASIC.PRG` and `flash.img` via `make basic flash-img` from the top-level repo, run `demos/wave_stream.bas` in `vc83_sim` across multiple string heap compactions (with `F`/`R`/`L` keystrokes), and verify zero screen corruption in captured screenshots.
