; SPDX-FileCopyrightText: 2026 Willis Blackburn
;
; SPDX-License-Identifier: MIT

; ===========================================================================
; VC83 Generic Bank-Call Trampoline (Window C: $C000-$CFFF)
;
; Keeps core BASIC dispatch unaware of bank switching. Each banked entry
; point defines a 6-byte stub in unbanked CODE via `bank_stub <target>`.
; `bank_call` saves the prior BANK_SELECT_C on the hardware stack, maps the
; target bank into Window C, calls the target, and restores BANK_SELECT_C
; while preserving A, X, Y, and processor flags on both entry and exit.
; ===========================================================================

.zeropage

bank_ptr:       .res 2                  ; Target address pointer for bank_call
bank_a:         .res 1                  ; Saved A register across bank switch
bank_p:         .res 1                  ; Saved processor flags across bank switch

.code

.macro bank_stub target
        .ident(.concat(.string(target), "_stub")):
        jsr     bank_call
        .byte   <.bank(target)
        .word   target
.endmacro

bank_call:
        sta     bank_a                  ; Save entry A
        php                             ; Save entry processor flags
        pla
        sta     bank_p
        pla                             ; Pop stub return address (points to bank - 1)
        sta     bank_ptr
        pla
        sta     bank_ptr+1
        lda     BANK_SELECT_C           ; Save caller's Bank C on hardware stack
        pha
        phy                             ; Save entry Y
        ldy     #1                      ; Read target bank byte from stub descriptor
        lda     (bank_ptr),y
        sta     BANK_SELECT_C           ; Map Window C to target bank
        iny                             ; Read target address low byte
        lda     (bank_ptr),y
        pha
        iny                             ; Read target address high byte
        lda     (bank_ptr),y
        sta     bank_ptr+1
        pla
        sta     bank_ptr                ; bank_ptr = target address
        ply                             ; Restore entry Y
        lda     bank_p                  ; Restore entry flags and A
        pha
        lda     bank_a
        plp
        jsr     @dispatch               ; Invoke banked target; returns here
        sta     bank_a                  ; Save exit A
        php                             ; Save exit processor flags
        pla
        sta     bank_p
        pla                             ; Restore caller's Bank C
        sta     BANK_SELECT_C
        lda     bank_p                  ; Restore exit flags and A
        pha
        lda     bank_a
        plp
        rts                             ; Return directly to original caller

@dispatch:
        jmp     (bank_ptr)
