# Proposal

## Why

The VC83 Wishbone bus has a flat 20-bit address space (`$00000`–`$FFFFF`), and all hardware documentation, memory maps, and OS comments use flat 20-bit addresses (e.g., `$80000` Video RAM, `$B0082` VCGA frame count, `$E00B7` RTC NVRAM). However, `PEEK24`/`PEEKW24` and `POKE24`/`POKEW24` currently pass their argument straight through to the bus accelerator's 24-bit segmented `DST_ADDR` registers (`segment * $10000 + offset`, where `segment` is a 4 KB bank number). That forces BASIC users to insert an extra zero nibble (`$E000B7` instead of `$E00B7`), and writing a flat 20-bit address like `$E00B7` silently maps to `$0E0B7` in system RAM. Renaming these operations to `PEEK20`/`PEEKW20` and `POKE20`/`POKEW20` and accepting flat 20-bit addresses eliminates this mismatch with zero hardware changes.

## What Changes

- **BREAKING**: Rename the `vc83_serial` BASIC extension statements and functions:
  - `POKE24` → `POKE20`
  - `POKEW24` → `POKEW20`
  - `PEEK24` → `PEEK20`
  - `PEEKW24` → `PEEKW20`
- **BREAKING**: Change the address operand from a 24-bit segmented `(segment, 16-bit offset)` value to a flat 20-bit Wishbone address (`$00000`–`$FFFFF`), converting `addr` in `set_dst_addr_from_fp0` to `DST_ADDR+2 = addr[19:12]` and `DST_ADDR[1:0] = {4'b0, addr[11:0]}` and raising `ERR: OUT OF RANGE` if `addr < 0` or `addr > $FFFFF`.
- Rename internal tokens and routine labels in `targets/vc83_serial/vc83_serial.inc` and `targets/vc83_serial/vc83_serial_extension.s` (`TOK_POKE20`, `TOK_POKEW20`, `TOK_PEEK20`, `TOK_PEEKW20`, `exec_poke20`, `exec_pokew20`, `fun_peek20`, `fun_peekw20`).
- Update BASIC demo programs in `demos/` and `.agents/skills/basic/SKILL.md` in the parent `vc83computer` repository to use `PEEK20`/`PEEKW20`/`POKE20`/`POKEW20` with flat 20-bit addresses (and note 32-bit `$` hex literal support in `SKILL.md`).

## Capabilities

### New Capabilities
- *(none)*

### Modified Capabilities
- `word-memory-access`: Replace `POKEW24`/`PEEKW24` (and `POKE24`/`PEEK24`) with `POKEW20`/`PEEKW20` (and `POKE20`/`PEEK20`) operating on flat 20-bit Wishbone bus addresses (`$00000`–`$FFFFF`).

## Impact

- **`submodules/vc83basic`**: `targets/vc83_serial/vc83_serial.inc`, `targets/vc83_serial/vc83_serial_extension.s`, and `vc83basic` tests/build.
- **`vc83computer` (parent repo)**: Demo `.bas` files (`demos/bach.bas`, `demos/bach_additive_samples.bas`, `demos/bounce.bas`, `demos/filter.bas`, `demos/grmode4_blocks.bas`, `demos/modmatrix.bas`, `demos/pantest.bas`, `demos/portamento.bas`, `demos/ringtest.bas`, `demos/sound.bas`, `demos/sweep.bas`, `demos/synthpad.bas`, `demos/sysctrl.bas`, `demos/techno.bas`) and `.agents/skills/basic/SKILL.md`.
- **Hardware / OS**: No RTL or `vc83os` changes required (`wb_address_expander` is unchanged).
