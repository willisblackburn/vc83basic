# Design

## Context

In `wb_address_expander.sv`, the bus accelerator computes a 20-bit flat Wishbone address from its 24-bit `DST_ADDR` registers (`dst_segment = DST_ADDR+2`, `dst_offset = {DST_ADDR+1, DST_ADDR+0}`) as:

```text
dst_flat_addr[19:0] = ((dst_offset[15:12] + dst_segment) << 12) | dst_offset[11:0]
```

Currently, `set_dst_addr_from_fp0` in `targets/vc83_serial/vc83_serial_extension.s` copies `FP0t[0..2]` directly into `DST_ADDR[0..2]`, exposing the segmented representation to BASIC programs (`$E000B7` for `$E00B7`).

## Goals / Non-Goals

**Goals:**
- Rename `POKE24`/`POKEW24`/`PEEK24`/`PEEKW24` to `POKE20`/`POKEW20`/`PEEK20`/`PEEKW20` (preserving existing token IDs `$6E`/`$6F`/`$9C`/`$9D` and dispatch table slots).
- Convert a flat 20-bit address (`$00000`–`$FFFFF`) in `FP0` into `(DST_ADDR+2 = addr[19:12], DST_ADDR+1 = {4'b0, addr[11:8]}, DST_ADDR+0 = addr[7:0])`.
- Reject negative addresses or addresses `>= $100000` with `ERR: OUT OF RANGE`.
- Preserve seamless 4 KB boundary crossing for `POKEW20`/`PEEKW20`.

**Non-Goals:**
- Changing `wb_address_expander.sv` or OS/assembly segmented bus-accelerator usage.
- Keeping backwards-compatible `POKE24`/`PEEK24` keyword aliases.

## Decisions

### 1. Flat 20-bit to Segmented `DST_ADDR` Conversion in `set_dst_addr_from_fp0`
After `truncate_fp_to_int32`, `FP0t[0..3]` holds the unsigned 32-bit integer magnitude and `FP0s` holds the sign bit:
1. Range check:
   - If `FP0s` is negative (`bit FP0s / bmi @out_of_range`), or `FP0t+3 != 0`, or `FP0t+2 >= $10`: jump to `raise_out_of_range`.
2. Split `addr[19:0]` into `DST_ADDR[2:0]`:
   - `DST_ADDR+0 = FP0t+0` (`addr[7:0]`)
   - `DST_ADDR+1 = FP0t+1 & $0F` (`{4'b0, addr[11:8]}`)
   - `DST_ADDR+2 = (FP0t+2 << 4) | (FP0t+1 >> 4)` (`addr[19:12]`)
   - `stz MODE` (`8bpp`, `DST_STEP = 1`, `DST_FRAC = 0`)
3. 4 KB boundary crossing for `POKEW20`/`PEEKW20`:
   - Because `DST_ADDR+1` has its upper nibble cleared (`$00..$0F`), when `DST_DATA_INC` increments `dst_offset` from `$0FFF` to `$1000`, `wb_address_expander` computes `dst_offset[15:12] + dst_segment = 1 + addr[19:12]`, so the high byte automatically targets `(addr + 1)[19:0]` with zero extra code.

### 2. Preserve Existing Token IDs & Dispatch Ranges
Keep the exact token slots in `targets/vc83_serial/vc83_serial.inc`:
- `TOK_POKE20 = $6E`, `TOK_POKEW20 = $6F` (covered by `BRANCH_IF_RANGE TOK_POKE20, 5, pvm_arg_2`)
- `TOK_PEEK20 = $9C`, `TOK_PEEKW20 = $9D` (covered by `BRANCH_IF_RANGE TOK_PEEK20, 5, pvm_fun_1`)

Rename `name_table_entry` strings and internal labels (`exec_poke20`, `exec_pokew20`, `fun_peek20`, `fun_peekw20`) to match.

### 3. Demo & Skill Updates in Parent Repo
All 14 active `.bas` demos in `demos/` that use `PEEK24`/`POKE24`/`POKEW24` (plus `.agents/skills/basic/SKILL.md`) will be updated to `PEEK20`/`POKE20`/`POKEW20` with flat 20-bit addresses (`$B00082` → `$B0082`, `$B00000` → `$B0000`, `$E00000` → `$E0000`, etc.).

## Risks / Trade-offs

- **[Breaking change for existing `.bas` files]** → All in-repo demos in `demos/` are updated as part of this change; external user programs using `PEEK24`/`POKE24` will get a clean `ERR: SYNTAX` rather than silently accessing the wrong memory bank.
- **[`addr = $FFFFF` with `PEEKW20`/`POKEW20`]** → Wraps around `20`-bit space to `$00000` (same wrap semantics as 16-bit `PEEKW`/`POKEW` at `$FFFF`).
