# Proposal

## Why

With VC83 OS updating `DEFAULT_DEVICE` (`$0363`) to the executable's launch device on `EXEC`, `B:BASIC.PRG` now starts with `DEFAULT_DEVICE = 'B'` (the read-only boot flash) instead of `'A'` (the user's SD card). Meanwhile, when a user runs `LOAD "H:GAME.BAS"` or `LOAD "N:DEMO.BAS"`, BASIC programs have no automatic way to load companion assets from `H:` or `N:` using bare filenames, and clearing the program with `NEW` should return the default device to `'A'`.

## What Changes

- Define `DEFAULT_DEVICE = $0363` in `targets/vc83_serial/vc83_serial.inc`.
- Set `DEFAULT_DEVICE` to `'A'` during `vc83_serial` BASIC startup (`initialize_target` in `targets/vc83_serial/vc83_serial_init.s`), since BASIC is launched from `B:`.
- Set `DEFAULT_DEVICE` to `'A'` when the user executes `NEW` in the `vc83_serial` target.
- Update `load` in `targets/vc83_serial/vc83_serial_io.s` so that when `LOAD` succeeds with an explicitly specified device prefix (such as `"H:GAME.BAS"` or `"N:DEMO.BAS"`), BASIC updates `DEFAULT_DEVICE` (`$0363`) to that device letter (if different from the current default). Bare `LOAD` paths (without a device prefix) and failed `LOAD` operations leave `DEFAULT_DEVICE` unchanged.

## Capabilities

### New Capabilities
- `vc83-default-device`: Defines VC83 BASIC (`vc83_serial` target) management of the OS `DEFAULT_DEVICE` (`$0363`) byte on startup, `NEW`, and `LOAD`.

### Modified Capabilities
<!-- None in vc83basic/openspec/specs/. -->

## Impact

- **`vc83_serial` target**: `targets/vc83_serial/vc83_serial.inc`, `targets/vc83_serial/vc83_serial_init.s`, `targets/vc83_serial/vc83_serial_io.s` (and `src/program.s` / `src/dispatch.s` if adding a target hook for `NEW`, keeping non-VC83 targets untouched).
- **Dependencies**: Relies on `vc83os` `DEFAULT_DEVICE` at `$0363` (from the `vc83os` `default-device` change).
