# duplicate-line-numbers Specification

## Purpose

Allows VC83 BASIC programs to store consecutive lines sharing the same line number as a logical group, supporting line-number-optional editing while preserving standard `GOTO`/`GOSUB`/`RESTORE` semantics and compact program storage.

## Requirements

### Requirement: Consecutive lines with identical line numbers
The BASIC program store SHALL permit multiple consecutive `Line` records to share the same 16-bit line number (`0`–`32767`), kept in non-decreasing line-number order before the `$FFFF` sentinel.

#### Scenario: Branch targets jump to the first line of a group
- **WHEN** a program contains multiple consecutive lines numbered `N` and executes `GOTO N`, `GOSUB N`, `ON ... GOTO/GOSUB`, `IF ... THEN N`, or `RESTORE N`
- **THEN** execution (or `DATA` reading) SHALL target the first line numbered `N` and proceed sequentially through the remaining lines in the group

#### Scenario: Leading unnumbered lines use line number 0
- **WHEN** unnumbered lines exist before any explicitly numbered line
- **THEN** those lines SHALL be stored with line number `0`

### Requirement: REPL replacement and deletion operate on the entire line-number group
When a line is entered or deleted at the REPL (`insert_or_update_line`), the interpreter SHALL remove all existing consecutive lines with that line number before inserting the new line (if non-empty).

#### Scenario: REPL line replacement deletes all duplicate lines in the group
- **WHEN** a program contains three lines numbered `10` and the user enters `10 PRINT "X"` at the REPL
- **THEN** all three prior line `10` records SHALL be removed and replaced by the single new line `10 PRINT "X"`

#### Scenario: REPL bare line number deletes the entire group
- **WHEN** a program contains three lines numbered `10` and the user enters bare `10` at the REPL
- **THEN** all three line `10` records SHALL be removed from the program

### Requirement: Position-based line insertion entry point
The program module SHALL expose `insert_line_at` to insert the tokenized `line_buffer` at `next_line_ptr` without deleting existing lines with the same line number.

#### Scenario: Inserting a continuation line after an existing line
- **WHEN** a caller sets `line_buffer` with line number `N` and sets `next_line_ptr` immediately after an existing line numbered `N`, then calls `insert_line_at`
- **THEN** the new line SHALL be inserted at `next_line_ptr` without removing existing lines numbered `N`

### Requirement: First-line-only line number display in LIST
When listing a program with `LIST`, the interpreter SHALL display the line number only on the first line of each consecutive line-number group; subsequent lines in the same group SHALL omit the line number and start at column 0.

#### Scenario: LIST suppresses repeated line numbers on continuation lines
- **WHEN** a program contains `10 INPUT N$`, a second line `10` with `PRINT "HELLO, ";N$`, and `20 END`, and the user runs `LIST`
- **THEN** `LIST` SHALL output:
  - `10 INPUT N$`
  - `PRINT "HELLO, ";N$`
  - `20 END`

#### Scenario: LIST with range shows first listed line's number
- **WHEN** `LIST 10,20` lists lines starting at group `10`
- **THEN** the first line of group `10` SHALL show `10`, its continuation lines SHALL omit `10`, and the first line of group `20` SHALL show `20`

#### Scenario: Single-line formatting supports optional line-number suppression
- **WHEN** a caller formats a single program line for display (e.g., `ED`)
- **THEN** the formatter SHALL support rendering the line either with its line number prefix (first line of a group) or without its line number prefix (continuation line, starting at column 0)
