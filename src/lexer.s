; SPDX-FileCopyrightText: 2022-2026 Willis Blackburn
;
; SPDX-License-Identifier: MIT

.include "lexer_data.inc"

.segment "PARSER"

; Encodes string using .byte and sets bit 7 (EOT) on the last character.

.macro name s
    .local @length
    @length = .strlen(s)

    .if (@length > 0)
        ; Output all characters *except* the last one, if any.
        .if (@length > 1)
            .repeat @length - 1, i
                .byte   .strat(s, i)
            .endrep
        .endif
        
        ; Output the last character, bitwise OR'd with EOT
        .byte   .strat(s, @length - 1) | EOT
    .else
        ; If string is empty then just output a single EOT byte.
        .byte   EOT
    .endif
.endmacro

keyword_counter .set 0

.macro name_table_entry s
        .byte   :+ - *
        name s
        keyword_counter .set keyword_counter + 1
.endmacro

.macro name_table_end
        .byte   0
.endmacro

keywords:
; $00..$0F: Delimiters ($00..$09), terminals ($0A..$0E), spare ($0F)
        name_table_entry ""             ; Index 0: placeholder for TOK_EOL ($00)
:       name_table_entry ","
:       name_table_entry ";"
:       name_table_entry "("
:       name_table_entry ")"
:       name_table_entry "NOT"
:       name_table_entry "THEN"
:       name_table_entry "TO"
:       name_table_entry "STEP"
:       name_table_entry ":"
        .repeat 6                       ; Pad $0A..$0F (non-printing terminals + spare)
:       name_table_entry ""
        .endrep
; $10..$1F: Operators ($10..$1D), unary ops ($1E..$1F)
:       name_table_entry "+"
:       name_table_entry "-"
:       name_table_entry "*"
:       name_table_entry "/"
:       name_table_entry "^"
:       name_table_entry "&"
:       name_table_entry "="
:       name_table_entry "<"
:       name_table_entry ">"
:       name_table_entry "<>"
:       name_table_entry "<="
:       name_table_entry ">="
:       name_table_entry "AND"
:       name_table_entry "OR"
        .repeat 2                       ; Pad $1E..$1F (TOK_UNARY_MINUS, TOK_UNARY_NOT)
:       name_table_entry ""
        .endrep
; $20..$3F: Unpadded I/O channels and platform custom syntax keywords
.ifdef enable_io_channels
:       name_table_entry "#0"
:       name_table_entry "#1"
:       name_table_entry "#2"
:       name_table_entry "#3"
:       name_table_entry "#4"
:       name_table_entry "#5"
:       name_table_entry "#6"
:       name_table_entry "#7"
.endif
.if .definedmacro(extension_custom_keywords)
        extension_custom_keywords
.endif
; $40..$7F: Core statements and core functions
KEYWORD_CORE_OFFSET = keyword_counter
.assert KEYWORD_CORE_OFFSET <= TOK_PRINT, error
:       name_table_entry "PRINT"
:       name_table_entry "?"
:       name_table_entry "LET"
:       name_table_entry "FOR"
:       name_table_entry "NEXT"
:       name_table_entry "IF"
:       name_table_entry "INPUT"
:       name_table_entry "READ"
:       name_table_entry "ON"
:       name_table_entry "GOTO"
:       name_table_entry "GOSUB"
:       name_table_entry "LIST"
:       name_table_entry "REM"
:       name_table_entry "RESTORE"
:       name_table_entry "DIM"
:       name_table_entry "DATA"
:       name_table_entry "POKE"
:       name_table_entry "POKEW"
:       name_table_entry "RUN"
:       name_table_entry "STOP"
:       name_table_entry "END"
:       name_table_entry "CONT"
:       name_table_entry "NEW"
:       name_table_entry "CLR"
:       name_table_entry "RETURN"
:       name_table_entry "POP"
:       name_table_entry "GET"
:       name_table_entry "PUT"
:       name_table_entry "SAVE"
:       name_table_entry "LOAD"
:       name_table_entry "LEN"
:       name_table_entry "STR$"
:       name_table_entry "CHR$"
:       name_table_entry "ASC"
:       name_table_entry "VAL"
:       name_table_entry "PEEK"
:       name_table_entry "PEEKW"
:       name_table_entry "ADR"
:       name_table_entry "INT"
:       name_table_entry "LOG"
:       name_table_entry "EXP"
:       name_table_entry "ABS"
:       name_table_entry "SGN"
:       name_table_entry "SQR"
:       name_table_entry "RND"
:       name_table_entry "LEFT$"
:       name_table_entry "RIGHT$"
:       name_table_entry "USR"
:       name_table_entry "MID$"
:       name_table_entry "FRE"
:       name_table_entry "INKEY$"
.ifdef enable_trig_functions
:       name_table_entry "SIN"
:       name_table_entry "COS"
:       name_table_entry "TAN"
:       name_table_entry "ATN"
.endif
; $80..$FF: Extension statements and functions (pad core to $80 only when extensions exist)
.if .definedmacro(extension_keywords)
        .repeat 64 - (keyword_counter - KEYWORD_CORE_OFFSET)
