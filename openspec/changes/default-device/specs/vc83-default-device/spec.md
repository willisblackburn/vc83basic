# vc83-default-device Specification

## Purpose

Defines how the `vc83_serial` target of VC83 BASIC manages the VC83 OS `DEFAULT_DEVICE` byte (`$0363`) during startup, `NEW`, and `LOAD`.

## ADDED Requirements

### Requirement: BASIC startup initializes DEFAULT_DEVICE to A:
During `vc83_serial` target startup (`initialize_target`), VC83 BASIC SHALL set OS `DEFAULT_DEVICE` (`$0363`) to `'A'` (`$41`) so interactive commands and bare filenames default to `A:` even though `BASIC.PRG` is executed from `B:`.

#### Scenario: Booting into BASIC sets DEFAULT_DEVICE to A:
- **WHEN** the OS executes `B:BASIC.PRG` (entering BASIC with `DEFAULT_DEVICE == 'B'`)
- **THEN** BASIC loads its startup assets (`B:CHARSET.DAT`, `B:PALETTE.DAT`) and sets `DEFAULT_DEVICE` (`$0363`) to `'A'` before displaying the `READY` prompt

### Requirement: NEW resets DEFAULT_DEVICE to A:
When the user executes `NEW` in `vc83_serial` BASIC, BASIC SHALL reset `DEFAULT_DEVICE` (`$0363`) to `'A'` (`$41`) in addition to clearing the program and variables.

#### Scenario: NEW restores default device after loading from N:
- **WHEN** `DEFAULT_DEVICE` is `'N'` (after loading a program from `N:`) and the user executes `NEW`
- **THEN** the program is cleared and `DEFAULT_DEVICE` (`$0363`) is reset to `'A'`

### Requirement: LOAD updates DEFAULT_DEVICE when an explicit device is specified
When `LOAD <filename$>` succeeds in `vc83_serial` BASIC (opening the file, reading it, and validating the `"VBAS"` header) and `<filename$>` explicitly specified a device prefix (`:` within the first 3 characters), BASIC SHALL update `DEFAULT_DEVICE` (`$0363`) to the normalized uppercase device letter of the loaded file (if different from the current `DEFAULT_DEVICE`). If `<filename$>` omitted a device prefix, or if `LOAD` fails (file not found, I/O error, or invalid `"VBAS"` header), BASIC SHALL leave `DEFAULT_DEVICE` unchanged.

#### Scenario: Loading a program from H: or N: updates DEFAULT_DEVICE
- **WHEN** `DEFAULT_DEVICE` is `'A'` and the user runs `LOAD "N:GAME.BAS"` (or `LOAD "h:game.bas"`) and the file loads and validates as `"VBAS"`
- **THEN** `DEFAULT_DEVICE` (`$0363`) SHALL be updated to `'N'` (or `'H'`), so subsequent bare `OPEN`/`DIR`/`LOAD` calls resolve to that device

#### Scenario: Loading a bare filename leaves DEFAULT_DEVICE unchanged
- **WHEN** `DEFAULT_DEVICE` is `'H'` and the user runs `LOAD "GAME.BAS"` (with no device prefix)
- **THEN** BASIC loads `"H:GAME.BAS"` and `DEFAULT_DEVICE` SHALL remain `'H'`

#### Scenario: Failed LOAD leaves DEFAULT_DEVICE unchanged
- **WHEN** `DEFAULT_DEVICE` is `'A'` and the user runs `LOAD "N:MISSING.BAS"` (or loads a non-VBAS file that fails header validation)
- **THEN** BASIC raises `ERR_IO_ERROR` and `DEFAULT_DEVICE` SHALL remain `'A'`
