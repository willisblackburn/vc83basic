# Tasks

## 1. Core Token Constants and Mapping

- [x] 1.1 Reassign token constants in `src/constants.m4` (`$0A`–`$0E` terminals, `$10`–`$1F` operators, `$20`–`$27` channels, `$40`–`$76` core statements + core functions) and regenerate `src/constants.inc` and `src/constants.h` via `make` (verify generated constants match the new layout).
- [x] 1.2 Update `src/lexer.s` to pad `$0A`–`$0F` (6 empty entries) and `$1E`–`$1F` (2 empty entries), leave `$20`–`$3F` unpadded, pad core `$77`–`$7F` only when `extension_keywords` is defined, remove `keyword_block_offsets`, implement the single `$40` (`KEYWORD_CORE_OFFSET`) mapping break, and add `.assert keyword_counter < 256, error` (verify `src/lexer.s` assembles cleanly).
- [x] 1.3 Update `src/expression.s` to change `.assert TOK_ADD = $20` to `.assert TOK_ADD = $10` and remove `.assert TOK_LEN = $80` (verify `src/expression.s` assembles cleanly).

## 2. Unified Dispatch, Listing, and PVM Matching

- [x] 2.1 Update `src/dispatch.s` to unify `dispatch_statement` and `dispatch_function` (`sbc #TOK_PRINT`, `bcs dispatch` instead of `bpl dispatch`), extract a shared `get_dispatch_flags` helper, remove `$5E`–`$5F` core statement padding, place core functions immediately after core statements, and pad core dispatch tables to `$80` only when `extension_vectors_l` is defined (verify `src/dispatch.s` assembles cleanly and `.assert` checks pass).
- [x] 2.2 Update `src/list.s` to replace `keyword_block_offsets` with the single `$40` (`KEYWORD_CORE_OFFSET`) mapping break and determine trailing keyword space via `get_dispatch_flags` (`(flags & $03) == 0`) instead of `cmp #64` (verify `src/list.s` assembles cleanly).
- [x] 2.3 Update the `MATCH` macro in `src/parser.s` to emit `.byte PVM_MATCH_RANGE, t` when `t >= $C0` and `.byte t` when `t < $C0` (verify `src/parser.s` assembles cleanly).

## 3. Target Extensions and Tests

- [x] 3.1 Update `targets/vc83_serial/vc83_serial.inc` to consolidate extension macros (`extension_keywords`, `extension_vectors_l`, `extension_vectors_h`, `extension_flags`), renumber extension tokens sequentially starting at `$80`, and remove `KEYWORD_BLOCK_7_OFFSET` / `KEYWORD_BLOCK_A_OFFSET` (verify `make build/basic_vc83_serial` succeeds).
- [x] 3.2 Update `targets/sim6502/sim6502.inc`, `targets/atari/atari.inc`, `targets/apple2/apple2_lc.inc` (`TOK_AT = $20`), and `targets/ac6502/ac6502.inc` (fixing stale `TOK_JOY`/`TOK_NVRAM_F`) to use the unified `$80+` extension macros and token numbering (verify all targets build with `make` and `apple2` remains within 8K).
- [x] 3.3 Update `tests/test.h` (`TOK_BYE`, `TOK_VER_S`) and add unit tests in `tests/lexer_test.c`, `tests/parser_test.c`, and `tests/list_test.c` verifying unified core/extension token mapping, `LIST` statement-vs-function spacing, and PVM/dispatch handling for tokens `>= $C0` (verify `make test && make expect_test` passes).

## 4. Full Verification

- [x] 4.1 Run `make clean && make && make test && make expect_test` in `submodules/vc83basic` and verify all targets build cleanly, `apple2` code size stays under 8K, and all unit and expect tests pass.
