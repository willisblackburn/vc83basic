# Proposal

## Why

VC83 BASIC currently has no way to export a program as plain text: `SAVE` writes tokenized binary (`VBAS`), and `LIST` only prints to the console. Adding filename support to `LIST` (`LIST "filename" [, start [, end]]`) provides the direct output counterpart to `SOURCE "filename"` (and mirrors Atari BASIC's `LIST "D:FILE"`), enabling users to save human-readable program listings or subsets of lines to files or output devices in a single command.

## What Changes

- Extend `pvm_list` in `src/parser.s` (under `.ifdef enable_io_channels`) to allow up to three comma-separated expressions (`LIST [filename$ [, start [, end]]]`).
- Extend `exec_list` in `src/list.s` (under `.ifdef enable_io_channels`) to evaluate its arguments via `evaluate_expression`:
  - When the first argument evaluates to a string, validate/evaluate any optional `start` and `end` numeric line-number arguments first, then open the destination file via a platform `list_open` hook on Channel 7, emit the listed lines through the existing `print_buffer`/`newline` pipeline, and close the file via `list_close`.
  - When the first argument evaluates to a number, list to the console as before and reject a third argument with `ERR: SYNTAX`.
- Implement `list_open` and `list_close` (plus error/Break cleanup in `enable_console`) on the channel-enabled targets (`targets/vc83_serial/vc83_serial_io.s`, `targets/sim6502/sim6502_io.s`, and `targets/atari/atari_io.s`), unconditionally closing Channel 7 before opening the destination with create/overwrite semantics (`OPEN_CREATE`), matching `SOURCE`.
- Add unit tests (`tests/parser_test.c`, `tests/list_test.c`), functional expect tests (`expect_tests/list.exp`), and end-to-end `vc83_sim` verification.

## Capabilities

### New Capabilities
- `list-to-file`: Writing plain-text program listings (whole program or line range) to a file or device specified by a string expression via `LIST filename$ [, start [, end]]` on channel-enabled targets.

### Modified Capabilities
<!-- None -->

## Impact

- Core parser and list executor (`src/parser.s`, `src/list.s`), gated behind `.ifdef enable_io_channels` so non-channel targets (`apple1`, `apple2`, `apple2_lc`, `ac6502`) have zero binary size increase.
- Platform I/O modules for `enable_io_channels` targets (`targets/vc83_serial/vc83_serial_io.s`, `targets/sim6502/sim6502_io.s`, `targets/atari/atari_io.s`).
- Existing `LIST`, `LIST start`, `LIST start, end`, and duplicate-line-number formatting behavior remain unchanged.
