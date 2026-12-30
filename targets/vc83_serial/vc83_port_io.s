; SPDX-FileCopyrightText: 2026 Willis Blackburn
;
; SPDX-License-Identifier: MIT

; ===========================================================================
; Bank D: I/O Port Commands (SPI, I2C, GPIO, PWM, ADC, Reset, BUF$)
; ===========================================================================
.segment "BANK_D"

; ===========================================================================
; SPIOPEN port, cs [, mode [, clk_div]]
; Configures and enables the SPI controller on the specified I/O port.
; ===========================================================================
exec_spiopen:
        jsr     eval_byte_arg           ; Evaluate port (0..15)
        pha                             ; Save port
        jsr     eval_next_byte_arg      ; Skip comma, evaluate CS line (0..3)
        cmp     #4                      ; Verify CS is in range 0..3
        bcs     io_out_of_range
        sta     tmp_l                   ; Save CS line
        stz     tmp_h                   ; Default mode = 0
        jsr     peek_byte               ; Optional mode argument present?
        beq     @default_clk
        jsr     eval_next_byte_arg      ; Skip comma, evaluate mode (0..7)
        cmp     #8                      ; Verify mode is in range 0..7
        bcs     io_out_of_range
        asl     A                       ; Shift mode into bits 3:1
        sta     tmp_h
        jsr     peek_byte               ; Optional clk_div argument present?
        beq     @default_clk
        jsr     eval_next_byte_arg      ; Skip comma, evaluate clk_div (0..255)
        bra     @apply

@default_clk:
        lda     #2                      ; Default clk_div = 2 (8.44 MHz)
@apply:
        sta     arg2                    ; Save clk_div
        pla                             ; Restore port
        ldx     #CAP_SPI
        jsr     check_io_port           ; Validate port and set up io_ptr
        ldy     #IO_SPI_CTRL
        lda     #0
        sta     (io_ptr),y              ; Disable SPI so CS select writes directly
        ldy     #IO_SPI_CLK_DIV
        lda     arg2
        sta     (io_ptr),y              ; Write IO_SPI_CLK_DIV ($22)
        iny                             ; Advance to IO_SPI_CS_SELECT ($23)
        lda     tmp_l
        sta     (io_ptr),y              ; Set idle CS line with cs_enable = 0
        ldy     #IO_SPI_CTRL
        lda     tmp_h
        ora     #$01                    ; Combine (mode << 1) with spi_en
        sta     (io_ptr),y              ; Enable SPI controller ($20)
        rts

; ===========================================================================
; I2COPEN port, addr [, clk_div]
; Configures and enables the I2C controller on the specified I/O port.
; ===========================================================================
exec_i2copen:
        jsr     eval_byte_arg           ; Evaluate port (0..15)
        pha                             ; Save port
        jsr     eval_next_byte_arg      ; Skip comma, evaluate target address
        bmi     io_out_of_range         ; Verify target address is 0..127
        sta     tmp_l                   ; Save target address
        jsr     peek_byte               ; Optional clk_div argument present?
        beq     @default_clk
        jsr     eval_next_byte_arg      ; Skip comma, evaluate clk_div (0..255)
        bra     @apply

@default_clk:
        lda     #85                     ; Default clk_div = 85 (~99.3 kHz)
@apply:
        sta     arg2                    ; Save clk_div
        pla                             ; Restore port
        ldx     #CAP_I2C
        jsr     check_io_port           ; Validate port and set up io_ptr
        ldy     #IO_I2C_CLK_DIV
        lda     arg2
        sta     (io_ptr),y              ; Write IO_I2C_CLK_DIV ($32)
        iny                             ; Advance to IO_I2C_ADDR ($33)
        lda     tmp_l
        sta     (io_ptr),y              ; Write IO_I2C_ADDR ($33)
        ldy     #IO_I2C_CTRL
        lda     #1
        sta     (io_ptr),y              ; Enable I2C controller ($30)
        rts

io_out_of_range:
        jmp     raise_out_of_range

; ===========================================================================
; BUF$(arg1 [, arg2, ...])
; Packs byte (0..255) and string arguments into a newly allocated string
; using the BASIC value stack (GC-safe, up to 255 bytes).
; ===========================================================================
fun_buf_s:
pack_arg_list:
        lda     #0
        pha                             ; Stack+2: arg_count = 0
        pha                             ; Stack+1: total_len = 0
