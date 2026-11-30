# Tasks

## 1. Rename Tokens & Implement 20-bit Flat Addressing in `vc83basic`

- [x] 1.1 Rename `TOK_POKE24`, `TOK_POKEW24`, `TOK_PEEK24`, `TOK_PEEKW24`, their `name_table_entry` strings, dispatch vector entries, and `BRANCH_IF_RANGE` references to `POKE20`/`POKEW20`/`PEEK20`/`PEEKW20` in `targets/vc83_serial/vc83_serial.inc`.
- [x] 1.2 Rename `exec_poke24`/`exec_pokew24`/`fun_peek24`/`fun_peekw24` to `exec_poke20`/`exec_pokew20`/`fun_peek20`/`fun_peekw20` in `targets/vc83_serial/vc83_serial_extension.s`, and update `set_dst_addr_from_fp0` to validate `0 <= addr <= $FFFFF` (raising `raise_out_of_range` otherwise) and split `addr[19:0]` into `DST_ADDR+2 = addr[19:12]`, `DST_ADDR+1 = {4'b0, addr[11:8]}`, `DST_ADDR+0 = addr[7:0]`.
- [x] 1.3 Build `vc83basic` and run its test suite (`make -C submodules/vc83basic all` and `make test-sim` from the `vc83computer` root) to verify clean assembly and passing tests.

## 2. Update Demos and Documentation in `vc83computer`

- [x] 2.1 Update all `.bas` files in `demos/` (`bach.bas`, `bach_additive_samples.bas`, `bounce.bas`, `filter.bas`, `grmode4_blocks.bas`, `modmatrix.bas`, `pantest.bas`, `portamento.bas`, `ringtest.bas`, `sound.bas`, `sweep.bas`, `synthpad.bas`, `sysctrl.bas`, `techno.bas`) to use `PEEK20`/`PEEKW20`/`POKE20`/`POKEW20` with flat 20-bit addresses (e.g., `$B00082` → `$B0082`, `$B00000` → `$B0000`, `$E00000` → `$E0000`).
- [x] 2.2 Update `.agents/skills/basic/SKILL.md` to document `POKE20`, `POKEW20`, `PEEK20`, `PEEKW20` (flat 20-bit addresses) and up-to-32-bit `$` hex literal support.

## 3. End-to-End Verification

- [x] 3.1 Verify `PEEK20($E0001)` returns `5`, `POKE20`/`PEEK20` and `POKEW20`/`PEEKW20` (including 4 KB boundary crossing and out-of-range rejection for `-1` and `$100000`) work as specified, and `POKE24`/`PEEK24` are rejected with `ERR: SYNTAX`.
