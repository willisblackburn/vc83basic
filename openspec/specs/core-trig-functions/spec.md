# core-trig-functions Specification

## Purpose

Defines the trigonometric functions (`SIN`, `COS`, `TAN`, and `ATN`) as unconditional core BASIC functions included in every target build.

## Requirements

### Requirement: Trigonometric functions are unconditionally built into all targets
The interpreter SHALL include the `SIN`, `COS`, `TAN`, and `ATN` functions and their supporting floating-point constant (`fp_pi`), lexer keywords, parser rules, and dispatch entries in every target build without any compile-time flag to exclude them.

#### Scenario: Trigonometric functions available on all targets including apple2
- **WHEN** any target (`sim6502`, `apple1`, `apple2`, `apple2_lc`, `atari`, `ac6502`, `vc83_serial`) is built
- **THEN** `SIN`, `COS`, `TAN`, and `ATN` are present in the keyword table, parser, dispatch table, and floating-point library

#### Scenario: No enable_trig_functions build flag exists
- **WHEN** searching core source, target entry points, and test headers for `enable_trig_functions`
- **THEN** no references to `enable_trig_functions` remain