@eval_loop:
        jsr     evaluate_expression     ; Evaluate next arg (number or string)
        lda     expr_type
        bne     @is_string
        jsr     require_byte_fp0        ; Numeric: validate 0..255 (AX = 0..255)
        jsr     push_int_fp0            ; Re-encode clean FP0 and push onto value stack
        lda     #1                      ; Byte contributes 1
        bra     @add_len

@is_string:
        jsr     push_string_s0          ; Push string on value stack (GC-safe)
        lday    S0
        jsr     load_s0                 ; A = string length (0..255)
@add_len:
        tsx
        clc
        adc     $101,x                  ; total_len += arg_len
        bcs     @overflow               ; Exceeds 255 bytes -> ERR_OUT_OF_RANGE
        sta     $101,x
        inc     $102,x                  ; arg_count++
        jsr     peek_byte
        cmp     #TOK_COMMA              ; More arguments?
        bne     @alloc
        inc     line_pos                ; Skip comma
        bra     @eval_loop

@overflow:
        jmp     raise_out_of_range

@alloc:
        pla                             ; A = total_len (0..255)
        jsr     string_alloc_for_copy   ; Allocate string at string_ptr, dst_ptr = data
        clc
        adc     dst_ptr                 ; Advance dst_ptr to end of string data
        sta     dst_ptr
        bcc     @ptr_ok
        inc     dst_ptr+1
@ptr_ok:
        pla                             ; A = arg_count
        sta     arg1                    ; Safe: no further expression evaluation
@pop_loop:
        ldx     stack_pos               ; Peek type of top Value on value stack
        lda     stack+Value::type,x
        bne     @pop_string
        jsr     pop_int_fp0             ; Pop byte (0..255) into A
        ldx     dst_ptr                 ; Decrement dst_ptr by 1
        bne     @dec_lo
        dec     dst_ptr+1
@dec_lo:
        dec     dst_ptr
        sta     (dst_ptr)               ; Store byte
        bra     @next_pop

@pop_string:
        jsr     pop_string_s0           ; S0 = data ptr, A = string length
        beq     @next_pop               ; Empty string: nothing to copy
        tay                             ; Save length in Y
        sty     arg2
        sec
        lda     dst_ptr                 ; Move dst_ptr back by length
        sbc     arg2
        sta     dst_ptr
        bcs     @copy_str
        dec     dst_ptr+1
@copy_str:
        dey
        lda     (S0),y                  ; Copy string bytes into buffer
        sta     (dst_ptr),y
        tya
        bne     @copy_str
@next_pop:
        dec     arg1
        bne     @pop_loop
        rts

; ===========================================================================
; SPI / I2C Helper Routines
; ===========================================================================
check_io_port:
        cmp     #16                     ; Verify port is in range 0..15
        bcs     bank_d_range_err
        ora     #$D0                    ; Map to Window D page ($D0..$DF)
        sta     io_ptr+1
        stz     io_ptr
        mva     #$E0, BANK_SELECT_D     ; Select I/O bank ($E0000) in Window D
        txa                             ; Capability mask in A
        and     (io_ptr)                ; Check IO_CAPABILITIES at offset $00
        beq     bank_d_io_error         ; Capability not supported -> I/O error
        rts

call_spixfer:
        jsr     API_SPIXFER
        bcs     bank_d_io_error
        rts

call_i2cxfer:
        jsr     API_I2CXFER
        bcs     bank_d_io_error
        rts

bank_d_io_error:
        jmp     raise_io_error

bank_d_range_err:
        jmp     raise_out_of_range

; ===========================================================================
; SPIWRITE port, arg1 [, arg2, ...]
; I2CWRITE port, arg1 [, arg2, ...]
; Transmits mixed byte (0..255) and string arguments as a single SPI or I2C
; write transaction.
; ===========================================================================
exec_spiwrite:
        ldx     #SPI_WRITE_ONLY         ; Discard received bytes, release CS
        bra     do_bus_write

exec_i2cwrite:
        ldx     #0                      ; Write with START and STOP
