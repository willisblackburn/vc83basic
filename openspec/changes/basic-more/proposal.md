# Proposal

## Why

Once `vc83os` provides `XIO_CONSOLE_MORE` (`$29`) on the `T:` console driver (`console-more-mode`), Astra 83 BASIC needs to activate it during multi-screen listing commands (`LIST`, `DIR`, `HELP`) and treat `ERR_BREAK` returned from `API_PUT` as a clean break rather than an I/O error.

## What Changes

- Mirror `XIO_CONSOLE_MORE = $29` in the `vc83_serial` / `astra83` target header.
- Add a target-only helper to toggle `T:` MORE mode on channel 0 when channel 0 is open to `T:` (no-op on `U:` or other devices).
- Enable `T:` MORE mode on entry to `LIST`, `DIR`, and `HELP` (using zero-cost `invoke_if_defined` hooks in `src/list.s` so non-Astra targets pay 0 bytes) and disable it on normal completion as well as in `enable_console` / `on_raise` so errors or breaks never leave `T:` stuck in MORE mode.
- Update `putch` in `targets/vc83_serial/vc83_serial_io.s` (or `targets/astra83/astra83_io.s`) so `ERR_BREAK` (`$0C`) returned by `API_PUT` dispatches to `on_break` (matching `getch`) instead of raising `ERR_IO_ERROR`, and closes any temporary Channel 7 opened by `DIR` or `HELP` before unwinding.

## Out of Scope

- The `T:` console driver pagination implementation itself (tracked in `submodules/vc83os` change `console-more-mode`).
- Adding a user-facing BASIC `MORE` statement (may be added separately if needed).
- Non-Astra 83 BASIC targets (`apple1`, `apple2`, `apple2_lc`, `atari`, `ac6502`, `sim6502`).

## Capabilities

### New Capabilities
- `vc83-more`: Defines how Astra 83 BASIC activates `T:` MORE pagination for `LIST`, `DIR`, and `HELP`, handles `ERR_BREAK` from `API_PUT` cleanly, and guarantees `T:` MORE mode is disabled on exit or error.

### Modified Capabilities
- None.

## Impact

- **`submodules/vc83basic`**: `src/list.s` (zero-byte-when-undefined `invoke_if_defined` hooks around listing), target `.inc`, `*_io.s` (`putch`, `enable_console`, `console_set_more`), `*_extension.s` (`exec_dir`), and `*_help.s` (`exec_help`).
- **Zero impact** on the 8 KB `apple2` core or other non-Astra targets.
- **Runtime dependency**: Requires `vc83os` change `console-more-mode` (`XIO_CONSOLE_MORE = $29`).
