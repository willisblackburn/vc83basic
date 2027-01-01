# Design

## Context

See `proposal.md` for motivation and scope.

Currently, `vc83basic` builds the Astra 83 target as `vc83_serial` from `targets/vc83_serial/` (`basic_vc83_serial.s`, `vc83_serial.cfg`, `vc83_serial.inc`, `vc83_serial_startup.s`, `vc83_serial_init.s`, `vc83_serial_io.s`, `vc83_serial_extension.s`), producing `build/basic_vc83_serial` and `build/basic_vc83_serial.mem`. The parent `vc83computer` repository's top-level `Makefile` builds `submodules/vc83basic/build/basic_vc83_serial` and copies it into `build/flash.img` as `B:BASIC.PRG`.

`src/init.s` is included via `src/basic.s` after each target's top-level `basic_<target>.s` sets target flags (`enable_trig_functions`, `enable_io_channels`) and includes `<target>.inc`. It defines `startup_message_text` in the `ONCE` segment as `.byte "VC83 BASIC "` followed by `version.inc`.

## Goals / Non-Goals

**Goals:**
- Complete rename from `vc83_serial` to `astra83` across `vc83basic` target files, `Makefile`, docs, specs, and the parent `vc83computer` build/skill references, leaving no stale `vc83_serial` references.
- Conditionalize `startup_message_text` in `src/init.s` cleanly with zero impact on non-`astra83` targets (`basic_apple2` remains identical byte-for-byte).
- Preserve git file history by using `git mv` for the directory and file renames.

**Non-Goals:**
- Changing the `"VC83"` 4-byte executable magic header in `astra83_startup.s` (required by `vc83os` `API_EXEC` when loading `BASIC.PRG`).
- Renaming the `"VBAS"` tokenized program file header or `VCGA` hardware register comments.
- Rebranding core VC83 BASIC or other targets (`sim6502`, `apple1`, `apple2`, `apple2_lc`, `atari`, `ac6502`).
- Modifying archived OpenSpec changes or unrelated in-flight OpenSpec changes.

## Decisions

1. **`__ASTRA83__` assembler define in `Makefile` for `startup_message_text`**
   - *Choice*: Pass `--asm-define __ASTRA83__` in the `build/basic_astra83.o` `cl65` command in `Makefile`, and guard `startup_message_text` in `src/init.s` with `.if .defined(__ASTRA83__)` to emit `.byte "ASTRA BASIC "` instead of `.byte "VC83 BASIC "`.
   - *Rationale*: Mirrors cc65's built-in `__APPLE2__` target macro (which `src/init.s` already checks with `.if .defined(__APPLE2__)`) for a `-t none` target. Adds 0 bytes to `CODE`/`PARSER` and 0 bytes to `basic_apple2`, and only adds 1 byte to `ONCE` on `basic_astra83` (`"ASTRA BASIC "` = 12 bytes vs `"VC83 BASIC "` = 11 bytes).
   - *Alternatives considered*:
     - Defining a flag in `targets/astra83/basic_astra83.s`: Diverges from the `__<TARGET>__` / `.if .defined(...)` convention used in `src/init.s`.
     - Moving `startup_message_text` into every target directory: Duplicates the banner definition and Apple II charmap logic across all 7 targets.

2. **Keep `"VC83"` executable header in `astra83_startup.s`**
   - *Choice*: Leave `.byte "VC83"` unchanged in `.segment "HEADER"` of `targets/astra83/astra83_startup.s`.
   - *Rationale*: `submodules/vc83os/src/os.s` (`API_EXEC`) validates the literal `"VC83"` magic bytes before loading any `.PRG` (`BOOT.PRG`, `BASIC.PRG`, `SETUP.PRG`). Changing the header in `vc83basic` alone would break booting `BASIC.PRG`.

3. **Coordinate parent `vc83computer` build and skill references**
   - *Choice*: Include tasks to update the parent `vc83computer/Makefile` (`BASIC_PRG` and `basic` sub-make goal) and `.agents/skills/basic/SKILL.md` in the same implementation pass so `make flash-img` and `make sim` continue to build cleanly immediately after renaming `vc83basic`'s target.
   - *Rationale*: Without updating `vc83computer/Makefile`, top-level `make basic` / `make flash-img` / `make test-sim` would fail immediately because `build/basic_vc83_serial` no longer exists.

## Risks / Trade-offs

- [Stale `build/basic_vc83_serial*` artifacts left in `submodules/vc83basic/build/`] -> Run `make clean && make all` in `submodules/vc83basic` during verification so no stale objects or `.d` dependency files remain.
- [Other open OpenSpec changes (`basic-screen-editor`, `name-table-length-size` in `vc83basic`; `vcga-64-sprites` in `vc83computer`) reference `targets/vc83_serial/`] -> Note in tasks/review; those changes are independent planning artifacts and will resolve paths to `targets/astra83/` when applied or updated.
- [Parent repo `doc/interrupt_handling_plan.md` and `doc/simulator-plan.md` mention `vc83_serial_*`] -> These are historical design plans in `vc83computer/doc/`; leave or update only if explicitly desired, while keeping active build (`Makefile`) and agent guidance (`.agents/skills/basic/SKILL.md`) strictly updated.