do_bus_write:
        phx                             ; Save transfer flags
        jsr     eval_byte_arg           ; Evaluate port (0..15)
        pha                             ; Save port
        inc     line_pos                ; Skip comma
        jsr     pack_arg_list           ; Pack mixed byte/string args into string_ptr
        lday    string_ptr
        jsr     load_s0                 ; S0 = data ptr, A = total length
        jsr     set_io_buffer_s0        ; Set io_ptr = S0, io_len = A
        pla                             ; Restore port
        plx                             ; Restore transfer flags
        stx     arg1
        cpx     #0                      ; I2C (flags=0) or SPI (flags=SPI_WRITE_ONLY)?
        beq     @i2c
        jmp     call_spixfer
@i2c:
        jmp     call_i2cxfer

; ===========================================================================
; SPI$(port, n)
; SPI$(port, tx$)
; SPI$(port, out, n)
; SPI$(port, out, tx$)
; Executes a full-duplex SPI exchange or zero-filled dummy-byte read, optionally
; preceded by a write phase (out = byte 0..255 or string) with CS held low.
; ===========================================================================
set_io_buffer_s0:
        sta     io_len                  ; Set low byte of transfer length
        stz     io_len+1                ; High byte of transfer length = 0
        mvax    S0, io_ptr              ; Point io_ptr to string data buffer
        rts

set_io_buffer_byte:
        sta     tmp_l                   ; Store single byte in scratch
        mva     #1, io_len
        stz     io_len+1
        mvax    #tmp_l, io_ptr
        rts

alloc_copy_s0:
        jsr     push_string_s0          ; Push source string on value stack
        lday    S0
        jsr     load_s0                 ; A = source string length
        jsr     string_alloc_for_copy   ; Allocate string (string_ptr), dst_ptr = data
        jsr     pop_string_s0           ; Pop relocated source string: S0 = data
        tay                             ; Length in Y
        ldax    S0                      ; Source data pointer in AX
        jmp     copy_y_from             ; Copy Y bytes from AX to dst_ptr

fun_spi_s:
        jsr     eval_byte_arg           ; Evaluate port (0..15)
        pha                             ; Save port
        inc     line_pos                ; Skip comma
        jsr     evaluate_expression     ; Evaluate 2nd arg (tx$, n, or out)
        jsr     peek_byte
        cmp     #TOK_COMMA              ; 3 arguments?
        beq     @three_args

        ; 2 arguments: SPI$(port, tx$) or SPI$(port, n)
        lda     expr_type
        bne     @two_string
        jsr     require_byte_fp0        ; 2nd arg is numeric n (0..255)
        ldy     #0                      ; Fill = $00
        jsr     alloc_filled_string     ; Allocate n zero bytes at string_ptr
        bra     @exchange

@two_string:
        jsr     alloc_copy_s0           ; Allocate copy of tx$ at string_ptr
        bra     @exchange

@three_args:
        ; 3 arguments: arg 2 is out (byte or string)
        lda     expr_type
        bne     @out_is_string
        jsr     require_byte_fp0        ; Validate out byte (0..255)
        pha                             ; Push out byte
        lda     #0                      ; Flag: 0 = byte
        bra     @push_out_flag

@out_is_string:
        jsr     push_string_s0          ; Push out$ on value stack (GC safe)
        lda     #1                      ; Flag: 1 = string
@push_out_flag:
        pha                             ; Save out type flag
        inc     line_pos                ; Skip comma
        jsr     evaluate_expression     ; Evaluate 3rd arg (tx$ or n)
        lda     expr_type
        bne     @arg3_string

        ; 3rd arg is numeric n (0..255)
        jsr     require_byte_fp0
        ldy     #0                      ; Fill = $00
        jsr     alloc_filled_string     ; Allocate n zero bytes at string_ptr
        bra     @write_out

@arg3_string:
        jsr     alloc_copy_s0           ; Allocate copy of tx$ at string_ptr

@write_out:
        pla                             ; Pull out type flag (0 = byte, 1 = string)
        bne     @write_out_str
        pla                             ; Pull out byte
        jsr     set_io_buffer_byte      ; Point io_ptr to 1-byte scratch
        bra     @do_phase1

@write_out_str:
        jsr     pop_string_s0           ; Pop out$: S0 = data ptr, A = length
        beq     @exchange               ; Skip Phase 1 if out$ is empty
        jsr     set_io_buffer_s0        ; io_ptr = S0, io_len = A
