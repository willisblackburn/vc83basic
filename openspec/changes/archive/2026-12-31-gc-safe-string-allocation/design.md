# Design

## Context

See `proposal.md` for motivation. In `vc83basic`, the string heap grows downward from `himem_ptr` toward `free_ptr`. When `string_alloc_memory` does not have enough free space, it invokes `compact` (`src/string.s`), which marks and relocates every string reachable from `for_all_referenced_strings`:

1. Scalar string variables (`variable_name_table_ptr`)
2. String array elements (`array_name_table_ptr`)
3. Active `TYPE_STRING` entries on the expression value stack (`stack`, from `stack_pos` up to `PRIMARY_STACK_SIZE` or the first control-structure entry)

Temporary pointers in zero-page (`S0`, `S1`, `src_ptr`) are **not** scanned or updated by `compact`. Under lazy expression evaluation, the most recently evaluated string result sits in `S0` (unpushed) until an operator or multi-argument function needs to preserve it across another evaluation or allocation.

An audit of all 13 `string_alloc*` call sites found two violations:
1. `op_concat` (`src/expression.s`): pushes `S0` (RHS) onto the value stack, but caches raw data pointers for both LHS and RHS in `S0` and `S1` *before* calling `string_alloc_for_copy`, then copies from those stale pointers after allocation.
2. `fun_left_s` / `fun_right_s` / `fun_mid_s` (`src/functions.s`): `fun_mid_s_pop_string` pops the source string off the value stack into `S0` *before* `fun_mid_s_finish` calls `string_alloc_for_copy`, leaving the source string both unrooted and stale if compaction runs.

## Goals / Non-Goals

**Goals:**
- Establish a single, uniform GC-safety discipline for all `string_alloc*` callers: keep all live source strings rooted in variables/arrays or on the expression stack, inspect stacked strings in place before allocation, and pop/reload pointers only after allocation.
- Fix `op_concat` and `LEFT$`/`RIGHT$`/`MID$` with minimal code size and zero redundant pop-push-pop traffic.
- Add deterministic unit tests that trigger `compact` during `&`, `LEFT$`, `RIGHT$`, and `MID$` with live temporary strings.

**Non-Goals:**
- Adding `S0`/`S1` as GC roots inside `compact` (would require tracking whether `S0`/`S1` currently hold valid string headers vs. raw data pointers, buffer pointers, or non-string scratch values).
- Refactoring the other 11 `string_alloc*` call sites, which already satisfy the invariant.

## Decisions

### Decision 1: Keep strings on the expression stack instead of rooting `S0`/`S1` in `compact`
- **Choice**: Require callers to keep live strings on the expression value stack (or in variables/arrays) across `string_alloc*` and reload/pop afterward, rather than teaching `compact` to scan `S0`/`S1`.
- **Rationale**: `S0` and `S1` are repurposed across `vc83basic` to hold either string header pointers, `header + 1` data pointers (after `load_s0`/`load_s1`), or non-heap pointers (like `#buffer`). Scanning them in `compact` would require extra tagging/invariants on every caller and still wouldn't help functions with more than two live strings (like `BUF$`). The value stack already has exact `TYPE_STRING` tags and header pointers.
- **Alternative considered**: Adding `S0`/`S1` root slots to `for_all_referenced_strings`. Rejected for the ambiguity and tag overhead above.

### Decision 2: Inspect stacked strings directly in place before allocation (no pop-push-pop)
- **Choice**: In `fun_left_s`/`fun_right_s`/`fun_mid_s`, read the stacked string's type and length directly from `stack + stack_pos` (`peek_string_len` / direct indexed read) to validate type and clamp lengths, keep it on the stack during `string_alloc_for_copy`, and call `pop_string_s0` only after `string_alloc_for_copy` returns.
- **Rationale**: Avoids popping a value only to push it back on the stack and pop it a second time. Keeps `stack_pos` unchanged until allocation is complete, so `compact` sees the entry directly.
- **Implementation sketch**:
  - In `fun_mid_s_pop_string` (rename to `fun_mid_s_peek_string`): check `stack+Value::type,x` == `TYPE_STRING` (raising `ERR_TYPE_MISMATCH` otherwise), load the string header pointer from `stack+Value::string_value_ptr,x` into `S0`, read its length byte `(S0),y` (`y = 0`) into `A` and `E`, and clamp `D` against `E` without modifying `stack_pos`.
  - In `fun_mid_s_finish`: save starting offset `A` in `E`, call `string_alloc_for_copy` with `A = D` (leaving `Y = D` and `dst_ptr = new string data`), then call `pop_string_s0` (which pops the relocated string header from `stack` and sets `S0` to its post-GC data pointer; `D`, `E`, `dst_ptr` are preserved by `pop_string_s0`—verify `Y` is reloaded from `D` before `copy_y_from`), add `E` to `S0`, and jump to `copy_y_from`.

### Decision 3: Reload `S0`/`S1` from the expression stack in `op_concat` after allocation
- **Choice**: Keep the existing `jsr push_string_s0` in `op_concat` (so both LHS and RHS are on the stack: RHS at `stack_pos`, LHS at `stack_pos + .sizeof(Value)`), compute `D` (LHS len) and `E` (RHS len) before `string_alloc_for_copy`, and after `string_alloc_for_copy` pop RHS via `pop_string_s1` (or reload RHS/LHS from the stack) and LHS via `pop_string_s0` before copying.
- **Rationale**: `op_concat` already pushes RHS onto the stack specifically for GC safety and pops both entries at the end; simply popping/reloading *after* `string_alloc_for_copy` instead of caching raw pointers beforehand fixes the stale-pointer bug with almost zero extra bytes. Note: popping RHS into `S1` first, then popping LHS into `S0` (using `pop_string` + `load_s1` / `pop_string_s0`), removes the separate `stack_free` call at the end!
- **Register/ZP check**: Verify `dst_ptr`, `D`, and `E` are preserved across `pop_string`, `load_s0`, `load_s1`, and `copy_y_from`. (`pop_string` documents `BC SAFE, DE SAFE`; `load_s0`/`load_s1` only modify target ZP pointer and `A`/`Y`; `copy_y_from` advances `dst_ptr` cleanly for the second copy.)

## Risks / Trade-offs

- **Register clobbering across `pop_string_s0` after `string_alloc_for_copy`** → `string_alloc_for_copy` returns length in `Y`, while `pop_string_s0` clobbers `Y` (`load_s0` uses `Y = 0`). Both `op_concat` and `fun_mid_s_finish` must load `Y` from `D` / `E` after popping, right before `copy_y_from`.
- **Error path stack balance** → In `fun_mid_s`, `fun_mid_s_peek_string` checks `TYPE_STRING` before modifying the stack; if `ERR_TYPE_MISMATCH` or `ERR_OUT_OF_RANGE` is raised, the interpreter's error handler resets the expression stack as usual.
- **Submodule boundary** → All code and spec changes live inside `submodules/vc83basic`; rebuilding `basic` in the top-level project will pick up the updated `BASIC.PRG` into `flash.img`.
