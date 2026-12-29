# Tasks

## 1. Startup Banner & `HELP` Statement Plumbing

- [ ] 1.1 Add target-gated startup banner hint line (`Type 'HELP' for commands.`) in `src/init.s` (`ONCE` segment) for the `vc83_serial` / `astra83` target only; verify `make` builds all targets cleanly and `basic_apple2` binary size is unchanged (`make test && make expect_test`).
- [ ] 1.2 Register `TOK_HELP` (`HELP`) in the target extension tables (`vc83_serial.inc` / `astra83.inc`, maintaining even extension keyword count) using `BRANCH_IF TOK_HELP, pvm_rem` (`PVM_SLURP`) and `PROLOG_NONE | EPILOG_NONE`, and add a new target-only help module (`vc83_help.s` / `astra83_help.s`) included from the target top-level `.s` file; verify `make build/basic_vc83_serial` (or `build/basic_astra83`) assembles cleanly.

## 2. `B:HELP.IDX` Lookup & Command-Line `HELP`

- [ ] 2.1 Implement topic normalization (trim spaces, strip optional outer quotes, uppercase `a..z`, default empty to `"INDEX"`), Channel 7 availability check (`$02E0`), and sequential `B:HELP.IDX` scanner validating the `"HLP\x01"` header and extracting `(offset[3], length[2], lines[1])`.
- [ ] 2.2 Implement `exec_help` streaming `length` bytes from `B:HELP.TXT` via `XIO_SEEK` (`$01`) on Channel 7 through `putch` to channel 0, or printing `NO HELP FOR '<NAME>'` without raising an error when not found (and raising `ERR_IO_ERROR` if Channel 7 is busy or files are missing); verify via simulator automation (`vc83_sim`) on `T:` for `HELP`, `HELP PLOT`, `HELP LEFT$`, `HELP ?`, `HELP VCGA`, `HELP M:`, and `HELP NOPE`.

## 3. Context-Sensitive Resolver (`resolve_help_context`)

- [ ] 3.1 Implement `resolve_help_context` using `next_token` up to `cursor_pos`, `get_dispatch_flags` (`flags & $03`) for statement vs. function classification, a 16-entry parenthesis/function stack, `:` reset, `REM`/`DATA`/`ERR` early stop, and `TOK_NON_TERMINAL` stall guard, plus `keywords` token-to-name lookup matching `list.s`; verify mid-word cursor, closed vs. nested functions, trailing function before `(`, `:`, `REM`, unclosed strings, prior syntax errors, and blank/no-keyword lines.

## 4. Interactive `T:` REPL `F1` Loop, `ED` Hook, and 64x14 Layer 0 Pop-up

- [ ] 4.1 Implement the scrollable 64x14 VCGA Layer 0 pop-up viewer (`X = 168`, `Y = 16` if Sprite 31 Y `$D1FA/$D1FB >= 240` else `Y = 248`, `BASE = $FA00`, `STRIDE = 64`, `ATTR = $7B`, `STRETCH = $04`, `COLOR_SHIFT = 1`), streaming visible lines from `B:HELP.TXT` via bus accelerator into `$80:FA00..FD7F`, polling keyboard FIFO + `break_flag` directly (avoiding Sprite 31 bleed-through), handling `Up`/`Down`/`Shift+Up`/`Shift+Down`/`Space` scrolling and `ESC`/`F1`/Break dismiss (`$D00C = 0`).
- [ ] 4.2 Add the interactive `T:` REPL key loop in `*_io.s` (`readline` when `channel == 0`, `default_channel == 0`, `T:`, and not running, keeping `API_READLINE` for `U:`, files, `SOURCE`, and `INPUT`) and add the `F1` (`$80`) branch in `ED` (`vc83_editor.s`), both invoking `help_at_cursor` (silent no-op when no keyword is resolved or Channel 7 is open).
- [ ] 4.3 Verify end-to-end in `vc83_sim` with compiled `B:HELP.TXT`/`B:HELP.IDX`: `F1` mid-word and after closed functions in both REPL and `ED`, top/bottom cursor-avoiding placement, scrolling a multi-page entry, clean Layer 2 restoration on `ESC`/`F1`, no-op on blank line, and `HELP` over serial `U:`.