@do_phase1:
        mva     #SPI_WRITE_ONLY | SPI_CS_HOLD, arg1
        tsx
        lda     $101,x                  ; Read port from stack
        jsr     call_spixfer            ; Phase 1: write out and hold CS low

@exchange:
        lday    string_ptr
        jsr     load_s0                 ; S0 = string_ptr + 1, A = length
        jsr     set_io_buffer_s0        ; io_ptr = S0, io_len = length
        stz     arg1                    ; Full-duplex exchange, release CS
        pla                             ; Restore port
        jmp     call_spixfer


; ===========================================================================
; I2C$(port, n)
; I2C$(port, out, n)
; Executes an I2C read (2 args) or write-then-repeated-start-read (3 args,
; with out as byte 0..255 or string) and returns the received bytes as a string.
; ===========================================================================
fun_i2c_s:
        jsr     eval_byte_arg           ; Evaluate port (0..15)
        pha                             ; Save port
        inc     line_pos                ; Skip comma
        jsr     evaluate_expression     ; Evaluate 2nd arg (n or out)
        jsr     peek_byte
        cmp     #TOK_COMMA              ; Check if 3rd argument is present
        beq     @three_args

        ; 2 arguments: I2C$(port, n)
        jsr     require_byte_fp0        ; Verify n is numeric 0..255
        jsr     string_alloc_for_copy   ; Allocate RX string at string_ptr
        bra     @read_phase

@three_args:
        ; 3 arguments: I2C$(port, out, n)
        lda     expr_type               ; 0 = numeric byte, 1 = string
        bne     @out_string
        jsr     require_byte_fp0        ; Validate out byte (0..255)
        pha                             ; Save out byte
        jsr     eval_next_byte_arg      ; Skip comma, evaluate n (0..255)
        jsr     string_alloc_for_copy   ; Allocate RX string at string_ptr
        pla                             ; Restore out byte
        jsr     set_io_buffer_byte      ; Point io_ptr to 1-byte scratch
        bra     @do_write_phase

@out_string:
        jsr     push_string_s0          ; Push out$ on value stack (GC safe)
        jsr     eval_next_byte_arg      ; Skip comma, evaluate n (0..255)
        jsr     string_alloc_for_copy   ; Allocate RX string at string_ptr
        jsr     pop_string_s0           ; Pop out$: S0 = data ptr, A = length
        beq     @read_phase             ; Skip write phase if out$ is empty
        jsr     set_io_buffer_s0        ; io_ptr = S0, io_len = A
@do_write_phase:
        mva     #I2C_NO_STOP, arg1      ; Write out without STOP
        tsx
        lda     $101,x                  ; Read port from stack
        jsr     call_i2cxfer            ; Phase 1: START + addr+W + out

@read_phase:
        lday    string_ptr
        jsr     load_s0                 ; S0 = string_ptr + 1, A = n
        jsr     set_io_buffer_s0        ; io_ptr = S0, io_len = n
        mva     #I2C_READ, arg1         ; Read n bytes with STOP at end
        pla                             ; Restore port
        jmp     call_i2cxfer

; ===========================================================================
; SPICLOSE port
; I2CCLOSE port
; Disables the SPI or I2C controller on the specified I/O port.
; PROLOG_POP_INT pops port into AX.
; ===========================================================================
exec_spiclose:
        ldy     #IO_SPI_CTRL
        jsr     require_byte_ax         ; Verify port high byte is 0
        ldx     #CAP_SPI
        bne     io_close                ; Unconditional

exec_i2cclose:
        ldy     #IO_I2C_CTRL
        jsr     require_byte_ax         ; Verify port high byte is 0
        ldx     #CAP_I2C
io_close:
        jsr     check_io_port           ; Validate port and set up io_ptr
        lda     #0
        sta     (io_ptr),y              ; Disable controller
        rts

