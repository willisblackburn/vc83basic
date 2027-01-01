# Tasks

## 1. Token, Lexer, and Parser Updates

- [x] 1.1 Update `src/constants.m4` to replace `TOK_UNARY_MINUS` / `TOK_UNARY_NOT` with `TOK_SHL` (`$1E`) / `TOK_SHR` (`$1F`), replace `PR_UNARY_OP` with `PR_SHIFT` (`$70`), and regenerate `src/constants.inc` via `make`; verify `src/constants.inc` reflects the new tokens and precedence.
- [x] 1.2 Update `generate_lexer_data.py` (`TOK_SYMBOL` pattern `[<>][<=>]?`) and regenerate `src/lexer_data.inc`, update `src/lexer.s` (`keywords` slots `$1E`–`$1F` to `"<<"` and `">>"`), update `src/parser.s` (`pvm_expression` range count `14` -> `16`), and update `basic.ebnf`; verify lexer/parser unit tests pass with `<<` and `>>` tokenized and `< <` / `> >` rejected.

## 2. Expression Evaluation and Shift Operations

- [x] 2.1 Refactor unary `+`, `-`, and `NOT` in `src/expression.s` out of `op_stack` / `operator_vectors` into recursive primary-expression handling (`@primary`); verify existing unary expression tests (`-2^2`, `2^-3`, `--5`, `NOT 0`, `NOT A = B`, `-"A"`) still pass via `make test`.
- [x] 2.2 Add `PR_SHIFT` to `operator_precedence_table` and implement `op_shl` (`<<`) and `op_shr` (`>>`) in `src/expression.s` via `FP0e` exponent adjustment (with `floor` on `>>`, zero/overflow/underflow handling, negative shift count `ERR_OUT_OF_RANGE`, and `ERR_TYPE_MISMATCH` for strings), plus add unit tests in `tests/` and functional tests in `expect_tests/` covering shifts, precedence, associativity, edge cases, and `LIST` round-tripping; verify with `make test && make expect_test`.

## 3. Build and Size Verification

- [x] 3.1 Build all targets (`make`) and verify the `apple2` target still fits within its 8K ROM budget and all unit and `expect` tests pass (`make test && make expect_test`).
