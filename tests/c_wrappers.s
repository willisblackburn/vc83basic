; SPDX-FileCopyrightText: 2022-2026 Willis Blackburn
;
; SPDX-License-Identifier: MIT

; Wrappers around assembly language functions to make them callable from C.
; The assembly language functions don't use the C stack, so the wrapper functions
; pop arguments from the C stack and put them in the right places before calling
; the assembly function.
; C prototypes are in test.h.

; cc65 runtime
.import popa, popax, return0, return1

.bss

; Wrappers use these fields to save register values prior to calling the delegate function and also to return values
; from that function to the caller.

_AX:
_A: .res 1
_X: .res 1
_Y: .res 1
.export _AX, _A, _X, _Y

_err: .res 1
.export _err

on_raise_sp: .res 1
exception_handler: .res 2

.code

; C exports for non-zero-page data.
; These must have corresponding extern declarations in test.h

.export _BC = BC, _DE = DE
.export _FP0t = FP0t, _FP0e = FP0e, _FP0s = FP0s
.export _FP1t = FP1t, _FP1e = FP1e, _FP1s = FP1s
.export _S0 = S0, _S1 = S1

.export _buffer = buffer
.export _line_buffer = line_buffer
.export _channel_fds = channel_fds

.export _pvm_statement = pvm_statement;
.export _pvm_expression = pvm_expression;

; Sets the err variable to 1 if carry is set, 0 otherwise.
set_err:
        pha                             ; Save return value
        lda     #0                      ; Roll carry left into A and save in err
        rol     A
        sta     _err
        pla                             ; Restore return value
        rts

; Generates the wrapper prologue.
; The prologue preserves registers in _A, _X, and _Y, installs the exception handler, and restores the registers.
; The wrapper can then JSR or JMP to the delegate function. If that function raises an exception, control returns to
; the prologue, which saves the error code in _err and returns.

.macro startwrap
        stax    _AX                     ; Save values
        sty     _Y
        mva     #0, _err                ; Clear error
        jsr     install_exception_handler
        bcc     :+                      ; Wrapper installed; continue on to call function
        sta     _err                    ; Save the error value
        rts
:
        ldax    _AX                     ; Recover values
        ldy     _Y
.endmacro

; Installs an exception handler.
; The exception handler itself is the code after the call to this function. Whenever the program performs
; "raise n," this function will appear to return with that value in A.
; The caller can check if it is handling an exception, or just returning from the initial call, by checking the carry.
; If carry is clear, then it is the initial call, and if set, then handling an exception.
; The caller should not return while there is still a chance that the program will jump to on_raise, in order to avoid
; its being re-entered from on_raise with the stack in an unknown state. 
; BC SAFE, DE SAFE

install_exception_handler:
        tay                             ; Remember the value of A; will be restored before returning
        lda     #0
        sta     parse_catch_sp          ; Ensure startwrap catches exceptions when initialize_program wasn't run
        plstaa  exception_handler       ; Remember return address of this function as the exception handler
        tsx
        stx     on_raise_sp             ; Remember the stack pointer after popping the address
        clc                             ; Clear carry to signal we're returning from original call
        bcc     on_raise_2              ; Unconditional; execute on_raise code but with carry clear

on_raise:
        plsta   B                       ; Pop return address into BC
        plsta   C
        ldy     #1                      ; The error byte follows the JSR instruction
        lda     (BC),y
        ldx     parse_catch_sp          ; Is try_parse_line catching parse errors?
        beq     @uncaught               ; No: unwind to startwrap handler
        txs                             ; Restore SP saved by try_parse_line
        ldx     #0
        stx     parse_catch_sp
        sec                             ; Return C=1 and error code in A
        rts
@uncaught:
        tay                             ; Save the exception value
        sec                             ; Signal this was caused by raise invocation
on_raise_2:
        ldx     on_raise_sp             ; Restore the stack pointer that we saved in install_exception_handler
        txs
        ldphaa  exception_handler       ; Restore the return address
        tya                             ; Return the exception number in A
        rts

; We have to define these two functions here because they are ordinarily defined in main, which is not included in tests.

raise_ps_ready:
        raise   PS_READY

raise_ps_running:
        raise   PS_RUNNING

; expression.s

_evaluate_number:
.export _evaluate_number
        jmp     evaluate_number

_evaluate_string:
.export _evaluate_string
        jsr     evaluate_string
        sty     _Y
        rts

_evaluate_expression:
.export _evaluate_expression
        startwrap
        jmp     evaluate_expression

_evaluate_argument_list:
.export _evaluate_argument_list
        jsr     evaluate_argument_list
        jmp     set_err

