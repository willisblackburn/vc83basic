# Spec Delta

## MODIFIED Requirements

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
