# Design

## Context

See `proposal.md` for motivation. VC83 BASIC's `vc83_serial` target extends the core interpreter through macros in `targets/vc83_serial/vc83_serial.inc` and statement/function implementations in `targets/vc83_serial/vc83_serial_extension.s`.

Current `vc83_serial` statement token layout:
- Block 6 (`$60..$6F`): 16 extension statements (`TOK_OPEN` through `TOK_POKEW20`).
- Block 7 (`$70..$7F`): 14 extension statements (`TOK_SPIWRITE` through `TOK_CONTROL = $7D`), leaving `$7E` and `$7F` unused.
- Core and target extensions must each maintain an even number of statement keywords so packed 4-bit attribute nybbles in `dispatch_flags` stay aligned.
- `exec_exec` in `targets/vc83_serial/vc83_serial_extension.s` already demonstrates the single-string-argument OS forwarding pattern using `PROLOG_POP_STRING` (which evaluates the argument list, enforces string type, and passes data pointer in `S0` and byte length in `A`).

## Goals / Non-Goals

**Goals:**
- Expose `MOUNT <path$>` and `UMOUNT <path$>` as thin, space-efficient wrappers around OS `API_DEVCTL` (`$E003`) with `DEVCTL_MOUNT` (`$03`) and `DEVCTL_UMOUNT` (`$04`).
- Reuse the interpreter's existing `PROLOG_POP_STRING` dispatch prolog, `pvm_expression` parser rule, and `io_error` error handler to minimize code size.
- Keep all changes isolated to the `vc83_serial` target so core BASIC and non-VC83 targets remain untouched.

**Non-Goals:**
- Exposing other `DEVCTL_*` commands (`DELETE`, `RENAME`, `MKDIR`, `RMDIR`, `FORMAT`, `MSC`, etc.) in this change.
- Performing BASIC-side parsing or validation of drive letters, paths, or hostnames (the OS `DEVCTL` router and device drivers already own all path parsing and validation).
- Adding a separate BASIC error code per OS `ERR_*` status (all VC83 OS I/O statements raise `ERR_IO_ERROR`).

## Decisions

### 1. Token Allocation: `TOK_MOUNT = $7E`, `TOK_UMOUNT = $7F`
Place `MOUNT` and `UMOUNT` at the end of extension statement Block 7 (`$7E` and `$7F`), right after `TOK_CONTROL = $7D`.
- **Rationale:** Uses the exact two remaining slots in Block 7 (`$70..$7F`), keeps the extension statement count even (32 total), and requires zero changes to core `src/lexer.s`, `src/dispatch.s`, or `src/list.s` (which already treats tokens `$40..$7F` as the 64 statement tokens).
- **Alternatives considered:** Reordering existing tokens to group with `OPEN`/`DIR` would require shifting token numbers and updating multiple `BRANCH_IF_RANGE` counts in `vc83_serial.inc` for no functional benefit.

### 2. Parser and Prolog Reuse
- PVM rule in `extension_pvm_statements`: `BRANCH_IF_RANGE TOK_MOUNT, 2, pvm_expression` (matches the pattern used by `SAVE`/`LOAD` in `src/parser.s` and `SPICLOSE`/`I2CCLOSE`/`EXEC` in `vc83_serial.inc`). Because `pvm_channel` is not called, `#channel` prefixes are rejected at parse time.
- Dispatch flags byte in `extension_statement_flags`:
  `.byte PROLOG_POP_STRING | (PROLOG_POP_STRING << 4) ; MOUNT, UMOUNT`
- **Rationale:** `PROLOG_POP_STRING` handles expression evaluation, `ERR: TYPE` checks on numeric arguments, and popping the string into `S0` (pointer) + `A` (length) in zero extra handler bytes.

### 3. Shared `DEVCTL` Forwarding Path
Define `DEVCTL_MOUNT = $03` and `DEVCTL_UMOUNT = $04` in `targets/vc83_serial/vc83_serial.inc`, and implement `exec_mount` and `exec_umount` in `targets/vc83_serial/vc83_serial_extension.s` right beside `exec_exec` (which already sits directly above `io_error:`):

```asm
exec_mount:
        ldy     #DEVCTL_MOUNT
        .byte   $2C                     ; BIT abs skips next 2-byte ldy
exec_umount:
        ldy     #DEVCTL_UMOUNT
        sta     path_len                ; Store path length
        mvax    S0, path_ptr            ; Store path pointer
        tya                             ; DEVCTL command code in A
        jsr     API_DEVCTL              ; Invoke OS DEVCTL ($E003)
        bcs     io_error                ; Raise I/O error if OS returns carry set
        rts
```

- **Rationale:** Follows the exact `.byte $2C` (`BIT abs`) fall-through idiom already used by `exec_move`/`exec_plot`/`exec_drawto`/`exec_fillto` in `vc83_serial_extension.s`. Total handler code is 22 bytes, and `bcs io_error` reuses the existing local `io_error` jump target.
- **Alternatives considered:** Two separate handlers would duplicate `path_len`/`path_ptr`/`API_DEVCTL`/`bcs` (+15 bytes).

## Risks / Trade-offs

- **Block 7 Statement Slots Exhausted (`$60..$7F` full at 32/32)** -> Adding any future `vc83_serial` extension statement beyond `MOUNT`/`UMOUNT` will require reclaiming a core Block 5 pad slot (`$5E..$5F`) or redesigning the statement/function token split in core `vc83basic`. This is acceptable because `MOUNT` and `UMOUNT` fit cleanly within the existing architecture today without touching core BASIC.