_push_fp0:
.export _push_fp0
        jsr     push_fp0
        jmp     set_err

_pop_fp0:
.export _pop_fp0
        startwrap
        jmp     pop_fp0

_push_string:
.export _push_string
        jsr     push_string
        jmp     set_err

_pop_string:
.export _pop_string
        startwrap
        jsr     pop_string
        sty     B                       ; Pointer is returned in AY instead of AX
        ldx     B
        rts

_stack_alloc:
.export _stack_alloc
        startwrap
        jmp     stack_alloc

_stack_free:
.export _stack_free
        jmp     stack_free

; fp.s

_load_fp0:
.export _load_fp0
        stx     B                       ; Move argument in AX to AY
        ldy     B
        jmp     load_fp0

_load_fp1:
.export _load_fp1
        stx     B                       ; Move argument in AX to AY
        ldy     B
        jmp     load_fp1

_store_fp0:
.export _store_fp0
        stx     B                       ; Move argument in AX to AY
        ldy     B
        jmp     store_fp0

_swap_fp0_fp1:
.export _swap_fp0_fp1
        jmp     swap_fp0_fp1

_int_to_fp:
.export _int_to_fp
        jmp     int_to_fp

_int32_to_fp:
.export _int32_to_fp
        jmp     int32_to_fp

_truncate_fp_to_int:
.export _truncate_fp_to_int
        startwrap
        jmp     truncate_fp_to_int

_truncate_fp_to_int32:
.export _truncate_fp_to_int32
        startwrap
        jmp     truncate_fp_to_int32

_floor:
.export _floor
        startwrap
        jmp     floor

_round:
.export _round
        startwrap
        jmp     round

_adjust_exponent:
.export _adjust_exponent
        pha                             ; popa uses Y so can't move it immediately
        jsr     popa
        tax                             ; Add byte
        pla
        tay                             ; Subtract byte
        txa                             ; Add byte into A
        jmp     adjust_exponent

_fp_to_string:
.export _fp_to_string
        jmp     fp_to_string

_string_to_fp:
.export _string_to_fp
        sta     B                       ; Have to shuffle pos to Y
        jsr     popax                   ; Address of ptr
        ldy     B      
        jsr     string_to_fp
        sty     _Y
        jmp     set_err

_normalize:
.export _normalize
        startwrap
        jmp     normalize

_fadd:
.export _fadd
        startwrap
        stx     B                       ; Move argument in AX to AY
        ldy     B
        jmp     fadd

_fsub:
.export _fsub
        startwrap
        stx     B                       ; Move argument in AX to AY
        ldy     B
        jmp     fsub

_fmul:
.export _fmul
        startwrap
        stx     B                       ; Move argument in AX to AY
        ldy     B
        jmp     fmul

_fdiv:
.export _fdiv
        startwrap
        stx     B                       ; Move argument in AX to AY
        ldy     B
        jmp     fdiv

_fpow:
.export _fpow
        startwrap
        stx     B                       ; Move argument in AX to AY
        ldy     B
        jmp     fpow

_fneg:
.export _fneg
        startwrap
        jmp     fneg

; Possible returns from fcmp are:
; C + Z         -> A = B
; C + NOT Z     -> A > B
; NOT C + Z     -> (not possible)
; NOT C + NOT Z -> A < B

_fcmp:
.export _fcmp
        startwrap
        stx     B                       ; Move argument in AX to AY
        ldy     B
        jsr     fcmp
        bcc     @less                   ; Carry clear means borrow so A < B
        beq     @equal
        ldax    #1
        rts

@equal:
        ldax    #0
        rts

@less:
        ldax    #-1
        rts

_fpoly:
.export _fpoly
        startwrap
        sta     B                       ; Number of coefficients; goes to Y
        jsr     popax                   ; AX points to the list of coefficients
        ldy     B
        jmp     fpoly

_fpoly_odd:
.export _fpoly_odd
        startwrap
        sta     B
        jsr     popax
        ldy     B
        jmp     fpoly_odd

_flog:
.export _flog
        startwrap
        jmp     flog
        jmp     set_err

_fexp:
.export _fexp
        startwrap
        jmp     fexp

_fcos:
.export _fcos
        startwrap
        jmp     fcos

_fsin:
.export _fsin
        startwrap
        jmp     fsin

_ftan:
.export _ftan
        startwrap
        jmp     ftan

_fatn:
.export _fatn
        startwrap
        jmp     fatn

; lexer.s

_next_token:
.export _next_token
        jmp     next_token

; list.s

