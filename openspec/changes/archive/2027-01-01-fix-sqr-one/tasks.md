# Tasks

## 1. Fix `fun_sqr` and Add Regression Tests

- [x] 1.1 In `src/functions.s`, guard `dec FP0e` in `fun_sqr` by checking `lda FP0e` / `beq @exp` after `jsr flog` so `LOG(1) = 0` does not underflow `FP0e` to 255; add `PRINT SQR(0)` and `PRINT SQR(1)` cases to `expect_tests/trig.exp` and verify `make && make test && make expect_test` passes across all targets with `basic_apple2_lc` fitting within the 10K (`$2800`) Language Card limit
