# Design

## Context

In `vc83basic`:
- `targets/vc83_serial/vc83_serial_init.s` (`initialize_target`) runs once at BASIC startup after `EXEC "B:BASIC.PRG"`. It loads `B:CHARSET.DAT` and `B:PALETTE.DAT`, initializes `GRMODE 0`, sets `channel = 0` / `default_channel = 0`, and displays the startup banner. Because `EXEC` sets `DEFAULT_DEVICE` (`$0363`) to `'B'`, `DEFAULT_DEVICE` is `'B'` upon entry to `initialize_target`.
- `NEW` is dispatched directly to `initialize_program` (`src/program.s`) via `src/dispatch.s`. `initialize_program` is target-independent (shared by `apple1`, `apple2`, `atari`, `ac6502`, `sim6502`, and `vc83_serial`) and is also called by `src/main.s` on startup and by `targets/vc83_serial/vc83_serial_io.s` (`@load_format_err`) when a `LOAD`ed file fails `"VBAS"` header validation.
- `LOAD` calls target-specific `load` in `targets/vc83_serial/vc83_serial_io.s`, which opens the filename on channel 7 (`$02E0`) via `API_OPEN`, reads into program RAM, closes channel 7, validates the 4-byte `"VBAS"` header, and calls `reset_program`.

## Goals / Non-Goals

**Goals:**
- Ensure `vc83_serial` BASIC starts at the `READY` prompt with `DEFAULT_DEVICE = 'A'`.
- Ensure `NEW` resets `DEFAULT_DEVICE` to `'A'` in `vc83_serial` without affecting other BASIC targets.
- Ensure a successful `LOAD` with an explicit device prefix (e.g., `LOAD "H:GAME.BAS"`, `LOAD "n:demo.bas"`) updates `DEFAULT_DEVICE` to that uppercase device letter, while bare `LOAD "GAME.BAS"` and failed `LOAD` leave `DEFAULT_DEVICE` unchanged.

**Non-Goals:**
- Adding a new BASIC keyword (such as `CHDRIVE` or `DRIVE`) — users and programs can also read/write `$0363` directly via `PEEK`/`POKE` if needed.
- Changing `SAVE`, `OPEN`, or `DIR` to modify `DEFAULT_DEVICE`.

## Decisions

### 1. Define `DEFAULT_DEVICE = $0363` in `vc83_serial.inc`
- **Choice**: Add `DEFAULT_DEVICE = $0363` alongside `WARM_START_VECTOR = $0360` in `targets/vc83_serial/vc83_serial.inc`.

### 2. Reset `DEFAULT_DEVICE = 'A'` on startup and `NEW`
- **Choice**:
  - In `targets/vc83_serial/vc83_serial_init.s` (`initialize_target`), execute `mva #'A', DEFAULT_DEVICE` during startup initialization.
  - For `NEW`, introduce a small `exec_new` wrapper (or target hook) so `NEW` calls `initialize_program` and, on `vc83_serial`, sets `DEFAULT_DEVICE = 'A'`.
- **Rationale**: Keeping the `DEFAULT_DEVICE = 'A'` reset in `NEW` (rather than inside shared `initialize_program`) avoids breaking non-VC83 targets and avoids unexpectedly resetting `DEFAULT_DEVICE` to `'A'` if `LOAD` hits `@load_format_err` (which calls `initialize_program`).

### 3. Update `DEFAULT_DEVICE` on successful `LOAD` with explicit device prefix
- **Choice**: In `targets/vc83_serial/vc83_serial_io.s` (`load`):
  - Before closing channel 7 (right after `API_OPEN` succeeds), inspect whether the caller's path (`S0`, length `(BC)`) specified an explicit `:` within its first 3 characters (matching the OS `parse_and_lookup_device` rule). If so, read the resolved uppercase device letter from `DEVICE_TABLE_BASE` via IOCB 7's `IOCB::device` byte (`$02E0`, bits `6:3` >> 1, matching `is_channel_0_other`) and save it in a temporary byte (or `0` if no explicit prefix was given).
  - After `"VBAS"` validation succeeds (just before `reset_program` / `rts`), if a non-zero explicit device letter was recorded and differs from `DEFAULT_DEVICE`, write it to `DEFAULT_DEVICE` (`$0363`).
- **Rationale**:
  - Using IOCB 7's resolved `DeviceEntry::letter` guarantees the letter is already normalized to uppercase and validated by the OS.
  - Waiting until after `"VBAS"` validation ensures failed opens, read errors, or non-VBAS files never corrupt `DEFAULT_DEVICE`.
  - Checking for an explicit prefix ensures bare `LOAD "FOO.BAS"` never touches `DEFAULT_DEVICE`.

## Risks / Trade-offs

- **Cross-target builds**: Any change touching `src/dispatch.s` or `src/program.s` must compile cleanly for all targets (`apple1`, `apple2`, `atari`, `ac6502`, `sim6502`, `vc83_serial`). Using a `.ifdef` or a tiny target-provided hook (defaulting to a no-op or `initialize_program` alias on other targets) keeps non-VC83 targets zero-cost.
