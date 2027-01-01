# Design

## Context

See `proposal.md` for motivation. Currently `basic_vc83_serial` occupies `$0800–$4F4B` (18,252 bytes) inside `$0800–$9FFF`, leaving 20,660 bytes (~20.2 KiB) for user programs, variables, arrays, and strings.

Hardware and OS facts shaping this design:
- `wb_address_expander.sv` expands CPU windows `$A000–$DFFF` via `(bank_select[n] << 12) | addr[11:0]`. Native 64 KB system RAM `$0A000–$0FFFF` corresponds to bank values `$0A`–`$0F`.
- The bus accelerator (`io_seg = $00`, `io_ptr = $A000..$BFFF`) maps `((io_ptr[15:12] + $00) << 12) | io_ptr[11:0]` directly to physical `$0A000–$0BFFF`, matching `BANK_SELECT_A = $0A` and `BANK_SELECT_B = $0B`.
- `vc83os` `os-bank-policy` guarantees returning OS API calls preserve `BANK_SELECT_A–C` and read caller CPU pointers in `$A000–$CFFF` while caller bank values are active. One-way `NMI` resets `BANK_SELECT_A–C` to `0` before jumping through `WARM_START_VECTOR`.
- `vc83os` `API_EXEC` reads sequential `[offset:2, seg:1, len:2, data:len]` segments until EOF and streams each via `DST_DATA_INC` into 20-bit physical RAM.
- `ld65` (`cc65 V2.19`) supports multiple `MEMORY` areas at `start = $C000, size = $1000` with distinct `bank = $0C`, `$0D`, `$0E`, `$0F` and resolves `<.bank(symbol)` in `ca65`.
- `BUFALLOC`/`BUFFREE` has been removed from `vc83os`, leaving all four 4 KB upper native RAM banks (`$0C`–`$0F`) unencumbered.

## Goals / Non-Goals

**Goals:**
- Expand contiguous linear RAM from `$0800–$9FFF` to `$0800–$BFFF` (`+8,192` bytes).
- Establish reusable 4 KB bank infrastructure named generically `BANK_C`, `BANK_D` (and `BANK_E`, `BANK_F` as future code moves in) so features can be relocated freely between banks by changing `.segment` directives.
- Keep `src/dispatch.s` completely unaware of banks by routing banked entries through a generic `bank_call` trampoline and 6-byte `bank_stub` entries.
- Relocate two self-contained initial groups: `vc83_editor.s` (code + BSS = 3,936 B) into `BANK_C`, and the I/O port commands (`SPI*`, `I2C*`, `PORT*`, `BUF$` = 960 B) into `BANK_D`.
- Fix missing `.code` at the end of `src/lexer.s` and `src/parser.s` so core modules included afterward remain in `CODE`.

**Non-Goals:**
- Modifying `FRE(0)` (`src/functions.s`).
- Relocating or overlaying the `ONCE` segment (`294` bytes stay in `MAIN`).
- Packing Banks D, E, or F full in this first pass.

## Decisions

### 1. Generic bank naming: `BANK_C`, `BANK_D`, `BANK_E`, `BANK_F`
- **Choice**: Name the 4 KB `MEMORY` areas, header regions, and segments after their hardware bank numbers (`BANK_C` = `$0C`, `BANK_D` = `$0D`; future `BANK_E` = `$0E`, `BANK_F` = `$0F`) rather than feature names (`ED`, `IO`).
- **Rationale**: Features can move between banks or share a bank as sizes evolve without renaming linker regions, headers, or build scripts. Only populated banks (`BANK_C`, `BANK_D`) are defined in `vc83_serial.cfg` initially so `BASIC.PRG` contains no 0-byte segments; adding `BANK_E` or `BANK_F` later follows the exact same 3-line `MEMORY`/`SEGMENTS` + 5-byte header pattern.

