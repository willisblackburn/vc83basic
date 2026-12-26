# Proposal

## Why

The `vc83_serial` target has exhausted all 32 extension statement token slots (`$60`–`$7F`, ending at `TOK_UMOUNT = $7F`) because statements are hard-capped at `$7F` by `TOK_LEN = $80` and tokens are capped at `$BF` by PVM opcodes (`$C0`–`$FF`). Meanwhile, 27 function slots (`$A5`–`$BF`) and 25 non-dispatch slots (`$0A`–`$3F`) sit unused, and the unified dispatch table in `dispatch.s` already has headroom for up to 256 combined statements and functions.

## What Changes

- **BREAKING**: Reorganize the token space (`$00`–`$FF`) to unify statements and functions and expand extension capacity from 32 statements + 38 functions to **128 combined extension tokens (`$80`–`$FF`)**:
  - `$00`–`$0F`: Delimiters (`$00`–`$09`), non-printing lexer terminals (`$0A`–`$0E`, moved from `$10`–`$14`), and 1 spare (`$0F`), unconditionally padded in `keywords`.
  - `$10`–`$1F`: Operators (`$10`–`$1D`, moved from `$20`–`$2D`) and unary operator slots (`$1E`–`$1F`), unconditionally padded in `keywords`.
  - `$20`–`$3F`: Unpadded I/O channels (`$20`–`$27`) and/or platform custom syntax keywords; `$30`–`$3F` reserved/unused.
  - `$40`–`$7F`: Core statements and core functions together (55 used with trig; padded to `$80` only on targets that define extensions, so `apple2`/`apple1` pay 0 bytes of padding).
  - `$80`–`$FF`: Extension statements and extension functions mixed freely (128 slots).
- Replace `keyword_block_offsets` in `lexer.s` and `list.s` with a single mapping break at `$40` (`KEYWORD_CORE_OFFSET`), eliminating manual `KEYWORD_BLOCK_*_OFFSET` markers in platform targets.
- Unify `dispatch_statement` and `dispatch_function` in `dispatch.s` (using `bcs dispatch` instead of `bpl dispatch` to support tokens `>= $C0`), and expose a `get_dispatch_flags` helper.
- Update `list.s` to determine trailing keyword spacing from `dispatch_flags` epilog bits (`(flags & $03) == 0` for statements vs. non-zero for functions) instead of checking a hardcoded token range.
- Update the PVM `MATCH` macro in `parser.s` to emit `PVM_MATCH_RANGE, t` for tokens `>= $C0` (requiring no PVM runtime changes).
- Update all platform targets (`vc83_serial`, `ac6502`, `apple2_lc`, `atari`, `sim6502`) and C unit tests (`tests/test.h`) to use the new token assignments (also fixing `ac6502`'s stale extension function tokens).

**Backward compatibility is explicitly out of scope.** Do not preserve old token values, saved binary `.vbas` compatibility, or legacy extension macro interfaces in any way.

## Capabilities

### New Capabilities
- `token-encoding`: Token space layout, keyword-to-token mapping, unified statement/function dispatch, PVM matching for tokens up to `$FF`, and `LIST` statement-vs-function spacing.

### Modified Capabilities
<!-- No existing specs have requirement changes. -->

## Impact

- **Core interpreter**: `src/constants.m4` (and generated `constants.inc`/`constants.h`), `src/lexer.s`, `src/parser.s`, `src/dispatch.s`, `src/expression.s`, `src/list.s`.
- **Targets**: `targets/vc83_serial/vc83_serial.inc`, `targets/ac6502/ac6502.inc`, `targets/apple2/apple2_lc.inc`, `targets/atari/atari.inc`, `targets/sim6502/sim6502.inc`.
- **Tests**: `tests/test.h` (symbolic extension token defines `TOK_BYE`, `TOK_VER_S`), plus new tests covering tokens `>= $C0` and unified dispatch/listing.
- **Code size**: Net reduction of ~15–20 bytes on the 8K-constrained `apple2` target (removing `keyword_block_offsets` and `$5E`–`$5F` padding, with zero core-tail padding).
