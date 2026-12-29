# vc83-screen-editor Specification

## Purpose

Defines the VC83 full-screen BASIC program editor (`ED`) and VC83 REPL console-bottom output positioning, built on top of the VC83 OS `T:` logical-line console `XIO` interface.

## Requirements

### Requirement: REPL avoids clobbering prior screen lines on output
On VC83 targets using `T:`, BASIC SHALL leave the cursor wherever `T: READLINE` placed it when a program line is entered without output, and SHALL move the cursor to `bottom_line` (`XIO_MOVE` with `arg4 = $FF`) before printing `READY`, error messages, or running immediate-mode statements.

#### Scenario: Editing consecutive lines in a console LISTing
- **WHEN** a user runs `LIST`, cursors up to line 10, edits it, and presses Enter
- **THEN** BASIC SHALL update line 10 without printing anything and re-enter `READLINE` with the cursor on the next logical line (line 20)

#### Scenario: Output moves to bottom of console first
- **WHEN** a user cursors up to an earlier line and submits an immediate command (`PRINT 1+1`) or a line with a syntax error
- **THEN** BASIC SHALL move the cursor to `(0, bottom_line)` on `T:` before printing output or `ERR:` / `READY` so existing lines above are not overwritten

### Requirement: ED command enters and exits full-screen editor mode
VC83 BASIC SHALL provide an `ED` extension statement (`ED` or `ED <line_number>`) available when the program is not running (or stopping into editor cleanly), opening a full-screen program editing session over `T:` and exiting back to `READY` on `ESC`.

#### Scenario: Enter ED at top of program or at a target line
- **WHEN** the user executes `ED` (or `ED 100`)
- **THEN** BASIC SHALL clear the `T:` console, render program lines starting at the first line of the program (or the first line with number `>= 100`), position the cursor at `(0, 0)`, and disable `CONT`

#### Scenario: Enter ED on an empty program
- **WHEN** the user executes `ED` with an empty program
- **THEN** `ED` SHALL display a single empty editable line at row 0 so the user can begin typing immediately without line numbers

#### Scenario: Exit ED with ESC
- **WHEN** the user presses `ESC` (`$1B`) inside `ED`
- **THEN** `ED` SHALL commit the current line if modified, clear or advance cleanly to `READY`, and return to the REPL

### Requirement: Complete-logical-line screen display and scrolling
`ED` SHALL use `T:` logical-line primitives to display, edit, and scroll program lines while maintaining the invariant that only complete logical lines appear on screen.

#### Scenario: Bottom line does not clip partially
- **WHEN** `ED` populates or scrolls the screen and the next program line requires more physical rows than remain blank at the bottom of the screen
- **THEN** `ED` SHALL leave those trailing bottom row(s) blank until the user scrolls down enough to fit the entire logical line

#### Scenario: Vertical navigation and scrolling across the program
- **WHEN** the user presses Up (`$84`) or Down (`$85`) in `ED`
- **THEN** `ED` SHALL step via `T: XIO_CONSOLE_CURSOR`; when stepping past the top or bottom displayed program line, `ED` SHALL scroll the screen via `T: XIO_CONSOLE_INSERT_ROW` / `XIO_CONSOLE_DELETE_ROW` and render the newly revealed program line

#### Scenario: Page Up, Page Down, Home, and End navigation
- **WHEN** the user presses `Shift+Up` (`$94`), `Shift+Down` (`$95`), `Shift+Left` (`$96`), or `Shift+Right` (`$97`) in `ED`
- **THEN** `Shift+Up`/`Shift+Down` SHALL scroll by one screenful of program lines and `Shift+Left`/`Shift+Right` SHALL move to the start or end of the current logical line via `T: XIO_CONSOLE_CURSOR`

### Requirement: Line commit, error wrapping, and screen refresh
Whenever the cursor leaves a modified logical line (via Up, Down, Enter, Page Up/Down, or ESC), `ED` SHALL read the logical line from `T:`, parse it, update program memory, and replace the displayed logical line with its `LIST`ed representation via `T: XIO_CONSOLE_REPLACE_LINE`.

#### Scenario: Valid edited line is re-listed in place
- **WHEN** the user edits a line (e.g., typing `PRINT "HELLO"` on an empty program) and leaves the line
- **THEN** `ED` SHALL store it with line number `0` (for leading unnumbered lines) or the active group's number, format it with `LIST`, and call `T: XIO_CONSOLE_REPLACE_LINE` so the screen shows `0 PRINT "HELLO"` (or the formatted continuation line without a number)

#### Scenario: Unparseable edited line is stored as TOK_ERR
- **WHEN** the user types a line with a syntax error in `ED` and leaves the line
- **THEN** `ED` SHALL wrap the raw text (after any valid leading line number) in `TOK_ERR`, store it in program memory, and replace the screen line via `T: XIO_CONSOLE_REPLACE_LINE` so it displays with the `ERR` prefix

