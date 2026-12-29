# Design: Astra 83 BASIC Help (`HELP` Command and `F1` Pop-up)

## Context

See `proposal.md` for motivation and `vc83computer` change `help-database` for the `B:HELP.TXT` / `B:HELP.IDX` database specification.

Key system constraints verified in the codebase:
- **8 KB `apple2` core limit**: Core `src/parser.s` and `src/lexer.s` must remain untouched so non-Astra targets pay 0 bytes.
- **8 KB `vc83os` ROM limit**: `submodules/vc83os/build/os.map` has only 2 bytes free (`$FFF8..$FFF9`), so `console_driver_readline` in `vc83os` cannot be expanded for `F1` interception.
- **VCGA layers & VRAM**: `GRMODE` uses Layer 2 (`T:` console) and Layer 3 (graphics/tilemap), leaving **Layer 0** disabled and in front of Layers 2 and 3. Even in `GRMODE 5` (320×200×256 = `$0000..$F9FF`) with the 4-line console at `$FE00..$FFFF`, VRAM `$FA00..$FDFF` (1,024 bytes) is untouched in every `GRMODE`.
- **Console cursor Y**: `T:`'s `console_update_cursor` writes the cursor's exact 16-bit screen-pixel Y (`0..479`) into Sprite 31's Y register (`$D1FA/$D1FB`) right before `API_GET` waits for a key and leaves `$D1FA/$D1FB` intact when hiding Sprite 31.
- **Even extension keyword count**: `extension_flags` in `vc83_serial.inc` / `astra83.inc` packs 2 keywords per byte; adding `TOK_HELP` alongside `TOK_ED` (or maintaining an even count) keeps nybble alignment intact.

## Goals / Non-Goals

**Goals:**
- Implement the entire feature inside the `vc83_serial` / `astra83` target (plus a 1-line `__ASTRA83__` / target-gated `ONCE` banner addition in `src/init.s`) with 0 bytes added to `apple2` core and 0 changes to `vc83os`.
- Keep RAM overhead minimal: reuse `buffer` for index scanning and line reading, stream help bodies directly from Channel 7 without loading multi-KB entries into BASIC RAM.
- Share `T:` logical-line editing XIO dispatch cleanly between interactive REPL `readline` and `ED`.

**Non-Goals:**
- Console `MORE` pagination (tracked separately).
- Authoring/building `B:HELP.TXT` / `B:HELP.IDX` (owned by `vc83computer` change `help-database`).

## Decisions

### 1. `HELP` statement uses `PVM_SLURP`
- **Choice**: Register `TOK_HELP` (`HELP`) in the target extension tables with `PROLOG_NONE | EPILOG_NONE` and `BRANCH_IF TOK_HELP, pvm_rem` in `extension_pvm_statements`.
- **Rationale**: Driver topics like `HELP M:` and `HELP T:` contain `:`, which the normal parser treats as a statement separator. `PVM_SLURP` captures the entire remainder of the line as raw bytes (same 1-line grammar rule as `REM`/`DATA`), handling `HELP`, `HELP PLOT`, `HELP LEFT$`, `HELP ?`, `HELP VCGA`, `HELP M:`, and `HELP "M:"` uniformly with zero extra PVM rules.
- **Normalization**: `exec_help` copies the slurped bytes from `line_ptr` into a small normalized name buffer (up to 31 bytes), trims leading/trailing spaces, strips matching outer `"..."` quotes, and uppercases `a..z`. Empty input maps to `"INDEX"`.
- **Alternative considered**: Adding a dedicated PVM rule matching `TOK_NAME | TOK_STRING | <any keyword>`. Rejected because `HELP M:` would still fail on `:` and adding a custom PVM rule costs more bytes.

### 2. Context-sensitive keyword resolver: lexer loop + paren stack (not PVM opcodes)
- **Choice**: Implement `resolve_help_context` in the target help module (`targets/vc83_serial/vc83_help.s` or `targets/astra83/astra83_help.s`), calling existing `next_token` in a loop across `buffer` while `token_start <= cursor_pos`.
- **State** (tiny BSS/stack footprint: ~20 bytes):
  - `stmt_tok` (1 byte): most recent statement token (`0` = none), reset to `0` on `TOK_COLON`.
  - `pending_fn` (1 byte): function token just seen, consumed when `TOK_LPAREN` follows; cleared by any other token.
  - `paren_stack[16]` + `paren_sp`: pushes `pending_fn` (or `0` for grouping/array parens) on `TOK_LPAREN`; pops on `TOK_RPAREN` (if `paren_sp > 0`).
