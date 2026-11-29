# Proposal

## Why

Static tables (`keywords` and `error_message_table`) currently store a 1-byte entry length prefix before every entry even though each keyword already marks its final character with `EOT` (`$80`) and contains no trailing payload bytes. Parameterizing the shared name-table routines with the entry length-field byte width (`0`, `1`, or `2`) eliminates every static length byte across `keywords` and `error_message_table` while keeping a single shared implementation (`find_name`, `lookup_name`, `initialize_name_ptr`, `advance_name_ptr`), saving `64` bytes on the 8 KB-constrained `basic_apple2` target (`$1FF6` → `$1FB6`) and `118` bytes on `basic_vc83_serial` (`$2EFD` → `$2E87`).

## What Changes

- Replace the unused `string_flag` zero-page byte in `src/zeropage.m4` with `name_length_size` (`0`, `1`, or `2`), recording the byte width of the entry length prefix for the active name-table scan at zero net zero-page cost.
- Pass the entry length-field width (`0`, `1`, or `2`) in `Y` to `initialize_name_ptr` and `find_name` (and provide a `find_array` helper for `array_name_table_ptr` with `Y = 2`), while `lookup_name` sets `name_length_size = 0` directly since `Y` carries the target entry index and `lookup_name` is used exclusively on `0`-width static tables.
- Update `advance_name_ptr` in `src/name.s` to dispatch on `name_length_size`:
  - `0`: scan characters until `EOT` (`$80`) to advance `next_name_ptr`, leaving `name_ptr` at the first character.
  - `1`: treat byte 0 as an unsigned 8-bit entry length (`1..255`), removing the prior `127`-byte cap on scalar variable entries.
  - `2`: treat bytes `0..1` as a 2-byte big-endian entry length (retaining bit 7 set on byte 0 so all three table formats share a single `$00` end-of-table terminator byte).
- Remove the `.byte :+ - *` length prefix from `name_table_entry` in `src/lexer.s` and drop the now-unused leading unnamed `:` labels on `name_table_entry` / `name_table_end` lines in `src/lexer.s` and all target `.inc` files.
- Encode `error_message_table` in `src/tables.s` using `EOT`-terminated `name` entries (`0` length-prefix bytes) and update `handle_error` in `src/main.s` to print `EOT`-terminated entries directly via `name_ptr`.
- Update C unit test wrappers (`tests/c_wrappers.s`, `tests/test.h`) and unit tests (`tests/name_test.c`, `tests/string_test.c`, `tests/list_test.c`) for the parameterized signatures and `0`/`1`/`2` table formats.

## Capabilities

### New Capabilities
<!-- None: internal representation and code-size refactoring (`skip_specs: true`). -->

### Modified Capabilities
<!-- None: externally observable BASIC language behavior is unchanged (`skip_specs: true`). -->

## Impact

- **Core interpreter (`src/`)**: `src/zeropage.m4`, `src/name.s`, `src/dim.s`, `src/string.s`, `src/lexer.s`, `src/tables.s`, `src/main.s`.
- **Target extensions (`targets/`)**: `targets/sim6502/sim6502.inc`, `targets/atari/atari.inc`, `targets/ac6502/ac6502.inc`, `targets/vc83_serial/vc83_serial.inc`, `targets/apple2/apple2_lc.inc` (removing leading unnamed `:` labels on `name_table_entry` lines).
- **Tests (`tests/`)**: `tests/test.h`, `tests/c_wrappers.s`, `tests/name_test.c`, `tests/string_test.c`, `tests/list_test.c`.
- **Binary sizes (`CODE + PARSER`)**: Saves `64` bytes on `basic_apple2` and `118` bytes on `basic_vc83_serial` (`+32` B code vs. `-96` B to `-150` B static table data across targets), with `0` additional zero-page or RAM bytes.
