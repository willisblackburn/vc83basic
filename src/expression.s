; SPDX-FileCopyrightText: 2022-2026 Willis Blackburn
;
; SPDX-License-Identifier: MIT

; stack must be page-aligned
.assert <stack = 0, error

; We depend on the values being at offset 0.
.assert Value::number_value = 0, error
.assert Value::string_value_ptr = 0, error

.assert TOK_ADD = $10, error
.assert PR_OPEN_PAREN = TYPE_NUMBER, error

; Evaluates an expression and leaves the result in FP0 (number) or S0 (string header), with type in expr_type.
; An expression is a primary expression, optionally followed by a binary operator and another expression.
; If we're here, there *must* be an expression. The expression ends when we don't find a binary operator
; after the primary expression.

evaluate_expression:
        phzp    VAR_NAME_STATE, VAR_NAME_STATE_SIZE         ; Remember the decoded name
        lda     #PR_OPEN_PAREN          ; Push the open paren, which will never be removed by process_operators
after_operator:
        jsr     push_operator
next_expression:
        jsr     @primary                ; Evaluate primary expression (including unary ops)
        jsr     peek_byte               ; Check if an operator follows
        and     #$F0
        cmp     #TOK_ADD
        beq     @operator
        lda     #PR_CLOSE_PAREN         ; Process any operators not yet processed (except open paren)
        jsr     process_operators
        inc     op_stack_pos            ; Pop the open paren
        plzp    VAR_NAME_STATE, VAR_NAME_STATE_SIZE         ; Recover the decoded name
        lda     expr_type               ; Return expr_type in A and set flags (Z=1 for number, Z=0 for string)
        rts

@operator:
        jsr     get_byte                ; Return the operator in A
        and     #$0F                    ; Get the operator number
        pha                             ; Keep on the stack while we process higher-precedence operators
        lsr     A                       ; Divide by 2        
        tax                             ; Move into X to use as index
        lda     operator_precedence_table,x ; Look up the precedence value
        jsr     process_operators       ; Handle operators >= the precedence of this operator
        jsr     push_pending            ; Push result for the new operator
        pla                             ; Get the operator value again
        ora     min_precedence          ; OR the precedence value, which process_operators left in min_precedence
        bne     after_operator          ; Unconditional because precedence is never 0

