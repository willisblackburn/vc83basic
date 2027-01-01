# Proposal

## Why

VC83 OS supports mounting and unmounting storage volumes and subdirectories via `API_DEVCTL` (`DEVCTL_MOUNT` and `DEVCTL_UMOUNT`)—including switching directories on `A:`/`B:`/`H:`, unmounting `A:` before USB Mass Storage mode, and mounting remote TNFS shares on `N:`—but the `vc83_serial` BASIC target currently has no statements to invoke these operations. Adding `MOUNT` and `UMOUNT` to the `vc83_serial` extension lets users mount and unmount drives directly from the BASIC prompt or programs without machine-code stubs.

## What Changes

- Add the `MOUNT <path$>` statement to the `vc83_serial` BASIC extension (`TOK_MOUNT = $7E`), forwarding the evaluated string expression to OS `API_DEVCTL` (`$E003`) with command `DEVCTL_MOUNT` (`$03`).
- Add the `UMOUNT <path$>` statement to the `vc83_serial` BASIC extension (`TOK_UMOUNT = $7F`), forwarding the evaluated string expression to OS `API_DEVCTL` (`$E003`) with command `DEVCTL_UMOUNT` (`$04`).
- Raise `ERR_IO_ERROR` if `API_DEVCTL` returns with Carry set, matching the error-handling convention of `OPEN`, `CLOSE`, `XIO`, `DIR`, and `EXEC`.

## Capabilities

### New Capabilities
- `vc83-storage-commands`: VC83 BASIC (`vc83_serial` extension) statements that forward storage volume control operations (`MOUNT` and `UMOUNT`) to the VC83 OS `API_DEVCTL` interface.

### Modified Capabilities
<!-- None: no existing spec requirements are modified. -->

## Impact

- **`targets/vc83_serial/vc83_serial.inc`**: Add `DEVCTL_MOUNT`/`DEVCTL_UMOUNT` constants, `TOK_MOUNT`/`TOK_UMOUNT` tokens (`$7E`, `$7F`), keyword entries, dispatch vectors, dispatch flags (`PROLOG_POP_STRING`), and PVM statement rule.
- **`targets/vc83_serial/vc83_serial_extension.s`**: Add `exec_mount` and `exec_umount` handlers forwarding to `API_DEVCTL`.
- **Token budget note**: `TOK_MOUNT` (`$7E`) and `TOK_UMOUNT` (`$7F`) fill the final two slots of extension statement Block 7 (`$70..$7F`), maintaining an even extension statement keyword count (32) with no changes to core BASIC or non-VC83 targets.
