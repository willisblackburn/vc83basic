; SPDX-FileCopyrightText: 2022-2026 Willis Blackburn
;
; SPDX-License-Identifier: MIT

; Copies bytes from a source address to a destination address.
; The source and destination byte ranges must not overlap unless the destination address is lower than the
; source address.
; On exit, src_ptr and dst_ptr will both have increased by size.
; src_ptr = source
; dst_ptr = destination (must be <=src_ptr)
; size = number of bytes to copy
; Alternate entry points:
; copy_a accepts a size < 256 bytes in A.
; BC SAFE, DE SAFE

copy_y_from:
        stax    src_ptr                 ; AX is src_ptr; dst_ptr must already be set
        tya                             ; Y is size
copy_a:
        ldx     #0
copy:
        stax    size                    ; Length into size; X will be the number of 256-byte blocks to copy
        ora     size+1                  ; Check for size = 0
        beq     @done                   ; Just skip everything
        lda     #0                      ; Low byte of #256
        sec
        sbc     size                    ; Subtract size from 256; this is initial Y value for short block
        tay                             ; Into Y
        beq     @next_byte              ; Even number of blocks; skip all the short block stuff
        lda     src_ptr                 ; Add size % 256 to source_ptr (C=0 since size != 0 borrowed)
        adc     size
        sta     src_ptr
        bcs     @src_has_carry          ; Need to add 1 to src_ptr high byte; can just skip decrement instead
        dec     src_ptr+1
@src_has_carry:
        clc                             ; Add size % 256 to dst_ptr
        lda     dst_ptr
        adc     size
        sta     dst_ptr
        bcs     @dst_has_carry
        dec     dst_ptr+1
@dst_has_carry:
        inx                             ; Add 1 to number of blocks to account for short block

; Once we get here, X is >0, and either:
; There are X 256-byte blocks to copy, and Y is 0.
; There are X-1 256-byte blocks to copy, plus one short block, and Y is (256 - size of short block).

@next_byte: 
        lda     (src_ptr),y             ; Copy one byte
        sta     (dst_ptr),y                
        iny                             ; Next byte
        bne     @next_byte              ; More to move
        inc     src_ptr+1               ; Add 256
        inc     dst_ptr+1               ; to both src_ptr and dst_ptr
        dex                             ; Decrement number of blocks
        bne     @next_byte              ; More to move

@done:
        rts

; Copy bytes backwards from a source address to a destination address.
; Used when the source and destination byte ranges overlap and destination address is higher than the source address.
; Returns src_ptr and dst_ptr set to their original values, so can also be used for non-overlapping copies, when we
; want to retain the src_ptr and dst_ptr values.
; src_ptr = source
; dst_ptr = destination (must be <=src_ptr if overlapping)
; size = number of bytes to copy
; Alternate entry points:
; BC SAFE, DE SAFE

reverse_copy:
        stax    size                    ; Length into size
        txa                             ; X is the number of 256-byte blocks to move;
        clc                             ; Move src_ptr and dst_ptr up to the remainder block
        adc     src_ptr+1
        sta     src_ptr+1
        txa
        clc
        adc     dst_ptr+1
        sta     dst_ptr+1
        inx                             ; X is number of blocks including partial block
        ldy     size                    ; The size of the partial block
        beq     @next_block
        bne     @decrement
@next_byte:
        lda     (src_ptr),y             ; Copy one byte
        sta     (dst_ptr),y
@decrement:
        dey
        bne     @next_byte
        lda     (src_ptr),y             ; Handle Y=0
        sta     (dst_ptr),y
@next_block:
        dex                             ; Any more blocks?
        beq     @done                   ; Nope
        dec     src_ptr+1               ; Back up address 256 bytes
        dec     dst_ptr+1
        bne     @decrement              ; Unconditional since we'll never copy into zero page
@done:
        rts

; Reads forward and finds the next non-whitespace character, which might be 0.
; read_ptr = the read address
; Y = the starting position
; Returns the next non-whitespace character in A and the position of that character in Y. If Z is set on return,
; it means the character read was 0.

continue_skip_whitespace:
        iny
skip_whitespace:
        lda     (read_ptr),y
        beq     @done
        cmp     #' '
        beq     continue_skip_whitespace
@done:
        rts

; Converts the 16-bit line number from (line_ptr) to FP in FP0.
; Y = Line::number (modified)
; AX = line number (modified)

line_number_to_fp:
        ldy     #Line::number+1         ; Load line number high byte
        lda     (line_ptr),y
        tax                             ; Move into X
        dey                             ; Position of line number low byte
        lda     (line_ptr),y
        jmp     int_to_fp

; Updates buffer_pos with X, and stores the string length (X-1) in buffer[0].
; X = next buffer write position (modified)
; buffer[0] = X - 1
; buffer_pos = X

finalize_buffer_string:
        stx     buffer_pos              ; Update buffer_pos
        dex                             ; Length of string
        stx     buffer                  ; Store length at buffer[0]
        rts

; Gets a single byte and returns it in A.
; The last instruction loads A, so this function will return with the Z and N flags set accordingly.
; X SAFE, BC SAFE, DE SAFE

get_byte:
        ldy     line_pos                ; Read line_pos into Y and increment
        inc     line_pos
        lda     (line_ptr),y            ; Load and return the byte
        rts

; EORs the next byte from the stream with a value in A, which sets the Z flag if the values were the same.
; X SAFE, BC SAFE, DE SAFE

peek_byte:
        ldy     line_pos                ; Read line_pos into Y and increment
        lda     (line_ptr),y            ; Load and return the byte
        rts
