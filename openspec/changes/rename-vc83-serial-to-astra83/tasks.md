# Tasks

## 1. Rename `vc83_serial` Target to `astra83` in `vc83basic`

- [ ] 1.1 Use `git mv` in `submodules/vc83basic` to rename `targets/vc83_serial/` to `targets/astra83/` and rename all 7 files inside it (`basic_vc83_serial.s` -> `basic_astra83.s`, `vc83_serial.cfg` -> `astra83.cfg`, `vc83_serial.inc` -> `astra83.inc`, `vc83_serial_startup.s` -> `astra83_startup.s`, `vc83_serial_init.s` -> `astra83_init.s`, `vc83_serial_io.s` -> `astra83_io.s`, `vc83_serial_extension.s` -> `astra83_extension.s`), update `.include` directives in `targets/astra83/basic_astra83.s` to the new filenames (keeping `.byte "VC83"` in `targets/astra83/astra83_startup.s`), and verify `git -C submodules/vc83basic grep -in "vc83" targets/astra83/` matches only the `"VC83"` executable magic header.
- [ ] 1.2 Update `submodules/vc83basic/Makefile` to replace `vc83_serial` with `astra83` in `TARGETS` and rename the build rules to `build/basic_astra83.o`, `build/basic_astra83`, and `build/basic_astra83.mem` (updating `--asm-include-dir targets/astra83`, adding `--asm-define __ASTRA83__`, and updating `-C targets/astra83/astra83.cfg`), and verify `make -C submodules/vc83basic clean && make -C submodules/vc83basic all build/basic_astra83.mem` succeeds cleanly.
- [ ] 1.3 Update `vc83_serial` table entries to `astra83` in `submodules/vc83basic/doc/vc83-vs-ehbasic.md` and `submodules/vc83basic/doc/full-screen-editor-plan.md`, and verify `git -C submodules/vc83basic grep -in "vc83_serial" -- ':!openspec/'` returns no matches.

## 2. Conditionalize Startup Banner for `astra83`

- [ ] 2.1 Update `startup_message_text` in `submodules/vc83basic/src/init.s` with `.if .defined(__ASTRA83__)` to emit `.byte "ASTRA BASIC "` on `astra83` and `.byte "VC83 BASIC "` on all other targets; rebuild with `make -C submodules/vc83basic all` and verify `strings submodules/vc83basic/build/basic_astra83` contains `ASTRA BASIC ` (and starts with `"VC83"`), `strings submodules/vc83basic/build/basic_sim6502` contains `VC83 BASIC `, `build/basic_apple2` remains within 8 KB, and `make -C submodules/vc83basic test expect_test` passes.

## 3. Update Parent `vc83computer` Build and Skill References

- [ ] 3.1 Update `BASIC_PRG` and the `basic` sub-make rule in `/Users/wboyce/git/vc83computer/Makefile` from `basic_vc83_serial` to `basic_astra83`, and update the source-of-truth path in `/Users/wboyce/git/vc83computer/.agents/skills/basic/SKILL.md` from `targets/vc83_serial/vc83_serial.inc` to `targets/astra83/astra83.inc`; verify `make flash-img` succeeds from the `vc83computer` root.

## 4. Integration Verification

- [ ] 4.1 Run `make test-sim` from the `vc83computer` root (and verify the simulator boot output displays `ASTRA BASIC `) and confirm `git -C submodules/vc83basic grep -in "vc83_serial" -- ':!openspec/changes/'` returns no code/doc matches outside existing specs awaiting archive sync.

## Workflow follow-up

- When syncing or archiving this change in `submodules/vc83basic`, also update the `## Purpose` lines of `openspec/specs/vc83-default-device/spec.md`, `openspec/specs/vc83-storage-commands/spec.md`, and `openspec/specs/word-memory-access/spec.md` to reference `astra83` instead of `vc83_serial`.
