# vc83-memory-banking Specification

## Purpose

Defines the VC83 BASIC extended linear RAM mapping (`$0800–$BFFF`) and 4 KB bank-switched code architecture (Banks C–F at physical `$0C000–$0FFFF`, swapped through Window C at `$C000–$CFFF`) so BASIC programs have substantially more contiguous user RAM while keeping core dispatch bank-agnostic.

## Requirements

### Requirement: Linear RAM expansion across `$0800–$BFFF`
On the VC83 target, BASIC SHALL map Bank Window A (`$A000–$AFFF`) to physical RAM bank `$0A` (`BANK_SELECT_A = $0A`) and Bank Window B (`$B000–$BFFF`) to physical RAM bank `$0B` (`BANK_SELECT_B = $0B`) at startup, set top of user RAM (`himem_ptr`) to `$C000`, and keep Windows A and B mapped to `$0A` and `$0B` throughout normal execution.

#### Scenario: Startup banner reflects expanded user RAM
- **WHEN** VC83 BASIC boots to the startup banner
- **THEN** `BANK_SELECT_A` equals `$0A`, `BANK_SELECT_B` equals `$0B`, `himem_ptr` equals `$C000`, and the startup banner reports the expanded free-RAM count (above 32,000 bytes)

#### Scenario: Strings and programs span `$A000–$BFFF` cleanly
- **WHEN** a BASIC program allocates strings near `$BFFF` or loads/saves a program extending above `$A000`
- **THEN** string storage, variable access, `SAVE`, `LOAD`, and OS path arguments (`OPEN`, `DIR`, `EXEC`) operate without bank corruption

### Requirement: Warm-start restoration of linear RAM banks
When VC83 BASIC re-enters via the OS NMI warm-start vector (`warm_start` after `Ctrl+Alt+Backspace`), BASIC SHALL restore `BANK_SELECT_A = $0A` and `BANK_SELECT_B = $0B` before resuming execution so user programs and string storage in `$A000–$BFFF` remain accessible.

#### Scenario: Program and strings survive warm reset
- **WHEN** a user has a BASIC program in memory and triggers `Ctrl+Alt+Backspace` (NMI warm reset, during which the OS resets `BANK_SELECT_A–C` to `0`)
- **THEN** BASIC restores `BANK_SELECT_A = $0A` and `BANK_SELECT_B = $0B`, preserves the program, and returns to the `READY` prompt with `$A000–$BFFF` mapped to native RAM

### Requirement: Multi-segment executable loading into Banks C–F
The VC83 BASIC executable SHALL use the VC83 multi-segment `API_EXEC` format to load unbanked segments into `$0800+` and each populated 4 KB bank segment (`BANK_C`, `BANK_D`, and future `BANK_E`, `BANK_F`) directly into its corresponding physical RAM range (`$0C000`, `$0D000`, `$0E000`, `$0F000`) linked to execute at `$C000–$CFFF`.

#### Scenario: OS EXEC loads main and banked segments without runtime copy
- **WHEN** VC83 OS executes `BASIC.PRG` via `API_EXEC`
- **THEN** Segment 0 loads at `$00:0800`, `BANK_C` loads at `$0C:0000` (physical `$0C000`), and `BANK_D` loads at `$0D:0000` (physical `$0D000`) before jumping to `startup`

### Requirement: Transparent bank-switching trampoline with bank-agnostic dispatch
Core BASIC dispatch SHALL remain unaware of banks. Each banked command or cross-bank entry point SHALL be invoked through an unbanked trampoline stub that saves `BANK_SELECT_C` on the hardware stack, switches Window C to the target routine's bank, calls the target, and restores the prior `BANK_SELECT_C` value while preserving `A`, `X`, `Y`, and processor flags on entry and exit.

#### Scenario: Nested and expression-bearing banked calls restore Window C
- **WHEN** a banked function evaluates an argument expression that invokes another banked function (such as `SPI$(1, BUF$(1, 2))`)
- **THEN** the inner call saves and restores `BANK_SELECT_C`, the outer call resumes in its own bank, and the original `BANK_SELECT_C` value is restored on return

#### Scenario: Errors raised inside a banked routine unwind cleanly
- **WHEN** a banked command raises a BASIC error (such as `ERR_OUT_OF_RANGE` or `ERR_IO_ERROR`)
- **THEN** `on_raise` in unbanked RAM handles the error and returns cleanly to the `READY` prompt

### Requirement: Full-screen editor resident in Bank C
The VC83 full-screen editor (`ED`), including its code and private working BSS (clipboard and viewport state), SHALL reside in Bank C (`$0C`) and execute transparently through its unbanked trampoline stub.

#### Scenario: ED operates identically from Bank C
- **WHEN** the user runs `ED` or `ED <line_number>`, edits, inserts, copies/pastes, commits, and exits with `ESC`
- **THEN** all editor operations, including `try_parse_line` error recovery and `list_line` rendering, behave identically to unbanked execution

### Requirement: I/O port commands resident in Bank D
The VC83 I/O port statements and functions (`SPIOPEN`, `SPICLOSE`, `SPIWRITE`, `SPI$`, `I2COPEN`, `I2CCLOSE`, `I2CWRITE`, `I2C$`, `PORTDIR`, `PORTWRITE`, `PORTRESET`, `PORTPWM`, `PORT`, `PORTADC`, and `BUF$`) together with their private helpers SHALL reside in Bank D (`$0D`) and execute transparently through unbanked trampoline stubs.

#### Scenario: I/O port commands execute identically from Bank D
- **WHEN** a BASIC program or immediate command invokes any SPI, I2C, GPIO/PORT, PWM, ADC, RESET, or `BUF$` statement or function
- **THEN** dispatch transfers through its unbanked stub into Bank D, executes the operation with expected arguments and return values, and restores `BANK_SELECT_C`

### Requirement: Proper segment restoration after lexer and parser
`src/lexer.s` and `src/parser.s` SHALL restore the `CODE` segment (`.code`) before ending so that files included after them in `src/basic.s` assemble into `CODE` rather than `PARSER`.

#### Scenario: Only lexer and parser code resides in PARSER segment
- **WHEN** `vc83basic` targets are assembled and linked
- **THEN** `PARSER` contains only the lexer and parser code/tables, subsequent core modules (`list.s`, `name.s`, `program.s`, `string.s`, `main.s`, etc.) assemble into `CODE`, and all targets build and pass existing unit and functional tests
