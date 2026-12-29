# Tasks

## 1. Console MORE Helpers & Break Handling (`*_io.s`, `*.inc`)

- [ ] 1.1 Define `XIO_CONSOLE_MORE = $29` in the `vc83_serial` / `astra83` target `.inc` file, implement `console_set_more` (`console_more_on` / `console_more_off`) in `*_io.s` (checking `IOCB 0` open and `!is_channel_0_other` before invoking `API_XIO`), and call `console_more_off` inside `enable_console` so `T:` is never left in MORE mode on error or break.
- [ ] 1.2 Update `putch` in `*_io.s` to branch to `on_break` when `API_PUT` returns Carry set with `A = ERR_BREAK` (`$0C`), and add a 1-byte `scratch_ch7_open` flag cleared and closed in `enable_console` on unwind so aborting `DIR` or `HELP` via `ESC`/Break never leaks Channel 7.

## 2. Wire `LIST`, `DIR`, and `HELP`

- [ ] 2.1 Add zero-cost `invoke_if_defined extension_before_list` and `invoke_if_defined extension_after_list` hooks in `src/list.s` and define them in the Astra 83 `.inc` file to call `console_more_on` / `console_more_off`; verify `make test && make expect_test` pass and `basic_apple2` binary size is unchanged.
- [ ] 2.2 Wrap `exec_dir` (`*_extension.s`) and `exec_help` (`*_help.s`) with `console_more_on` / `console_more_off` and `scratch_ch7_open` tracking around Channel 7 usage; verify `make` builds the Astra 83 target cleanly.

## 3. End-to-End Verification

- [ ] 3.1 Verify in `vc83_sim` (with `vc83os` `console-more-mode` applied) that long `LIST`, `DIR`, and `HELP` outputs pause with `Press space to continue` on `T:`, advance by page (`Space`) and line (`Enter`), abort cleanly on `ESC` without `ERR: IO ERROR` or leaked Channel 7, leave `T:` MORE mode disabled afterward, and do not pause when channel 0 is `U:`.
