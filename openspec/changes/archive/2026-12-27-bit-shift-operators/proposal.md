# Proposal

## Why

Working with binary protocols, sensor registers, and bitfields in VC83 BASIC (such as I2C and SPI devices) requires frequent power-of-two scaling and bitfield extraction. Without dedicated bit-shift operators, programs must resort to `INT(x / 2^n)` or `x * 2^n`, which is verbose and slow on a 6502/65C02. Adding `<<` and `>>` makes bit manipulation concise and fast by adjusting the floating-point exponent directly.

## What Changes

- Add binary left-shift (`<<`) and right-shift (`>>`) operators to VC83 BASIC expressions across all targets.
- Evict unary `-` and `NOT` from the 16-entry binary operator table (`$10`–`$1F`) and handle them directly during primary expression evaluation, freeing token slots `$1E` and `$1F` for `TOK_SHL` (`<<`) and `TOK_SHR` (`>>`) as first-class binary operators.
- Update the lexer DFA (`generate_lexer_data.py` / `src/lexer_data.inc`), `keywords` table (`src/lexer.s`), PVM expression grammar (`src/parser.s`), and expression evaluator (`src/expression.s`) to support `<<` and `>>` with dedicated shift precedence.
- Implement `<<` and `>>` via exponent adjustment on the floating-point significand, truncating fractional bits via `floor` (`INT`) on right shift.
- Add unit tests and functional (`expect`) tests for `<<`, `>>`, precedence, negative values, edge cases, `LIST` formatting, and unary operator regression coverage.

## Capabilities

### New Capabilities
- `bit-shift-operators`: Binary `<<` (left shift) and `>>` (right shift) operators, their precedence, numeric semantics, error handling, and `LIST` round-tripping.

### Modified Capabilities
- `token-encoding`: Reassign `$1E`–`$1F` in the `$10`–`$1F` operator block from unary operator pseudo-slots to binary operator tokens `<<` and `>>`.

## Impact

- Core VC83 BASIC interpreter (`submodules/vc83basic`): `generate_lexer_data.py`, `src/lexer_data.inc`, `src/constants.m4` (`src/constants.inc`), `src/lexer.s`, `src/parser.s`, `src/expression.s`, `basic.ebnf`.
- Affects all VC83 BASIC targets (including the 8K `apple2` target; evicting unary operators from `op_stack` offsets most of the code-size cost).
- No changes to the OS, hardware RTL, or existing program compatibility (all existing unary and binary operator behavior is preserved).
