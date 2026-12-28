# i2c-spi-ergonomics Specification

## Purpose

Improves the ergonomics and cross-bus parity of VC83 BASIC's `I2C$`, `SPI$`, `I2CWRITE`, and `SPIWRITE` commands by accepting single-byte or string write payloads, SPI dummy-byte read counts with optional fill bytes, and varargs mixed byte/string writes.

## Requirements

### Requirement: Single-byte or string write phase in `I2C$`
In the 3-argument form `I2C$(port, out, n)`, `out` SHALL accept either a string or a numeric byte (`0`–`255`). When `out` is numeric, the interpreter SHALL transmit that single byte in the write phase (with repeated START) before reading `n` (`0`–`255`) bytes.

#### Scenario: Read register using a numeric byte address
- **WHEN** `I2C$(1, $24, 1)` is evaluated
- **THEN** the interpreter SHALL write the single byte `$24` without STOP, then read `1` byte with STOP and return it as a 1-byte string

#### Scenario: Read register using a multi-byte string address
- **WHEN** `I2C$(1, BUF$($01, $02), 4)` is evaluated
- **THEN** the interpreter SHALL write `[$01, $02]` without STOP, then read `4` bytes with STOP

#### Scenario: Out-of-range numeric byte raises out of range
- **WHEN** `I2C$(1, 256, 1)` or `I2C$(1, -1, 1)` is evaluated
- **THEN** the interpreter SHALL raise `ERR_OUT_OF_RANGE`

### Requirement: Dummy-byte reads in `SPI$`
The `SPI$` function SHALL accept a numeric read count `n` (`0`–`255`) in place of a TX string (`SPI$(port, n)` or `SPI$(port, out, n [, fill])`), clocking `n` dummy bytes of value `fill` (`0`–`255`, default `0`) and returning the `n` received bytes. Existing full-duplex `SPI$(port, tx$)` behavior SHALL be preserved.

#### Scenario: Clock dummy bytes without a write phase
- **WHEN** `SPI$(1, 4)` is evaluated
- **THEN** the interpreter SHALL exchange 4 `$00` bytes and return the 4 received bytes
- **AND** when `SPI$(1, "", 4, $FF)` is evaluated
- **THEN** the interpreter SHALL exchange 4 `$FF` bytes without a write phase and return the 4 received bytes

#### Scenario: Write single command byte then read dummy bytes
- **WHEN** `SPI$(1, $8F, 6)` is evaluated
- **THEN** the interpreter SHALL write `$8F` with CS held low, then exchange 6 `$00` bytes and release CS, returning the 6 received bytes
- **AND** when `SPI$(1, $8F, 6, $FF)` is evaluated
- **THEN** the interpreter SHALL write `$8F` with CS held low, then exchange 6 `$FF` bytes and release CS, returning the 6 received bytes

### Requirement: Single-byte or string write phase in `SPI$`
In 3- and 4-argument `SPI$` calls (`SPI$(port, out, n [, fill])` and `SPI$(port, out, tx$)`), `out` SHALL accept either a numeric byte (`0`–`255`) or a string, transmitting `out` with CS held low and RX discarded (or skipping the write phase when `out` is `""`) before the exchange phase.

#### Scenario: Write single command byte then full-duplex exchange
- **WHEN** `SPI$(1, $02, TX$)` is evaluated
- **THEN** the interpreter SHALL write `$02` with CS held low, then perform a full-duplex exchange of `TX$` and release CS

#### Scenario: Invalid 4th argument with string exchange raises error
- **WHEN** `SPI$(1, $8F, "AB", $FF)` is evaluated
- **THEN** the interpreter SHALL raise `ERR_TYPE_MISMATCH`

#### Scenario: Out-of-range length, fill, or command byte raises out of range
- **WHEN** `SPI$(1, 256)`, `SPI$(1, $8F, 4, 256)`, or `SPI$(1, 300, 4)` is evaluated
- **THEN** the interpreter SHALL raise `ERR_OUT_OF_RANGE`

### Requirement: Varargs mixed byte and string payloads in `I2CWRITE` and `SPIWRITE`
`I2CWRITE port, arg1 [, arg2, ...]` and `SPIWRITE port, arg1 [, arg2, ...]` SHALL accept one or more payload arguments, each being either a numeric byte (`0`–`255`) or a string, concatenating them in argument order (up to 255 total bytes) and transmitting the combined payload in a single I2C or SPI write transaction.

#### Scenario: Write literal bytes without BUF$
- **WHEN** `I2CWRITE 1, $10, 0` or `SPIWRITE 1, $06, $01` is executed
- **THEN** the interpreter SHALL transmit `[$10, $00]` or `[$06, $01]` as a single bus write transaction

#### Scenario: Write mixed bytes and strings
- **WHEN** `I2CWRITE 1, $01, DATA$` or `SPIWRITE 1, $02, ADDR$, PAYLOAD$` is executed
- **THEN** the interpreter SHALL transmit the concatenated bytes and strings as a single bus write transaction

#### Scenario: Single string argument preserves existing behavior
- **WHEN** `I2CWRITE 1, TX$` or `SPIWRITE 1, TX$` is executed
- **THEN** the interpreter SHALL transmit `TX$` as a single bus write transaction

#### Scenario: Payload exceeding 255 bytes or invalid byte raises out of range
- **WHEN** `I2CWRITE 1, STRING$(200, 1), STRING$(100, 2)` or `SPIWRITE 1, 256` is executed
- **THEN** the interpreter SHALL raise `ERR_OUT_OF_RANGE`