; ===========================================================================
; PORTDIR port, dir
; Sets the 16-bit GPIO direction mask (0 = input, 1 = output).
; PROLOG_POP_INT pops dir into AX; port is on the value stack.
; ===========================================================================
exec_portdir:
        stax    DE                      ; Save 16-bit direction mask in DE
        jsr     pop_byte_fp0            ; Pop port (0..255) into A
        ldx     #CAP_GPIO
        jsr     check_io_port           ; Validate port and set up io_ptr
        ldy     #IO_GPIO_DIR_0
        lda     D
        sta     (io_ptr),y              ; Write Group 0 direction ($12)
        ldy     #IO_GPIO_DIR_1
        lda     E
        sta     (io_ptr),y              ; Write Group 1 direction ($1A)
        rts

; ===========================================================================
; PORTWRITE port, value [, mask]
; Writes to the 16-bit GPIO output registers, optionally masked by mask.
; ===========================================================================
exec_portwrite:
        jsr     eval_byte_arg           ; Evaluate port (0..15)
        pha                             ; Save port
        jsr     eval_next_int_arg       ; Skip comma, evaluate 16-bit value
        stax    DE                      ; Save value in DE
        lda     #$FF
        sta     tmp_l                   ; Default mask = $FFFF
        sta     tmp_h
        jsr     peek_byte               ; Optional mask argument present?
        beq     @apply
        jsr     eval_next_int_arg       ; Skip comma, evaluate 16-bit mask
        stax    tmp_l                   ; Save mask in tmp_l/tmp_h
@apply:
        pla                             ; Restore port
        ldx     #CAP_GPIO
        jsr     check_io_port           ; Validate port and set up io_ptr
        ldy     #IO_GPIO_OUT_0
        lda     (io_ptr),y              ; Read Group 0 output ($10)
        eor     D
        and     tmp_l
        eor     (io_ptr),y
        sta     (io_ptr),y              ; Write updated Group 0 output ($10)
        ldy     #IO_GPIO_OUT_1
        lda     (io_ptr),y              ; Read Group 1 output ($18)
        eor     E
        and     tmp_h
        eor     (io_ptr),y
        sta     (io_ptr),y              ; Write updated Group 1 output ($18)
        rts

; ===========================================================================
; PORTRESET port [, pulse_len [, polarity]]
; Triggers a hardware reset pulse on the specified I/O port.
; ===========================================================================
exec_portreset:
        jsr     eval_byte_arg           ; Evaluate port (0..15)
        pha                             ; Save port
        mva     #63, tmp_l              ; Default pulse_len = 63 (~478 us)
        mva     #$04, tmp_h             ; Default CTRL = $04 (auto-pulse, active-low)
        jsr     peek_byte               ; Optional pulse_len argument present?
        beq     @apply
        jsr     eval_next_byte_arg      ; Skip comma, evaluate pulse_len (0..255)
        sta     tmp_l
        jsr     peek_byte               ; Optional polarity argument present?
        beq     @apply
        jsr     eval_next_byte_arg      ; Skip comma, evaluate polarity (0..1)
        cmp     #2                      ; Verify polarity is 0 or 1
        bcs     port_out_of_range
        asl     A                       ; Shift polarity into bit 1
        ora     #$04                    ; Combine with auto-pulse trigger (bit 2)
        sta     tmp_h
@apply:
        pla                             ; Restore port
        ldx     #CAP_RESET
        jsr     check_io_port           ; Validate port and set up io_ptr
        ldy     #IO_RESET_PULSE_LEN
        lda     tmp_l
        sta     (io_ptr),y              ; Write pulse length ($71)
        dey                             ; Advance to IO_RESET_CTRL ($70)
        lda     tmp_h
        sta     (io_ptr),y              ; Trigger reset pulse ($70)
        rts

port_out_of_range:
        jmp     raise_out_of_range