@primary:
        jsr     get_byte                ; Get the next thing
        cmp     #TOK_ADD                ; Unary + does nothing
        beq     @primary
        cmp     #TOK_SUB                ; Unary -
        beq     @unary_minus
        cmp     #TOK_NOT                ; Unary NOT
        beq     @unary_not
        ldy     #TYPE_NUMBER            ; Default expr_type to TYPE_NUMBER (0)
        sty     expr_type
        cmp     #TOK_LPAREN
        beq     evaluate_paren
        cmp     #TOK_NUM
        beq     evaluate_number
        cmp     #TOK_STRING
        beq     evaluate_string
        cmp     #TOK_NAME
        beq     evaluate_variable
        invoke_if_defined extension_function_token  ; Target may map a token to a function (C must stay set)
        inc     line_pos                ; None of the above; assume it's a function and skip '('
        jsr     dispatch_function
        inc     line_pos                ; Skip ')'
        rts

@unary_minus:
        jsr     @primary                ; Evaluate operand
        jsr     require_number
        jmp     fneg

@unary_not:
        jsr     @primary                ; Evaluate operand
        jmp     unary_op_not

evaluate_paren:
        jsr     evaluate_expression     ; Evaluate the subexpression; it pushes its own open paren
        inc     line_pos                ; Consume the ')'
        rts

evaluate_number:
        ldax    line_ptr
        ldy     line_pos
        jsr     string_to_fp            ; May fail with carry set
        bcs     raise_format_error
        sty     line_pos                ; Update line_pos
        rts

raise_format_error:
        raise   ERR_FORMAT_ERROR

evaluate_string:
        jsr     get_byte                ; A = length, line_pos now points to first character
        jsr     string_alloc_for_copy   ; Allocates on heap, sets dst_ptr = string_ptr + 1
        jsr     epilog_set_string       ; Set S0 = string_ptr and expr_type = TYPE_STRING
        lda     line_ptr                ; Calculate source address: line_ptr + line_pos
        clc
        adc     line_pos
        sta     src_ptr
        lda     line_ptr+1
        adc     #0
        sta     src_ptr+1               ; src_ptr points to source characters
        tya                             ; A = length
        sec                             ; SEC + ADC = length + line_pos + 1
        adc     line_pos
        sta     line_pos                ; Advance line_pos past characters and ending quote
        tya                             ; A = length
        jmp     copy_a                  ; Copies A bytes from src_ptr to dst_ptr and returns

evaluate_variable:
        jsr     get_variable_2
        lda     var_name_type
        beq     @number
        inc     expr_type               ; TYPE_STRING
        ldy     #0
        lda     (name_ptr),y
        sta     S0
        iny
        lda     (name_ptr),y
        sta     S0+1
        rts
@number:
        lday    name_ptr                ; Load directly into FP0
        jmp     load_fp0

; Operator precedence table
; We index this by the operator index divided by 2.

operator_precedence_table:
        .byte   PR_ADD                  ; +, -
        .byte   PR_MUL                  ; *, /
        .byte   PR_POW                  ; ^, &
        .byte   PR_RELATIONAL           ; =, <
        .byte   PR_RELATIONAL           ; >, <>
        .byte   PR_RELATIONAL           ; <=, >=
        .byte   PR_LOGICAL              ; AND, OR
        .byte   PR_SHIFT                ; <<, >>

; Evaluate a number of arguments. The argument list will either end in a 0 (as in a series of arguments for a
; statement) or in a close paren (as in a DIM statement, array reference, or function call).
; A = the number of arguments expected
; Returns the number of arguments that were expected but not found; will be negative if too many argument found.

evaluate_argument_list:
        pha                             ; Save expected count
        jsr     peek_byte
        cmp     #TOK_RPAREN
        beq     @done
@loop:
        jsr     evaluate_expression
        jsr     push_pending            ; Push result for function prolog / statement
        tsx
        dec     $101,x                  ; Decrement remaining
        jsr     peek_byte
        cmp     #TOK_COMMA
        bne     @done                   ; No comma, stop
        inc     line_pos                ; Skip comma
        bne     @loop                   ; And continue; unconditional
@done:
        pla                             ; Return remaining count
        rts

push_operator:
        ldx     op_stack_pos
        raieq   ERR_EXPRESSION_TOO_COMPLEX   ; If already zero then fail
        dex                             ; Grow down
        sta     op_stack,x              ; Store operator
        stx     op_stack_pos            ; Update stack pointer
        rts

; Process operators with a precedence >= the precedence passed in A.
; The open and close parens will never be handled through the jump table: close paren is never actually put on the
; operator stack, and open parens have such a low precedence that they will never be evaluated.
; Because evaluate_expression always pushes a PR_OPEN_PAREN sentinel ($00) beforehand and min_precedence is always
; >= PR_CLOSE_PAREN ($20), the operator stack will never underflow.
; A = minimum precedence

process_operators:
        sta     min_precedence          ; Store the minimum precedence
@next:
        ldx     op_stack_pos            ; Get operator stack position
        lda     op_stack,x              ; Get whatever operator it is
        cmp     min_precedence          ; Compare with minimum precedence
        bcc     @done                   ; If carry clear (we had to borrow) then op prec < min prec; stop
        jsr     @dispatch               ; JSR to operator evaluator so RTS takes us back here
        jmp     @next

@dispatch:
        inc     op_stack_pos            ; Move stack position to next operator
        and     #$0F                    ; Keep lower 4 bits
        tax                             ; Set up operator vector index
        lda     operator_vectors_h,x    ; Invoke vector
        pha
        lda     operator_vectors_l,x
        pha

@done:
        rts                             ; This is either RTS from process_operators or JMP to operator handler

op_concat:
        lda     expr_type
        ldx     stack_pos
        and     stack+Value::type,x     ; Must both be TYPE_STRING ($01)
        bne     @type_ok
        jmp     raise_type_mismatch
@type_ok:
        jsr     load_stack_string_ptr   ; X is already stack_pos -> LHS header in AY
        jsr     deref_src               ; A = left length (leaves S0 intact)
        sta     E
        jsr     push_string             ; Push RHS header (S0) for GC safety
        jsr     deref_s0_src            ; A = right length (handles NULL)
        clc
        adc     E                       ; Total length = right + left
        bcs     expr_out_of_range
        jsr     string_alloc_for_copy   ; Allocate result; dst_ptr = new string data
        ldx     stack_pos               ; Peek post-GC LHS header (below RHS on stack)
        lda     stack+.sizeof(Value)+Value::string_value_ptr,x
        ldy     stack+.sizeof(Value)+Value::string_value_ptr+1,x
        jsr     deref_src               ; src_ptr = relocated LHS data, A = left length
        jsr     copy_a                  ; Copy LHS to dst_ptr (advances dst_ptr)
        jsr     pop_string_src          ; Pop post-GC RHS -> src_ptr = RHS data, A = right length
        jsr     copy_a                  ; Copy RHS to dst_ptr
        jsr     stack_free_value        ; Pop LHS
        jmp     epilog_set_string

expr_out_of_range:
        jmp     raise_out_of_range

op_eq:
        jsr     compare_values
op_eq_tail:
        beq     set_value_1             ; A = B
        bne     set_value_0             ; A <> B

op_ne:
        jsr     compare_values
op_ne_tail:
        bne     set_value_1             ; A <> B
        beq     set_value_0             ; A = B

op_lt:
        jsr     compare_values
        bcc     set_value_1             ; A < B
        bcs     set_value_0             ; A >= B

op_ge:
        jsr     compare_values
        bcc     set_value_0             ; A < B
        bcs     set_value_1             ; A >= B

op_gt:
        jsr     compare_values
        bcs     op_ne_tail              ; A >= B

set_value_0:
        jmp     clear_fp0

op_le:
        jsr     compare_values
        bcs     op_eq_tail

set_value_1:
        jmp     load_one_fp0

unary_op_not:
        jsr     require_number
        lda     FP0e
        beq     set_value_1             ; Zero -> 1
        bne     set_value_0             ; Non-zero -> 0

op_shr:
        jsr     fneg                    ; Right shift is left shift by -n
op_shl:
        jsr     require_number          ; Verify right operand is numeric
        jsr     truncate_fp_to_int      ; Convert shift count to signed 16-bit int in AX
        stax    DE                      ; Save shift count in DE
        jsr     pop_fp0                 ; Pop left operand into FP0 (verifies numeric)
        lda     FP0e                    ; Left operand is 0?
        beq     @done                   ; 0 << n = 0
        clc
        adc     D                       ; Add low byte of signed shift count
        sta     FP0e
        lda     #0                      ; Compute high byte: 0 + E + carry
        adc     E
        bmi     @underflow              ; Negative high byte -> underflow
        bne     expr_out_of_range       ; Positive high byte -> overflow (> 255)
        lda     FP0e                    ; Exponent 0 is reserved for zero -> underflow
        beq     @underflow
        jmp     floor                   ; Floor fractional bits

@underflow:
        bit     FP0s                    ; Positive underflows to 0; negative to -1
        bpl     set_value_0
        jsr     load_one_fp0
        jmp     fneg
@done:
        rts

compare_num_values:
        jsr     load_fp1
        jsr     swap_fp0_fp1
        jmp     fcmp_2

; Compares two strings: right operand in S0, left on stack.
; Returns flags based on comparison.
; CMP s1 len, s2 len
; C=0 (borrow) if s1 len < s2 len
; C=1 (not borrow) if s1 len >= s2 len

compare_string_values:
        lday    S0                      ; Right string header pointer
        jsr     deref_dst               ; Convert to data pointer in dst_ptr, A = right string length
        sta     E                       ; Length of second string in E
        jsr     pop_string_src          ; Get first string from stack into src_ptr
        sta     D                       ; Length of first string in D
        cmp     E                       ; Compare first string length to second
        bcc     @use_first_string_length
        lda     E                       ; Replace length in A with the shorter second string length 
@use_first_string_length:
        sta     B                       ; Store shortest string length in B
        ldy     #$FF                    ; Start at first character ($FF because we pre-increment Y)
@next_character:
        iny
        cpy     B                       ; Out of characters?
        beq     @compare_lengths        ; Yes
        lda     (src_ptr),y             ; Compare the next character
        cmp     (dst_ptr),y
        beq     @next_character
        rts                             ; Return with the flags from the comparison

@compare_lengths:
        lda     D                       ; Characters are the same, so shorter string is lesser or equal
        cmp     E
        rts

compare_values:
        lda     expr_type               ; Right operand type
        ldx     stack_pos               ; Get stack pointer
        cmp     stack+Value::type,x     ; Type of first argument
        beq     @match
        jmp     raise_type_mismatch
@match:
        cmp     #TYPE_STRING            ; Is it a string?
        beq     @string
        lda     #>(compare_num_values-1)
        ldx     #<(compare_num_values-1)
        jmp     call_binary_operator
@string:
        mva     #TYPE_NUMBER, expr_type ; Comparison result is always a number
        jmp     compare_string_values

; Take the two values from the top of the stack and invoke a binary operator.
; The operator handler address -1 is passed in XA (note least-significant byte is in X).
; Right operand is already in FP0.
; Left operand is popped from value stack and its address passed in AY.

call_binary_operator:
        phax                            ; Push operator handler address -1 onto the stack so we can RTS to it
        jsr     require_number          ; Make sure right operand is TYPE_NUMBER (0)
        jsr     stack_free_value_with_type ; A is 0, so checks left operand is TYPE_NUMBER (0)
        txa                             ; Original value of stack_pos, returned in X
        ldy     #>stack                 ; Stack page
        rts                             ; JMP to the operator handler

; Since we're passing the address in XA, be sure to do LDA second, since it's the high byte and
; is guaranteed not to be zero.

op_mul:
        ldx     #<(fmul-1)
        lda     #>(fmul-1)
        bne     call_binary_operator

op_div_handler:
        jsr     load_fp1
        jsr     swap_fp0_fp1
        jmp     fdiv_2

op_div:
        ldx     #<(op_div_handler-1)
        lda     #>(op_div_handler-1)
        bne     call_binary_operator

op_pow_handler:
        stay    DE                      ; Save pointer to base in DE
        lday    #fpow_exponent
        jsr     store_fp0               ; Store exponent in fpow_exponent
        lday    DE
        jsr     load_fp0                ; Load base into FP0
        lday    #fpow_exponent          ; Pointer to exponent in AY
        jmp     fpow                    ; fpow(base in FP0, exponent in AY)

op_pow:
        ldx     #<(op_pow_handler-1)
        lda     #>(op_pow_handler-1)
        bne     call_binary_operator

op_sub:
        jsr     fneg                    ; FP0 = -right
        ldx     #<(fadd-1)              ; (-right) + left = left - right
        lda     #>(fadd-1)
        bne     call_binary_operator
        
op_add:
        ldx     #<(fadd-1)
        lda     #>(fadd-1)
        bne     call_binary_operator

; Push the value in FP0 onto the value stack.
; FP0 = the value to push
; DE SAFE

push_int_fp0:
        jsr     int_to_fp

; Fall through

push_fp0:
        jsr     stack_alloc_value       ; Returns with A set to the offset
        tay                             ; Stack offset into Y
        lda     #TYPE_NUMBER            ; Assign the number type
        sta     stack+Value::type,y
        tya                             ; Low byte of store address
        ldy     #>stack                 ; Stack page
        jmp     store_fp0               ; Store FP0 in the AY address

pop_int_fp0:
        jsr     pop_fp0
        jmp     truncate_fp_to_int

; Pops a value from the stack into an FP register.
; DE SAFE

.assert TYPE_NUMBER = $00, error

pop_fp0:
        lda     #TYPE_NUMBER            ; Make sure it's a number
        jsr     stack_free_value_with_type
        txa                             ; Original stack position into A to use as low byte of pointer
        ldy     #>stack                 ; Stack page
        jmp     load_fp0                ; Load value into FP0

; Pushes the pending value (FP0 or S0 based on expr_type) onto the value stack.
push_pending:
        lda     expr_type
        beq     push_fp0
        bne     push_string

; Pushes the string header in S0 onto the value stack.
; DE SAFE

push_string:
        jsr     stack_alloc_value
        tay
        lda     #TYPE_STRING            ; Assign the string type
        sta     stack+Value::type,y
        lda     S0                      ; Copy low byte of string address
        sta     stack+Value::string_value_ptr,y     ; Save low and high byte of string address
        lda     S0+1                    ; High byte
        sta     stack+Value::string_value_ptr+1,y   ; Carry still clear for return
        rts

pop_string_src:
        jsr     pop_string
        jmp     deref_src

; Pops the string value from the stack and returns the address in AY.
; BC SAFE, DE SAFE

pop_string:
        lda     #TYPE_STRING            ; Make sure it's a string
        jsr     stack_free_value_with_type
        bcc     load_stack_string_ptr   ; Unconditional (C=0 from stack_free_value)

; Peeks the string value on top of the stack without popping it so it stays
; rooted across string allocations. Returns the header address in AY.
; BC SAFE, DE SAFE

peek_string:
        ldx     stack_pos
        lda     #TYPE_STRING            ; Make sure it's a string
        cmp     stack+Value::type,x
        bne     raise_type_mismatch
load_stack_string_ptr:
        lda     stack+Value::string_value_ptr,x     ; Return with address in AY
        ldy     stack+Value::string_value_ptr+1,x
        rts

; Allocate space on the stack by moving the stack pointer down by some number of bytes.
; A = the number of bytes to allocate
; Returns carry clear on success and the new stack pointer in A, or carry set on error.
; X SAFE, Y SAFE, BC SAFE, DE SAFE

stack_alloc_value:
        lda     #.sizeof(Value)
stack_alloc:
        clc
        sbc     stack_pos               ; Do A - stack_pos - 1
        bcs     raise_stack             ; Fail if stack has stack is grown too low
        eor     #$FF                    ; It's already 1 less than we want so inverting gives two's complement
        sta     stack_pos               ; Update the stack pointer
        rts

raise_stack:
        raise   ERR_STACK

; Frees space on the stack by moving the stack pointer up.
; No error checking; the caller must know for sure that there is something on the stack that can be removed.
; X SAFE, Y SAFE, BC SAFE, DE SAFE

stack_free_value:
        lda     #.sizeof(Value)
stack_free:
        clc
        adc     stack_pos               ; Add stack pointer to whatever value was passed in
        sta     stack_pos               ; Save stack pointer back
        rts                             ; Carry should be clear here because stack should not underflow

; Frees the space used on the stack by one value and checks the type of that value.
; A = the type to check
; On success, carry will be clear and X will point to the previous value of stack_pos (where the freed value was).
; Y SAFE, BC SAFE, DE SAFE

stack_free_value_with_type:
        ldx     stack_pos               ; Get stack pointer
        cmp     stack+Value::type,x     ; Test the type
        beq     stack_free_value        ; Type check succeeded so remove value from stack
raise_type_mismatch:
        raise   ERR_TYPE_MISMATCH       ; Not the expected type

; Evaluates an expression and raises a type mismatch error unless it is TYPE_NUMBER.
; Returns with A=0 and Z set.

evaluate_numeric_expression:
        jsr     evaluate_expression

; Raises a type mismatch error unless expr_type is TYPE_NUMBER. Returns with A=0 and Z set.

require_number:
        lda     expr_type
        bne     raise_type_mismatch
        rts

op_and:
        jsr     set_up_logical_op
        and     D                       ; AND low bytes
        pha
        txa                             ; High byte into A
        and     E                       ; AND high bytes
        jmp     finish_logical_op

op_or:
        jsr     set_up_logical_op
        ora     D                       ; OR low bytes
        pha
        txa                             ; High byte into A
        ora     E                       ; OR low bytes

; Fall through

finish_logical_op:
        tax
        mva     #TYPE_NUMBER, expr_type ; Result is TYPE_NUMBER
        pla                             ; Recover low byte
        jmp     int_to_fp

set_up_logical_op:
        jsr     require_number
        jsr     truncate_fp_to_int      ; FP0 right operand -> int in AX
        stax    DE                      ; Store returned value in DE
        jsr     pop_fp0                 ; Left operand -> FP0
        jmp     truncate_fp_to_int

operator_vectors_l:
        .byte   <(op_add-1)
        .byte   <(op_sub-1)
        .byte   <(op_mul-1)
        .byte   <(op_div-1)
        .byte   <(op_pow-1)
        .byte   <(op_concat-1)
        .byte   <(op_eq-1)
        .byte   <(op_lt-1)
        .byte   <(op_gt-1)
        .byte   <(op_ne-1)
        .byte   <(op_le-1)
        .byte   <(op_ge-1)
        .byte   <(op_and-1)
        .byte   <(op_or-1)
        .byte   <(op_shl-1)
        .byte   <(op_shr-1)

operator_count = * - operator_vectors_l

; We can only handle 16 operators.
.assert operator_count <= 16, error

operator_vectors_h:
        .byte   >(op_add-1)
        .byte   >(op_sub-1)
        .byte   >(op_mul-1)
        .byte   >(op_div-1)
        .byte   >(op_pow-1)
        .byte   >(op_concat-1)
        .byte   >(op_eq-1)
        .byte   >(op_lt-1)
        .byte   >(op_gt-1)
        .byte   >(op_ne-1)
        .byte   >(op_le-1)
        .byte   >(op_ge-1)
        .byte   >(op_and-1)
        .byte   >(op_or-1)
        .byte   >(op_shl-1)
        .byte   >(op_shr-1)

.assert (* - operator_vectors_h) = operator_count, error
