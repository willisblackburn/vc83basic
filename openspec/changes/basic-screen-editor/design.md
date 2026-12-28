# Design: Duplicate Line Numbers, `TOK_ERR`, and `ED` Full-Screen Editor

## Context

See `proposal.md` for motivation. VC83 BASIC stores programs as sorted variable-length `Line` structs (`next_line_offset`, 16-bit `number`, statements, terminated by a `0, $FFFF` sentinel) between `program_ptr` and `variable_name_table_ptr`. `MAX_LINE_LENGTH` is 240 bytes (`constants.m4`), matching `T:`'s 240-character logical line limit.

Constraints:
- **Core size**: `apple2` targets 8K (`CODE` + `PARSER` currently `$2069` bytes), so core changes (`duplicate-line-numbers`, `error-line-token`) must stay minimal.
- **Even keyword counts**: `dispatch_flags` packs two 4-bit attribute nybbles per byte (`dispatch.s`). Currently `core_dispatch_count` is odd (55 with trig, 51 without), with an unused padding nybble at the end of `dispatch_flags`. Adding one core token (`TOK_ERR`) makes `core_dispatch_count` even and fills that padding nybble for 0 extra bytes in `dispatch_flags`.
- **VC83 extension target**: `targets/vc83_serial/` (`basic_vc83_serial`, ~13.2 KB in 38 KB RAM) hosts platform commands and has ample room for `ED`, its 240-byte clipboard, and its screen-window state.
- **OS dependency**: `ED` and REPL bottom-row positioning depend on the `T:` XIO interface defined in `vc83os` change `console-logical-lines` (`$21`–`$28`).

## Goals / Non-Goals

**Goals:**
- Keep core BASIC changes tiny (~50–70 bytes) and platform-independent so `duplicate-line-numbers` and `error-line-token` are testable immediately via `make test` and `make expect_test` on `sim6502`.
- Use program memory + `T:` VRAM as the sole state for `ED` — no 1–2 KB shadow screen buffer in BASIC RAM.
- Enforce a clean "complete logical lines only" screen invariant in `ED` so `T: READ_LINE` and `T: REPLACE_LINE` always operate on complete program lines.
- Make `ED` line-number edits, group suffix renumbering, and cut/copy/paste intuitive and non-destructive.

**Non-Goals:**
- Per-character attribute/color highlighting for `ERR` lines (deferred; `ERR <text>` displays as plain text in v1).
- Multi-line clipboard / selection blocks (single-line clipboard + `Ctrl+K` / `Ctrl+X` / `Ctrl+C` / `Ctrl+V` in v1).
- Porting `ED` to non-VC83 targets (Apple II, Atari, `sim6502`) in this change.

## Decisions

### 1. Core `duplicate-line-numbers` mechanics
- **`insert_or_update_line` (`program.s`)**: Loop `find_line` + `shrink_a` until `find_line` returns Carry set (no remaining matches for `line_number`), then fall through to public label `insert_line_at`. Costs ~7 bytes; `line_number` is below the pointer range shifted by `grow_shrink_common`, so it is preserved across `shrink_a`.
- **`LIST` suppression (`list.s`)**: In `exec_list`, track `prev_line_number` (2 bytes, initialized to `$FFFF`). Before listing each line, compare `(next_line_ptr)->number` to `prev_line_number`. If equal, call `list_line_no_num` (new entry point skipping `line_number_to_fp` + `fp_to_string`, starting `buffer_pos = 0` so continuation lines start at column 0); otherwise update `prev_line_number` and call `list_line`. Both entry points are directly reusable by `ED`.
- **Leading unnumbered lines**: Stored with line number `0`. Because `0` is a valid BASIC line number, the first line of a leading unnumbered block displays `0 ...`, and subsequent `0` lines omit `0` just like any other group.

### 2. Core `TOK_ERR` (`ERR`) and `try_parse_line`
- **Token placement**: Place `TOK_ERR` at `$5E` (immediately after `TOK_LOAD`, before `TOK_LEN`, shifting core functions `$5E..$76` -> `$5F..$77`). This keeps `TOK_ERR` invariant regardless of `enable_trig_functions`, keeps all statements contiguous before functions, and turns the odd core count even so `dispatch_flags` grows by 0 bytes (its `PROLOG_NONE | EPILOG_NONE` nybble occupies the existing padding slot).
- **Lexer / PVM / LIST / Execution**:
  - `keywords` (`lexer.s`): add `name_table_entry "ERR"`.
  - `parser.s`: `BRANCH_IF TOK_ERR, pvm_rem` (reuses `SLURP`).
  - `list.s`: add `cmp #TOK_ERR; beq @rem_data_loop` alongside `TOK_DATA` and `TOK_REM`.
  - `dispatch.s`: point `TOK_ERR`'s dispatch vector directly to `raise_syntax_error` (0 bytes of handler code).
  - Because `ERR` is a real `SLURP` statement, if a user touches an `ERR` line in `ED` without deleting `ERR`, `try_parse_line` parses it right back as `TOK_ERR` instead of double-prefixing `ERR ERR ...`.
