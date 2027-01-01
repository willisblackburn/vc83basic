# Proposal

## Why

GitHub issue #252 reports that `SQR(1)` fails with `ERR: RANGE`. `fun_sqr` computes $\sqrt{x} = \exp(\ln(x) / 2)$ by calling `flog` and unconditionally decrementing `FP0e`; when $x = 1$, `flog` returns `0` (`FP0e = 0`), so `dec FP0e` underflows `FP0e` to `255` and causes `fexp` to raise `ERR: RANGE`.

## What Changes

- Guard the exponent decrement in `fun_sqr` (`src/functions.s`) so that when `flog` returns zero (`FP0e = 0`), `FP0e` is not decremented before calling `fexp`.
- Add regression test cases for `SQR(0)` and `SQR(1)` to `expect_tests/trig.exp`.

## Capabilities

### New Capabilities
- `sqr-function`: Defines the `SQR(x)` square-root function behavior for zero, `1`, positive values, and negative values.

### Modified Capabilities
<!-- No existing specs cover SQR. -->

## Impact

- **Core source**: `src/functions.s` (`fun_sqr`, +4 bytes).
- **Tests**: `expect_tests/trig.exp` (add `SQR(0)` and `SQR(1)` test cases).
- **Targets**: Applies to all targets since `fun_sqr` is in the shared core.
