# Tasks

## 1. Parser and Core `LIST` Execution

- [x] 1.1 Extend `pvm_list` in `src/parser.s` (under `.ifdef enable_io_channels`) to accept up to three comma-separated expressions (`LIST [expr [, expr [, expr]]]`) while keeping non-channel targets unchanged, and add parser unit tests in `tests/parser_test.c` for `LIST "FILE"`, `LIST "FILE",10`, `LIST "FILE",10,50`, `LIST F$,10,50`, and syntax rejections (`LIST #1`, `LIST "FILE",10,20,30`). Verify with `make test` in `submodules/vc83basic` once `list_open`/`list_close` stubs are linked (or immediately for `parser_test`).
- [x] 1.2 Update `exec_list` in `src/list.s` (under `.ifdef enable_io_channels`) to evaluate arguments via `evaluate_expression`, push a string filename and validate/evaluate optional numeric `start`/`end` arguments before calling `list_open` (raising `ERR: TYPE` on non-numeric line numbers, `ERR: SYNTAX` on three numeric arguments, and `ERR: IO` on `list_open`/`list_close` failure), and call `list_close` at `@done`. Keep non-channel targets on the existing `get_line_number` path.

## 2. Platform `list_open` / `list_close` Hooks and Tests

- [x] 2.1 Implement `list_file_open`, `list_open`, `list_close`, and `enable_console`/`on_reset` cleanup in `targets/sim6502/sim6502_io.s` (unconditionally closing `channel_fds[7]` if open, then opening with `O_WRONLY | O_CREAT | O_TRUNC`). Add unit tests in `tests/list_test.c` and functional tests in `expect_tests/list.exp` covering full listing, single-line and range listings, string variable/expression filenames, overwrite, empty program/empty range, reclaiming an already-open `#7`, pre-open type/syntax validation, and `LIST "file" : PRINT "DONE"` inside a program. Verify with `make test expect_test` in `submodules/vc83basic`.
- [x] 2.2 Implement `list_file_open`, `list_open`, `list_close`, and `enable_console` (preserving `A = program_state` across `jsr list_close`) / `on_reset` cleanup in `targets/vc83_serial/vc83_serial_io.s` (unconditionally calling `API_CLOSE` on Channel 7, then opening with `OPEN_CREATE`) and in `targets/atari/atari_io.s` (unconditionally closing CIO IOCB 7, then opening with mode 8). Verify with `make all` in `submodules/vc83basic` that all targets assemble cleanly and `basic_apple2` binary size is unchanged (`$207D` / 8317 bytes).

## 3. End-to-End VC83 Simulator Verification

- [x] 3.1 Rebuild the VC83 flash image and simulator (`make sim` from the workspace root) and verify end-to-end in `vc83_sim` via simulator automation (with a writable SD card image on `A:`): confirm `LIST "A:OUT.BAS"` followed by `NEW` and `SOURCE "A:OUT.BAS"` round-trips a numbered program, confirm `LIST "A:PART.BAS",20,30` exports only lines 20–30, confirm `LIST "A:OUT.BAS"` succeeds after `OPEN #7` (unconditionally closing and reusing `#7`), and confirm `LIST "A:BAD.BAS","X"` raises `ERR: TYPE` without creating `BAD.BAS`.