### 2. Multi-segment `BASIC.PRG` emitted directly by `ld65`
- **Choice**: Declare `BANK_C_HDR` / `BANK_C` and `BANK_D_HDR` / `BANK_D` sequentially in `vc83_serial.cfg` with `file = %O`:
  ```
  MEMORY {
      ZEROPAGE:    file = "",  start = $0080,  size = $0080;
      HEADER:      file = %O,  start = $0000,  size = 11;
      MAIN:        file = %O,  start = %S,     size = $C000 - %S,  bank = $00, define = yes;
      BANK_C_HDR:  file = %O,  start = $0000,  size = 5;
      BANK_C:      file = %O,  start = $C000,  size = $1000,       bank = $0C, define = yes;
      BANK_D_HDR:  file = %O,  start = $0000,  size = 5;
      BANK_D:      file = %O,  start = $C000,  size = $1000,       bank = $0D, define = yes;
  }
  SEGMENTS {
      ZEROPAGE:    load = ZEROPAGE,    type = zp;
      HEADER:      load = HEADER,      type = ro;
      STARTUP:     load = MAIN,        type = ro;
      CODE:        load = MAIN,        type = ro;
      PARSER:      load = MAIN,        type = ro;
      ONCE:        load = MAIN,        type = ro,  define = yes;
      BUFFERS:     load = MAIN,        type = bss, align = 256;
      BSS:         load = MAIN,        type = bss, define = yes;
      BANK_C_HDR:  load = BANK_C_HDR,  type = ro;
      BANK_C:      load = BANK_C,      type = ro,  define = yes;
      BANK_C_BSS:  load = BANK_C,      type = bss;
      BANK_D_HDR:  load = BANK_D_HDR,  type = ro;
      BANK_D:      load = BANK_D,      type = ro,  define = yes;
      BANK_D_BSS:  load = BANK_D,      type = bss;
  }
  ```
  In `vc83_serial_startup.s`, emit 5-byte headers in `BANK_C_HDR` (`.word $0000; .byte $0C; .word __BANK_C_SIZE__`) and `BANK_D_HDR` (`.word $0000; .byte $0D; .word __BANK_D_SIZE__`).
- **Rationale**: Zero external packaging scripts, zero runtime relocation copy loop, and `ld65` enforces the 4,096-byte limit on `BANK_n + BANK_n_BSS` at link time without writing BSS bytes to `BASIC.PRG`.
- **Alternative considered**: Post-processing separate binaries with a Python packager. Rejected as unnecessary complexity when `ld65` emits the exact format natively.

### 3. Generic inline-descriptor trampoline (`bank_call` + `bank_stub`)
- **Choice**: Place one shared `bank_call` routine (58 bytes) and 4 target-only zero-page scratch bytes (`bank_ptr` 2 B, `bank_a` 1 B, `bank_p` 1 B, allocated in `.zeropage` inside `vc83_bank.s` using `$D8–$DB` from the 40 free bytes `$D8–$FF`) in unbanked `CODE`. Each banked entry point declares a 6-byte stub in unbanked `CODE`:
  ```asm
  .macro bank_stub target
          .ident(.concat(.string(target), "_stub")):
          jsr     bank_call
          .byte   <.bank(target)
          .word   target
  .endmacro
  ```
  `bank_call` saves `A` and `P` in ZP, pops the stub's return address into `bank_ptr`, pushes the current `BANK_SELECT_C` onto the hardware stack, reads the bank byte at `(bank_ptr)+1` into `BANK_SELECT_C` and the 16-bit target address at `(bank_ptr)+2..3` into `bank_ptr`, restores `Y`, `A`, and `P`, calls `jsr @dispatch` (`jmp (bank_ptr)`), then saves exit `A`/`P`, pops and restores `BANK_SELECT_C`, restores exit `A`/`P`, and returns directly to the original caller via `rts`.
- **Rationale**:
  - `src/dispatch.s` requires zero changes — `extension_vectors_l`/`h` simply reference `<fn>_stub`.
  - Full `A`/`X`/`Y`/`P` preservation handles `PROLOG_POP_INT`, `PROLOG_POP_STRING`, `EPILOG_PUSH_INT`, and Carry-returning calls uniformly.
  - Hardware-stack saving of `BANK_SELECT_C` supports nested cross-bank calls (e.g., `SPI$(1, BUF$(...))`) and interacts cleanly with `try_parse_line`'s `parse_catch_sp` unwind.
  - `<.bank(target)` means relocating a function between banks requires editing only its `.segment` line.
- **Alternative considered**: Modifying `dispatch.s` with a per-token bank table. Rejected per explicit requirement to keep core BASIC dispatch bank-agnostic.

### 4. Linear RAM bank setup & palette initialization
- **Choice**:
  - Define `BANK_SELECT_B := $01` and `BANK_SELECT_C := $02` in `vc83_serial.inc`.
  - In `startup` (`vc83_serial_startup.s`), set `BANK_SELECT_A = $0A` and `BANK_SELECT_B = $0B` immediately before calling `initialize_target`.
  - In `warm_start` (`vc83_serial_io.s`), restore `BANK_SELECT_A = $0A` and `BANK_SELECT_B = $0B` immediately on entry (before checking `"VBAS"`).
  - In `initialize_target` (`vc83_serial_init.s`), remove the redundant hardcoded `himem_ptr` assignment (since `initialize_program` sets `himem_ptr` from `__MAIN_START__ + __MAIN_SIZE__`), and duplicate Palette 0 to Palettes 1–3 through `BANK_SELECT_D = $B0` (`$D800..$DF00`) instead of borrowing `BANK_SELECT_A`.
