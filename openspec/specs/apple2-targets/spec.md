# apple2-targets Specification

## Purpose

Defines the Apple II build targets (`apple2` and `apple2_lc`), their shared BASIC extension feature set, their memory placement contracts, and the 10K Language Card code-size constraint.

## Requirements

### Requirement: Apple II targets provide identical BASIC features
Both the `apple2` and `apple2_lc` targets SHALL include the same core BASIC interpreter and Apple II extension statements and functions (`GR`, `TEXT`, `HOME`, `COLOR`, `PLOT`, `HLIN`, `VLIN`, `PDL`, and `SCRN`).

#### Scenario: Low-memory Apple II target supports Apple II extensions
- **WHEN** a user runs `build/basic_apple2` and executes `GR`, `COLOR`, `PLOT`, `HLIN`, `VLIN`, `TEXT`, `HOME`, `PDL(0)`, or `SCRN(0,0)`
- **THEN** the interpreter recognizes and executes each statement or function identically to `build/basic_apple2_lc`

#### Scenario: Language Card Apple II target supports Apple II extensions
- **WHEN** a user runs `build/basic_apple2_lc` and executes `GR`, `COLOR`, `PLOT`, `HLIN`, `VLIN`, `TEXT`, `HOME`, `PDL(0)`, or `SCRN(0,0)`
- **THEN** the interpreter recognizes and executes each statement or function

### Requirement: Low-memory apple2 target leaves Language Card unused
The `apple2` target SHALL load and execute entirely in main RAM without writing to or switching the Apple II Language Card, leaving the Language Card available for ProDOS or other software.

#### Scenario: Building and running apple2 without a Language Card
- **WHEN** `build/basic_apple2` is linked and executed on an Apple II
- **THEN** all code and data segments reside in main RAM (`$0803`–`$95FF`) and Language Card soft switches (`$C080`–`$C08F`) are not accessed

### Requirement: Language Card apple2_lc target fits in 10K
The `apple2_lc` target SHALL relocate its runtime code (`CODE` and `PARSER` segments) into the 10,240-byte (`$2800`) Language Card region at `$D000`–`$F7FF` and MUST fit within that 10K limit at link time.

#### Scenario: Linking apple2_lc within the 10K Language Card limit
- **WHEN** `make build/basic_apple2_lc` runs
- **THEN** the combined `CODE` and `PARSER` size is at most 10,240 bytes (`$2800`) and linking against `apple2_lc.cfg` succeeds

#### Scenario: Exceeding the 10K Language Card limit fails the build
- **WHEN** the combined `CODE` and `PARSER` size of `apple2_lc` exceeds `$2800` bytes
- **THEN** linking fails with a memory overflow error for the `LC` memory area

### Requirement: No 8K ceiling on apple2 target
The `apple2` target SHALL NOT be constrained to an 8,192-byte code-size limit.

#### Scenario: Building apple2 with full core and Apple II extensions
- **WHEN** `make build/basic_apple2` runs with trigonometric functions and Apple II extensions included
- **THEN** the build succeeds even when total code size exceeds 8,192 bytes
