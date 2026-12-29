# Spec Delta

## Purpose

Defines the Astra 83 BASIC help facility (`vc83_serial` / `astra83` target only): startup banner guidance, the `HELP` command outputting to channel 0, lexer-based context resolution up to the cursor, interactive `F1` help interception in the REPL and `ED`, and the scrollable 64x14 VCGA Layer 0 pop-up viewer backed by `B:HELP.IDX` and `B:HELP.TXT`.

## ADDED Requirements

### Requirement: Startup banner prompts users to type HELP
On the `vc83_serial` / `astra83` target, the startup banner SHALL include a hint line directing users to the `HELP` command (for example, `Type 'HELP' for commands.`), stored in the `ONCE` segment so it consumes zero permanent RAM and has zero effect on other targets (`apple1`, `apple2`, `apple2_lc`, `atari`, `ac6502`, `sim6502`).

#### Scenario: Astra 83 target displays help hint at startup
- **WHEN** `basic_vc83_serial` / `basic_astra83` starts up
- **THEN** the startup banner prints the BASIC version line, the free-bytes line, and a line prompting the user to type `HELP` for commands

#### Scenario: Non-Astra targets are unaffected
- **WHEN** `basic_apple2` or `basic_sim6502` is built and started
- **THEN** its startup banner does not include the `HELP` hint and its `CODE`/`PARSER` size is unchanged

### Requirement: HELP statement parses arbitrary topics and outputs to channel 0
The `vc83_serial` / `astra83` target SHALL provide a `HELP` extension statement (`TOK_HELP`) whose parser rule slurps the remainder of the line so keywords, punctuation aliases, hardware names, and driver names containing colons parse without syntax errors. `HELP` SHALL look up the normalized topic in `B:HELP.IDX` and stream the matching entry from `B:HELP.TXT` to channel 0.

#### Scenario: Bare HELP displays top-level index
- **WHEN** the user enters `HELP` with no arguments (on `T:` or serial `U:`)
- **THEN** BASIC looks up `INDEX` in `B:HELP.IDX` and prints its text from `B:HELP.TXT` to channel 0

#### Scenario: HELP looks up statements, functions, hardware, and drivers
- **WHEN** the user enters `HELP PLOT`, `HELP LEFT$`, `HELP ?`, `HELP VCGA`, `HELP M:`, or `HELP "M:"`
- **THEN** BASIC trims whitespace, strips optional surrounding quotes, uppercases the topic, looks up the matching entry in `B:HELP.IDX`, and streams its text from `B:HELP.TXT` to channel 0

#### Scenario: Unknown topic prints friendly message without raising an error
- **WHEN** the user enters `HELP FOO` and `FOO` is not present in `B:HELP.IDX`
- **THEN** BASIC prints `NO HELP FOR 'FOO'` followed by a newline to channel 0 and returns cleanly without raising a BASIC runtime error

#### Scenario: HELP works over serial console U:
- **WHEN** channel 0 is open to `U:` (serial console) and the user enters `HELP PLOT`
- **THEN** BASIC streams the help text to channel 0 (`U:`) without attempting to configure VCGA Layer 0

#### Scenario: Unavailable Channel 7 or missing help files raises I/O error
- **WHEN** `HELP` is executed while Channel 7 is already open or `B:HELP.IDX` / `B:HELP.TXT` cannot be opened
- **THEN** BASIC leaves Channel 7 untouched if it was already open, closes Channel 7 if `HELP` opened it, and raises `ERR_IO_ERROR`

### Requirement: Context-sensitive keyword resolution up to cursor position
The `vc83_serial` / `astra83` target SHALL provide a context resolver that scans a raw source line up to a given character cursor position using the existing lexer and a statement/parenthesis stack, returning the active enclosing statement or function token (`$40..$FF`) or `0` if none is in context, without altering core `parser.s`.

#### Scenario: Cursor inside or immediately after a statement keyword
- **WHEN** the line is `10 PLOT 100, 200` and the cursor is mid-word (`10 PL|OT 100, 200`), at word start (`10 |PLOT`), or after its arguments (`10 PLOT 100, |`)
- **THEN** the resolver returns `TOK_PLOT`

#### Scenario: Cursor inside a nested function vs. after a closed function
- **WHEN** the line is `10 PLOT PEEK(10 + (A)), 20`
- **THEN** with the cursor inside `PEEK(` (including inside grouping parens `(A|`), the resolver returns `TOK_PEEK`; with the cursor after the closing `)` of `PEEK(...)` (e.g. at `, |`), the resolver returns `TOK_PLOT`

