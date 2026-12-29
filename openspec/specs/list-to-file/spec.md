# list-to-file Specification

## Purpose

Extends the VC83 BASIC `LIST` statement on channel-enabled targets to accept a destination filename string expression (`LIST filename$ [, start [, end]]`), writing plain-text program listings directly to files or output devices as the output counterpart to `SOURCE`.

## Requirements

### Requirement: LIST writes program text to a file specified by a string expression
On channel-enabled targets (`enable_io_channels`), `LIST filename$` SHALL evaluate `filename$` as a string expression, open the destination file for creation or overwrite, write the formatted program listing using the same line formatting as console `LIST` with platform line endings, and close the file.

#### Scenario: List entire program to a filename literal
- **WHEN** a program is in memory and the user executes `LIST "OUT.BAS"` (or `LIST "A:OUT.BAS"`)
- **THEN** the interpreter creates `"OUT.BAS"` containing the same lines that `LIST` displays on the console, each terminated by a platform newline, and closes the file

#### Scenario: List using a string variable or expression
- **WHEN** `F$ = "OUT.BAS"` and the user executes `LIST F$` or `LIST "OUT" & ".BAS"`
- **THEN** the interpreter evaluates the string expression and writes the program listing to `"OUT.BAS"`

#### Scenario: Overwrite an existing file
- **WHEN** `"OUT.BAS"` already exists with previous contents and the user executes `LIST "OUT.BAS"`
- **THEN** the interpreter truncates and replaces `"OUT.BAS"` with the current program listing

#### Scenario: Empty program creates an empty file
- **WHEN** no program lines are in memory and the user executes `LIST "OUT.BAS"`
- **THEN** the interpreter creates an empty (0-byte) `"OUT.BAS"` file and closes it without error

#### Scenario: Round-trip with SOURCE on VC83
- **WHEN** a user lists a numbered BASIC program with `LIST "A:OUT.BAS"`, runs `NEW`, and runs `SOURCE "A:OUT.BAS"`
- **THEN** `SOURCE` re-enters the program lines so `LIST` matches the original program

### Requirement: LIST to file supports optional start and end line numbers
When one or two numeric expressions follow the filename (`LIST filename$, start` or `LIST filename$, start, end`), the interpreter SHALL write only the matching line or inclusive line range to the file using the same range semantics as console `LIST`.

#### Scenario: List a single line number to a file
- **WHEN** a program has lines 10, 20, and 30 and the user executes `LIST "OUT.BAS", 20`
- **THEN** `"OUT.BAS"` contains only line 20 (including any consecutive duplicate-numbered continuation lines in group 20)

#### Scenario: List a line range to a file
- **WHEN** a program has lines 10, 20, 30, and 40 and the user executes `LIST "OUT.BAS", 20, 30`
- **THEN** `"OUT.BAS"` contains lines 20 through 30 inclusive

#### Scenario: Range matching no lines writes an empty file
- **WHEN** a program has lines 10 and 20 and the user executes `LIST "OUT.BAS", 100, 200`
- **THEN** `"OUT.BAS"` is created as an empty (0-byte) file

#### Scenario: Program listing preserves LIST-to-file syntax
- **WHEN** a program contains `10 LIST "OUT.BAS",10,20` and the user runs `LIST`
- **THEN** `LIST` displays `10 LIST "OUT.BAS",10,20`

### Requirement: LIST validates arguments before opening the destination file
`LIST` SHALL validate argument count and numeric line-number types before opening or truncating the destination file, raising `ERR: TYPE` for non-numeric line-number arguments and `ERR: SYNTAX` for invalid argument counts or channel prefixes.

#### Scenario: Reject non-numeric start or end argument without creating the file
- **WHEN** the user executes `LIST "OUT.BAS", "A"` or `LIST "OUT.BAS", 10, "B"`
- **THEN** the interpreter raises `ERR: TYPE` and does not create or modify `"OUT.BAS"`

#### Scenario: Reject three numeric arguments with no filename
- **WHEN** the user executes `LIST 10, 20, 30`
- **THEN** the interpreter raises `ERR: SYNTAX`

#### Scenario: Reject more than three arguments
- **WHEN** the user executes `LIST "OUT.BAS", 10, 20, 30`
- **THEN** the interpreter raises `ERR: SYNTAX`

#### Scenario: Reject channel prefix on LIST
- **WHEN** the user executes `LIST #1`
- **THEN** the interpreter raises `ERR: SYNTAX`

### Requirement: LIST manages Channel 7 lifecycle across errors and Break
`LIST filename$` SHALL unconditionally close Channel 7 before opening the destination on Channel 7 (matching `SOURCE`), SHALL raise `ERR: IO` if opening, writing, or closing fails, and SHALL close Channel 7 and restore console output if an error or Break interrupts listing.

#### Scenario: Channel 7 already open is closed and reused
- **WHEN** Channel 7 is already open (for example, via a prior `OPEN #7`) and `LIST "OUT.BAS"` executes
- **THEN** the interpreter closes Channel 7, opens `"OUT.BAS"` on Channel 7, writes the listing, and closes Channel 7

#### Scenario: Invalid path or open failure raises ERR: IO
- **WHEN** opening the destination filename fails
- **THEN** the interpreter raises `ERR: IO` and subsequent output continues on the console

#### Scenario: Interrupted listing closes Channel 7 and restores console output
- **WHEN** a write error or Break occurs mid-way through `LIST "OUT.BAS"`
- **THEN** the interpreter closes Channel 7, resets output to channel 0, and reports the error or stop on the console

#### Scenario: Listing inside a running program restores console output afterward
- **WHEN** a running program executes `10 LIST "OUT.BAS" : PRINT "DONE"`
- **THEN** `"OUT.BAS"` receives the program listing, Channel 7 is closed, and `"DONE"` is printed to the console
