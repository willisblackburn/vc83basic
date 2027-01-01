# Proposal

## Why

Entering and editing VC83 BASIC programs currently relies solely on line-numbered REPL input, where re-typing or manually managing line numbers is tedious and every line requires a unique line number even when it is never a branch target. With the `T:` console driver upgraded to logical-line editing (`vc83os` change `console-logical-lines`), BASIC can add a full-screen program editor (`ED`) and optional line numbers without duplicating screen/line-editing machinery or maintaining a separate shadow text buffer.

## What Changes

- **Core BASIC — Duplicate line numbers**:
  - Update `insert_or_update_line` so REPL edits/deletions remove **all** consecutive lines sharing that line number before inserting the replacement.
  - Export `insert_line_at` as a public entry point for position-based insertion.
  - Update `LIST` to suppress repeated line numbers on continuation lines (displaying the line number only on the first line of each consecutive group, with continuation lines left-aligned at column 0), and expose a helper so `ED` can format a single line with or without its line number.
- **Core BASIC — Error line token (`TOK_ERR`)**:
  - Add a core statement token `TOK_ERR` (`ERR`) that slurps raw source text to EOL (like `REM`/`DATA`), lists as `ERR <text>`, and jumps to `raise_syntax_error` if reached during execution.
  - Add a non-raising `parse_line` entry point so `ED` can catch syntax errors and store the raw text as a `TOK_ERR` line instead of unwinding to `READY`.
- **VC83 target — REPL console integration**:
  - Before printing `READY`, errors, or executing immediate-mode output on `T:`, move the console cursor to `bottom_line` via `T:` XIO so cursor-up editing of a `LIST`ing does not clobber lines on screen when output is produced, while silent program-line edits leave the cursor on the next logical line.
- **VC83 target — `ED` full-screen program editor**:
  - Add the `ED` extension command (`ED` or `ED <line_number>`) in `targets/vc83_serial/` built directly on `T:` logical-line XIOs and `API_GET`.
  - Maintain a complete-logical-line screen invariant (never drawing partially clipped logical lines at the top or bottom of the screen).
  - Support line-number-optional entry (leading unnumbered lines become line `0`; continuation lines inherit the preceding group's number), suffix group renumbering (changing/adding/deleting a line number renumbers from that line to the end of its group, appending to the end of an existing target group if one exists, scrolling to the new location, and applying the triggering cursor move), `Enter` to commit and open a new blank line below without splitting, `Ctrl+K` (cut to end of line), `Ctrl+X` (cut line excluding line number), `Ctrl+C` (copy line excluding line number), `Ctrl+V` (paste clipboard inline at cursor), `Shift+Arrows` (Page Up/Down, Line Start/End), and `ESC` to commit and exit.
  - On committing any dirty line, re-list the tokenized line (including `ERR <text>` for unparseable lines) and update the screen via `T:` `REPLACE_LINE`.
- Per-character attribute/color highlighting for `ERR` lines is explicitly deferred to a future change.

## Capabilities

### New Capabilities
- `duplicate-line-numbers`: Core support for consecutive identical line numbers as logical groups, delete-all-matching REPL updates, `insert_line_at`, and first-line-only group numbering in `LIST`.
- `error-line-token`: Core `TOK_ERR` (`ERR`) statement token for storing unparseable lines in program memory and non-raising `parse_line` support.
- `vc83-screen-editor`: VC83 `ED` full-screen program editor and VC83 REPL console-bottom cursor management built on `T:` logical-line XIOs.

### Modified Capabilities
<!-- None: adding TOK_ERR in $40-$7F and TOK_ED in $80-$FF conforms to the existing token-encoding spec without changing its requirements. -->

## Impact

- **Depends on**: `vc83os` change `console-logical-lines` (for `T:` logical-line XIOs, `bottom_line` positioning, fixed `$28`/`$29` cursor ZP addresses, and blinking cursor in `GET`). Core capabilities (`duplicate-line-numbers`, `error-line-token`) are platform-independent and testable via `make test` and `make expect_test` on `sim6502` immediately.
- **Affected BASIC core code**: `src/constants.m4`, `src/lexer.s`, `src/parser.s`, `src/dispatch.s`, `src/program.s`, `src/list.s`, `src/main.s`, plus unit and expect tests.
- **Affected VC83 target code**: `targets/vc83_serial/vc83_serial.inc`, `targets/vc83_serial/vc83_serial_io.s`, `targets/vc83_serial/vc83_serial_extension.s`, and a new `targets/vc83_serial/vc83_editor.s`.
- **Code size**: Core changes stay compact (~50–70 bytes; `TOK_ERR` makes `core_dispatch_count` even, filling the existing padding nybble in `dispatch_flags` at zero flag-table cost). `ED` lives entirely in the VC83 target extension.