- **Rationale**: Keeps Windows A and B permanently mapped to `$0A` and `$0B` throughout both initialization and warm restarts.

### 5. Initial module placement in `BANK_C` and `BANK_D`
- **Bank C (`$0C`)**: All of `vc83_editor.s` code (`3,660` B in `BANK_C`) and BSS (`276` B in `BANK_C_BSS`, including `ed_clip_buf` which is only accessed via direct CPU loads/stores, never via OS `io_ptr`) = `3,936 / 4,096` B (`160` B spare). One stub: `exec_ed_stub`.
- **Bank D (`$0D`)**: I/O port commands extracted from `vc83_serial_extension.s` into a standalone module `vc83_port_io.s` (`exec_spiopen`, `exec_spiclose`, `exec_spiwrite`, `fun_spi_s`, `exec_i2copen`, `exec_i2cclose`, `exec_i2cwrite`, `fun_i2c_s`, `exec_portdir`, `exec_portwrite`, `exec_portreset`, `exec_portpwm`, `fun_port`, `fun_portadc`, `fun_buf_s`, plus private helpers `pack_arg_list`, `check_io_port`, `call_spixfer`, `call_i2cxfer`, `do_bus_write`, `io_close`, `set_io_buffer_s0`, `set_io_buffer_byte`, `alloc_copy_s0`) = `966 / 4,096` B (`3,130` B spare). Fifteen stubs in unbanked `CODE`.
  - Shared argument helpers (`eval_byte_arg`, `eval_next_byte_arg`, `eval_next_int_arg`, `require_int_fp0`, `require_byte_fp0`, `require_byte_ax`, `pop_byte_fp0`, `eval_next_string_arg`, `io_error`, `io_range_err`, `io_type_mismatch` — 49 B) and `tmp_l`/`tmp_h` (used as an OS `io_ptr` scratch byte by `set_io_buffer_byte` with `io_seg = $00`) remain in unbanked `CODE`/`BSS` because non-banked commands (`XIO`, `MIDI`, `HEX$`, `LE`/`BE`, `BITX`) also call them.

### 6. Restore `.code` at end of `src/lexer.s` and `src/parser.s`
- **Choice**: Add `.code` at the end of `src/lexer.s` and `src/parser.s`.
- **Rationale**: Both files enter `.segment "PARSER"` and never switch back, causing every subsequent core file included in `src/basic.s` (`list.s`, `name.s`, `program.s`, `string.s`, `main.s`, etc.) to assemble into `PARSER`. Adding `.code` restricts `PARSER` strictly to the lexer and parser while preserving total code size and `apple2_lc.cfg`'s contiguous `CODE` + `PARSER` Language Card layout (`__PARSER_LOAD__ + __PARSER_SIZE__ - __CODE_LOAD__`).

## Risks / Trade-offs

- **Bank C headroom (`160` bytes remaining)**: `vc83_editor.s` + `BANK_C_BSS` uses 3,936 of 4,096 bytes. If future features (such as `F1` help hooks in `basic-help`) exceed 160 bytes in `vc83_editor.s`, `ed_clip_buf` (`240` bytes) can be moved to unbanked `BSS` or `BANK_C` code can call into another bank via `bank_stub`.
- **Direct cross-bank calls are not caught by `ld65`**: If code in Bank C directly `jsr`s a symbol in Bank D without going through its `*_stub` entry, it will jump to the wrong bank. Mitigation: keep all banked internal helpers private to their bank, and only export `*_stub` names to `vc83_serial.inc` dispatch vectors and external callers.
- **Zero-page scratch in `bank_call` (`bank_a`, `bank_p`, `bank_ptr`)**: Safe for re-entrancy because those bytes are only live inside `bank_call`'s prologue/epilogue and never across the target invocation, and `keyboard_irq_handler` never calls `bank_call`.
- **`FRE(0)` signedness above 32,767 bytes**: Out of scope per user decision; `FRE(0)` will report negative values while free memory exceeds 32,767 bytes until addressed separately, while the startup banner (`init.s`) already adjusts for >32 KB and reports the exact positive byte count.
