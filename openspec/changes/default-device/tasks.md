# Tasks

## 1. Constants and Startup

- [ ] 1.1 Define `DEFAULT_DEVICE = $0363` in `targets/vc83_serial/vc83_serial.inc`.
- [ ] 1.2 Update `initialize_target` in `targets/vc83_serial/vc83_serial_init.s` to set `DEFAULT_DEVICE` to `'A'`.

## 2. NEW and LOAD Handling

- [ ] 2.1 Update `NEW` handling for `vc83_serial` (e.g., `exec_new` wrapper or target hook) so `NEW` resets `DEFAULT_DEVICE` to `'A'` without affecting non-VC83 targets or `@load_format_err`.
- [ ] 2.2 Update `load` in `targets/vc83_serial/vc83_serial_io.s` to detect whether the `LOAD` path explicitly specified a device prefix (`:` within the first 3 characters), capture the resolved uppercase device letter from IOCB 7 / `DEVICE_TABLE_BASE` before closing channel 7, and write it to `DEFAULT_DEVICE` (`$0363`) after `"VBAS"` validation succeeds (if different from the current default).

## 3. Build and Verification

- [ ] 3.1 Build `vc83basic` (`make all` / `vc83_serial` target) and verify non-VC83 targets still build cleanly.
- [ ] 3.2 Verify in `vc83_sim` that: booting into BASIC leaves `PEEK($0363) = 65` (`'A'`); `LOAD "H:..."` / `LOAD "N:..."` updates `DEFAULT_DEVICE` to `'H'`/`'N'`; bare `LOAD "FOO.BAS"` and failed `LOAD` leave `DEFAULT_DEVICE` unchanged; and `NEW` resets `DEFAULT_DEVICE` back to `'A'`.
