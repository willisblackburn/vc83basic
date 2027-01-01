# Design

## Context

See [proposal.md](proposal.md) for motivation. Currently:
- `targets/apple2/apple2.inc` defines Apple II hardware/ROM addresses, while `targets/apple2/apple2_lc.inc` includes `apple2.inc` and adds the Apple II BASIC extension tokens (`TOK_AT`, `TOK_GR`–`TOK_SCRN`) and extension macros (`extension_custom_keywords`, `extension_keywords`, `extension_pvm_statements`, `extension_pvm_functions`, `extension_vectors_l`, `extension_vectors_h`, `extension_flags`, `extension_pvm_code`).
- `targets/apple2/apple2_extension_lc.s` implements `exec_color`, `exec_plot`, `exec_hlin`, `exec_vlin`, `fun_pdl`, and `fun_scrn` using standard Apple II Monitor ROM routines (`SETCOL`, `PLOT`, `HLINE`, `VLINE`, `PREAD`, `SCRN`) with no Language Card dependencies.
- `targets/apple2/apple2_lc.cfg` already enforces the 10K (`$2800`) Language Card limit via `LC: start = $D000, size = $2800` for the `CODE` and `PARSER` segments.
- `enable_trig_functions` is defined as `1` in every target except `apple2`, and guarded with `.ifdef enable_trig_functions` in `src/dispatch.s`, `src/fp.s`, `src/lexer.s`, and `src/parser.s`.

## Goals / Non-Goals

**Goals:**
- Share a single Apple II include file and extension implementation between `apple2` and `apple2_lc`.
- Remove all `enable_trig_functions` conditional compilation from core, targets, and tests.
- Keep `apple2` and `apple2_lc` differing only in startup/init, reset handler, and linker configuration (`apple2.cfg` vs `apple2_lc.cfg`).
- Document the 10K `apple2_lc` budget as the governing Apple II code-size constraint.

**Non-Goals:**
- Changing the Apple II extension command set or adding new Apple II statements/functions.
- Changing how `apple2_lc` copies the Monitor ROM or switches Language Card banks (e.g., using Bank 1).
- Adding ProDOS `.SYSTEM` header or ProDOS MLI file I/O support to `apple2`.

## Decisions

### 1. Merge `apple2_lc.inc` into `apple2.inc` and rename `apple2_extension_lc.s` to `apple2_extension.s`
- **Rationale:** Nothing in `apple2_lc.inc` or `apple2_extension_lc.s` is specific to the Language Card. Merging the extension macros into `apple2.inc` and renaming the implementation to `apple2_extension.s` eliminates duplication and makes it obvious that both targets expose identical BASIC features.
- **Alternative considered:** Keep `apple2_lc.inc` and have `basic_apple2.s` include it. Rejected because the `_lc` suffix would be misleading once the low-memory target uses it.

### 2. Remove `enable_trig_functions` completely rather than defaulting it to enabled
- **Rationale:** Every target will include `SIN`, `COS`, `TAN`, and `ATN`. Retaining an unused compile-time toggle violates the project's simplicity rule and leaves dead conditional branches in `src/dispatch.s`, `src/fp.s`, `src/lexer.s`, and `src/parser.s`. Note that `core_dispatch_count` stays even (4 trig functions added unconditionally, matching all existing targets that already set `enable_trig_functions = 1`), preserving `dispatch_flags` nybble alignment.
- **Alternative considered:** Keep `enable_trig_functions` as an opt-out flag. Rejected because no target uses the opt-out configuration.

### 3. Rely on `apple2_lc.cfg` for link-time 10K enforcement
- **Rationale:** `apple2_lc.cfg` already defines `LC: start = $D000, size = $2800` (10,240 bytes) for `CODE` and `PARSER`. No extra build script or size-check wrapper is needed—`ld65` fails the build automatically if `apple2_lc` exceeds 10K. Currently `basic_apple2_lc` builds at 8,847 bytes (`$228F`), leaving 1,393 bytes (`$0571`) of headroom.

## Risks / Trade-offs

- **Larger `apple2` binary in main RAM:** Including trig functions and Apple II extensions increases `basic_apple2` by ~1.1 KB (~8.8 KB total), reducing free main RAM for BASIC programs under `apple2` by the same amount. → Acceptable trade-off; users who want maximum main RAM under DOS 3.3 use `apple2_lc`, while `apple2` prioritizes leaving the Language Card free.
- **Dependency files in `build/`:** Removing `apple2_lc.inc` and renaming `apple2_extension_lc.s` may leave stale `.d` dependency entries if incremental builds are run without cleaning. → Run `make clean && make` during verification.
