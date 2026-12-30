# Tasks

## 1. Implement Immediate `SYNC 0` Reset

- [x] 1.1 Update `exec_sync` in `targets/vc83_serial/vc83_serial_extension.s` to save `n` in `Y`, configure `MODE = 0` and `SRC_ADDR = $B0082` (using `mva #$82, SRC_ADDR`, `stz SRC_ADDR+1`, `mva #$B0, SRC_ADDR+2`), branch immediately to `@reset` (`mva SRC_DATA, sync_last_frame`) when `n = 0`, and keep the existing `sync_last_frame += n` and `@spin` / overdue logic for `n = 1..127`. Verify by running `make all test expect_test` in `submodules/vc83basic` and confirming all targets assemble cleanly, `basic_apple2` binary size is unchanged, and all unit and expect tests pass.
- [x] 1.2 Rebuild the VC83 flash image (`make flash-img` from the workspace root) and verify `SYNC` end-to-end in `vc83_sim` via simulator automation: confirm `SYNC 0` captures the current `$B0082` frame count and returns immediately (0-frame delta) even when the prior baseline is 1–127 frames ahead of `$B0082` (mod 256), confirm `SYNC 0` followed by `SYNC 3` advances by 3 frames, confirm an overdue `SYNC 1` resets the baseline without spinning, and confirm `SYNC -1` and `SYNC 128` raise `ERR: RANGE`.
