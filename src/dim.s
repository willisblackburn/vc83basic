; SPDX-FileCopyrightText: 2022-2026 Willis Blackburn
;
; SPDX-License-Identifier: MIT

; DIM statement:

exec_dim:
        inc     line_pos                ; Skip TOK_NAME
        jsr     get_name                ; Get the name and type
        lda     arity                   ; See if it's an array name
        bpl     @invalid_variable       ; Nope
        jsr     find_array              ; Evaluate dimensions (A = $FF) and look up in array table
        bcc     raise_exists
        jsr     dimension_array         ; Go do it
        jsr     peek_byte               ; Check for comma (more arrays)
        beq     @done                   ; No more arrays
        inc     line_pos                ; Skip ','
        bne     exec_dim                ; Unconditional: loop for next array

@done:
        rts

@invalid_variable:
        jmp     raise_invalid_variable

raise_exists:
        raise   ERR_EXISTS