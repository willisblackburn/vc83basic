# Proposal

## Why

In `exec_sync`, `SYNC 0` is intended to reset the frame synchronization baseline (`sync_last_frame`) to the current VCGA frame counter and return immediately. Because the current implementation routes `n = 0` through the same spin loop as `n > 0`, `SYNC 0` blocks for up to 127 frames whenever `sync_last_frame` happens to be 1–127 frames ahead of the 8-bit VCGA frame counter (for example, on first use or after an idle gap of 129–255 frames mod 256).

## What Changes

- Change `SYNC 0` in `exec_sync` (`targets/vc83_serial/vc83_serial_extension.s`) to unconditionally read the current 8-bit VCGA frame counter (`$B0082`), store it into `sync_last_frame`, and return immediately without spinning.
- Preserve existing `SYNC n` behavior for `n = 1..127` (advance `sync_last_frame` by `n` mod 256, spin until reached, or reset `sync_last_frame` to the current frame if already overdue) and range validation (`0..127`, otherwise `ERR: RANGE`).

## Capabilities

### New Capabilities
- `vc83-frame-sync`: VC83 BASIC `SYNC n` statement behavior for synchronizing execution to the 60 Hz VCGA frame counter, including immediate baseline reset on `SYNC 0`.

### Modified Capabilities
<!-- None -->

## Impact

- `submodules/vc83basic/targets/vc83_serial/vc83_serial_extension.s` (`exec_sync`).
- No impact on core BASIC or non-VC83 targets (such as `apple2`).
- Minimal code size delta (~2 bytes net in `basic_vc83_serial`).
