# vc83-frame-sync Specification

## Purpose

Defines the behavior of the VC83 BASIC `SYNC n` statement, which synchronizes BASIC program execution to the 60 Hz VCGA frame counter using a rolling 8-bit frame baseline.

## Requirements

### Requirement: SYNC 0 resets the frame baseline and returns immediately
When invoked with `n = 0`, `SYNC 0` SHALL unconditionally read the current 8-bit VCGA frame counter, store that value as the synchronization baseline, and return immediately without waiting for any frame boundary, regardless of the previous baseline value.

#### Scenario: Prior baseline is ahead of current frame counter
- **WHEN** the stored baseline is 1 to 127 frames ahead of the current 8-bit VCGA frame counter (modulo 256) and the program executes `SYNC 0`
- **THEN** the interpreter updates the baseline to the current frame counter and returns immediately without spinning

#### Scenario: Prior baseline is behind or equal to current frame counter
- **WHEN** the stored baseline is equal to or 1 to 128 frames behind the current 8-bit VCGA frame counter (modulo 256) and the program executes `SYNC 0`
- **THEN** the interpreter updates the baseline to the current frame counter and returns immediately

#### Scenario: Subsequent SYNC waits relative to the reset baseline
- **WHEN** a program executes `SYNC 0` followed immediately by `SYNC n` (with `1 <= n <= 127`)
- **THEN** `SYNC n` waits until the VCGA frame counter advances `n` frames from the frame captured by `SYNC 0`

### Requirement: SYNC n paces execution to n frames from the baseline
For integer `n` in the range `1..127`, `SYNC n` SHALL add `n` (modulo 256) to the stored 8-bit baseline to form the target frame and wait until the VCGA frame counter reaches that target. If the target is already overdue (the signed 8-bit difference `target - current` is negative), `SYNC n` SHALL reset the baseline to the current VCGA frame counter and return immediately.

#### Scenario: Wait for n frames on schedule
- **WHEN** the baseline was recently established and a program executes `SYNC 2` before 2 frames have elapsed
- **THEN** `SYNC 2` waits until the VCGA frame counter equals `(baseline + 2) mod 256` and returns

#### Scenario: Overdue target resets baseline and returns immediately
- **WHEN** more than `n` frames (and fewer than `n + 128` frames, modulo 256) have elapsed since the previous baseline and a program executes `SYNC n`
- **THEN** `SYNC n` does not spin, updates the baseline to the current VCGA frame counter, and returns immediately

#### Scenario: 8-bit frame counter wraparound
- **WHEN** the baseline is near 255 (e.g., 254) and a program executes `SYNC 4`
- **THEN** `SYNC 4` computes the wrapped target `(254 + 4) mod 256 = 2` and waits until the 8-bit frame counter wraps past 255 and reaches 2

### Requirement: SYNC validates argument range
`SYNC n` SHALL accept integer arguments in the range `0..127` and SHALL raise an out-of-range error (`ERR: RANGE`) for any value less than `0` or greater than `127`.

#### Scenario: Reject negative argument
- **WHEN** a program executes `SYNC -1`
- **THEN** the interpreter raises an out-of-range error (`ERR: RANGE`)

#### Scenario: Reject argument greater than 127
- **WHEN** a program executes `SYNC 128`
- **THEN** the interpreter raises an out-of-range error (`ERR: RANGE`)
