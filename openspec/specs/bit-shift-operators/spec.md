# bit-shift-operators Specification

## Purpose

Adds binary bit-shift operators (`<<` and `>>`) to VC83 BASIC expressions for fast power-of-two scaling and bitfield manipulation using floating-point exponent adjustment.

## Requirements

### Requirement: Left-shift operator (`<<`)
The interpreter SHALL support the binary left-shift operator `<<` in numeric expressions, shifting the left operand by the integer value of the right operand via floating-point exponent addition (`x * 2^n`).

#### Scenario: Shift positive integer left
- **WHEN** the expression `1 << 8` is evaluated
- **THEN** the result SHALL be `256`

#### Scenario: Shift negative value left
- **WHEN** the expression `-3 << 2` is evaluated
- **THEN** the result SHALL be `-12`

#### Scenario: Shift zero left
- **WHEN** the expression `0 << 10` is evaluated
- **THEN** the result SHALL be `0`

#### Scenario: Shift left by zero
- **WHEN** the expression `42 << 0` is evaluated
- **THEN** the result SHALL be `42`

#### Scenario: Left-shift overflow
- **WHEN** `x << n` would exceed the maximum representable floating-point exponent (for non-zero `x`)
- **THEN** the interpreter SHALL raise `ERR_OUT_OF_RANGE`

### Requirement: Right-shift operator (`>>`)
The interpreter SHALL support the binary right-shift operator `>>` in numeric expressions, shifting the left operand right by the integer value of the right operand via floating-point exponent subtraction followed by floor truncation (`INT(x / 2^n)`).

#### Scenario: Shift positive integer right with truncation
- **WHEN** the expression `5 >> 1` is evaluated
- **THEN** the result SHALL be `2`

#### Scenario: Arithmetic right shift of negative integer
- **WHEN** the expression `-5 >> 1` is evaluated
- **THEN** the result SHALL be `-3`

#### Scenario: Shift zero right
- **WHEN** the expression `0 >> 5` is evaluated
- **THEN** the result SHALL be `0`

#### Scenario: Large right shift underflows to 0 or -1
- **WHEN** `100 >> 200` is evaluated
- **THEN** the result SHALL be `0`
- **AND** when `-100 >> 200` is evaluated
- **THEN** the result SHALL be `-1`

### Requirement: Shift operand validation and negative shift counts
Both operands of `<<` and `>>` SHALL be numeric. A negative shift count SHALL shift in the opposite direction (`x << -n` equals `x >> n`, and `x >> -n` equals `x << n`).

#### Scenario: String operand raises type mismatch
- **WHEN** `"A" << 1` or `1 >> "A"` is evaluated
- **THEN** the interpreter SHALL raise `ERR_TYPE_MISMATCH`

#### Scenario: Negative shift count reverses shift direction
- **WHEN** `8 << -1` is evaluated
- **THEN** the result SHALL be `4`
- **AND** when `1 >> -3` is evaluated
- **THEN** the result SHALL be `8`

### Requirement: Shift operator precedence and associativity
The `<<` and `>>` operators SHALL be left-associative and SHALL have precedence strictly lower than `+` and `-`, and strictly higher than relational operators (`=`, `<`, `>`, `<>`, `<=`, `>=`) and bitwise/logical operators (`AND`, `OR`).

#### Scenario: Addition binds tighter than shift
- **WHEN** `1 + 2 << 3` is evaluated
- **THEN** it SHALL evaluate as `(1 + 2) << 3` = `24`

#### Scenario: Shift binds tighter than relational and bitwise operators
- **WHEN** `16 >> 2 = 4` is evaluated
- **THEN** it SHALL evaluate as `(16 >> 2) = 4` = `1`
- **AND** when `$F5 >> 4 AND $0F` is evaluated
- **THEN** it SHALL evaluate as `($F5 >> 4) AND $0F` = `15`

#### Scenario: Left associativity of chained shifts
- **WHEN** `16 >> 1 >> 1` is evaluated
- **THEN** it SHALL evaluate as `(16 >> 1) >> 1` = `4`

### Requirement: Lexical tokenization and LIST formatting
The lexer SHALL tokenize `<<` and `>>` as single operator tokens (rejecting whitespace between `<` and `<` or `>` and `>` as a syntax error), and `LIST` SHALL print them as `<<` and `>>`.

#### Scenario: Whitespace-separated angle brackets are a syntax error
- **WHEN** a line containing `PRINT 1 < < 2` or `PRINT 8 > > 1` is parsed
- **THEN** the parser SHALL raise `ERR_SYNTAX_ERROR`

#### Scenario: LIST preserves shift operators
- **WHEN** `10 A=B<<2:C=D>>1` is entered and `LIST` is executed
- **THEN** `LIST` SHALL output `<<` and `>>` without inserting spaces between the paired angle brackets

### Requirement: Unary operator semantics preserved
Unary `-`, unary `+`, and unary `NOT` SHALL preserve their existing precedence (binding tighter than all binary operators, including `^`, `<<`, and `>>`) and behavior after removal from the binary operator table.

#### Scenario: Unary minus with exponentiation and shifts
- **WHEN** `2^-3` is evaluated
- **THEN** it SHALL evaluate as `2^(-3)` = `0.125`
- **AND** when `-2^2` is evaluated
- **THEN** it SHALL parse as `(-2)^2` (raising `ERR_OUT_OF_RANGE` from negative base in `fpow`, rather than `-(2^2)` = `-4`)
- **AND** when `-8 >> 1` is evaluated
- **THEN** it SHALL evaluate as `(-8) >> 1` = `-4`
- **AND** when `1 << -(-2)` is evaluated
- **THEN** it SHALL evaluate as `1 << 2` = `4`
