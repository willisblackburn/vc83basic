# Tasks

## 1. Remove `enable_trig_functions` Build Option

- [x] 1.1 Remove `.ifdef enable_trig_functions` / `.endif` guards from `src/dispatch.s`, `src/fp.s`, `src/lexer.s`, and `src/parser.s` so `SIN`, `COS`, `TAN`, `ATN`, and `fp_pi` are always compiled; verify `git grep enable_trig_functions src/` returns no matches
- [x] 1.2 Remove `enable_trig_functions = 1` from `targets/ac6502/basic_ac6502.s`, `targets/apple1/basic_apple1.s`, `targets/apple2/basic_apple2_lc.s`, `targets/atari/basic_atari.s`, `targets/sim6502/basic_sim6502.s`, `targets/vc83_serial/basic_vc83_serial.s`, `tests/basic_tests.s`, and `#define enable_trig_functions 1` from `tests/test.h`; verify `git grep enable_trig_functions src/ targets/ tests/` returns no matches and `make test` passes

## 2. Unify Apple II Targets and Update Size Requirement

- [x] 2.1 Merge the extension token definitions and `extension_*` macros from `targets/apple2/apple2_lc.inc` into `targets/apple2/apple2.inc`, remove `targets/apple2/apple2_lc.inc`, and rename `targets/apple2/apple2_extension_lc.s` to `targets/apple2/apple2_extension.s`; update `targets/apple2/basic_apple2.s` and `targets/apple2/basic_apple2_lc.s` to both include `apple2.inc` and `apple2_extension.s`, and verify `make clean && make build/basic_apple2 build/basic_apple2_lc` succeeds with `basic_apple2_lc` fitting within the 10K (`$2800`) Language Card region
- [x] 2.2 Update `.agents/rules/coding.md` to replace the 8K `apple2` requirement with the 10K Language Card requirement on `apple2_lc`, and update `README.md` to describe `basic_apple2` as having the same features as `basic_apple2_lc` while running in low memory and leaving the Language Card free (e.g. for ProDOS); verify no stale references to the 8K `apple2` limit remain in `.agents/rules/coding.md` or `README.md`

## 3. Full Build and Test Verification

- [x] 3.1 Run `make clean && make && make test && make expect_test` and verify all targets build cleanly (with `basic_apple2_lc` <= `$2800` bytes) and all unit and expect tests pass