- **Non-raising `try_parse_line` (`parser.s` / `lexer.s`)**:
  - Replace the two `raise` sites inside the parse pipeline (`raise_syntax_error` in `parser.s` and `@line_too_long` in `append_line_buffer` in `lexer.s`) with Carry-set returns (error code in `A`) when called via `try_parse_line`, or check a flag / return Carry from internal parse routines and have `parse_line` wrap `try_parse_line` with `bcc @ok; jmp raise_error_a`.
  - Wait: since `run_pvm` can be recursively nested (`PVM_CALL`), checking Carry on `append_line_buffer` vs saving/restoring hardware stack pointer `S` in `try_parse_line` is an important tradeoff:
    - **Choice**: Use a lightweight 1-byte `parse_catch_sp` (or return-via-Carry for `parse_line`, checking overflow in `append_line_buffer` or via a catchable `on_raise` hook). Specifically, because `parse_pvm` only fails on `bcs` (already Carry-based!) and only `append_line_buffer` calls `raise ERR_LINE_TOO_LONG`, checking a single 1-byte `parse_no_raise` flag in `on_raise` (or having `try_parse_line` check `strlen` / save `S` before calling `parse_line` and letting `on_raise` restore `S` and return Carry set when `parse_catch_sp != 0`) costs ~15 bytes, handles *every* possible parse error (including `ERR_LINE_TOO_LONG` or `ERR_OUT_OF_RANGE` on line number > 32767) with zero changes to `append_line_buffer` or `run_pvm`!
    - **Alternative considered**: Threading Carry checks through every `append_line_buffer` call in `lexer.s` and `parser.s`. Rejected because it adds bytes at every call site in the 8K `apple2` core.

### 3. VC83 REPL bottom-line cursor positioning (`vc83_serial_io.s` / `main.s`)
- In `vc83_serial_io.s`, add a small helper `console_move_bottom` that checks `channel == 0` and `!is_channel_0_other`, then invokes `API_XIO` with `arg1 = XIO_MOVE`, `arg4 = $FF`.
- Call `console_move_bottom`:
  - Inside `enable_console` (called by `on_raise` before printing `READY` or `ERR: ...`).
  - Before entering `immediate_mode` execution (via an optional `invoke_if_defined extension_before_immediate` hook in `main.s`, 0 bytes on non-VC83 targets).
- Result: typing a valid program line at any cursor line updates the program silently and loops back to `readline` with the cursor on the next logical line; errors, `READY`, and immediate commands jump cleanly to `(0, bottom_line)` first.

### 4. `ED` architecture (`targets/vc83_serial/vc83_editor.s`)
- **Extension registration**: Add `ED` (`TOK_ED`) in `vc83_serial.inc` (maintaining even extension keyword count in `extension_flags`). PVM accepts optional line-number expression: `GUARD TOK_COLON / GUARD TOK_EOL / CALL pvm_expression / RETURN`. Also mirror the pinned OS zero-page console cursor addresses `con_line` (`$28`) and `con_cur_pos` (`$29`) and console XIOs `$22`–`$28` in `vc83_serial.inc`.
- **State maintained in BSS** (small fixed footprint, no heap allocation):
  - `ed_top_ptr` (2 bytes): pointer to the first program `Line` displayed at logical line 0.
  - `ed_cur_ptr` (2 bytes): pointer to the program `Line` currently under the cursor (or pointing at the `$FFFF` sentinel when on the trailing virtual blank line).
  - `ed_vis_lines` (1 byte): count of complete logical lines currently rendered on screen from `ed_top_ptr`.
  - `ed_dirty` (1 byte): non-zero if the current logical line was edited since last commit.
  - `ed_new_line` (1 byte): non-zero when editing a newly opened blank line (via `Enter`) that does not yet have a `Line` record in program memory (its insertion target is `ed_cur_ptr`).
  - `ed_clip_len` (1 byte) + `ed_clip_buf` (240 bytes): single-line clipboard (statement text only, no line number).
  - Current logical line index and character offset are read directly from the pinned OS zero-page addresses `con_line` (`$28`) and `con_cur_pos` (`$29`), so `ED` does not duplicate physical row tracking.
