# sqr-function Specification

## Purpose

Defines the square-root function `SQR(x)` behavior for zero, `1`, positive values, and negative values.

## Requirements

### Requirement: SQR computes the square root of non-negative numbers
The `SQR` function SHALL return the square root of any non-negative numeric argument, including `0` and `1`, and SHALL raise `ERR: RANGE` for negative arguments.

#### Scenario: Square root of 1 returns 1
- **WHEN** the user evaluates `SQR(1)`
- **THEN** the interpreter returns `1` without raising `ERR: RANGE`

#### Scenario: Square root of 0 returns 0
- **WHEN** the user evaluates `SQR(0)`
- **THEN** the interpreter returns `0`

#### Scenario: Square root of positive numbers other than 1
- **WHEN** the user evaluates `SQR(4)` or `SQR(2)`
- **THEN** the interpreter returns `2` or `1.41421355` respectively

#### Scenario: Square root of a negative number raises range error
- **WHEN** the user evaluates `SQR(-1)`
- **THEN** the interpreter raises `ERR: RANGE`
