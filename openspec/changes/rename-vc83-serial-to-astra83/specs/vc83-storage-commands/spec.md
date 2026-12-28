# Spec Delta

## MODIFIED Requirements

### Requirement: MOUNT statement forwards DEVCTL_MOUNT to VC83 OS
The `astra83` BASIC target SHALL provide a `MOUNT <path$>` statement that evaluates a single string expression and invokes OS `API_DEVCTL` (`$E003`) with command `DEVCTL_MOUNT` (`$03`), `path_ptr` pointing to the evaluated string's character data, and `path_len` set to the string's length in bytes.

#### Scenario: Mount a storage volume or subdirectory with a string literal
- **WHEN** a user executes `MOUNT "A:/GAMES"` in immediate mode or in a running program
- **THEN** BASIC evaluates `"A:/GAMES"` and calls `API_DEVCTL` with `A = DEVCTL_MOUNT` (`$03`), `path_ptr` referencing `"A:/GAMES"`, and `path_len = 8`
- **AND** execution continues normally when `API_DEVCTL` returns with Carry clear

#### Scenario: Mount a network share using a string expression
- **WHEN** a user executes `H$ = "192.168.1.10" : MOUNT "N:" & H$ & "/vc83"`
- **THEN** BASIC evaluates the concatenated string `"N:192.168.1.10/vc83"` and passes its pointer and length to `API_DEVCTL` with `A = DEVCTL_MOUNT` (`$03`)

#### Scenario: Program listing preserves MOUNT syntax
- **WHEN** a user enters `10 MOUNT "N:10.0.0.1/share"` and runs `LIST`
- **THEN** BASIC prints `10 MOUNT "N:10.0.0.1/share"`

### Requirement: UMOUNT statement forwards DEVCTL_UMOUNT to VC83 OS
The `astra83` BASIC target SHALL provide a `UMOUNT <path$>` statement that evaluates a single string expression and invokes OS `API_DEVCTL` (`$E003`) with command `DEVCTL_UMOUNT` (`$04`), `path_ptr` pointing to the evaluated string's character data, and `path_len` set to the string's length in bytes.

#### Scenario: Unmount a mounted drive
- **WHEN** a user executes `UMOUNT "A:"` or `UMOUNT "N:"`
- **THEN** BASIC evaluates the string expression and calls `API_DEVCTL` with `A = DEVCTL_UMOUNT` (`$04`), `path_ptr` referencing the string data, and `path_len = 2`
- **AND** execution continues normally when `API_DEVCTL` returns with Carry clear

#### Scenario: Program listing preserves UMOUNT syntax
- **WHEN** a user enters `20 UMOUNT "N:"` and runs `LIST`
- **THEN** BASIC prints `20 UMOUNT "N:"`
