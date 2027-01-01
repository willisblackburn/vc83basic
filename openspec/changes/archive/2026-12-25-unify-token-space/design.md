# Design

## Context

See [proposal.md](./proposal.md) for motivation. Currently `vc83_serial` has exhausted all 32 extension statement tokens (`$60`–`$7F`) while 27 function tokens (`$A5`–`$BF`) and 25 non-dispatch slots (`$0A`–`$3F`) are unused, and `$C0`–`$FF` are excluded from single-byte token matching by `MATCH`'s `.assert t < $C0`. At the same time, the `apple2` build must fit within 8K ROM.

## Goals / Non-Goals

**Goals:**
- Expand extension token capacity on `vc83_serial` (and all targets) to 128 combined statement/function tokens (`$80`–`$FF`) with stable `$80+` extension IDs across future core additions.
- Keep all tokens single-byte and preserve (or reduce) code size on the 8K `apple2` build.
- Eliminate `keyword_block_offsets` and manual `KEYWORD_BLOCK_*_OFFSET` markers in target `.inc` files.

**Non-Goals:**
- Two-byte / prefixed escape tokens (unnecessary once `$80`–`$FF` provides 128 extension slots).
- Binary compatibility with previously saved `.vbas` files created under the old token numbering.
- Changing PVM bytecode opcodes or runtime interpreter loop.

## Decisions

### 1. Token Map Reorganization

```text
Range      Contents                                  Empty keyword pads
---------+-----------------------------------------+--------------------
$00-$0F    Delimiters ($00-$09)                      6 entries (12 B)
           Terminals ($0A-$0E): NON_TERMINAL, NUM,
           SYMBOL, NAME, STRING; spare ($0F)
$10-$1F    Operators ($10-$1D), unary ($1E-$1F)      2 entries ( 4 B)
$20-$3F    Unpadded I/O channels ($20-$27) and/or    0 (omitted if unused)
           custom syntax keywords; $30-$3F reserved
=========  <-- single mapping break at $40 (KEYWORD_CORE_OFFSET) -->  =========
$40-$7F    Core statements ($40-$5D) + core funcs    0 on apple2/apple1
           ($5E-$76 w/ trig); padded to $7F ONLY     9 entries (18 B) on
           when target defines extensions            targets w/ extensions
$80-$FF    Extension statements & functions          0 (up to 128 slots)
```

- **Why move `$10`–`$14` into `$0A`–`$0E` and operators to `$10`–`$1F`?** `$0A`–`$0F` had to be padded anyway to align operators on a 16-byte boundary (`expression.s` uses `and #$F0; cmp #TOK_ADD`). Moving the 5 non-printing terminals into `$0A`–`$0E` collapses two sparse blocks into one and frees `$20`–`$3F` for unpadded channels/custom keywords.
- **Why pad core to `$80` only when extensions are defined?** Targets with extensions get stable `$80+` token numbers immune to future core additions in `$40`–`$7F`, while `apple2` and `apple1` (no extensions) pay 0 bytes of padding in `keywords`, `dispatch_vectors_l`/`h`, and `dispatch_flags`.
- **Alternatives considered**:
  - *Escape/prefix token (`[TOK_EXT, sub]`) *: Unbounded space, but requires 2-byte token buffering in `next_token`/`run_pvm_next_token`, extra `list.s` and `dispatch.s` handling, and larger tokenized lines.
  - *Shifting `TOK_LEN` to `$90`*: Only adds 16 statement slots and leaves function/statement split rigid.

### 2. Single Mapping Break at `$40` (Replacing `keyword_block_offsets`)

- Below `$40`, `keywords` has 8 unconditional empty entries (`$0A`–`$0F`, `$1E`–`$1F`, 16 bytes total) followed by any enabled `$20+` channels/custom keywords with no trailing padding. Thus `token == name_index` for all `< $40`.
- At `TOK_PRINT` (`$40`), `KEYWORD_CORE_OFFSET = keyword_counter` marks the sole break:
  - `lexer.s`: if `name_index >= KEYWORD_CORE_OFFSET`, `token = name_index + ($40 - KEYWORD_CORE_OFFSET)`.
  - `list.s`: if `token >= $40`, `name_index = token - ($40 - KEYWORD_CORE_OFFSET)`.
