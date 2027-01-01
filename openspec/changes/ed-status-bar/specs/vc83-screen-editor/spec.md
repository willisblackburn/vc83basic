# Spec Delta

## ADDED Requirements

### Requirement: Editor displays a bottom status bar on Layer 1
While `ED` is active on a `T:` console with at least 2 physical rows, `ED` SHALL reallocate the bottom physical row of the console layer to a dedicated 1-row VCGA Layer 1 status bar, and SHALL return that row to the console layer and disable Layer 1 upon exiting `ED`.

#### Scenario: Entering ED allocates the bottom row to Layer 1 and shrinks T: by one row
- **WHEN** the user enters `ED` in any `GRMODE` (including 80x25 Mode 0, 53x30 Mode 1, 106x30 Mode 2, 106x60 Mode 3, and 4-row split consoles `GRMODE 4`–`27`)
- **THEN** `ED` SHALL reduce the console layer's height by 1 row (8 unstretched pixels), reopen `T:` on channel 0 with its original open mode so `T:` operates on rows `0 .. orig_rows - 2`, and enable an opaque 1-row VCGA Layer 1 at the vacated bottom row displaying `"Astra BASIC | ESC = exit | ^X/^C/^V = cut/copy/paste"` (padded with spaces to the console width, or truncated if narrower) in visually distinct hardware reverse video (`COLOR_SHIFT = $FF`)

#### Scenario: Editing and scrolling in ED never overwrite or flicker the status bar
- **WHEN** the user scrolls, pages, wraps lines, inserts lines, or deletes lines inside `ED`
- **THEN** `T:` SHALL scroll and wrap within rows `0 .. orig_rows - 2` and the Layer 1 status bar on row `orig_rows - 1` SHALL remain intact and readable

#### Scenario: Exiting ED restores the console layer to full height
- **WHEN** the user exits `ED` via `ESC`, `Break` (`ERR_BREAK`), or an error/warm-start unwind
- **THEN** `ED` SHALL disable Layer 1, restore the console layer's original height, and reopen `T:` on channel 0 so the full console height is available at `READY`
