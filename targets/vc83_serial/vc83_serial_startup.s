; SPDX-FileCopyrightText: 2022-2026 Willis Blackburn
;
; SPDX-License-Identifier: MIT

.export startup
.import __MAIN_START__, __ONCE_LOAD__, __ONCE_SIZE__
.import __BANK_C_SIZE__, __BANK_D_SIZE__

.segment "HEADER"

        .byte   "VC83"                  ; Executable magic header
        .word   startup                 ; Start address ($0800)
        .word   __MAIN_START__          ; Segment 0 load offset ($0800)
        .byte   $00                     ; Segment 0 load segment ($00)
        .word   __ONCE_LOAD__ + __ONCE_SIZE__ - __MAIN_START__ ; Segment 0 byte size

.segment "BANK_C_HDR"

        .word   $0000                   ; Bank C load offset ($0C000)
        .byte   $0C                     ; Bank C load segment ($0C)
        .word   __BANK_C_SIZE__         ; Bank C byte size

.segment "BANK_D_HDR"

        .word   $0000                   ; Bank D load offset ($0D000)
        .byte   $0D                     ; Bank D load segment ($0D)
        .word   __BANK_D_SIZE__         ; Bank D byte size

.segment "STARTUP"

startup:
        cld                             ; Clear decimal flag
        ldx     #$FF
        txs                             ; Initialize the stack to $FF
        mva     #$0A, BANK_SELECT_A     ; Map $A000-$AFFF to native RAM ($0A000)
        mva     #$0B, BANK_SELECT_B     ; Map $B000-$BFFF to native RAM ($0B000)
        jsr     initialize_target
        jsr     main
@halt:
        jmp     @halt                   ; Nowhere to go on this platform
