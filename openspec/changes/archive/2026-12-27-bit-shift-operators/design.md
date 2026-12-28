# Design

## Context

See `proposal.md` for motivation.

In VC83 BASIC's expression evaluator (`src/expression.s`), each pending operator on `op_stack` is packed into a single byte: the high nibble holds precedence (`$00`..`$F0`) and the low nibble holds the operator vector index (`0..15`). All 16 operator vector slots (`$10`–`$1F`) are currently occupied:
- `$10`–`$1D`: 14 binary operators (`+`, `-`, `*`, `/`, `^`, `&`, `=`, `<`, `>`, `<>`, `<=`, `>=`, `AND`, `OR`).
- `$1E`–`$1F`: 2 pseudo-tokens (`TOK_UNARY_MINUS`, `TOK_UNARY_NOT`) that are never emitted by the lexer, have empty padding entries in `keywords` (`src/lexer.s`), and exist only so unary `-` and `NOT` can ride on `op_stack` with `PR_UNARY_OP = $F0`.

Meanwhile, the lexer DFA (`generate_lexer_data.py` -> `src/lexer_data.inc`) uses `[<>][>=]?` for relational symbols, which collapses `<` and `>` into a single state (`state_8`) transitioning on `=` and `>`. That already matches `>>` as a single unrecognized `TOK_SYMBOL`, while `<<` lexes as two `TOK_LT` tokens.

## Goals / Non-Goals

**Goals:**
- Support `<<` and `>>` as standard binary operators with minimal code-size growth (preserving the 8K `apple2` build budget).
- Implement shifts directly via floating-point exponent adjustment (`FP0e`) rather than floating-point multiply/divide.
- Preserve exact existing semantics for all unary and binary operators, including `LIST` output.

**Non-Goals:**
- Changing `AND`, `OR`, or `HEX$` from 16-bit to 32-bit.
- Adding bitwise `XOR` or unsigned logical right shift (`>>>`).
- Changing unary operator precedence relative to `^` or `=`.

## Decisions

### Decision 1: Evict unary operators from `$10`–`$1F` instead of special-casing paired `<`/`>`

**Choice:** Remove `TOK_UNARY_MINUS`, `TOK_UNARY_NOT`, and `PR_UNARY_OP` from the `op_stack` / `operator_vectors` scheme, evaluate unary `+`, `-`, and `NOT` directly in the primary expression evaluator via recursive call, and assign `$1E` (`TOK_SHL`) and `$1F` (`TOK_SHR`) to `<<` and `>>` as first-class binary operators.

**Why this beats special-casing `<<`/`>>` as paired `TOK_LT`/`TOK_GT`:**
1. **Grammatically natural:** Unary operators are already part of `primary_expression` in `basic.ebnf` and `pvm_primary_expression` in `src/parser.s`. Because `PR_UNARY_OP` (`$F0`) was already strictly higher than every binary operator (`$40`–`$C0`), evaluating unary `-` and `NOT` by recursively calling `@primary` before returning to the binary operator loop produces identical parse trees and results for every expression (including `-2^2`, `2^-3`, `--5`, `NOT NOT X`, `-(A+B)`, and `NOT A = B`).
2. **Smaller and simpler across every layer:**
   - **Lexer (`generate_lexer_data.py`):** Changing `[<>][>=]?` to `[<>][<=>]?` keeps `state_8` as a single DFA state (changing `'$3D', $02` to `'$3C', $03` — **0 bytes** added to `lexer_data.inc`). The spurious `><` combination fails `find_name` in `keywords` and raises `ERR_SYNTAX_ERROR` just as `>>` did previously.
   - **Keywords (`src/lexer.s`):** Replaces the 2 empty padding entries at `$1E`–`$1F` with `name_table_entry "<<"` and `name_table_entry ">>"` (+6 bytes).
   - **Parser (`src/parser.s`):** `pvm_expression` changes `BRANCH_IF_RANGE TOK_ADD, 14, pvm_expression` to `16` (**0 bytes**).
   - **LIST (`src/list.s`):** No changes (**0 bytes**); `<<` and `>>` expand directly from `keywords`.
   - **Evaluator (`src/expression.s`):** `operator_precedence_table` gains 1 byte (`PR_SHIFT` at index 7, matching `($1E & $0F) >> 1 = 7`). Removing `@unary_operator` and `PR_UNARY_OP` offsets the small recursive calls for unary `-` and `NOT` in `@primary`.
