# Proposal

## Why

The `vc83_serial` target in `vc83basic` targets the Astra 83 computer, whose branding has moved from VC83 to Astra 83. Renaming the target, its directory/files, and its startup banner to `astra83` / `ASTRA BASIC` aligns the build system, target sources, and on-screen identity with the Astra 83 name while preserving `VC83 BASIC` branding for all other retrocomputer targets.

## What Changes

- **BREAKING**: Rename the `vc83_serial` target to `astra83` in `Makefile` (`TARGETS`, `build/basic_astra83.o`, `build/basic_astra83`, `build/basic_astra83.mem`), pass `--asm-define __ASTRA83__` when assembling `build/basic_astra83.o`, and remove all `vc83_serial` Makefile goals and references.
- **BREAKING**: Rename `targets/vc83_serial/` to `targets/astra83/` and rename every file inside it:
  - `basic_vc83_serial.s` -> `basic_astra83.s`
  - `vc83_serial.cfg` -> `astra83.cfg`
  - `vc83_serial.inc` -> `astra83.inc`
  - `vc83_serial_startup.s` -> `astra83_startup.s`
  - `vc83_serial_init.s` -> `astra83_init.s`
  - `vc83_serial_io.s` -> `astra83_io.s`
  - `vc83_serial_extension.s` -> `astra83_extension.s`
- Update `.include` directives in `targets/astra83/basic_astra83.s` to reference the renamed `astra83*` files.
- Update `startup_message_text` in `src/init.s` (checking `.if .defined(__ASTRA83__)`) so that builds of the `astra83` target emit `"ASTRA BASIC "` (followed by `version.inc`), while all other targets (`sim6502`, `apple1`, `apple2`, `apple2_lc`, `atari`, `ac6502`) continue to emit `"VC83 BASIC "`.
- Keep the 4-byte `"VC83"` executable magic header in `targets/astra83/astra83_startup.s` for compatibility with OS `API_EXEC` loading of `BASIC.PRG`, and keep `"VBAS"` program headers and `VCGA` hardware register comments unchanged.
- Update remaining `vc83_serial` references in `vc83basic` documentation (`doc/vc83-vs-ehbasic.md`, `doc/full-screen-editor-plan.md`), `vc83basic` specs, and the parent `vc83computer` repository (`Makefile`, `.agents/skills/basic/SKILL.md`).

## Capabilities

### New Capabilities
- `astra83-target`: Defines the `astra83` build target layout, build artifacts (`build/basic_astra83`, `build/basic_astra83.mem`), `"ASTRA BASIC "` startup banner behavior, `"VC83"` OS executable header compatibility, and removal of `vc83_serial` target references.

### Modified Capabilities
- `vc83-default-device`: Update target references from `vc83_serial` to `astra83` in the startup, `NEW`, and `LOAD` `DEFAULT_DEVICE` requirements.
- `vc83-storage-commands`: Update target references from `vc83_serial` to `astra83` in the `MOUNT` and `UMOUNT` requirements.
- `word-memory-access`: Update target references from `vc83_serial` to `astra83` in the `POKE20`, `PEEK20`, `POKEW20`, and `PEEKW20` requirements.

## Impact

- **`submodules/vc83basic`**: `Makefile`, `src/init.s`, `targets/vc83_serial/*` (moved via `git mv` to `targets/astra83/*`), `doc/vc83-vs-ehbasic.md`, `doc/full-screen-editor-plan.md`, and `openspec/specs/{vc83-default-device,vc83-storage-commands,word-memory-access}/spec.md`.
- **Parent `vc83computer` repo**: Top-level `Makefile` (`BASIC_PRG` and `basic` sub-make goal) and `.agents/skills/basic/SKILL.md` (source-of-truth path).
- **Binary size**: `basic_astra83` grows by 1 byte in the `ONCE` segment (`"ASTRA BASIC "` vs `"VC83 BASIC "`), with 0 bytes added to `CODE`/`PARSER` and 0 bytes changed on `basic_apple2` or any other target.
- **In-flight OpenSpec changes**: Other open changes in `submodules/vc83basic/openspec/changes/` (`basic-screen-editor`, `name-table-length-size`) and `vc83computer/openspec/changes/` (`vcga-64-sprites`) reference `targets/vc83_serial/` and will need their paths adjusted if applied after this change.
