# Tasks

## 1. Fix Core `PARSER` Segment Restoration

- [x] 1.1 Add `.code` at the end of `src/lexer.s` and `src/parser.s` so files included after them in `src/basic.s` assemble into `CODE`; verify `make -C submodules/vc83basic all test expect_test` succeeds across all targets (including `apple2` <= 8 KB and `apple2_lc`) and `build/basic_vc83_serial.map` shows only lexer/parser bytes in `PARSER`.

## 2. Linear RAM Expansion (`$0800–$BFFF`) & Bank Infrastructure

- [x] 2.1 Update `targets/vc83_serial/vc83_serial.cfg` to set `__HIMEM__ = $C000`, `MAIN` size to `$C000 - %S` (`bank = $00`), and define `BANK_C_HDR`/`BANK_C` (`$C000`, `$1000`, `bank = $0C`, with `BANK_C` and `BANK_C_BSS` segments) and `BANK_D_HDR`/`BANK_D` (`$C000`, `$1000`, `bank = $0D`, with `BANK_D` and `BANK_D_BSS` segments); define `BANK_SELECT_B := $01` and `BANK_SELECT_C := $02` in `targets/vc83_serial/vc83_serial.inc`; verify `make -C submodules/vc83basic build/basic_vc83_serial` links cleanly.
- [x] 2.2 Update `targets/vc83_serial/vc83_serial_startup.s`, `vc83_serial_init.s`, and `vc83_serial_io.s` to emit 5-byte `BANK_C_HDR` and `BANK_D_HDR` segment headers, set `BANK_SELECT_A = $0A` and `BANK_SELECT_B = $0B` in `startup`, restore them in `warm_start`, remove the redundant hardcoded `himem_ptr` initialization in `initialize_target`, and duplicate palettes through `BANK_SELECT_D = $B0` instead of borrowing `BANK_SELECT_A`; verify `basic_vc83_serial` links cleanly and binary segment headers parse to `$00:0800`, `$0C:0000`, and `$0D:0000`.
- [x] 2.3 Add `targets/vc83_serial/vc83_bank.s` (included from `basic_vc83_serial.s`) implementing the generic `bank_call` trampoline (preserving `A`, `X`, `Y`, flags, and hardware-stacked `BANK_SELECT_C`, using 4 bytes of target-only ZP scratch) and the `bank_stub` macro (6 bytes per entry using `<.bank(target)`); verify `make -C submodules/vc83basic build/basic_vc83_serial` assembles and links cleanly.

## 3. Relocate Editor (`BANK_C`) and I/O Port Commands (`BANK_D`)

- [x] 3.1 Move `targets/vc83_serial/vc83_editor.s` code to `.segment "BANK_C"` and its BSS to `.segment "BANK_C_BSS"`, add `bank_stub exec_ed` in unbanked `CODE`, and point `TOK_ED` in `extension_vectors_l`/`h` (`vc83_serial.inc`) to `exec_ed_stub`; verify `build/basic_vc83_serial.map` confirms `BANK_C` + `BANK_C_BSS` fits within `$1000` bytes and `make -C submodules/vc83basic build/basic_vc83_serial` succeeds.
- [x] 3.2 Extract the I/O port commands (`exec_spiopen`, `exec_spiclose`, `exec_spiwrite`, `fun_spi_s`, `exec_i2copen`, `exec_i2cclose`, `exec_i2cwrite`, `fun_i2c_s`, `exec_portdir`, `exec_portwrite`, `exec_portreset`, `exec_portpwm`, `fun_port`, `fun_portadc`, `fun_buf_s`, and their private helpers `pack_arg_list`, `check_io_port`, `call_spixfer`, `call_i2cxfer`, `do_bus_write`, `io_close`, `set_io_buffer_s0`, `set_io_buffer_byte`, `alloc_copy_s0`) into a separate module `targets/vc83_serial/vc83_port_io.s` assembled in `.segment "BANK_D"` while keeping shared argument helpers and `tmp_l`/`tmp_h` in unbanked `CODE`/`BSS`; add the 15 `bank_stub` entries and update `extension_vectors_l`/`h` in `vc83_serial.inc`; verify `build/basic_vc83_serial.map` confirms `BANK_D` fits within `$1000` bytes and low-RAM `__BSS_RUN__ + __BSS_SIZE__` drops by ~4.7 KB.

## 4. Integration Verification

- [x] 4.1 Rebuild `flash.img` and `vc83_sim` (`make sim` from `vc83computer` root) and run `make test-sim`; verify all simulator tests pass, startup banner reports > 32,000 bytes free, `ED` works end-to-end from Bank C (including `try_parse_line` and `list_line`), I/O port commands and nested `BUF$`/`SPI$`/`I2C$` expressions work from Bank D, and `Ctrl+Alt+Backspace` warm start preserves programs/strings in `$A000–$BFFF`.
