# Design

## Context

See `proposal.md` for motivation. `exec_sync` in `targets/vc83_serial/vc83_serial_extension.s` receives `n` as a 16-bit integer in `AX` (popped by `PROLOG_POP_INT`). After validating `X == 0` and `A < 128`, it currently adds `A` into `sync_last_frame`, configures the bus accelerator (`MODE = 0`, `SRC_ADDR = $B0082`), and enters `@spin`, which compares `sync_last_frame - SRC_DATA` as a signed 8-bit value and only refreshes `sync_last_frame` on the overdue fallthrough (`mva SRC_DATA, sync_last_frame`).

Because `basic_vc83_serial` runs on a 65C02 and follows VC83 BASIC's space-optimization rules, the fix should minimize code size and reuse existing bus-accelerator setup and baseline-capture instructions.

## Goals / Non-Goals

**Goals:**
- Make `SYNC 0` unconditionally capture the current 8-bit VCGA frame counter (`$B0082`) into `sync_last_frame` and return immediately.
- Keep `SYNC 1..127` behavior and `0..127` range validation unchanged.
- Keep code growth minimal (~2 bytes net).

**Non-Goals:**
- Changing the 8-bit width of `sync_last_frame` or supporting waits longer than 127 frames.
- Adding implicit baseline initialization on `RUN` or startup (programs explicitly call `SYNC 0` to establish a baseline before a timed loop).

## Decisions

### Decision 1: Configure `SRC_ADDR` once before branching on `n == 0`, reusing the overdue reset tail
- **Approach**: Save `n` (`A`) into `Y` (`tay`) right after range validation, set up `MODE = 0` and `SRC_ADDR = $B0082`, then `tya` / `beq @reset` to jump directly to the existing `mva SRC_DATA, sync_last_frame` instruction before `@done: rts`.
- **Why**: Both `n = 0` and `n > 0` need `MODE = 0` and `SRC_ADDR = $B0082`, and both `n = 0` and the overdue case end by storing `SRC_DATA` into `sync_last_frame` and returning. Sharing both setup and epilogue avoids duplicating 14+ bytes of bus-accelerator setup.
- **Alternative considered**: Branching on `n == 0` before setting up `SRC_ADDR` (would duplicate `MODE`/`SRC_ADDR` initialization or require a subroutine call).

### Decision 2: Use `stz SRC_ADDR+1` in the `SRC_ADDR` setup
- **Approach**: Replace `mvax #$0082, SRC_ADDR` (8 bytes) with `mva #$82, SRC_ADDR` + `stz SRC_ADDR+1` (6 bytes) on this 65C02-only target.
- **Why**: Saves 2 bytes, bringing the net size change of the `SYNC 0` fix down to +2 bytes (`tay` + `tya` + `beq @reset` = +4 bytes, minus 2 bytes saved).

## Risks / Trade-offs

- **Stale baseline without `SYNC 0`** → Unchanged from before: a program that omits `SYNC 0` before calling `SYNC n` after a long idle period still sees wraparound modulo 256. With this fix, calling `SYNC 0` before entering a loop is guaranteed to reset the baseline immediately without ever blocking.
