# error-line-token Specification

## Purpose

Introduces a core `ERR` (`TOK_ERR`) statement token so unparseable source lines can be stored safely in BASIC program memory, listed visibly, and rejected at runtime, alongside a non-raising `parse_line` entry point for editors.

## Requirements

### Requirement: ERR statement token stores raw unparsed text
The interpreter SHALL provide a core statement token `TOK_ERR` (keyword `ERR`) in the `$40`–`$7F` core dispatch range that slurps the remainder of the line as raw ASCII text (matching `REM` and `DATA`).

#### Scenario: Parsing an ERR statement preserves raw text
- **WHEN** the parser tokenizes `10 ERR PRNT X`
- **THEN** it SHALL emit `TOK_ERR` followed by the raw text `PRNT X` through `TOK_EOL` without raising a syntax error

#### Scenario: LIST formats a TOK_ERR line with ERR prefix
- **WHEN** `LIST` formats a line containing `TOK_ERR` and raw text `PRNT X`
- **THEN** it SHALL output `<line_number> ERR PRNT X` (or `ERR PRNT X` on a continuation line), preserving the raw text verbatim

#### Scenario: Executing a TOK_ERR line raises a syntax error
- **WHEN** `RUN` reaches a line containing `TOK_ERR`
- **THEN** execution SHALL halt with `ERR: SYNTAX AT <line_number>`

#### Scenario: Saving and loading preserves TOK_ERR lines
- **WHEN** a program containing a `TOK_ERR` line is saved with `SAVE` and reloaded with `LOAD`
- **THEN** the `TOK_ERR` line and its raw text SHALL round-trip intact

### Requirement: Non-raising parse entry point
The parser SHALL provide an entry point (`try_parse_line`) that attempts to parse `buffer` into `line_buffer` and returns error status via the carry flag instead of unwinding the stack to `on_raise`, while the REPL (`parse_line`) continues to raise errors directly.

#### Scenario: Valid line returns carry clear
- **WHEN** `try_parse_line` parses a syntactically valid line in `buffer`
- **THEN** it SHALL populate `line_buffer` and return with Carry clear

#### Scenario: Syntax or line-too-long error returns carry set without unwinding stack
- **WHEN** `try_parse_line` encounters a syntax error or line-length overflow in `buffer`
- **THEN** it SHALL return cleanly to its caller with Carry set and the error code in `A`, preserving any parsed line number (or `$FFFF` if absent) in `line_buffer+Line::number`

#### Scenario: REPL still rejects syntax errors immediately
- **WHEN** a user enters a syntactically invalid line at the REPL
- **THEN** the REPL SHALL report the error (`ERR: SYNTAX` / `ERR: TOO LONG`) and SHALL NOT store a `TOK_ERR` line in program memory
