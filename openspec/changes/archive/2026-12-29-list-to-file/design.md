# Design

## Context

See `proposal.md` for motivation. In VC83 BASIC:
- `pvm_list` (`src/parser.s`) currently accepts 0, 1, or 2 expressions (`LIST [expr [, expr]]`).
- `exec_list` (`src/list.s`) currently reads arguments via `get_line_number` (which assumes `TOK_NUM`) and emits formatted lines through `print_buffer` and `newline`, both of which route characters through `putch` using the zero-page `channel` variable.
- Targets with `enable_io_channels = 1` (`vc83_serial`, `sim6502`, `atari`) all support 8 channels (`0..7`), route `putch` through `channel`, reserve Channel 7 for internal file commands (`SAVE`, `LOAD`, `DIR`, `SOURCE`), and call `enable_console` from `on_raise` (`src/main.s`) on every error or Break.
- Non-channel targets (`apple1`, `apple2`, `apple2_lc`, `ac6502`) do not define `enable_io_channels` and have tight ROM/RAM budgets (especially `apple2`).

## Goals / Non-Goals

**Goals:**
- Support `LIST filename$ [, start [, end]]` on all `enable_io_channels` targets (`vc83_serial`, `sim6502`, `atari`) while preserving `LIST [start [, end]]` and `tests/list_test.c`'s custom-channel test harness.
- Zero binary size impact on targets without `enable_io_channels`.
- Validate line-number arguments before creating/truncating the file.
- Guarantee Channel 7 is closed on normal completion, I/O error, and Break.

**Non-Goals:**
- Supporting `LIST #channel` syntax.
- Modifying `LIST` line formatting (including duplicate-line-number suppression rules).
- Changing `DEFAULT_DEVICE` (`$0363`) when listing to a file on another drive.

## Decisions

### Decision 1: Keep `pvm_list` grammar expression-based and allow a 3rd optional expression under `enable_io_channels`
- **Approach**: Extend `pvm_list` so that under `.ifdef enable_io_channels`, a second `,` followed by a third `pvm_expression` is accepted (`expr [, expr [, expr]]`). Keep non-channel targets unchanged at up to 2 expressions.
- **Why**: `filename$` can be any string expression (`"A:FOO.BAS"`, `F$`, `"A:" & N$`), which cannot be distinguished from numeric expressions at parse time. Accepting up to 3 expressions in the parser and rejecting a 3rd argument at runtime in `exec_list` when arg 1 is numeric keeps the parser tiny (+5 bytes on channel targets, 0 bytes on `apple2`) and supports arbitrary string expressions.
- **Alternative considered**: Splitting `pvm_list` on `TOK_STRING` at parse time — rejected because it would fail for string variables (`LIST F$`) and string expressions (`LIST D$ & "OUT.BAS"`).

### Decision 2: Evaluate arguments before calling `list_open`
- **Approach**: In `exec_list` (under `.ifdef enable_io_channels`), evaluate arg 1 with `evaluate_expression`.
  - If string (`Z=0`): push the string onto the value stack (`push_pending`), parse optional `, start` and `, end` (verifying numeric type -> `ERR: TYPE`, truncating via `truncate_fp_to_int`, calling `find_line` / storing `line_number`), pop the filename (`pop_string_s0`), then call `list_open` (raising `ERR: IO` on carry set).
  - If number (`Z=1`): call `truncate_fp_to_int` and `find_line`, parse optional `, end` (verifying numeric type), and if another token (`,`) remains (`peek_byte != 0`), jump to `raise_syntax_error`.
- **Why**: Evaluating and type-checking `start`/`end` before `list_open` ensures bad arguments (like `LIST "OUT.BAS", "BAD"`) never create or truncate the destination file, and reuses `on_raise`'s automatic `reset_stack_pos` rollback if an error occurs while the filename is on the value stack.

### Decision 3: Platform `list_open` / `list_close` hooks with a `list_file_open` guard flag
- **Approach**: Each `enable_io_channels` target's `*_io.s` provides:
  - `list_file_open` (1-byte BSS flag, cleared on `on_reset` / BSS init).
  - `list_open`: unconditionally closes Channel 7 first (`API_CLOSE` on `vc83_serial`; close `channel_fds[7]` if `!= $FF` on `sim6502`; CIO `CLOSE` on IOCB 7 on `atari`), then opens `S0` (length in `(BC)`) for create/overwrite on Channel 7 (`OPEN_CREATE` on `vc83_serial`, `O_WRONLY|O_CREAT|O_TRUNC` on `sim6502`, CIO mode 8 on `atari`), sets `channel = 7` and `list_file_open = 1`, and returns `C=0` (or `C=1` on open failure).
  - `list_close`: if `list_file_open == 0`, returns immediately with `C=0` without modifying `channel` or Channel 7; otherwise clears `list_file_open`, sets `channel = 0`, closes Channel 7, and returns `C` reflecting close status.
  - `enable_console`: preserves `A` (`pha` / `pla` on `vc83_serial`, which inspects `A = program_state`) around `jsr list_close` so any Break or write error mid-`LIST` closes Channel 7 cleanly.
- **Why**:
  - Reuses the entire `exec_list` formatting and `print_buffer`/`newline`/`putch` pipeline with zero duplicated output code.
  - Because `list_close` is a no-op when `list_file_open == 0`, console `LIST` (including `tests/list_test.c`, which sets `channel = 1` before calling `exec_list`) leaves `channel` untouched.
  - Unconditionally closing Channel 7 matches `SOURCE` and avoids confusing `ERR: IO` failures when a user left `#7` open interactively.
- **Alternative considered**: Duplicating the line-listing loop inside `vc83_serial_extension.s` — rejected because it would duplicate `exec_list` logic, only work on `vc83_serial`, and lose `sim6502` `expect_test` coverage.

## Risks / Trade-offs

- **Channel 7 contention with `SOURCE`** → Calling `LIST "file"` from inside a `SOURCE` script closes Channel 7 (terminating the `SOURCE` stream), consistent with `SOURCE` itself unconditionally closing Channel 7. A future `#n` channel override (e.g., `LIST #n "file"`) can address concurrent use if needed.
- **Duplicate line numbers and `SOURCE` round-tripping** → Programs with consecutive duplicate line numbers (created via `ED`) list continuation lines without line numbers per `duplicate-line-numbers/spec.md`; `LIST "file"` preserves exact `LIST` output rather than inventing synthetic line numbers, so standard numbered programs round-trip cleanly with `SOURCE` while unnumbered `ED` continuation lines remain a visual/text export.
- **`enable_console` register preservation on `vc83_serial`** → `enable_console` expects `program_state` in `A`; saving `A` across `jsr list_close` avoids corrupting the `ERR_STOPPED + 1` check.