:       name_table_entry ""
        .endrep
        extension_keywords
.endif
:       name_table_end
.assert keyword_counter < 256, error

; Parses the next token from buffer using the DFA data tables in lexer_data.inc.
; Writes token characters or matched token byte into line_buffer.
; Reads using X (buffer_pos) and writes using Y (line_pos).
; Skips leading whitespace. Returns the next token in line_buffer at position line_pos, then the
; token value in the following positions. Updates line_pos.
; Returns the next token in A.
; DE SAFE

; Buffers must be page-aligned.
.assert <buffer = 0, error
.assert <line_buffer = 0, error

; Appends A to line_buffer and advances line_pos.
; Checks against MAX_LINE_LENGTH and raises ERR_LINE_TOO_LONG if exceeded.

append_line_buffer:
        ldy     line_pos
        cpy     #MAX_LINE_LENGTH
        bcs     @line_too_long
        sta     line_buffer,y
        iny
        sty     line_pos
        rts

@line_too_long:
        raise   ERR_LINE_TOO_LONG

next_token:
        ldx     buffer_pos
        dex                             ; Negate initial inx

@whitespace:
        inx
        lda     buffer,x                ; Load next character
        bne     @not_at_eol             ; Idempotent return if EOL reached
        rts

@not_at_eol:
        cmp     #' '                    ; Space?
        beq     @whitespace             ; Skip space

@init_dfa:
        jsr     append_line_buffer      ; Advance line_pos for token type byte
        sty     var_name_ptr            ; Start of token value in var_name_ptr
        lda     #>line_buffer           
        sta     var_name_ptr+1          ; High byte
        mva     #0, B                   ; B = current DFA state byte offset (relative to state_0)

@dfa_loop:
        ldy     B                       ; Y = state byte offset
        lda     state_0,y               ; Read terminal token tag at offset 0
        cmp     #$80                    ; Carry = 1 if bit 7 (case fold flag) set, else 0
        and     #$7F                    ; Forget the case fold flag
        sta     C                       ; Will need the terminal token without the case fold flag later
        lda     buffer,x                ; Read input character
        bcc     @char_ready             ; Carry clear -> no case folding needed
        cmp     #'a'
        bcc     @char_ready
        cmp     #'z'+1
        bcs     @char_ready
        and     #$DF                    ; Convert 'a'..'z' -> 'A'..'Z'
@char_ready:
        pha                             ; Save the character on the stack
        iny                             ; Y = state + 1 (transition count offset)
        lda     state_0,y               ; Read transition count
        beq     @finish_token           ; 0 transitions -> finish token matching
        sta     B                       ; Re-use B for counting down the number of transitions
        iny                             ; Y = state + 2 (first min_char offset)
