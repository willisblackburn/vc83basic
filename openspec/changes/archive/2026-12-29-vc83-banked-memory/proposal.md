# Proposal

## Why

On VC83 (`targets/vc83_serial`), BASIC shares `$0800–$9FFF` (38,912 bytes) between the interpreter and the user's program, leaving only 20,660 bytes (~20.2 KiB) of free user RAM. Expanding contiguous RAM into `$A000–$BFFF` via Bank Windows A and B and relocating self-contained BASIC features into 4 KB banks swapped through Window C (`$C000–$CFFF`) establishes the memory layout and banking infrastructure needed to grow user program space toward 36+ KiB while keeping `dispatch.s` bank-agnostic.

## What Changes

- **Expand contiguous user RAM to `$BFFF` (+8,192 bytes)**:
  - Set `__HIMEM__` to `$C000` and `MAIN` size to `$C000 - %S` in `targets/vc83_serial/vc83_serial.cfg`, and remove the redundant hardcoded `himem_ptr` initialization from `targets/vc83_serial/vc83_serial_init.s` (relying on `initialize_program`).
  - Configure `BANK_SELECT_A = $0A` and `BANK_SELECT_B = $0B` in `startup` (`vc83_serial_startup.s`) and restore both registers in `warm_start` (`vc83_serial_io.s`) after OS NMI hardware reset.
  - Switch palette duplication in `vc83_serial_init.s` to use `BANK_SELECT_D = $B0` instead of borrowing `BANK_SELECT_A`, leaving Window A mapped to `$0A`.
- **Add 4 KB bank-switching infrastructure for Banks C, D, E, and F (`$0C`–`$0F`)**:
  - Define generic 4 KB banked `MEMORY` and `SEGMENTS` entries in `vc83_serial.cfg` using `ld65`'s `bank =` attribute (`BANK_C` at `$0C`, `BANK_D` at `$0D`, with `BANK_E` at `$0E` and `BANK_F` at `$0F` following the same layout as future code moves into them) and emit 5-byte VC83 executable segment headers so `API_EXEC` loads each bank directly into physical `$0C000–$0FFFF`.
  - Add a generic `bank_call` trampoline and `bank_stub` macro in unbanked `CODE` that saves `BANK_SELECT_C` on the hardware stack, maps the target bank via `<.bank(target)`, invokes the target routine, and restores `BANK_SELECT_C` while preserving `A`, `X`, `Y`, and processor flags on both entry and exit. Core `src/dispatch.s` remains unaware of banks.
- **Relocate two initial feature groups into Banks C and D**:
  - **Bank C (`$0C`)**: Move the full-screen editor (`vc83_editor.s` code and BSS, 3,936 bytes) into `BANK_C` / `BANK_C_BSS`, dispatched via `exec_ed_stub`.
  - **Bank D (`$0D`)**: Move the I/O port commands (`SPIOPEN`, `SPICLOSE`, `SPIWRITE`, `SPI$`, `I2COPEN`, `I2CCLOSE`, `I2CWRITE`, `I2C$`, `PORTDIR`, `PORTWRITE`, `PORTRESET`, `PORTPWM`, `PORT`, `PORTADC`, `BUF$`, plus their private helpers; 960 bytes) into `BANK_D`, dispatched via 15 `bank_stub` entries.
- **Fix missing `.code` segment restoration in `src/lexer.s` (and `src/parser.s`)**:
  - Restore `.code` at the end of `src/lexer.s` (and `src/parser.s`) so subsequent files included by `src/basic.s` remain in the `CODE` segment instead of being placed in `PARSER`.

## Out of Scope

- Changing `FRE(0)` (`src/functions.s`) to unsigned 16-bit conversion.
- Reclaiming or relocating the `ONCE` segment.
- Moving additional feature groups (such as Lexer/Parser/List, Graphics/VCGA, or remaining extensions) into Banks D, E, or F — deferred to follow-up changes once this banking infrastructure is proven.
- Non-VC83 targets (`apple1`, `apple2`, `apple2_lc`, `atari`, `ac6502`, `sim6502`), beyond verifying that fixing `.code` in `lexer.s`/`parser.s` preserves their builds and tests.

## Capabilities

### New Capabilities
- `vc83-memory-banking`: Defines VC83 BASIC's `$0800–$BFFF` linear RAM mapping (`BANK_SELECT_A = $0A`, `BANK_SELECT_B = $0B`), warm-start bank restoration, multi-segment loading of 4 KB banks (`$0C`–`$0F`) via `API_EXEC`, transparent bank-call trampolines preserving registers/flags/re-entrancy/error unwinding, and initial placement of `ED` (Bank C) and I/O port commands (Bank D).

### Modified Capabilities
- None.

## Impact

- **`submodules/vc83basic`**:
  - Core: `src/lexer.s` and `src/parser.s` (restore `.code` segment at end of file; zero code-size change on all targets).
  - VC83 target: `targets/vc83_serial/vc83_serial.cfg`, `vc83_serial.inc`, `vc83_serial_startup.s`, `vc83_serial_init.s`, `vc83_serial_io.s`, `vc83_serial_extension.s`, `vc83_editor.s`, plus new `vc83_bank.s` (bank trampoline) and `vc83_port_io.s` (Bank D I/O port commands).
- **Free user RAM**: Increases from 20,660 bytes (~20.2 KiB) to ~33,600 bytes (~32.8 KiB) in this first pass (+12.9 KiB), with Banks D (~3.1 KB free), E (4 KB free), and F (4 KB free) ready for subsequent moves.
- **OS dependency**: Relies on `vc83os` multi-segment `API_EXEC` and the `os-bank-policy` contract (OS preserves `BANK_SELECT_A–C` across returning API calls; `NMI` resets them before jumping to `WARM_START_VECTOR`).