- **Complete-logical-line screen invariant** (aligned with `T:`'s logical-line XIOs):
  - All `T:` XIOs (`XIO_MOVE`, `XIO_CONSOLE_INSERT_ROW`, `XIO_CONSOLE_DELETE_ROW`) operate directly in logical-line indices, and `T:` scroll-up deletes logical line 0 in full (all of its physical rows).
  - When rendering downward from `ed_top_ptr`, `ED` formats each line with `list_line` (or `list_line_no_num` if `line->number == prev_number`), computes `rows = max(1, ceil(len / num_cols))` (with `num_cols` / `num_rows` read from Layer 2 VCGA registers on `ED` entry), and only draws the line if `next_row + rows <= num_rows`. Any leftover rows at the bottom remain blank.
  - When `INSERT_CHAR` returns `A = 1` (row added below, pushing lower lines down; `T:` blanks any bottom line partially pushed off screen) or `REPLACE_LINE` returns `delta > 0`, `ED` recomputes `ed_vis_lines` from `ed_top_ptr`.
  - When `DELETE_CHAR` returns `A = $FF` (row collapsed) or `REPLACE_LINE` returns `delta < 0`, `ED` checks if the next program line after the last visible line now fits in the newly vacated bottom row(s) and renders it via `XIO_MOVE` + `XIO_CONSOLE_REPLACE_LINE`.
  - When `INSERT_CHAR` returns `A = 2` (or `REPLACE_LINE` scrolls at the bottom), `T:` has scrolled logical line 0 completely off screen (decrementing `con_line`), so `ED` simply advances `ed_top_ptr` by one program line (or by the number of scrolled top lines) and updates `ed_vis_lines` — no partial top rows ever exist.
- **Commit & suffix group renumbering flow**:
  1. Call `T: XIO_CONSOLE_READ_LINE` (`arg2 = 0`) into `buffer`, NUL-terminate.
  2. If empty (`len == 0`):
     - If `!ed_new_line` and `ed_cur_ptr` is not sentinel: delete `ed_cur_ptr` via `shrink_a`, delete its logical line via `XIO_CONSOLE_DELETE_ROW` (`arg2 = $FF`, `arg3 = 1`), and pull next line into bottom if space opened. If the deleted line was the first of a group, re-render the new first line of that group so its line number becomes visible!
     - If `ed_new_line`: remove the blank logical line via `XIO_CONSOLE_DELETE_ROW` (`arg2 = $FF`, `arg3 = 1`), clear `ed_new_line`.
  3. If non-empty: call `try_parse_line`:
     - On Carry set: construct a `TOK_ERR` line in `line_buffer` preserving any parsed line number (or `$FFFF` if none) followed by `TOK_ERR` + raw text from `buffer` (after any parsed line number prefix), truncated if needed to `MAX_LINE_LENGTH`.
  4. Determine target line number `new_num` and whether renumbering/relocation is needed:
     - Let `prev_num` = line number of the line immediately before `ed_cur_ptr` (or `0` if at `program_ptr`).
     - Let `old_num` = `ed_cur_ptr->number` (or `prev_num` if `ed_new_line` or sentinel).
     - If `line_buffer->number == $FFFF` (user entered no line number):
       - If editing the **first line of a group** (not `ed_new_line`, not sentinel, and `old_num != prev_num`): the user deleted the group's line number -> `new_num = prev_num`, renumber group suffix from `ed_cur_ptr` forward to `prev_num` (merges upward!).
       - Otherwise: `new_num = old_num` (inherits current group number; in-place replace or insert!).
     - If `line_buffer->number != $FFFF` (user entered explicit number `M`):
       - `new_num = M`.
       - If `!ed_new_line` and not sentinel and `M != old_num`: renumber from `ed_cur_ptr` through the end of `old_num`'s group to `M`.
  5. **In-place vs relocation**:
     - Find insertion point for `new_num`: scan past all existing lines with `number <= new_num` (so if group `new_num` already exists, insertion point is at the **end** of group `new_num`!).
     - If the renumbered block (1 line for a new/single line, or K lines for a renumbered group suffix) is already in valid sorted position (`prev_num <= new_num` and `next_after_group_num > new_num`, or equals `new_num` at end of group): update in place, format with `list_line`/`list_line_no_num`, and call `T: XIO_CONSOLE_REPLACE_LINE`.
     - If out of order (must relocate): move the line/group block to the end of group `new_num` (using a small helper moving lines one by one via `line_buffer` + `insert_line_at` + `shrink_a`, which requires zero extra heap buffer!), set `ed_cur_ptr` to the moved line's new address, recenter/scroll `ed_top_ptr` so `ed_cur_ptr` is visible, redraw screen, and then execute the triggering cursor movement (Up/Down/etc.).
- **Key dispatch summary**:
  - Printable ASCII (`$20`–`$7E`) -> `XIO_CONSOLE_INSERT_CHAR`, `ed_dirty = 1`
  - Backspace (`$7F` / `$08`) -> `XIO_CONSOLE_DELETE_CHAR` (`arg2 = 0`), `ed_dirty = 1`
  - Left (`$86`) / Right (`$87`) / Shift+Left (`$96`) / Shift+Right (`$97`) -> `XIO_CONSOLE_CURSOR`
  - Up (`$84`) / Down (`$85`) -> save `prev_line = con_line` and call `XIO_CONSOLE_CURSOR`. If `con_line == prev_line` and `A == 0`, stayed within a wrapped logical line (done!). Otherwise the move crossed out of the logical line (or hit screen edge `$FF`/`$01`): if `ed_dirty`, move back to `prev_line` via `XIO_MOVE(0, prev_line)` and commit first (which may relocate + redraw), then apply the Up/Down move and update `ed_cur_ptr` (scrolling via `XIO_CONSOLE_INSERT_ROW(0)` / `XIO_CONSOLE_DELETE_ROW(0, 1)` when stepping past line `0` or `ed_vis_lines - 1`).
  - Shift+Up (`$94`) / Shift+Down (`$95`) -> commit if dirty, advance/rewind `ed_top_ptr` by ~screen height, redraw
  - Enter (`$0A`) -> commit if dirty (unless blank uncommitted line); insert a new blank logical line at `con_line + 1` via `XIO_CONSOLE_INSERT_ROW` (scrolling top logical line off if at bottom edge, advancing `ed_top_ptr` if `con_line` decremented), move cursor to `(0, new_line)` via `XIO_MOVE`, set `ed_new_line = 1`, point `ed_cur_ptr` to the line after the committed line
  - `Ctrl+K` (`$0B`) -> save `cut_pos = con_cur_pos` (`$29`), read logical line via `XIO_CONSOLE_READ_LINE` (`arg2 = 0`), copy slice `buffer[cut_pos .. len-1]` into `ed_clip_buf`, truncate line on screen via `XIO_CONSOLE_REPLACE_LINE` (`io_len = cut_pos`), restore cursor via `XIO_MOVE(cut_pos, con_line)`, `ed_dirty = 1`
  - `Ctrl+C` (`$03`) -> read logical line, strip leading line number + space if present, store in `ed_clip_buf`
  - `Ctrl+X` (`$18`) -> copy statement text (minus line number) into `ed_clip_buf`, delete current line from program + screen via `XIO_CONSOLE_DELETE_ROW` (re-showing line number on next line if deleted line was a group header)
  - `Ctrl+V` (`$16`) -> loop over `ed_clip_buf` calling `XIO_CONSOLE_INSERT_CHAR`, `ed_dirty = 1`
  - `ESC` (`$1B`) -> commit if dirty, move to bottom/clear, exit to `PS_READY`

## Risks / Trade-offs

- **Out of memory during `ED` commit or relocation** → Check available RAM (`string_ptr - free_ptr`) against line length before `grow_a` / relocation so OOM does not corrupt `ED` state or exit unexpectedly; if insufficient, report error cleanly or refuse commit.
- **Line relocation by moving one line at a time** → Moving a multi-line group one line at a time via `line_buffer` + `insert_line_at` + `shrink_a` is O(K * program_size) in time, which is instantaneous on a 33.75 MHz 65C02 for <= 38 KB programs and uses zero extra RAM buffer. Must carefully track source vs destination pointer adjustment when destination is below source (`dst < src` shifts `src` upward by inserted length).
- **Deleting the first line of a multi-line group** → The next line in that group becomes the new first line and must now show its line number. Explicitly check `ed_cur_ptr->number` after deletion and re-render that line via `XIO_CONSOLE_REPLACE_LINE` if it is on screen.
- **Shifting core function tokens `$5E`–`$76` by +1 for `TOK_ERR`** → Verify `parser.s` range checks (`TOK_ASC`, `TOK_LEN`, `TOK_LEFT_S`, `TOK_MID_S`, `TOK_FRE`, `TOK_SIN`), `constants.m4`, `dispatch.s`, and C unit tests (`tests/*.c`) all use symbolic constants and regenerate `constants.inc`/`constants.h` cleanly.