@check_range:
        pla                             ; Read character from D
        pha                             ; Keep it on the stack
        sec
        sbc     state_0,y               ; A = char - min_char
        iny                             ; Y points to count_chars
        cmp     state_0,y               ; Compare (char - min_char) to count_chars
        bcs     @out_of_range           ; Carry set -> not in range [0, count-1]
        iny                             ; Y points to target_state byte offset
        lda     state_0,y
        sta     B                       ; B is once again the state byte offset relative to state_0
        pla                             ; Read character from stack
        jsr     append_line_buffer      ; Store in line_buffer
        inx
        bne     @dfa_loop               ; Unconditional

@out_of_range:
        iny                             ; Skip dest_state
        iny                             ; Point to next min_char
        dec     B                       ; Decrement number of remaining transition records
        bne     @check_range            ; If more than check them, else @finish_token

@finish_token:
        pla                             ; Don't need the character on the stack anymore
        stx     buffer_pos        
        ldy     line_pos                ; Always safe to set EOT bit on last character written
        lda     line_buffer-1,y         ; It will either be necessary (names, numbers),
        ora     #EOT                    ;     overwritten (single-character tokens), or discarded (strings)
        sta     line_buffer-1,y
        lda     C                       ; Read back the terminal token we saved earlier
        ldy     var_name_ptr            ; Get the line_pos+1 value we saved earlier
        sta     line_buffer-1,y         ; Save the terminal token into the position we reserved for it

; When we entered this function, line_pos was L. Now we have set up:
;     L   = the matched token
;     L+1 = the first character of the token value (var_name_ptr points here)
;     ...
;     L+n = the last character of the token value, with EOT bit set
; Note that n may be zero, if the first character didn't match anything in state 0; token will be NON_TERMINAL.
; Now we adjust the token and/or value encoding based on the token type.
; If SYMBOL or NAME, try to map the token value to a keyword. If matched, replace token at L with the keyword
; token and discard the value. Otherwise, just return the original toke and the full value.
; If NUM, everything is already formatted correctly, so just return.
; If STRING, the character at L+1 is a quote; replace it with the length byte and discard the last character of
; the value, which will be the end quote.
; All other tokens have no value, so discard the value before returning.

        cmp     #TOK_NUM
        beq     @encode_number
        cmp     #TOK_STRING
        beq     @encode_string

; If we get here then we have a symbol or a name. Look it up in `keywords` name tables, and if successful,
; output that token instead. Note: Although we have one keyword table, we have separate tokens for symbols and
; names, because if we can't tokenize the keyword, the parser has to be able to distinguish between them.

@encode_symbol_or_name:
        ldax    #keywords
        jsr     find_name
        bcs     @return_terminal_token
        cmp     #KEYWORD_CORE_OFFSET    ; Dispatchable keyword ($40+)?
        bcc     @store_token            ; Below $40: token == keyword index
        adc     #(TOK_PRINT - KEYWORD_CORE_OFFSET - 1) ; C=1 from CMP; map to $40+
@store_token:
        ldy     var_name_ptr            ; Reload line_pos+1 since find_name clobbered it
        sta     line_buffer-1,y         ; Overwrite the original token with the keyword token
        sty     line_pos                ; This will become the new line_pos since we replaced the token
@encode_number:
        rts

; When we get here the buffer looks like this:
; T"XYZZY"
; ^ the TOK_STRING token
;  ^ var_name_ptr
;         ^ line_pos (one last the ending quote, which has EOT set)
; We replace the beginning quote with the string length, excluding the end quote, which remains to
; make LIST easier to implement. The length is (line_pos - 1) - (var_name_ptr + 1)
; or (line_pos - var_name_ptr - 2).

@encode_string:
        lda     line_pos
        sbc     var_name_ptr            ; Carry will be set because we got here via CMP + BEQ
        sbc     #2
        ldy     var_name_ptr            ; Will point to the quote at the start of the string
        sta     line_buffer,y           ; Replace with length byte

@return_terminal_token:
        lda     C
        rts

