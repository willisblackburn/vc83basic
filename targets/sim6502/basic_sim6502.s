; SPDX-FileCopyrightText: 2022-2026 Willis Blackburn
;
; SPDX-License-Identifier: MIT

enable_io_channels = 1

.include "sim6502.inc"
.include "basic.s"
.include "main.s"
.include "sim6502_startup.s"
.include "sim6502_init.s"
.include "sim6502_extension.s"
.include "sim6502_io.s"
