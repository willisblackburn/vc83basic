# Proposal

## Why

Maintaining an artificial 8K code-size ceiling on the `apple2` target required stripping trigonometric functions (`SIN`, `COS`, `TAN`, `ATN`) via a conditional `enable_trig_functions` flag and excluding the Apple II graphics/I/O extensions from `apple2`, even though `apple2` runs in main RAM with no 8K hardware limit and `apple2_lc` is the target actually constrained by the 10K (`$D000`–`$F7FF`) Language Card region. Unifying the two Apple II targets around the 10K Language Card budget removes an unnecessary build split and gives the low-memory `apple2` build full feature parity while keeping the Language Card free for ProDOS or other software.

## What Changes

- Replace the 8K size requirement on `apple2` with a 10K (`$2800` bytes) Language Card size requirement on `apple2_lc`.
- Give `apple2` full feature parity with `apple2_lc` (including low-res graphics statements `GR`, `TEXT`, `HOME`, `COLOR`, `PLOT`, `HLIN`, `VLIN` and functions `PDL`, `SCRN`) while continuing to load and run from main RAM (`$0803`) without using the Language Card.
- **BREAKING** (build configuration): Remove the `enable_trig_functions` compile-time flag and include `SIN`, `COS`, `TAN`, and `ATN` unconditionally in the core interpreter for all targets, restoring them to `apple2`.
- Consolidate the shared Apple II extension definitions and implementations so `apple2` and `apple2_lc` differ only in startup, reset, and memory layout.
- Update project rules and documentation (`.agents/rules/coding.md` and `README.md`) to reflect the 10K `apple2_lc` budget and unified Apple II feature set.

## Capabilities

### New Capabilities
- `apple2-targets`: Defines the two Apple II targets (`apple2` in main RAM and `apple2_lc` in Language Card RAM), their shared Apple II extension feature set, and the 10K Language Card code-size constraint on `apple2_lc`.
- `core-trig-functions`: Defines `SIN`, `COS`, `TAN`, and `ATN` as unconditional core BASIC functions built into every target without a compile-time exclusion option.

### Modified Capabilities
<!-- No existing specs cover Apple II targets or trigonometric function build configuration. -->

## Impact

- **Core source**: `src/dispatch.s`, `src/fp.s`, `src/lexer.s`, `src/parser.s` (remove `.ifdef enable_trig_functions` guards).
- **Apple II target**: `targets/apple2/basic_apple2.s`, `targets/apple2/basic_apple2_lc.s`, `targets/apple2/apple2.inc`, `targets/apple2/apple2_lc.inc` (merged into `apple2.inc` and removed), `targets/apple2/apple2_extension_lc.s` (renamed to `apple2_extension.s`).
- **Other targets & tests**: Remove `enable_trig_functions = 1` / `#define enable_trig_functions 1` from `targets/ac6502/basic_ac6502.s`, `targets/apple1/basic_apple1.s`, `targets/atari/basic_atari.s`, `targets/sim6502/basic_sim6502.s`, `targets/vc83_serial/basic_vc83_serial.s`, `tests/basic_tests.s`, and `tests/test.h`.
- **Docs & rules**: `.agents/rules/coding.md`, `README.md`.