- **Algorithm**:
  1. Save `buffer_pos`, `line_pos`, `read_ptr`, and skip any leading line number via `string_to_fp_2` (resetting `buffer_pos` to 0 if none) — or simply let `next_token` read the leading `TOK_NUM` and ignore `TOK_NUM`! (Ignoring `TOK_NUM` is even simpler and avoids clobbering `FP0`.)
  2. Loop: skip spaces to find `token_start`; if `buffer[token_start] == 0` or `token_start > cursor_pos`, stop.
  3. Set `line_pos = 0` (so `line_buffer` never overflows `MAX_LINE_LENGTH` during scanning!) and call `next_token`.
  4. Guard against stalls: if `buffer_pos == prev_pos`, `inc buffer_pos` (handles stray invalid characters returning `TOK_NON_TERMINAL` without advancing).
  5. Classify token `A`:
     - `TOK_COLON`: `stmt_tok = 0`, `paren_sp = 0`, `pending_fn = 0`.
     - `TOK_LPAREN`: push `pending_fn` onto `paren_stack` (if `paren_sp < 16`), `pending_fn = 0`.
     - `TOK_RPAREN`: if `paren_sp > 0`, `dec paren_sp`; `pending_fn = 0`.
     - `A >= TOK_PRINT` (`$40`):
       - Call `get_dispatch_flags(A - TOK_PRINT)` (`dispatch.s`):
         - `(flags & $03) == 0` (statement): `stmt_tok = A`, `paren_sp = 0`, `pending_fn = 0`. If `A == TOK_REM` or `A == TOK_DATA` or `A == TOK_ERR`, stop scanning immediately (rest of line is raw text).
         - `(flags & $03) != 0` (function): `pending_fn = A`.
     - Anything else (`TOK_NAME`, `TOK_NUM`, `TOK_STRING`, operators, etc.): `pending_fn = 0`.
  6. Result priority: if `pending_fn != 0` return `pending_fn`; else scan `paren_stack` from `paren_sp - 1` down to `0` for the first non-zero token; else return `stmt_tok` (or `0`).
- **Token-to-name lookup**: For the resolved token `T >= TOK_PRINT`, convert `T` to its keyword index (`T - TOK_PRINT + KEYWORD_CORE_OFFSET`, accounting for the padding gap before `$80` just like `list.s`) and extract its uppercase ASCII name via `lookup_name` in `keywords` — reusing `list.s`'s exact table with zero duplicate strings.
- **Rationale**: Zero changes to core `parser.s`, handles mid-word cursors without mutating `buffer`, resolves closed/nested functions accurately, and survives syntax errors earlier on the line (where a PVM parse would abort before reaching the cursor).

### 3. Interactive `T:` REPL input loop for `F1`
- **Choice**: In `*_io.s`'s `readline`, when `channel == 0`, `default_channel == 0`, `!is_channel_0_other`, and `program_state != PS_RUNNING` (interactive REPL on `T:`), run a small BASIC-side key loop using `API_GET` + `T:` XIOs `$22`–`$25` (matching `console_driver_readline`'s prompt-aware behavior: record entry `(con_line, con_cur_pos)`, handle printable `$20`–`$7E`, BS `$08`/`$7F`, arrows `$84`–`$87`, Home/End `$96`–`$97`, Enter `$0A`, and intercept `F1` `$80`).
- **Fallback**: `U:`, files, `SOURCE`, and running-program `INPUT` continue calling `API_READLINE` unchanged.
- **Sharing with `ED`**: `ED`'s key loop in `vc83_editor.s` adds a single `cmp #$80 / beq @help` branch invoking the exact same `help_at_cursor` entry point (which reads the active line via `XIO_CONSOLE_READ_LINE` with `arg2 = 0`, reads `con_cur_pos` from `$29`, calls `resolve_help_context`, and shows the pop-up if a keyword matched).
- **Rationale**: Avoids touching the full 8 KB `vc83os` ROM (only 2 bytes free) and keeps REPL and `ED` `F1` behavior identical.

### 4. Index lookup (`B:HELP.IDX`) and body streaming (`B:HELP.TXT`)
- **Channel 7 lifecycle**: Check IOCB 7 (`$02E0`, bit 7 set = open) before touching Channel 7.
  - `HELP` command: if Channel 7 is open, raise `ERR_IO_ERROR`.
  - `F1` pop-up: if Channel 7 is open (e.g. user program left `#7` open before stopping), bail silently without disturbing Channel 7.
