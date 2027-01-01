; SPDX-FileCopyrightText: 2022-2026 Willis Blackburn
;
; SPDX-License-Identifier: MIT

; Functions that decode the tokenized program for display on the console.
; Most functions decode from the line pointed to by line_ptr, using line_pos as the read position,
; and render the line in buffer, using buffer_pos as the write position.

; LIST statement:
; Scans through the program and prints each line.
; We use line_ptr and next_line_ptr to list the program.
; It's possible that LIST is being called from within the program, so we save the existing next_line_ptr value
; on the stack and restore it after so we can resume execution after the LIST statement.

.assert TOK_PRINT = $40, error

exec_list:
        ldphaa  next_line_ptr
        ldpha   next_line_pos
        jsr     reset_next_line_ptr
        lda     #$FF
        sta     line_number             ; Set line number to max in case user did not provide arguments
        sta     line_number+1
        sta     prev_line_number        ; Initialize previous line number to $FFFF
        sta     prev_line_number+1
        jsr     peek_byte               ; Look to see if there are arguments
        beq     @next_line              ; Nothing after LIST, just go
.ifdef enable_io_channels
        jsr     evaluate_expression     ; Evaluate first arg (filename$ or start line)
        bne     @filename               ; Non-zero expr_type means string filename
        jsr     @set_start_line         ; Numeric arg 1: set start line
        jsr     @parse_end_line         ; Optional numeric arg 2: set end line
        jsr     peek_byte               ; Reject 3rd arg when no filename was given
        bne     @syntax_err
        beq     @next_line              ; Unconditional: Z=1

@filename:
        jsr     push_pending            ; Preserve filename string while evaluating line range
        lda     #$FF
        sta     line_number             ; Restore max line number (string alloc borrows line_number)
        sta     line_number+1
        jsr     peek_byte               ; Optional start line after filename?
        beq     @open_file
        inc     line_pos                ; Skip ','
        jsr     @eval_start_line        ; Evaluate numeric start line and find it
        jsr     @parse_end_line         ; Optional numeric end line

@open_file:
        jsr     pop_string_src          ; Restore filename into src_ptr, length in A (and (BC))
        jsr     list_open               ; Open destination file on channel 7
        bcc     @next_line
        jmp     raise_io_error

@eval_start_line:
        jsr     evaluate_expression
        bne     @type_err               ; Start line must be numeric
@set_start_line:
        jsr     truncate_fp_to_int      ; Line number in AX
        jmp     find_line               ; Stores start line in line_number and sets next_line_ptr

@parse_end_line:
        jsr     peek_byte               ; Another argument?
        beq     @parse_done
        inc     line_pos                ; Skip ','
        jsr     evaluate_expression
        bne     @type_err               ; End line must be numeric
        jsr     truncate_fp_to_int
        stax    line_number             ; Save ending line number
@parse_done:
        rts

@type_err:
        jmp     raise_type_mismatch

@syntax_err:
        jmp     raise_syntax_error
.else
        jsr     get_line_number         ; Go get start line number
        jsr     find_line               ; Stores the line number in line_number
        jsr     peek_byte               ; Anything else?
        beq     @next_line              ; Nope: the value in line_number becomes the terminating line number
        inc     line_pos                ; There's another arg, so skip over the ','
        jsr     get_line_number         ; Save the ending line number in line_number
        stax    line_number
.endif

@next_line:
        jsr     compare_next_line_to_target ; Verify we haven't crossed the ending line number
        bcc     @print                  ; < limit => print it 
        bne     @done                   ; > limit => stop listing

@print:
        mvaa    next_line_ptr, line_ptr
        ldy     #Line::number+1         ; Load line number into AX to compare with prev_line_number
        lda     (line_ptr),y
        tax
        dey
        lda     (line_ptr),y
        cmp     prev_line_number
        bne     @with_num
        cpx     prev_line_number+1
        bne     @with_num
        jsr     list_line_no_num        ; Consecutive line sharing number: list statements only
        jmp     @listed

@with_num:
        stax    prev_line_number        ; Record new line number
        jsr     list_line
@listed:
        beq     @done                   ; If it was zero bytes then no more lines
        jsr     print_buffer
        jsr     newline
        jsr     advance_next_line_ptr
        bne     @next_line              ; Unconditional: advance_next_line_ptr leaves Y=3 (Z=0)

@done:
.ifdef enable_io_channels
        jsr     list_close              ; Close list file if opened, restoring channel 0
        bcc     @close_ok
        jmp     raise_io_error

@close_ok:
.endif
        plsta   next_line_pos
        plstaa  next_line_ptr
        rts

; Outputs a line with a line number and all statements separated by ':'.
; Alternate entry list_line_no_num omits the line number prefix.
; line_ptr = the line to write
; Returns Z=1 (A=0) if line_ptr points to the null sentinel line, else Z=0.

.assert Line::next_line_offset = 0, error

list_line_no_num:
        ldy     #Line::next_line_offset ; Load next_line_offset
        lda     (line_ptr),y
        beq     list_null_line          ; If it's the null statement then we're at the end of the program
        lda     #0                      ; Clear buffer[0] so add_whitespace never sees stale data
        sta     buffer
        mva     #1, buffer_pos          ; Start writing at buffer[1] (length byte is buffer[0])
        bne     list_line_statements    ; Unconditional: A is 1 (Z=0)

