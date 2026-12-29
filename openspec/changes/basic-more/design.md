# Design: Astra 83 BASIC Integration with `T:` MORE Mode

## Context

See `proposal.md` for motivation and `submodules/vc83os` change `console-more-mode` for the `T:` `XIO_CONSOLE_MORE` (`$29`) behavior.

Key constraints in `vc83basic`:
- `src/list.s` is shared across all targets including the 8 KB `apple2` core, so any hook in `exec_list` must compile to 0 bytes on non-Astra targets (`invoke_if_defined`).
- `putch` in `targets/vc83_serial/vc83_serial_io.s` (or `targets/astra83/astra83_io.s`) currently jumps straight to `raise_io_error` whenever `API_PUT` returns Carry set — unlike `getch`, which already checks `cmp #ERR_BREAK / beq on_break`.
- `DIR` (`exec_dir`) and `HELP` (`exec_help`) open Channel 7 (`IOCB 7` at `$02E0`) while streaming output via `putch`. Because `on_break` unwinds via `raise ERR_STOPPED` straight into `on_raise` -> `enable_console`, any open scratch Channel 7 must be closed (or tracked) so aborting `DIR` or `HELP` via `ESC`/Break does not leak Channel 7 open!

## Goals / Non-Goals

**Goals:**
- Activate `T:` MORE pagination automatically for `LIST`, `DIR`, and `HELP` with minimal target-only code (~40 bytes) and 0 bytes added to core targets.
- Guarantee `T:` MORE mode is always turned off and scratch Channel 7 is never leaked when output aborts via `ESC`, Break, or an error.

**Non-Goals:**
- Reimplementing pagination in BASIC or paginating `U:` serial output.
- Adding a BASIC `MORE` keyword (deferred; users can still invoke `XIO #0, 41, 1` / `XIO #0, 41, 0` directly if desired).

## Decisions

### 1. Target helper `console_set_more`
- **Choice**: Add a small helper `console_set_more` in `*_io.s` taking `A = 0` (disable) or `A = 1` (enable):
  1. Check `IOCB 0` (`$0200`) bit 7 is set (open) and `!is_channel_0_other` (open to `T:`). If not, return immediately.
  2. Call `API_XIO` on channel 0 with `arg1 = XIO_CONSOLE_MORE` (`$29`), `arg2 = A`.
- **Rationale**: Mirrors existing `console_move_bottom` right next to it in `*_io.s`, automatically ignores `U:` and closed channel 0, and stays tiny.

### 2. Zero-cost hooks in `src/list.s` and direct calls in `DIR`/`HELP`
- **Choice**:
  - In `src/list.s`, add `invoke_if_defined extension_before_list` right before `@next_line` and `invoke_if_defined extension_after_list` right before returning in `@done`.
  - In the `vc83_serial` / `astra83` `.inc` file, define those two macros to call `console_more_on` / `console_more_off` (`lda #1 / jsr console_set_more` and `lda #0 / jsr console_set_more`).
  - In `exec_dir` (`*_extension.s`) and `exec_help` (`*_help.s`), call `console_more_on` right before emitting output and `console_more_off` before returning.
  - In `enable_console` (`*_io.s`, invoked on every `on_raise` transition to `PS_READY` or error), call `console_more_off` before printing `READY` / `ERR:` so no exception path can leave `T:` in MORE mode.

### 3. Handling `ERR_BREAK` in `putch` without leaking Channel 7
- **Choice**:
  - In `putch` (`*_io.s`), on Carry set from `API_PUT`:
    ```asm
    @put_err:
            cmp     #ERR_BREAK
            beq     on_break
            jmp     raise_io_error
    ```
  - Track a 1-byte BSS flag `scratch_ch7_open` (set when `DIR` or `HELP` opens Channel 7, cleared when it closes Channel 7), and in `enable_console` (when transitioning to `PS_READY` or error / break), if `scratch_ch7_open != 0`, call `API_CLOSE` on Channel 7 and clear `scratch_ch7_open`.
- **Rationale**: Without closing scratch Channel 7 on unwind, pressing `ESC` or Break midway through `DIR` or `HELP` would leave `IOCB 7` open (breaking subsequent `DIR`, `LOAD`, `SAVE`, and `HELP` until `NEW`/warm start), whereas closing Channel 7 unconditionally in `enable_console` would wrongly close a user program's own `OPEN #7` channel! Tracking `scratch_ch7_open` distinguishes BASIC-owned scratch usage from user-owned `#7` cleanly in ~12 bytes.

## Risks / Trade-offs

- **Dependency on `vc83os` `console-more-mode`** → If `basic-more` is run against an older `vc83os` ROM without `XIO_CONSOLE_MORE` (`$29`), `API_XIO` returns `ERR_NOT_SUPPORTED` in Carry; `console_set_more` intentionally ignores that error return so BASIC remains safe and non-crashing even on older OS images.
- **Target rename sequencing (`vc83_serial` -> `astra83`)** → Apply edits to `targets/astra83/` if `rename-vc83-serial-to-astra83` lands first, and wire `exec_help` once `basic-help` lands.
