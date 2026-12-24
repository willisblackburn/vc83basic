# Spec Delta

## Purpose

Defines VC83 BASIC SPI configuration and transfer commands (`SPIOPEN` and `SPI$`), providing ergonomic half-duplex command-and-read transfers with per-port configurable dummy bytes alongside full-duplex SPI exchanges.

## ADDED Requirements

### Requirement: SPIOPEN configures a per-port dummy byte
The VC83 BASIC interpreter SHALL accept an optional fifth numeric argument `dummy` (`0..255`) in `SPIOPEN port, cs [, mode [, clk_div [, dummy]]]` and store it per port (`0..15`). When `dummy` is omitted in `SPIOPEN`, or at interpreter startup/reset, the port's dummy byte SHALL default to `$FF`.

#### Scenario: Default dummy byte when omitted
- **WHEN** the user executes `SPIOPEN 2, 0` or `SPIOPEN 2, 0, 0, 4`
- **THEN** the SPI controller on port 2 is configured with the specified parameters and port 2's dummy byte is set to `$FF`

#### Scenario: Explicit dummy byte
- **WHEN** the user executes `SPIOPEN 2, 0, 0, 4, $00`
- **THEN** port 2's dummy byte is set to `$00` without affecting other ports

#### Scenario: Reset dummy byte on subsequent SPIOPEN
- **WHEN** the user executes `SPIOPEN 2, 0, 0, 4, $00` and later executes `SPIOPEN 2, 0, 0, 4`
- **THEN** port 2's dummy byte is reset to `$FF`

#### Scenario: Reject out-of-range dummy byte
- **WHEN** the user executes `SPIOPEN 2, 0, 0, 4, 256` or `SPIOPEN 2, 0, 0, 4, -1`
- **THEN** the interpreter raises an out-of-range error (`ERR: RANGE`)

### Requirement: SPI$ accepts a numeric read length or a transmit string as its final argument
The VC83 BASIC interpreter SHALL evaluate the final argument of `SPI$(port, [cmd$,] tx_or_rxlen)` polymorphically. A string `tx$` SHALL perform a full-duplex exchange returning the received bytes; a numeric `rx_len` (`0..255`) SHALL transmit `rx_len` copies of the port's configured dummy byte and return the received bytes. In the 3-argument form, `cmd$` SHALL first be written with CS held asserted (skipped if empty) before the exchange or read releases CS.

#### Scenario: Three-argument half-duplex read with numeric length
- **WHEN** port 2 is opened with `SPIOPEN 2, 0, 0, 4` and the user evaluates `SPI$(2, BUF$(3, 0, 0, 0), 1)`
- **THEN** the interpreter writes `$03, $00, $00, $00` while holding CS low, clocks out 1 byte of `$FF`, releases CS, and returns a 1-byte string containing the received byte

#### Scenario: Two-argument half-duplex read with custom dummy byte
- **WHEN** port 2 is opened with `SPIOPEN 2, 0, 0, 4, $AA` and the user evaluates `SPI$(2, 4)`
- **THEN** the interpreter clocks out 4 bytes of `$AA` in a single CS-asserted transaction and returns a 4-byte string of the received bytes

#### Scenario: Zero-length numeric read
- **WHEN** the user evaluates `SPI$(2, BUF$(3, 0, 0, 0), 0)`
- **THEN** the interpreter writes `$03, $00, $00, $00`, releases CS, and returns the empty string `""`

#### Scenario: Preserve full-duplex string exchange
- **WHEN** the user evaluates `SPI$(2, BUF$(1, $80, 0))` or `SPI$(2, BUF$(3, 0, 0, 0), BUF$(0))`
- **THEN** the interpreter performs the full-duplex exchange using the provided string bytes and returns the received bytes

#### Scenario: Reject out-of-range numeric read length
- **WHEN** the user evaluates `SPI$(2, 256)` or `SPI$(2, BUF$(3), -1)`
- **THEN** the interpreter raises an out-of-range error (`ERR: RANGE`)

#### Scenario: Enforce argument types on port and cmd$
- **WHEN** the user evaluates `SPI$("2", 1)` or `SPI$(2, 3, 1)`
- **THEN** the interpreter raises a type mismatch error (`ERR: TYPE`)
