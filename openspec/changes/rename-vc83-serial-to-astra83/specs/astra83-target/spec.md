# Spec Delta

## Purpose

Defines the `astra83` target in `vc83basic`, covering its target name, source layout, build artifacts, startup banner branding (`ASTRA BASIC`), and OS executable header compatibility.

## ADDED Requirements

### Requirement: Astra 83 target name and build artifacts
The build system SHALL define the `astra83` target in `TARGETS` and produce `build/basic_astra83` and `build/basic_astra83.mem` from `targets/astra83/`, replacing the former `vc83_serial` target with no remaining `vc83_serial` Makefile rules or target files.

#### Scenario: Building all targets produces basic_astra83
- **WHEN** `make all` or `make build/basic_astra83` is run in `vc83basic`
- **THEN** `build/basic_astra83` is built cleanly from `targets/astra83/basic_astra83.s` and `targets/astra83/astra83.cfg`
- **AND** no `targets/vc83_serial/` directory or `basic_vc83_serial` build rule exists

#### Scenario: Building the Verilog memory image produces basic_astra83.mem
- **WHEN** `make build/basic_astra83.mem` is run in `vc83basic`
- **THEN** `build/basic_astra83.mem` is generated from `build/basic_astra83` at offset `$0800`

### Requirement: Astra 83 target startup banner displays ASTRA BASIC
When building the `astra83` target, `startup_message_text` SHALL begin with `"ASTRA BASIC "` followed by the build version string, while all other targets SHALL continue to begin with `"VC83 BASIC "`.

#### Scenario: Astra 83 target startup message
- **WHEN** `build/basic_astra83` starts up and prints the startup banner
- **THEN** the banner line begins with `ASTRA BASIC ` followed by the git version string and `<N> BYTES FREE`

#### Scenario: Non-Astra targets retain VC83 BASIC startup message
- **WHEN** any other target (such as `build/basic_sim6502` or `build/basic_apple2`) starts up and prints the startup banner
- **THEN** the banner line begins with `VC83 BASIC ` followed by the version string and `<N> BYTES FREE`

### Requirement: OS executable header compatibility
`build/basic_astra83` SHALL retain the 4-byte `"VC83"` executable magic header at the start of its `HEADER` segment so the OS `API_EXEC` loader can load `BASIC.PRG`.

#### Scenario: OS loads basic_astra83 as BASIC.PRG
- **WHEN** `build/basic_astra83` is packaged as `B:BASIC.PRG` in `flash.img` and executed via OS `API_EXEC`
- **THEN** the first 4 bytes of the binary are `"VC83"` and the OS loads and starts BASIC cleanly

### Requirement: No VC83 naming references in Astra 83 target sources
The `targets/astra83/` directory, its filenames, its `.include` directives, and its target-specific documentation references SHALL use `astra83` naming with no remaining `vc83_serial` or `VC83` naming references (other than the `"VC83"` OS executable magic header).

#### Scenario: Source audit of targets/astra83/
- **WHEN** `targets/astra83/` is searched case-insensitively for `vc83`
- **THEN** the only match is the `"VC83"` executable magic header in `targets/astra83/astra83_startup.s`