#### Scenario: Clearing all text on a line deletes it
- **WHEN** the user deletes all characters on a program line in `ED` and leaves the line
- **THEN** `ED` SHALL remove that line from program memory and delete the logical line from the screen via `T: XIO_CONSOLE_DELETE_ROW` (pulling subsequent program lines up to fill the screen)

### Requirement: Suffix group renumbering and sorted relocation on line-number edits
When a line committed in `ED` adds, changes, or deletes a line number, `ED` SHALL renumber from that line through the end of its current line-number group (leaving earlier lines in the group unchanged), move the renumbered lines to maintain sorted order, scroll the screen to their new position, and then apply the triggering cursor movement.

#### Scenario: Changing a group's first line number renumbers the entire group
- **WHEN** group `10` contains three lines (`10 A=1`, `B=2`, `C=3`) and the user changes `10 A=1` to `15 A=1`
- **THEN** all three lines SHALL be renumbered to `15`, relocated in sorted order if needed, and displayed starting with `15 A=1` followed by unnumbered `B=2` and `C=3`

#### Scenario: Adding a line number to a continuation line splits the group forward
- **WHEN** group `10` contains `10 A=1`, `B=2`, `C=3` and the user edits `B=2` to `15 B=2`
- **THEN** `10 A=1` SHALL remain line `10`, while `B=2` and `C=3` SHALL both be renumbered to `15` (staying in place if `15` fits in sorted order, or moving together to sorted position `15`)

#### Scenario: Deleting a group's first line number merges the group upward
- **WHEN** the user removes the line number from the first line of group `20`
- **THEN** all lines in group `20` SHALL adopt the immediately preceding group's line number (or `0` if at the top of the program) and display without a repeated line number

#### Scenario: Renumbering to an existing line number appends to the end of that group
- **WHEN** the user enters or renumbers line(s) to line number `M` and group `M` already exists in the program
- **THEN** the newly numbered line(s) SHALL be inserted immediately after the last existing line in group `M`

#### Scenario: Out-of-order numbered line relocates, scrolls, and applies pending cursor move
- **WHEN** a program has `10 INPUT N$`, continuation `PRINT "HELLO, ";N$`, and `20 PRINT "IT IS ";TEMP;" DEGREES TODAY"`, and the user types `15 TEMP=72` at the end of the program and presses Up arrow
- **THEN** `ED` SHALL insert `15 TEMP=72` just before line `20`, scroll/redraw the screen to show line `15` in its new position, and then execute the Up arrow movement so the cursor lands on the unnumbered continuation line `PRINT "HELLO, ";N$`

### Requirement: Enter inserts a new line without splitting
Pressing Enter (`$0A`) in `ED` SHALL commit the current line (if dirty) and insert a new blank logical line immediately below it without splitting the current line's text.

#### Scenario: Enter opens a new line below even from mid-line
- **WHEN** the cursor is anywhere on a non-empty program line and the user presses Enter
- **THEN** `ED` SHALL commit the full line intact, insert a new blank line directly below it (scrolling up if at the bottom of the screen), and place the cursor at column 0 of that new blank line

#### Scenario: Enter on an already-blank line does not store empty program lines
- **WHEN** the user presses Enter on a blank uncommitted line
- **THEN** `ED` SHALL NOT insert an empty record into program memory

### Requirement: Line and end-of-line cut, copy, and inline paste
`ED` SHALL maintain a single-line clipboard buffer (up to 240 characters) excluding line numbers, with inline paste at the cursor.

#### Scenario: Cut line excludes line number and removes line
- **WHEN** the user presses `Ctrl+X` (`$18`) on a line
- **THEN** `ED` SHALL copy the line's statement text (excluding any leading line number) into the clipboard buffer and delete the line from program memory and the screen

#### Scenario: Copy line excludes line number and keeps line
- **WHEN** the user presses `Ctrl+C` (`$03`) on a line
- **THEN** `ED` SHALL copy the line's statement text (excluding any leading line number) into the clipboard buffer without modifying the program

#### Scenario: Cut to end of line enables manual line splitting
- **WHEN** the user presses `Ctrl+K` (`$0B`) with the cursor mid-line
- **THEN** `ED` SHALL copy the text from the cursor through the end of the logical line into the clipboard buffer, delete those characters from the logical line on screen, and mark the line dirty

#### Scenario: Paste inserts clipboard inline at cursor
- **WHEN** the user presses `Ctrl+V` (`$16`) (for example, on a new blank line or immediately after typing `100 `)
- **THEN** `ED` SHALL insert the clipboard characters at the cursor via `T: XIO_CONSOLE_INSERT_CHAR` and mark the line dirty so committing it joins the active group (or becomes line `100` if `100 ` was typed ahead of it)