; ===========================================================================
; PORTPWM port [, pin, period, duty [, prescaler [, invert]]]
; Configures and enables (or disables) the 16-bit PWM generator on a port.
; ===========================================================================
exec_portpwm:
        jsr     eval_byte_arg           ; Evaluate port (0..15)
        pha                             ; Save port
        stz     tmp_h                   ; Default CTRL = 0 (disabled)
        jsr     peek_byte               ; Check if only port was given
        beq     @apply_ctrl             ; 1 arg: disable PWM on port
        jsr     eval_next_byte_arg      ; Skip comma, evaluate pin (0..15)
        cmp     #16                     ; Verify pin is in range 0..15
        bcs     port_out_of_range
        asl     A                       ; Shift pin into bits 7:4
        asl     A
        asl     A
        asl     A
        ora     #$01                    ; Set bit 0 (pwm_en = 1)
        sta     tmp_h                   ; Save CTRL byte
        jsr     eval_next_int_arg       ; Skip comma, evaluate 16-bit period
        stax    arg2                    ; Save period in arg2/arg3
        jsr     eval_next_int_arg       ; Skip comma, evaluate 16-bit duty
        stax    DE                      ; Save duty in DE
        stz     tmp_l                   ; Default prescaler = 0
        jsr     peek_byte               ; Optional prescaler argument present?
        beq     @apply_all
        jsr     eval_next_byte_arg      ; Skip comma, evaluate prescaler (0..255)
        sta     tmp_l
        jsr     peek_byte               ; Optional invert argument present?
        beq     @apply_all
        jsr     eval_next_byte_arg      ; Skip comma, evaluate invert (0..1)
        cmp     #2                      ; Verify invert is 0 or 1
        bcs     port_out_of_range
        asl     A                       ; Shift invert into bit 1
        ora     tmp_h
        sta     tmp_h
@apply_all:
        pla                             ; Restore port
        ldx     #CAP_PWM
        jsr     check_io_port           ; Validate port and set up io_ptr
        ldy     #IO_PWM_PRESCALER
        lda     tmp_l
        sta     (io_ptr),y              ; Write prescaler ($51)
        iny
        lda     arg2
        sta     (io_ptr),y              ; Write period low ($52)
        iny
        lda     arg3
        sta     (io_ptr),y              ; Write period high ($53)
        iny
        lda     D
        sta     (io_ptr),y              ; Write duty low ($54)
        iny
        lda     E
        sta     (io_ptr),y              ; Write duty high ($55)
        lda     arg2                    ; If period == 0 and duty == 0, disable PWM
        ora     arg3
        ora     D
        ora     E
        bne     @write_ctrl
        stz     tmp_h
        bra     @write_ctrl

@apply_ctrl:
        pla                             ; Restore port
        ldx     #CAP_PWM
        jsr     check_io_port           ; Validate port and set up io_ptr
@write_ctrl:
        ldy     #IO_PWM_CTRL
        lda     tmp_h
        sta     (io_ptr),y              ; Write PWM control register ($50)
        rts

; ===========================================================================
; PORT(port)
; Returns the 16-bit GPIO input state for the specified I/O port.
; PROLOG_POP_INT pops port into AX.
; ===========================================================================
fun_port:
        jsr     require_byte_ax         ; Verify port high byte is 0
        ldx     #CAP_GPIO
        jsr     check_io_port           ; Validate port and set up io_ptr
        ldy     #IO_GPIO_IN_1
        lda     (io_ptr),y              ; Read Group 1 input ($19)
        tax                             ; High byte in X
        ldy     #IO_GPIO_IN_0
        lda     (io_ptr),y              ; Read Group 0 input ($11) in A
        rts

; ===========================================================================
; PORTADC(port)
; Enables the ADC slice and returns the 12-bit analog sample (0..4095).
; PROLOG_POP_INT pops port into AX.
; ===========================================================================
fun_portadc:
        jsr     require_byte_ax         ; Verify port high byte is 0
        ldx     #CAP_ANALOG
        jsr     check_io_port           ; Validate port and set up io_ptr
        ldy     #IO_ADC_CTRL
        lda     #1
        sta     (io_ptr),y              ; Ensure ADC is enabled ($60)
        ldy     #IO_ADC_DATA_LO
        lda     (io_ptr),y              ; Read low byte ($62) and latch high nibble
        pha                             ; Save low byte
        iny                             ; Advance to IO_ADC_DATA_HI ($63)
        lda     (io_ptr),y              ; Read latched high nibble
        tax                             ; High byte in X
        pla                             ; Low byte in A
        rts

.code

bank_stub exec_spiopen
bank_stub exec_i2copen
bank_stub fun_buf_s
bank_stub exec_spiwrite
bank_stub exec_i2cwrite
bank_stub fun_spi_s
bank_stub fun_i2c_s
bank_stub exec_spiclose
bank_stub exec_i2cclose
bank_stub exec_portdir
bank_stub exec_portwrite
bank_stub exec_portreset
bank_stub exec_portpwm
bank_stub fun_port
bank_stub fun_portadc
