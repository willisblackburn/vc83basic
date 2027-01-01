# Proposal

## Why

Inside `ED`, the screen looks nearly identical to the normal `T:` console after a `LIST`, making it hard to tell at a glance whether you are in the full-screen editor or the REPL—and leaving key bindings (`ESC`, `^X`, `^C`, `^V`) undiscoverable. Reallocating the bottom console row to a distinct VCGA Layer 1 status bar while `ED` is active makes editor mode immediately recognizable without complicating `T:` scrolling or modifying `vc83os`.

## What Changes

- Reallocate the bottom physical row of the active console layer to a 1-row VCGA Layer 1 status bar for the duration of an `ED` session:
  - On `ED` entry, save the console layer's original height, shrink it by 8 pixels (1 row), and reopen `T:` on channel 0 (preserving its open mode) so `T:` operates natively on rows `0 .. orig_rows - 2`.
  - Configure VCGA Layer 1 as an opaque 1-row tilemap positioned at the vacated bottom row, pointing directly at the console layer's vacated last VRAM row (`L2.BASE + (orig_rows - 1) * L2.STRIDE`) with `COLOR_SHIFT = $FF` (hardware reverse video: light background, black text).
  - Render `"Astra BASIC | ESC = exit | ^X/^C/^V = cut/copy/paste"` (padded with spaces to `ed_cols`, truncated if narrower) into the status bar row across all console modes without special-casing 4-row split consoles.
- On `ED` exit (`ESC`, `Break`, or error/unwind path), disable Layer 1, restore the console layer's original height, and reopen `T:` on channel 0 so the full screen height is returned cleanly before `READY`.

## Capabilities

### New Capabilities
<!-- None: extends the existing vc83-screen-editor capability. -->

### Modified Capabilities
- `vc83-screen-editor`: Adds a Layer 1 bottom status bar while `ED` is active and defines console-layer height reallocation on entry and full-height restoration on exit.

## Impact

- **Affected code**: `submodules/vc83basic/targets/vc83_serial/vc83_editor.s` and `submodules/vc83basic/targets/vc83_serial/vc83_serial_io.s` (unwind safety in `enable_console` / `warm_start`).
- **Unaffected**: `submodules/vc83os` (0 bytes changed in OS ROM), core `submodules/vc83basic/src/` and non-VC83 targets (`apple2` 8K binary untouched), and Palette RAM (reverse video uses `COLOR_SHIFT = $FF` against existing `B:PALETTE.DAT`).
- **VRAM**: Zero additional VRAM allocated; Layer 1 reuses the console layer's vacated last VRAM row across all `GRMODE` presets (`0`–`3` and `4`–`27`).