3. **Clean lexical boundaries:** Because `<<` and `>>` are single tokens, whitespace-separated `A < < B` or `A > > B` is properly rejected as a syntax error.

**Alternative considered (special-casing paired `TOK_LT`/`TOK_GT`):**
- Requires splitting `>` from `<` in `generate_lexer_data.py` (adds a DFA state), adding special-case branches in `pvm_expression` (~10–15 bytes), peeking ahead in `evaluate_expression` to recognize repeated `TOK_LT`/`TOK_GT`, and encoding a bit-4 flag in the precedence nibble so `@dispatch`/`op_lt`/`op_gt` can distinguish shifts from comparisons (~20–30 bytes). It would also accept `A < < B` with intervening whitespace as `A << B`. Rejected as larger, more complex, and more fragile.

### Decision 2: Operator precedence `PR_SHIFT = $70`

**Choice:** Define `PR_SHIFT = $70`, placing `<<` and `>>` strictly below `PR_ADD` (`$80`) and strictly above `PR_RELATIONAL` (`$60`), matching C/Python/JavaScript.

**Rationale:**
- `A + B << 2` evaluates as `(A + B) << 2`.
- `X >> 4 = 3` evaluates as `(X >> 4) = 3`.
- `X >> 4 AND $0F` evaluates as `(X >> 4) AND $0F`.
- Left-associative automatically via `process_operators` (`cmp min_precedence; bcc @done`).

### Decision 3: Unified shift implementation via signed `FP0e` adjustment + `floor`

**Choice:**
- `op_shr` negates the right operand (`jsr fneg`) and falls straight through into `op_shl` (mirroring how `op_sub` calls `fneg` and uses `fadd`). Thus negative shift counts naturally reverse shift direction (`x << -n` = `x >> n`, `x >> -n` = `x << n`).
- `op_shl` validates the right operand is numeric (`require_number`), converts it to a signed 16-bit integer `DE` (`truncate_fp_to_int`), and pops the left operand into `FP0` (`pop_fp0`, verifying numeric).
- If `FP0e == 0` (left operand is `0`), return `0` immediately.
- Add 16-bit signed `DE` to `(0, FP0e)`:
  - Negative high byte (`A < 0`) or zero result exponent (`A == 0, FP0e == 0`): underflow — return `0` for positive `FP0s`, `-1` for negative `FP0s` (arithmetic right shift).
  - Positive high byte (`A > 0`): overflow — raise `ERR_OUT_OF_RANGE`.
  - Valid exponent (`1..255`): store `FP0e` and `jmp floor` (which floors fractional bits on right shifts and is harmless for integer left shifts).

**Alternative considered (exponent-only `>>` without `floor`):**
- Subtracting `n` from `FP0e` alone produces `5 >> 1 = 2.5` instead of `2`, breaking bitfield extraction (`B3 >> 1`) unless the user wraps every shift in `INT(...)`. Calling `floor` costs one `jmp` (3 bytes) and gives standard integer right-shift semantics.

## Risks / Trade-offs

- **Hardware stack depth for chained unary operators** → Evaluating unary `-` and `NOT` via `jsr @primary` uses 2 bytes of 6502 hardware stack per chained unary operator instead of 1 byte on `op_stack`. Realistic expressions chain at most 1–2 unary operators; `op_stack` was already bounded to 16 entries.
- **8K `apple2` target code size** → Evicting unary ops from `op_stack` and reusing `floor` keeps the net size increase very small (~30–40 bytes). Verify `apple2` still fits within 8K during `make`.
- **Order of operand evaluation / stack discipline** → Follow the existing `op_div` / `op_and` pattern (`call_binary_operator` pops left operand pointer in `AY` while right operand is in `FP0`), ensuring `TYPE_STRING` on either side raises `ERR_TYPE_MISMATCH`.