#### Scenario: Cursor immediately after a function name before opening parenthesis
- **WHEN** the line is `10 PLOT PEEK|`
- **THEN** the resolver returns `TOK_PEEK`

#### Scenario: Multi-statement lines, comments, strings, and prior syntax errors
- **WHEN** the line contains `:` statement separators (`10 PRINT 1 : COLOR |`), a comment (`10 REM PLOT |`), an unclosed string (`10 PRINT "PLOT |`), or an earlier syntax error (`10 PLOT 10,, PEEK(|`)
- **THEN** the resolver returns `TOK_COLOR`, `TOK_REM`, `TOK_PRINT`, and `TOK_PEEK` respectively

#### Scenario: Blank line or no keyword in context
- **WHEN** the line is blank (`|`), contains only a line number (`10 |`), or is an implicit assignment with no keyword (`10 X = |`)
- **THEN** the resolver returns `0` (no active keyword)

### Requirement: F1 key triggers context-sensitive help in REPL and ED
Pressing `F1` (`$80`) while editing a line on the `T:` console — either at the BASIC REPL or inside `ED` — SHALL read the current logical line and cursor offset without modifying the line or cursor position, run the context resolver, and open the Layer 0 help pop-up if a keyword is resolved and present in `B:HELP.IDX`.

#### Scenario: F1 at the interactive T: REPL
- **WHEN** channel 0 is open to `T:` (not `U:`, files, or `SOURCE`) and the user presses `F1` (`$80`) while typing `10 PLOT 100, |`
- **THEN** BASIC opens the Layer 0 help pop-up for `PLOT`, and when dismissed returns seamlessly to line editing with the typed text and cursor position intact

#### Scenario: F1 inside ED
- **WHEN** the user presses `F1` (`$80`) inside `ED` with the cursor on `10 PRINT LEFT$(A$, |`
- **THEN** `ED` opens the Layer 0 help pop-up for `LEFT$` without committing or altering the edited line, and returns to `ED` at the same cursor position when dismissed

#### Scenario: F1 with no keyword in context does nothing
- **WHEN** the user presses `F1` (`$80`) on a blank line or where the context resolver returns `0` (or when Channel 7 is already open or the keyword has no entry in `B:HELP.IDX`)
- **THEN** BASIC does not open the pop-up and editing continues uninterrupted

#### Scenario: Non-T: input channels continue using OS API_READLINE
- **WHEN** BASIC reads a line from `U:` (serial console), a file channel, or `SOURCE` redirection
- **THEN** BASIC delegates directly to OS `API_READLINE` unchanged

### Requirement: Scrollable 64x14 VCGA Layer 0 pop-up overlay
When invoked via `F1`, the help pop-up SHALL render on VCGA Layer 0 as an opaque 64x14 tilemap using Tile Slot 7 (console font), Palette 2 with contrasting color shift, and VRAM `$FA00..$FDFF` (896 bytes), positioned in the top or bottom half of the screen opposite the cursor, with keyboard scrolling and zero redraw of Layer 2 or Layer 3 on dismiss.

#### Scenario: Pop-up avoids the cursor half of the screen
- **WHEN** `F1` opens the pop-up while the `T:` cursor's screen Y coordinate is in the bottom half (`Y >= 240`)
- **THEN** Layer 0 is positioned in the top half (`X = 168`, `Y = 16`, spanning `Y = 16..239`); when cursor `Y < 240`, Layer 0 is positioned in the bottom half (`X = 168`, `Y = 248`, spanning `Y = 248..471`)

#### Scenario: Scrolling long entries inside the pop-up
- **WHEN** an entry has more than 12 body lines
- **THEN** the pop-up displays a header with the topic name and visible line range, 12 body lines, and a footer hint; `Up` (`$84`) and `Down` (`$85`) scroll by 1 line, `Shift+Up` (`$94`), `Shift+Down` (`$95`), and `Space` (`$20`) scroll by a page (12 lines), clamped cleanly to the entry's line bounds

#### Scenario: Dismissing the pop-up restores underlying display cleanly
- **WHEN** the user presses `ESC` (`$1B`) or `F1` (`$80`) while the pop-up is open
- **THEN** BASIC disables Layer 0 (`$D00C = 0`), closes Channel 7, and returns to the active editing session with Layer 2 (`T:`) and Layer 3 (graphics, if active) completely intact