- Replaces 47 bytes (`keyword_block_offsets` table + `lexer.s` loop + `list.s` shift/mask) with ~16 bytes of code + 16 bytes of padding = **~15 bytes net savings**.

### 3. Unified Dispatch & `get_dispatch_flags` Helper

- In `dispatch.s`:
  - `dispatch_statement`: `sec; sbc #TOK_PRINT; bcs dispatch` (replacing `bpl dispatch` so indices `128..191`, i.e., tokens `$C0`–`$FF`, branch unconditionally with the same 2-byte instruction).
  - `dispatch_function`: `sbc #TOK_PRINT` (C is already set from `cmp #TOK_NAME` in `expression.s`, since `TOK_NAME = $0D < $40`) and fall directly into `dispatch`.
  - Factor the `dispatch_flags` nybble lookup (`cpx #16` / `lsr A` / `lda dispatch_flags-8,y`) into a `get_dispatch_flags` helper callable from both `dispatch.s` and `list.s`.
  - Keep the 16 zero-flag core statements (`PRINT`..`DATA`) at `$40`–`$4F` so the `cpx #16` flag-table omission optimization remains valid.
- In `list.s`:
  - After `expand_tokenized_name` (which returns with C=1), `lda C; sbc #TOK_PRINT; bcc @skip_statement_space` skips tokens `< $40`.
  - Call `get_dispatch_flags` and test `and #$03`: every statement has `EPILOG_NONE` (`0`) and every function has `EPILOG_PUSH_*` (`1..3`). If zero, emit trailing space when not at EOL.
- Target extension macros:
  - Combine `extension_statement_keywords`/`extension_function_keywords` into `extension_keywords` (and likewise `extension_vectors_l`, `extension_vectors_h`, `extension_flags`) so targets can mix statements and functions freely in `$80`–`$FF` with at most one even-count padding entry at the end. Keep `extension_pvm_statements` and `extension_pvm_functions` separate since PVM dispatches them from `pvm_statement` and `pvm_primary_expression`.

### 4. PVM Matching for Tokens `>= $C0`

- `match_token` in `parser.s` already implements `PVM_MATCH_RANGE` (`$C0 | (count - 1)`, `min_token`) for any 8-bit `min_token` up to `$FF` (`A = C - min_token <= count - 1`).
- Update the `MATCH t` macro to emit `.byte t` when `t < $C0` and `.byte PVM_MATCH_RANGE, t` (`count = 1`) when `t >= $C0`.
- `BRANCH_IF`, `GUARD`, `BRANCH_IF_RANGE`, and `GUARD_RANGE` automatically inherit support for `$C0`–`$FF` with zero PVM runtime code changes.

## Risks / Trade-offs

- **8-bit `keywords` index limit (`name_index` <= 255)** → With 32 slots in `$00`–`$1F`, up to 16 in `$20`–`$2F`, and 192 in `$40`–`$FF`, the maximum possible `keywords` count is 240, safely under 255. Add a `.assert keyword_counter < 256, error` guard in `lexer.s`.
- **PVM 10-bit branch offset limit (+/-512 bytes)** → Adding many extension statements/functions in the future can push `pvm_statement` or `pvm_primary_expression` branches past 511 bytes; existing `.assert` in `write_opcode_address` will catch this immediately at assembly time.
- **Even-count nybble alignment in `dispatch_flags`** → Core has 55 entries with trig (`$40`–`$76`), 51 without trig (`$40`–`$72`). When extensions are defined, padding core to `$80` (64 entries, even) automatically satisfies even alignment; when no extensions are defined (`apple2`/`apple1`), core needs 1 padding entry only if odd (51 + 1 = 52, 2.5 bytes -> 1 byte in `dispatch_flags`, or `.assert` handles `(dispatch_count - 16 + 1) / 2`).
- **Saved `.vbas` files** → Token byte values change; existing tokenized files must be re-saved from source.
