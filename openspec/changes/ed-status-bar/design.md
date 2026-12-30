# Design: `ED` Bottom Status Bar on VCGA Layer 1

## Context

See `proposal.md` for motivation. In VC83 `GRMODE 0`–`27`, BASIC uses Layer 2 for the `T:` console tilemap (opaque in Modes `0`–`3`, transparent 4-row window at VRAM `$FE00` in Modes `4`–`27`) and Layer 3 for graphics, leaving Layer 1 unused. The `T:` driver (`submodules/vc83os/src/console_driver.s`) manages `0 .. con_rows - 1` rows on its layer and currently has only 2 bytes free in the 8 KB OS ROM (`$1FFE`/`$2000`), so `vc83os` should remain untouched.

## Goals / Non-Goals

**Goals:**
- Give `ED` a visually unmistakable bottom status bar across all `GRMODE` presets (`0`–`3` and `4`–`27`, no special-casing for 4-row consoles).
- Keep `T:` scrolling, wrapping, row insert/delete, and `$0C` clear completely decoupled from the status bar without modifying `vc83os`.
- Allocate zero extra VRAM and leave Palette RAM untouched.
- Guarantee Layer 1 is disabled and the console layer's full height is restored on every exit path (`ESC`, `ERR_BREAK`, I/O error, or NMI warm start).

**Non-Goals:**
- Dynamic status bar contents (line/column counters, filename, dirty indicator) — deferred to a future change; v1 renders a static hint string.
- Preserving the edited program listing on screen after `ESC` (reopening `T:` at restored full height clears the screen cleanly before `READY`).
- Adding a resize or status-bar XIO to `vc83os`.

## Decisions

### 1. Reallocate Layer 2's bottom row to VCGA Layer 1 (rather than drawing inside `T:`)
- **Choice**: On `ED` entry, save the console layer's `HEIGHT` (2 bytes) and `IOCB0_MODE` (1 byte), subtract `8` from the console layer's VCGA `HEIGHT` register, close and reopen channel 0 (`T:`) with the saved open mode so `T:` recomputes `con_rows = orig_rows - 1`, and configure Layer 1 (`$D020`–`$D033`) as an opaque 1-row tilemap sitting at the vacated bottom row.
- **Layer 1 register setup** (derived dynamically from the console layer's registers at `L = IOCB0_LAYER * 32`):
  - `L1.X = L.X`, `L1.WIDTH = L.WIDTH`, `L1.STRIDE = L.STRIDE`, `L1.STRETCH = L.STRETCH`
  - `L1.HEIGHT = 8` (1 tile row)
  - `L1.Y = L.Y + ((orig_HEIGHT - 8) << v_stretch)`, where `v_stretch = (L.STRETCH >> 2) & 3` (verified exact across Mode 0 `Y=40+384=424`, Mode 1/2 `Y=0+464=464`, Mode 3 `Y=0+472=472`, and 4-row split modes `Y=376+48=424` / `360+48=408` / `416+48=464`).
  - `L1.BASE_ADDRESS = L.BASE_ADDRESS + (orig_rows - 1) * L.STRIDE` (computed via the bus accelerator multiplier `MUL_A/B/C`). Because `T:` now has `con_rows = orig_rows - 1`, `T:` never touches this VRAM row, and zero extra VRAM is required even in `GRMODE 4`–`27` (`$FE00`–`$FFBF`).
  - `L1.ATTRIBUTES = L.ATTRIBUTES & $7F` (same tile set 7, palette 2, 1 bpp, with transparency bit 7 cleared so the bar is opaque even in split graphics modes).
  - `L1.COLOR_SHIFT = $FF` (255). In 1 bpp mode, VCGA computes `palette[(pixel + color_shift) & $FF]`: pixel `0` selects `palette[255]` (`#F7F7F7` near-white in `B:PALETTE.DAT`) and pixel `1` selects `palette[0]` (`#000000` black), giving crisp hardware reverse video without modifying Palette RAM.
  - `L1.MODE = 3` (visible tilemap), `HSCROLL = VSCROLL = ATTR_OFFSET = 0`.
- **VRAM write**: Using `DST_ADDR = $80:L1.BASE_ADDRESS` (`MODE = 0`), write up to `min(len, ed_cols)` bytes of `"Astra BASIC | ESC = exit | ^X/^C/^V = cut/copy/paste"` (52 bytes) followed by `' '` padding through `ed_cols`.
- **Alternative considered**: Drawing the status bar in row `orig_rows - 1` inside `T:` or overlaying Layer 1 without shrinking `T:`. Rejected because `T:`'s `con_delete_vram_row` pulls row `N-1` into row `N-2`, `con_insert_vram_row` overwrites row `N-1`, `$0C` clears row `N-1`, and wrapping on row `N-2` would write behind an unshrunk overlay.

### 2. Guaranteed restoration on all exit and unwind paths
- **Choice**: Track a 1-byte `ed_status_active` flag (plus saved `ed_saved_height` 2 bytes and `ed_saved_mode` 1 byte) in BSS (`vc83_editor.s`).
- Factor `ed_teardown_status`: if `ed_status_active != 0`, clear `ed_status_active`, disable Layer 1 (`$D02C = 0`), restore the console layer's `HEIGHT` to `ed_saved_height`, and reopen `T:` on channel 0 with `ed_saved_mode` (`API_CLOSE(0)` + `API_OPEN(0)`).
- Call `ed_teardown_status`:
  - On normal `ED` exit (`ed_exit`, reached by `ESC` and `ERR_BREAK`) right before `raise_ps_ready` (removing the now-unnecessary `ed_vis_lines - 1` + `$0A` workaround since reopening `T:` clears and homes the screen cleanly).
  - From `enable_console` (`vc83_serial_io.s`) when `ed_status_active != 0`, so any unexpected `raise_io_error` or unwind inside `ED` restores the screen cleanly.
  - Note: on NMI `warm_start`, `os.s` closes channels and resets hardware (and `warm_start` clears `ed_status_active` or re-runs `GRMODE` as needed); clearing `ed_status_active` in `warm_start` prevents stale state after warm reset.

### 3. Guard for degenerate 1-row custom layers
- If a user manually configures a 1-row tilemap (`orig_rows < 2`) before calling `ED`, skip status-bar reallocation and run `ED` with `ed_rows = orig_rows` (`ed_status_active = 0`). Standard `GRMODE` modes always have `orig_rows >= 4` (`4`, `25`, `30`, `60`).

## Risks / Trade-offs

- **Screen clears on `ED` exit** → Reopening `T:` at restored full height invokes `console_home_and_clear`, clearing the editor view before `READY` (standard `vi`/`nano` behavior). Acceptable per design decision.
- **Layer 1 clobbered if user configured custom Layer 1 before `ED`** → `GRMODE 0`–`27` never enable Layer 1; disabling Layer 1 on exit leaves standard `GRMODE` state exact.
- **Status text width on narrow custom layers** → The 52-character string fits every `GRMODE` (narrowest is 53-col Mode 1); clamping the copy loop to `ed_cols` avoids overflowing VRAM on hypothetical narrower custom layers.
