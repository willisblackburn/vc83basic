# token-encoding Specification

## Purpose

Defines the VC83 BASIC single-byte token encoding, keyword-to-token mapping, unified statement/function dispatch across `$40`–`$FF`, PVM token matching up to `$FF`, and statement-vs-function spacing during `LIST`.

## Requirements

### Requirement: Unified single-byte token space layout
The interpreter SHALL organize single-byte tokens across `$00`–`$FF` as follows:
- `$00`–`$0F`: Delimiters (`$00`–`$09`), non-printing lexer terminal tags (`$0A`–`$0E` for `TOK_NON_TERMINAL`, `TOK_NUM`, `TOK_SYMBOL`, `TOK_NAME`, `TOK_STRING`), and reserved slot `$0F`.
- `$10`–`$1F`: Binary operators (`$10`–`$1D` for `+`, `-`, `*`, `/`, `^`, `&`, `=`, `<`, `>`, `<>`, `<=`, `>=`, `AND`, `OR`; `$1E`–`$1F` for `<<` and `>>`).
- `$20`–`$3F`: Optional platform-specific non-dispatch tokens (I/O channels `#0`–`#7` and custom syntax keywords), with `$30`–`$3F` reserved.
- `$40`–`$7F`: Core statements and core functions in a single contiguous dispatch range.
- `$80`–`$FF`: Target extension statements and extension functions in a single contiguous dispatch range (up to 128 combined tokens).

#### Scenario: Core statements and functions occupy $40-$7F
- **WHEN** a core statement (such as `PRINT`, `LOAD`) or core function (such as `LEN`, `ATN`) is tokenized
- **THEN** the lexer SHALL emit a single-byte token in the range `$40`–`$7F`

#### Scenario: Extension statements and functions occupy $80-$FF
- **WHEN** a target defines extension statements and/or extension functions
- **THEN** the lexer SHALL emit single-byte tokens starting at `$80`, supporting up to 128 combined extension tokens through `$FF`

#### Scenario: Targets without extensions incur no core-tail padding
- **WHEN** a target defines no extension statements or functions (such as `apple2` or `apple1`)
- **THEN** the build SHALL omit padding between the last core token and `$80`

#### Scenario: Shift operators occupy $1E-$1F
- **WHEN** `<<` or `>>` is tokenized
- **THEN** the lexer SHALL emit `$1E` (`TOK_SHL`) or `$1F` (`TOK_SHR`) respectively

### Requirement: Single-break keyword-to-token mapping
The lexer and `LIST` command SHALL map between `keywords` table indices and token values using an identity mapping for tokens below `$40` and a single constant offset break at `$40`.

#### Scenario: Non-dispatch keywords map 1:1 below $40
- **WHEN** the lexer tokenizes a delimiter, operator, I/O channel, or platform custom syntax keyword (token `< $40`), or `LIST` expands that token
- **THEN** the token value SHALL equal its index in the `keywords` table

#### Scenario: Dispatchable keywords map across the $40 break
- **WHEN** the lexer tokenizes a core or extension statement/function, or `LIST` expands a token `>= $40`
- **THEN** the mapping SHALL translate between `token` and `keyword_index` via the single offset at `$40` without per-16-entry block offset tables

### Requirement: Unified statement and function dispatch up to $FF
The interpreter SHALL dispatch both statements and functions through the unified dispatch table for any token in `$40`–`$FF`, including tokens `>= $C0`.

#### Scenario: Statement token >= $C0 executes correctly
- **WHEN** a target defines an extension statement with a token value in `$C0`–`$FF`
- **THEN** the interpreter SHALL tokenize, parse, execute, and `LIST` that statement identically to tokens below `$C0`

#### Scenario: Function token >= $C0 evaluates correctly
- **WHEN** a target defines an extension function with a token value in `$C0`–`$FF`
- **THEN** the interpreter SHALL tokenize, parse, evaluate in expressions, and `LIST` that function identically to tokens below `$C0`

### Requirement: PVM matching supports tokens >= $C0
The parser virtual machine SHALL match exact tokens and token ranges across the full `$00`–`$FF` range without colliding with PVM opcodes (`$C0`–`$FF`).

#### Scenario: Single-token PVM match for token >= $C0
- **WHEN** a PVM rule matches a single token with value `>= $C0`
- **THEN** the PVM SHALL match only that exact token value and SHALL NOT misinterpret it as a PVM opcode

### Requirement: LIST distinguishes statements from functions by dispatch metadata
When formatting a tokenized line, `LIST` SHALL emit a trailing space after statement keywords (when followed by additional tokens on the line) and SHALL NOT emit a trailing space after function keywords, regardless of whether the token is in `$40`–`$7F` or `$80`–`$FF`.

#### Scenario: LIST adds space after core and extension statements
- **WHEN** `LIST` formats a core statement (`$40`–`$7F`) or an extension statement (`$80`–`$FF`) followed by arguments such as `(1+2)` or `#1`
- **THEN** `LIST` SHALL insert a space between the statement keyword and the following token

#### Scenario: LIST omits space after core and extension functions
- **WHEN** `LIST` formats a core function (`$40`–`$7F`) or an extension function (`$80`–`$FF`) followed by `(`
- **THEN** `LIST` SHALL NOT insert a space between the function name and `(`
