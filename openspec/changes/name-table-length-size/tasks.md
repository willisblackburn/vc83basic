# Tasks

## 1. Parameterize Name-Table Widths, Drop Static Lengths, and Update Unit Tests

- [ ] 1.1 Replace `byte(string_flag)` with `byte(name_length_size)` in `src/zeropage.m4`, update `initialize_name_ptr`, `find_name`, `lookup_name`, and `advance_name_ptr` (plus `find_array`) in `src/name.s` for `0`/`1`/`2` length-field widths, and pass the appropriate width at variable/array call sites in `src/name.s`, `src/dim.s`, and `src/string.s`; verify `src/zeropage.s` and `src/zeropage.h` regenerate without errors.
- [ ] 1.2 Remove `.byte :+ - *` from `name_table_entry` and pass `ldy #0` to `find_name` in `src/lexer.s`, strip unused unnamed `:` labels from `name_table_entry`/`name_table_end` lines in `src/lexer.s` and `targets/{sim6502/sim6502,atari/atari,ac6502/ac6502,vc83_serial/vc83_serial,apple2/apple2_lc}.inc`, convert `error_message_table` in `src/tables.s` to `name` entries, and update `handle_error` in `src/main.s` to print `EOT`-terminated entries; verify `make all` succeeds for every target and reduces `basic_apple2` and `basic_vc83_serial` code sizes as expected.
- [ ] 1.3 Update `find_name` and `initialize_name_ptr` C wrappers and prototypes in `tests/c_wrappers.s` and `tests/test.h`, remove `string_flag` in `tests/list_test.c`, and update `tests/name_test.c` and `tests/string_test.c` to exercise `0`-, `1`- (including `>127`-byte entries), and `2`-byte name tables; verify all C unit tests pass with `make test`.

## 2. End-to-End Integration Verification

- [ ] 2.1 Run `make expect_test` to verify keyword tokenization, `LIST` keyword expansion, scalar/array variable operations, string compaction, and error-message printing end to end across the interpreter test suite.