- **Index scan**: Open `B:HELP.IDX` (`OPEN_READ`) on Channel 7, verify 4-byte header `"HLP\x01"`, and scan records sequentially using a 256-byte read buffer (reusing `line_buffer` during `F1` so `buffer` isn't clobbered — or reading after `resolve_help_context` finishes with `buffer`!). Close Channel 7 immediately after finding `(offset[3], length[2], lines[1])` or hitting `$00` sentinel.
- **Command-line `HELP` streaming**: Open `B:HELP.TXT` on Channel 7, call `XIO_SEEK` (`arg1 = $01`, `arg2..arg4 = offset`), read in chunks (e.g. 128 bytes into `buffer`) up to `length` bytes, outputting each byte via `putch` (which automatically checks `break_flag` for Ctrl-C / Break), then close Channel 7.

### 5. Scrollable 64x14 VCGA Layer 0 pop-up
- **Hardware configuration** (VCGA bank `$B0`, Layer 0 registers `$D000..$D014`):
  - Cursor half check: read 16-bit Sprite 31 Y from `$D1FA/$D1FB`. If `Y >= 240` -> `popup_y = 16` (top half, `16..239`); else `popup_y = 248` (bottom half, `248..471`).
  - `X = 168` (`$00A8`, centered horizontally across 848 px screen and inside 640 px `GRMODE 0` frame).
  - `WIDTH = 512` (`$0200` — 64 tiles × 8 px), `HEIGHT = 112` (`$0070` — 14 tiles × 8 px, doubled to 224 screen px by `STRETCH = $04`).
  - `BASE_ADDRESS = $FA00` (`64 * 14 = 896` bytes in `$FA00..$FD7F`, within `$FA00..$FDFF`).
  - `STRIDE = 64` (`$0040`).
  - `ATTRIBUTES = $7B` (opaque, Tile Slot 7 console font at `$A3800`, Palette 2, 1bpp).
  - `STRETCH = $04` (1X width × 2X height, matching `GRMODE 0` text proportions).
  - `COLOR_SHIFT = 1` (inverts Palette 2 foreground/background so the pop-up stands out cleanly against Layer 2).
  - `MODE = 3` (tilemap, enabled last after VRAM is populated so no garbage flashes on screen).
- **Layout inside 64×14**:
  - Row 0: Header (` <TOPIC>` left-aligned, `[start-end/total]` right-aligned).
  - Rows 1..12: 12 body lines, 1-space left padding (`col 1..62`), right-padded with spaces to col 63.
  - Row 13: Footer (` Up/Dn:Scroll  Spc:Page  ESC/F1:Close` or simplified when `lines <= 12`).
- **Rendering & scrolling**:
  - Maintain `top_line` (`0 .. max(0, lines - 12)`).
  - On initial display and each scroll step: `XIO_SEEK` Channel 7 to `offset`, skip `top_line` newlines while streaming chunks, then render 12 lines directly into `$80:FA40..FD3F` via the bus accelerator (`DST_ADDR` / `DST_DATA_INC`, `MODE = 0`).
  - Input loop reads raw keys via `API_GET` on `K:` / `T:` (without enabling Sprite 31 — read directly from `KEYBOARD_FIFO_LEVEL` / `KEYBOARD_FIFO_DATA` or `API_GET` on channel 0 with Sprite 31 suppressed! Note: reading `KEYBOARD_FIFO_LEVEL`/`DATA` while polling `break_flag` avoids `T:` re-enabling Sprite 31 over the pop-up!).
  - Keys: `Up` (`$84`) `-1`, `Down` (`$85`) `+1`, `Shift+Up` (`$94`) `-12`, `Shift+Down` (`$95`) / `Space` (`$20`) `+12`, `ESC` (`$1B`) / `F1` (`$80`) / Break -> disable Layer 0 (`$D00C = 0`), restore `BANK_SELECT_D = $E0`, close Channel 7, return.

## Risks / Trade-offs

- **Sprite 31 blinking over the pop-up if calling `T:` `API_GET`** → `T:`'s `console_driver_get_byte` enables Sprite 31 (`z = 1`, above Layer 0) while waiting for a key. Polling `KEYBOARD_FIFO_LEVEL`/`KEYBOARD_FIFO_DATA` directly (plus `break_flag`) inside the pop-up key loop avoids activating Sprite 31 completely and guarantees no cursor artifact bleeds over Layer 0.
- **Line buffer & zero-page preservation during `F1`** → Both REPL and `ED` call `help_at_cursor` mid-edit. `help_at_cursor` reads the line from `T:` VRAM into `buffer` and restores any clobbered BASIC zero-page pointers (`buffer_pos`, `line_pos`, `line_ptr`, `read_ptr`) before returning; `T:` itself preserves its own VRAM and `(con_line, con_cur_pos)` untouched.
- **Target rename sequencing (`vc83_serial` -> `astra83`)** → If `rename-vc83-serial-to-astra83` lands before `basic-help` is implemented, place the new files under `targets/astra83/` (`astra83_help.s`, `astra83.inc`, `astra83_io.s`, `astra83_editor.s`) and gate the banner line on `__ASTRA83__`.
- **Re-seeking `HELP.TXT` on each scroll step** → Skipping up to ~100 lines over SPI TNFS takes a few milliseconds (negligible for human key-press scrolling) and requires zero dynamic RAM buffers for arbitrary-length entries.