_list_statement:
.export _list_statement
        jmp     list_statement

_list_line:
.export _list_line
        jmp     list_line

_list_line_no_num:
.export _list_line_no_num
        jmp     list_line_no_num

_exec_list:
.export _exec_list
        startwrap
        jmp     exec_list

; name.s

_clear_memory:
.export _clear_memory
        sta     B                       ; Size in A; we need it in Y
        jsr     popax                   ; Address of memory
        ldy     B      
        jmp     clear_memory

_find_name:
.export _find_name
        jsr     find_name
        jmp     set_err

_initialize_name_ptr:
.export _initialize_name_ptr
        jmp     initialize_name_ptr

_advance_name_ptr:
.export _advance_name_ptr
        jsr     advance_name_ptr
        jmp     set_err

_lookup_name:
.export _lookup_name
        sta     B                       ; Index arrives in A; we need it in Y
        jsr     popax                   ; Name table pointer
        ldy     B                       ; Load index into Y
        jsr     lookup_name
        jmp     set_err

_get_name:
.export _get_name
        jmp     get_name

_add_variable:
.export _add_variable
        startwrap
        jsr     add_variable
        jmp     set_err

_dimension_array:
.export _dimension_array
        startwrap
        jsr     dimension_array
        jmp     set_err

_find_array_element:
.export _find_array_element
        startwrap
        jmp     find_array_element

_imul_16:
.export _imul_16
        jsr     imul_16
        jmp     set_err

; parser.s

_parse_line:
.export _parse_line
        startwrap
        jmp     parse_line

_try_parse_line:
.export _try_parse_line
        jsr     try_parse_line
        sta     _A                      ; Save A (error code on C=1)
        ldx     #0
        bcs     @err
        stx     _X                      ; _X = 0 (carry clear)
        txa                             ; Return 0 in A and _err
        sta     _err
        rts
@err:
        lda     #1
        sta     _X                      ; _X = 1 (carry set)
        lda     _A                      ; Return error code in A and _err
        sta     _err
        rts

_parse_pvm:
.export _parse_pvm
        startwrap
        jmp     parse_pvm

_match_token:
.export _match_token
        jsr     match_token
        beq     @matched
        lda     #0
        tax
        rts
@matched:
        lda     #1
        ldx     #0
        rts

; program.s

_initialize_target:
.export _initialize_target
        jmp     initialize_target

_initialize_program:
.export _initialize_program
        jmp     initialize_program

_reset_next_line_ptr:
.export _reset_next_line_ptr
        jmp     reset_next_line_ptr

_find_line:
.export _find_line
        jsr     find_line
        jmp     set_err

_advance_next_line_ptr:
.export _advance_next_line_ptr
        jmp     advance_next_line_ptr

_insert_or_update_line:
.export _insert_or_update_line
        startwrap
        jmp     insert_or_update_line

_insert_line_at:
.export _insert_line_at
        startwrap
        jmp     insert_line_at

_grow:
.export _grow
        startwrap
        jsr     popax                   ; Get ptr (ignore high byte in X)
        tay                             ; Store in Y
        ldax    _AX                     ; Recover the original AX values (still in _AX)
        jmp     grow

_shrink:
.export _shrink
        startwrap
        jsr     popax                   ; Get ptr (ignore high byte in X)
        tay                             ; Store in Y
        ldax    _AX                     ; Recover the original AX values (still in _AX)
        jmp     shrink

; string.s

_deref_s0_src:
.export _deref_s0_src
        jmp     deref_s0_src

_deref_src:
.export _deref_src
        stx     B                       ; Move argument in AX to AY
        ldy     B
        jmp     deref_src

_deref_dst:
.export _deref_dst
        stx     B                       ; Move argument in AX to AY
        ldy     B
        jmp     deref_dst

_read_string:
.export _read_string
        sta     B                       ; Have to shuffle pos to Y
        jsr     popax                   ; Address of ptr
        ldy     B      
        jsr     read_string
        sty     _Y
        jmp     set_err

_string_alloc:
.export _string_alloc
        startwrap
        jsr     string_alloc
        sty     B                       ; Move return from AY to AX
        ldx     B
        rts

_compact:
.export _compact
        jmp     compact

; util.s

_copy:
.export _copy
        jmp     copy

_reverse_copy:
.export _reverse_copy
        jmp     reverse_copy

_skip_whitespace:
.export _skip_whitespace
        tay
        jsr     skip_whitespace
        sty     _Y
        jmp     set_err

_get_byte:
.export _get_byte
        jmp     get_byte

_peek_byte:
.export _peek_byte
        jmp     peek_byte
