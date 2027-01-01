# Proposal

## Why

Users writing programs in Astra 83 BASIC (`vc83_serial` / `astra83` target) currently have no on-machine reference for BASIC commands, functions, hardware registers, or OS drivers. Adding a `HELP` command, a startup banner prompt, and `F1` context-sensitive pop-up help gives immediate offline access to the system help database (`B:HELP.IDX` and `B:HELP.TXT`) without impacting the 8 KB core targets (`apple2`, etc.) or the full 8 KB OS ROM.

## What Changes

- **Startup banner**: On the `vc83_serial` / `astra83` target, display a hint line such as `Type 'HELP' for commands.` in the `ONCE` segment startup banner.
- **`HELP` extension statement**: Add `TOK_HELP` (`HELP`) on the `vc83_serial` / `astra83` target using `PVM_SLURP` so bare `HELP`, keywords (`HELP PLOT`, `HELP LEFT$`, `HELP ?`), hardware topics (`HELP VCGA`), and driver names with colons (`HELP M:`, `HELP T:`) all parse cleanly. `HELP` looks up the entry in `B:HELP.IDX` and streams the corresponding text from `B:HELP.TXT` to channel 0 (supporting both `T:` and serial `U:`), or prints `NO HELP FOR '<NAME>'` without raising an error when no entry matches.
- **Context-sensitive `F1` (`$80`) help**:
  - Add a target-only context resolver that lexes the current logical line up to the cursor position using `next_token` and a lightweight parenthesis/statement stack (classifying statements vs. functions via `get_dispatch_flags`), resolving nested/closed functions and mid-word cursors without modifying core `parser.s`.
  - Intercept `F1` (`$80`) both in `ED` and during interactive `T:` REPL input (using a BASIC-side `API_GET` + `T:` console XIO `$22`–`$25` loop when channel 0 is interactive `T:`, falling back to `API_READLINE` for `U:`, files, and `SOURCE`).
  - When `F1` resolves a keyword, open a scrollable **64x14** VCGA Layer 0 pop-up overlay (VRAM `$FA00..$FDFF`, Tile Slot 7 font, Palette 2 contrasting color shift) in the top or bottom half of the screen opposite the cursor, restoring the underlying screen cleanly on dismiss without redrawing Layer 2/3. When no keyword is in context, `F1` does nothing.

## Out of Scope

- Authoring/compiling `HELP.TXT` and `HELP.IDX` and packaging them into `build/flash.img` (tracked in `vc83computer` change `help-database`).
- Console `MORE` pagination for `HELP`, `DIR`, and `LIST` (tracked as a separate change).
- Non-Astra 83 targets (`apple1`, `apple2`, `apple2_lc`, `atari`, `ac6502`, `sim6502`).

## Capabilities

### New Capabilities
- `vc83-help`: Defines the `vc83_serial` / `astra83` startup banner help hint, `HELP` statement parsing and channel-0 output, lexer/paren-stack context resolution, REPL and `ED` `F1` handling, and the 64x14 scrollable Layer 0 pop-up viewer reading `B:HELP.IDX` and `B:HELP.TXT`.

### Modified Capabilities
- None (existing `vc83-screen-editor` requirements remain unchanged; `F1` inside `ED` is specified as part of `vc83-help`).

## Impact

- **`submodules/vc83basic`**: `src/init.s` (target-gated `ONCE` banner line), `targets/vc83_serial/` (or `targets/astra83/` after `rename-vc83-serial-to-astra83`): target header (`TOK_HELP`), `*_io.s` (interactive `T:` REPL loop), `vc83_editor.s` (`F1` key dispatch), and a new target-only help module (lookup, context resolver, Layer 0 pop-up viewer).
- **Zero impact** on the 8 KB `apple2` core or `vc83os` 8 KB ROM.
- **Runtime dependency**: Reads `B:HELP.IDX` and `B:HELP.TXT` produced by `vc83computer` change `help-database` via Channel 7.