list_line:
        ldy     #Line::next_line_offset ; Load next_line_offset
        lda     (line_ptr),y
        beq     list_null_line          ; If it's the null statement then we're at the end of the program
        jsr     line_number_to_fp
        jsr     fp_to_string

list_line_statements:
        mva     #.sizeof(Line), line_pos

@next:
        jsr     list_statement
        ldy     #Line::next_line_offset
        lda     line_pos                ; Current position
        cmp     (line_ptr),y            ; At next line offset?
        bcs     @finish                 ; Yep
        lda     #':'                    ; Else write ':' and next statement
        jsr     append_buffer
        bcc     @next

@finish:
        ldx     buffer_pos
        jmp     finalize_buffer_string

list_null_line:
        sta     buffer                  ; Store 0 length
        rts

; Outputs a statement.

list_statement:
        inc     line_pos                ; Skip past the next statement offset

@next_token:
        jsr     get_byte                ; Get next token byte
        bne     @not_eol                ; 0 = TOK_EOL
@done:
        rts

@not_eol:
        cmp     #TOK_NUM
        beq     @list_num_or_name
        cmp     #TOK_NAME
        beq     @list_num_or_name
        cmp     #TOK_STRING
        beq     @list_string
        sta     C                       ; Save token in C
        cmp     #TOK_PRINT              ; Dispatchable keyword ($40+)?
        bcc     @lookup_keyword         ; Below $40: keyword index == token
        sbc     #(TOK_PRINT - KEYWORD_CORE_OFFSET) ; C=1 from CMP; map to keywords index
@lookup_keyword:
        tay
        ldax    #keywords
        jsr     expand_tokenized_name
        lda     C                       ; Get back the original token
        sbc     #TOK_PRINT              ; C=1 from expand_tokenized_name; < $40 clears carry
        bcc     @skip_statement_space   ; Not a statement or function
        jsr     get_dispatch_flags      ; Get 4-bit prolog/epilog flags in A
        and     #$03                    ; Epilog bits non-zero -> function, zero -> statement
        bne     @skip_statement_space
        jsr     peek_byte               ; Check if more tokens on line
        beq     @skip_statement_space   ; If at EOL, don't add space
        jsr     add_whitespace          ; Space after keyword (ignores '?')

@skip_statement_space:
        lda     C                       ; Get back original token
        cmp     #TOK_DATA
        beq     @rem_data_loop
        cmp     #TOK_REM
        beq     @rem_data_loop
        cmp     #TOK_ERR
        bne     @next_token

@rem_data_loop:
        jsr     get_byte
        beq     @done
        jsr     append_buffer
        bne     @rem_data_loop          ; Unconditional

@list_string:
        jsr     add_whitespace
        inc     line_pos                ; Skip the length byte
        lda     #'"'
        bne     @append

@list_num_or_name:
        jsr     add_whitespace
@num_name_loop:
        jsr     get_byte
@append:
        pha
        and     #<~EOT
        jsr     append_buffer
        pla
        bpl     @num_name_loop
        bmi     @next_token             ; Unconditional


; Given a name table index obtained from a token, list the name from the name table.
; AX = pointer to the start of the name table
; Y = index number

expand_tokenized_name:
        jsr     lookup_name             ; Get the statement name
        ldy     #0
        lda     (name_ptr),y
        and     #<~EOT                  ; In case EOT is set
        sec
        sbc     #'?'                    ; Skip whitespace if character outside the range '?'-'Z'
        cmp     #28
        bcs     @next_name_byte
        jsr     add_whitespace

@next_name_byte:
        lda     (name_ptr),y
        cmp     #EOT                    ; Sets C=1 if EOT bit was set
        and     #<~EOT                  ; Clear if it was (preserves C)
        jsr     append_buffer           ; Preserves C
        iny                             ; Preserves C
        bcc     @next_name_byte         ; Loop if EOT was not set
        rts

; Adds whitespace to the output if necessary.
; Whitespace is necessary if buffer_pos > 0 and if buffer[buffer_pos-1] is a name character or is a ')' or '"'.
; Y SAFE, BC SAFE, DE SAFE

add_whitespace:
        ldx     buffer_pos              ; Current write position
        beq     @done                   ; Just return if it's zero
        lda     buffer-1,x              ; Get buffer[x-1]
        cmp     #'$'
        beq     append_buffer_space
        cmp     #')'
        beq     append_buffer_space
        cmp     #'"'
        beq     append_buffer_space
        cmp     #'_'
        beq     append_buffer_space
        sec
        sbc     #'0'
        cmp     #10
        bcc     append_buffer_space
        sbc     #'A'-'0'
        cmp     #26
        bcc     append_buffer_space

@done:
        rts

; Writes a single byte to buffer at position buffer_pos and increments buffer_pos.
; Does not check for buffer overflow; we assume this can't happen.
; INC will leave zero flag set as long as buffer_pos hasn't overrun.
; A = the byte to write (preserved)
; buffer_pos = the buffer position (updated)
; Y SAFE, BC SAFE, DE SAFE

append_buffer_space:
        lda     #' '

append_buffer:
        ldx     buffer_pos              ; Load position
        inc     buffer_pos              ; Increment position
        sta     buffer,x                ; Store A in buffer
        rts
