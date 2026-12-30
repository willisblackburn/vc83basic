# Spec Delta

## Purpose

Defines how Astra 83 BASIC (`vc83_serial` / `astra83` target) activates `T:` console MORE pagination (`XIO_CONSOLE_MORE`) for `LIST`, `DIR`, and `HELP`, handles `ERR_BREAK` returned from `API_PUT` cleanly, and guarantees MORE mode is disabled on completion or unwind.

## ADDED Requirements

### Requirement: LIST, DIR, and HELP activate T: MORE pagination on channel 0
On the `vc83_serial` / `astra83` target, `LIST`, `DIR`, and `HELP` SHALL enable MORE mode on `T:` (`XIO_CONSOLE_MORE` = `$29`, `arg2 = 1`) before emitting output when channel 0 is open to `T:`, and SHALL disable MORE mode (`arg2 = 0`) upon completion. Other BASIC output statements (such as `PRINT`) SHALL NOT automatically enable MORE mode.

#### Scenario: Long LIST pauses at screen boundaries on T:
- **WHEN** channel 0 is open to `T:` and the user runs `LIST` on a program spanning more than `num_rows - 1` physical rows
- **THEN** BASIC enables `T:` MORE mode before listing so `T:` prompts `Press space to continue` on page boundaries, and disables `T:` MORE mode when `LIST` finishes

#### Scenario: DIR and HELP pause on T: without affecting U: serial
- **WHEN** the user runs `DIR` or `HELP` with channel 0 open to `T:`
- **THEN** BASIC enables `T:` MORE mode during the command and disables it afterward; when channel 0 is open to `U:` (serial console), BASIC does not invoke `XIO_CONSOLE_MORE` and output streams without pausing

#### Scenario: Non-Astra targets are unaffected
- **WHEN** `basic_apple2` or `basic_sim6502` is built
- **THEN** `LIST` and all core segments add zero bytes of code

### Requirement: Output break during MORE pagination stops cleanly and restores state
When `API_PUT` returns Carry set with `A = ERR_BREAK` (`$0C`) (such as when the user presses `ESC` or Break at `T:`'s MORE prompt), BASIC SHALL handle it as a break (`STOPPED` / clean return to `READY`) rather than `ERR: IO ERROR`, SHALL disable `T:` MORE mode before returning to the prompt, and SHALL close any temporary Channel 7 opened by `DIR` or `HELP`.

#### Scenario: Pressing ESC during LIST stops cleanly without IO ERROR
- **WHEN** the user presses `ESC` (`$1B`) at `T:`'s `Press space to continue` prompt during `LIST`
- **THEN** BASIC does not report `ERR: IO ERROR`, disables `T:` MORE mode, and returns cleanly to the REPL

#### Scenario: Pressing ESC during DIR or HELP closes Channel 7 and disables MORE mode
- **WHEN** the user presses `ESC` (`$1B`) at `T:`'s `Press space to continue` prompt during `DIR` or `HELP`
- **THEN** BASIC closes Channel 7, disables `T:` MORE mode, and returns cleanly to the REPL so subsequent `DIR`, `LOAD`, `SAVE`, or `HELP` commands succeed
