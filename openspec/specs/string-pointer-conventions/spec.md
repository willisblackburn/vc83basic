# string-pointer-conventions Specification

## Purpose

Defines the register ownership and dereferencing conventions separating string header pointers from dereferenced string data pointers in VC83 BASIC, eliminating dual-purpose pointer ambiguity and redundant target/core helper patterns while preserving exact BASIC runtime behavior across all build targets.

## Requirements

### Requirement: S0 holds only undereferenced string header pointers
Throughout expression evaluation, variable assignment, and stack operations, `S0` SHALL exclusively represent the header pointer of the last evaluated string (pointing to its length byte, or `$0000` for an uninitialized string) and SHALL NOT be overwritten with a dereferenced data pointer (`&data[0]`). `S1` SHALL remain available as a secondary string header pointer register.

#### Scenario: Expression evaluation leaves string header in S0
- **WHEN** the interpreter evaluates any string expression (literal, string variable, array element, concatenation, or string-returning function)
- **THEN** `S0` holds the resulting string header address (or `$0000` for an uninitialized string variable) and `expr_type` equals `TYPE_STRING`

#### Scenario: Read and input publish string header in S0
- **WHEN** `INPUT` or `READ` parses a string value into heap memory at `string_ptr`
- **THEN** the string parser updates `S0` to `string_ptr` directly so callers can invoke `assign_variable` without duplicating `string_ptr` to `S0` copies

### Requirement: Dereferenced string data pointers live exclusively in src_ptr and dst_ptr
Any routine that reads or writes string character bytes SHALL dereference a string header pointer (`S0`, `string_ptr`, or an `AY` header address) into `src_ptr` or `dst_ptr` using the shared dereferencing helpers, which return the string length in `A` (`0` for `$0000`) and preserve the header pointer in `BC`.

#### Scenario: Dereferencing a normal or NULL string into src_ptr or dst_ptr
- **WHEN** a caller dereferences a non-null string header into `src_ptr` or `dst_ptr`
- **THEN** the target pointer equals `header + 1` (first character byte), `A` equals the string's length byte (`0..255`), and `BC` equals the header address
- **AND WHEN** the header pointer is `$0000`
- **THEN** `A` equals `0` without reading address `$0000`

#### Scenario: String allocation for copy dereferences string_ptr into dst_ptr
- **WHEN** a caller allocates an output string for copying or filling
- **THEN** the allocator allocates the string at `string_ptr` and dereferences `string_ptr` into `dst_ptr` with the length in `A` and `Y`

#### Scenario: String comparison and concatenation operate without S1 data pointers
- **WHEN** the interpreter executes string comparison (`=`, `<>`, `<`, `<=`, `>`, `>=`) or string concatenation (`&`)
- **THEN** string comparison dereferences the two operands into `src_ptr` and `dst_ptr`, and string concatenation writes into `dst_ptr` while sequentially copying each source operand from `src_ptr` with `S0` untouched as a header register

### Requirement: Target I/O and extensions follow the src_ptr/dst_ptr convention with no dead helpers
All target build configurations (`vc83_serial`, `sim6502`, `atari`, `ac6502`, `apple2`, `apple1`) and VC83 extension routines (`PROLOG_POP_STRING` handlers, `OPEN`/`DIR`/`SAVE`/`LOAD`/`MOUNT`/`EXEC`/`SOURCE`, `BUF$`/`SPI$`/`I2C$`/`LE`/`BE`) SHALL consume dereferenced string data from `src_ptr`, SHALL NOT perform redundant push-then-pop round-trips when no intervening evaluation or allocation occurs, and SHALL pass string length directly without duplicating OS path-open setup.

#### Scenario: All targets build and pass tests under the unified convention
- **WHEN** all VC83 BASIC targets and the unit test suite are built and executed
- **THEN** every target assembles without errors and every existing and new string, expression, parser, and program test passes

#### Scenario: VC83 filesystem and bus commands behave identically
- **WHEN** `OPEN`, `DIR`, `SAVE`, `LOAD`, `LIST "file"`, `SOURCE`, `MOUNT`, `EXEC`, `BUF$`, `SPI$`, `I2C$`, `LE`, and `BE` execute on VC83
- **THEN** each command reads the exact string data from `src_ptr` with the exact byte length and produces identical observable behavior to before the refactor
