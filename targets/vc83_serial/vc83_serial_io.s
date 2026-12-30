; SPDX-FileCopyrightText: 2022-2026 Willis Blackburn
;
; SPDX-License-Identifier: MIT

.segment "BSS"
default_channel: .res 1
load_device:     .res 1
list_file_open:  .res 1
.segment "CODE"

; ===========================================================================
; is_channel_0_other
;
; Checks if channel 0 is open to a non-console device (e.g. U: or a file).
; Returns carry set if open to other device, carry clear if closed or open to T:.
; ===========================================================================
is_channel_0_other:
        lda     $0200                   ; IOCB 0 device byte
        bpl     @not_other              ; Bit 7 is 0: closed (not other device)
        and     #$78                    ; Device table index << 3
        lsr                             ; Index * 4
        tax
        lda     $0300, x                ; Device letter in Device Table
        cmp     #'T'
        beq     @not_other              ; Open to T:: return carry clear
        sec                             ; Carry set: open to other device
        rts
@not_other:
        clc
        rts

; ===========================================================================
; ensure_console_visible
;
; Checks if channel 0 is open to T: (carry clear) or another device (carry
; set). When open to T:, enables VCGA Layer 2 in tilemap mode if hidden.
; Preserves carry flag of is_channel_0_other on return.
; ===========================================================================
ensure_console_visible:
        jsr     is_channel_0_other      ; Check if channel 0 is open to other device
        bcs     @done                   ; Leave alone if open to other device (e.g., U:)
        mva     #$B0, BANK_SELECT_D     ; Select VCGA register bank
        lda     $D04C                   ; VCGA_L2_MODE
        bne     @already_visible        ; Skip enabling if layer 2 is already active
        mva     #3, $D04C               ; Tilemap mode for layer 2
@already_visible:
        mva     #$E0, BANK_SELECT_D     ; Restore standard bank
        clc
@done:
        rts

; ===========================================================================
; enable_console
;
; Called by main interpreter (on_raise) when transitioning to PS_READY or error.
; A = new program_state (PS_READY or error code)
; Returns carry clear to display READY, carry set to suppress READY.
; ===========================================================================
enable_console:
        pha                             ; Preserve program_state across list_close
        jsr     list_close              ; Close channel 7 if interrupted during LIST "file"
        pla
        cmp     #ERR_STOPPED + 1        ; Check if stopped (STOP/Ctrl-C) or normal termination (PS_READY)
        bcc     @check_suppress         ; Suppress READY / STOPPED if <= ERR_STOPPED
        lda     default_channel         ; Error occurred; check if SOURCE is active
        beq     @ensure_active
        jsr     API_CLOSE               ; Close redirected default_channel (7)
        stz     default_channel
        bra     @ensure_active

@check_suppress:
        lda     default_channel         ; Check if input is redirected by SOURCE
        beq     @ensure_active
        sec                             ; Carry set suppresses READY / STOPPED
        rts

@ensure_active:
        ; 1. Check if channel 0 is closed
        lda     $0200                   ; Check IOCB 0 device byte
        bmi     @check_c                ; If open (bit 7 set) then check device
        ; Channel 0 closed: re-open T: via GRMODE 0
        lda     #0                      ; Re-open T: in default text mode 0
        tax
        jsr     exec_grmode
        clc                             ; Carry clear to display READY prompt
        rts

@check_c:
        ; 2. Channel 0 is open; check if it's T: and ensure Layer 2 is visible
        jsr     ensure_console_visible
        bcs     @done                   ; Leave alone if open to other device (e.g., U:)
        jsr     console_move_bottom     ; Move cursor to bottom_line before READY/ERR

@done:
        clc                             ; Carry clear to display prompt
        rts

; ===========================================================================
; console_move_bottom
;
; Moves T: cursor to bottom_line (XIO_MOVE arg4=$FF) when channel 0 is open
; to T: and the active BASIC channel is 0.
; ===========================================================================
console_move_bottom:
        lda     channel                 ; Check active channel (bits 2:0)
        and     #$07
        bne     @done                   ; Explicit non-zero channel: leave cursor alone
        lda     IOCB0_DEVICE            ; Is channel 0 open?
        bpl     @done                   ; Bit 7 clear: closed
        jsr     is_channel_0_other      ; Is channel 0 open to non-T: device?
        bcs     @done                   ; Yes: leave alone
        mva     #XIO_MOVE, arg1
        mva     #$FF, arg4              ; $FF = bottom_line
        lda     #0                      ; Channel 0
        jsr     API_XIO
@done:
        rts

; Reset handler. Closes all open channels (1..7), installs the keyboard
; break interrupt handler, and registers the NMI warm-start entry point.
on_reset:
        stz     default_channel         ; Clear redirected channel on reset
        stz     list_file_open          ; Clear list file flag on reset
        ldx     #7
@loop:
        phx
        txa
        jsr     API_CLOSE
        plx
        dex
        bne     @loop

        mvaa    #warm_start, WARM_START_VECTOR ; Register NMI warm-start vector
        mvaa    #keyboard_irq_handler, arg1 ; Install keyboard break handler
        lda     #IRQ_KEYBOARD
        jsr     API_SETIRQ
        mva     #$E0, BANK_SELECT_D     ; Select peripheral bank
        lda     #$02                    ; Bit 1 = keyboard break IRQ
        sta     KEYBOARD_STATUS         ; Clear any stale break IRQ latch (W1C)
        tsb     KEYBOARD_OPTIONS        ; Enable keyboard break IRQ
        cli                             ; Enable CPU interrupts
        rts

; Warm-start entry point invoked by OS NMI handler on Ctrl+Alt+Backspace.
warm_start:
        mva     #$0A, BANK_SELECT_A     ; Restore $A000-$AFFF native RAM mapping
        mva     #$0B, BANK_SELECT_B     ; Restore $B000-$BFFF native RAM mapping
        ldy     #3                      ; Verify 4-byte "VBAS" header in RAM
@check_vbas:
        lda     __BSS_RUN__ + __BSS_SIZE__,y
        cmp     vbas_header,y
        bne     @cold_start             ; Header corrupted -> full cold start
        dey
        bpl     @check_vbas

        mva     #OP_STACK_SIZE, op_stack_pos ; Reset operator stack
        mva     #PRIMARY_STACK_SIZE, stack_pos ; Reset primary stack
        sta     reset_stack_pos
        stz     resume_line_ptr+1       ; Disable CONT
        stz     parse_catch_sp          ; Clear try_parse_line catch frame
        jsr     on_reset                ; Re-initialize channels and IRQ
        jmp     raise_ps_ready          ; Return to READY prompt

@cold_start:
        jmp     startup

; Gets a single byte/key from channel (blocking).
; Returns carry clear and byte in A if ok, carry set if error / EOF.
getch:
        lda     channel
        and     #$07                    ; Mask to 3-bit channel number (0..7)
        jsr     API_GET
        bcc     @done                   ; Success -> return byte in A
        cmp     #ERR_BREAK              ; Aborted by break?
        beq     on_break
        sec                             ; Restore carry set for EOF / error
@done:
        rts

; Polls for a key without blocking using API_STATUS.
; Returns carry clear and byte in A if available, carry set if no byte.
inkey:
        lda     channel
        and     #$07
        jsr     API_STATUS
        bcs     @no_key
        tax                             ; Count of waiting keys in X
        beq     @no_key
        lda     channel
        and     #$07
        jsr     API_GET
        rts
@no_key:
        sec
        rts

; Outputs a single character to channel.
; A = character
putch:
        pha
        lda     program_state           ; Check break while running (e.g. LIST / PRINT)
        bne     @output
        bit     break_flag              ; Break requested?
        bmi     on_break

@output:
        pla
        sta     arg1                    ; Character in arg1
        lda     channel
        and     #$07                    ; Channel in A
        jsr     API_PUT
        bcs     @put_err
        rts

@put_err:
        jmp     raise_io_error

; Keyboard break ISR (dispatched by OS irq handler with BANK_SELECT_D = $E0).
keyboard_irq_handler:
        lda     #$02
        sta     KEYBOARD_STATUS         ; Clear break IRQ latch (W1C)
        sec
        ror     break_flag              ; Set bit 7 of break_flag
        rts

; Emits record delimiter (NL).
newline:
        lda     #$0A                    ; Newline
        jmp     putch

; Emits field separator (tabs across zones).
tab:
        ldx     #4
@tab_loop:
        txa
        pha
        lda     #' '
        jsr     putch
        pla
        tax
        dex
        bne     @tab_loop
        clc
        rts

; Aborts running BASIC program when break is detected.
on_break:
        stz     break_flag              ; Clear break flag
        jmp     exec_stop

; Reads a text record (line) from channel into buffer.
; NUL-terminates at EOL, returns length in A.
readline:
        ; Check if reading from default channel (channel == 0)
        lda     channel                 ; Check channel being read
        bne     @read_explicit          ; If non-zero (or bit 7 set), read channel directly

        ; Reading from default channel
        lda     default_channel         ; Check if input is redirected by SOURCE
        beq     @read_console_0

        ; default_channel != 0: read from default_channel (e.g. channel 7)
        mvaa    #buffer, io_ptr
        stz     io_seg
        mvaa    #BUFFER_SIZE, io_len
        lda     default_channel         ; Channel to read from
        jsr     API_READLINE            ; Read line from redirected channel
        bcs     @default_eof
        jmp     @format_line

@default_eof:
        ; EOF / error on default_channel: close it, clear default_channel, return EOF
        lda     default_channel         ; Channel that hit EOF
        jsr     API_CLOSE               ; Close redirected channel
        stz     default_channel         ; Reset default channel to 0
        sec                             ; Carry set indicates EOF
        rts

@read_console_0:
        ; Reading from console channel 0. If open to T:, ensure Layer 2 visible
        jsr     ensure_console_visible
@do_read_0:
        lda     #0
        bra     @do_read

@read_explicit:
        lda     channel
        and     #$07                    ; Mask to 3-bit channel number (0..7)

@do_read:
        pha
        mvaa    #buffer, io_ptr
        stz     io_seg
        mvaa    #BUFFER_SIZE, io_len
        pla
        jsr     API_READLINE
        bcs     @read_error

@format_line:
        ; Replace trailing NL ($0A) with NUL
        tay
        beq     @empty
        dey
        lda     buffer, y
        cmp     #$0A
        bne     @no_nl
        lda     #0
        sta     buffer, y
        tya
        clc
        rts

@no_nl:
        iny
        lda     #0
        sta     buffer, y
        tya
        clc
        rts

@empty:
        lda     #0
        sta     buffer
        clc
        rts

@read_error:
        cmp     #ERR_BREAK              ; Aborted by break?
        bne     @return_error
        lda     program_state           ; Running a program (e.g. INPUT)?
        bne     @return_error
        jmp     exec_stop               ; Yes -> stop at current line

@return_error:
        sec
        rts

; Saves program memory to file.
; S0 = filename string, length in (BC)
save:
        ; Check if Channel 7 is open by inspecting IOCB 7 ($02E0)
        lda     $02E0
        bpl     @channel_available
        sec
        rts
@channel_available:
        ; Open file on channel 7 for write
        ldy     #0
        lda     (BC), y                 ; String length
        sta     path_len
        lda     S0
        sta     path_ptr
        lda     S0+1
        sta     path_ptr+1
        lda     #OPEN_CREATE            ; 1
        sta     arg1
        lda     #7
        jsr     API_OPEN
        bcc     @open_ok
        rts
@open_ok:
        ; Write program from (__BSS_RUN__ + __BSS_SIZE__) to variable_name_table_ptr
        sec
        lda     variable_name_table_ptr
        sbc     #<(__BSS_RUN__ + __BSS_SIZE__)
        sta     io_len
        lda     variable_name_table_ptr+1
        sbc     #>(__BSS_RUN__ + __BSS_SIZE__)
        sta     io_len+1

        lda     #<(__BSS_RUN__ + __BSS_SIZE__)
        sta     io_ptr
        lda     #>(__BSS_RUN__ + __BSS_SIZE__)
        sta     io_ptr+1
        stz     io_seg

        lda     #7
        jsr     API_WRITE
        php                             ; Save carry flag

        lda     #7
        jsr     API_CLOSE

        plp                             ; Restore carry flag
        rts

; Loads program memory from file.
; S0 = filename string, length in (BC)
load:
        ; Check if Channel 7 is open
        lda     $02E0
        bpl     @channel_available
        sec
        rts
@channel_available:
        ; Open file on channel 7 for read
        ldy     #0
        lda     (BC), y
        sta     path_len
        lda     S0
        sta     path_ptr
        lda     S0+1
        sta     path_ptr+1
        lda     #OPEN_READ              ; 0
        sta     arg1
        lda     #7
        jsr     API_OPEN
        bcc     @open_ok
        rts
@open_ok:
        ; Record resolved uppercase device letter if path had explicit ':' in first 3 chars
        stz     load_device
        ldy     #0
        lda     (BC), y                 ; Original filename length
        cmp     #3
        bcc     @scan_colon_limit
        lda     #3
@scan_colon_limit:
        tax                             ; X = min(len, 3)
        beq     @no_explicit_dev
@scan_colon:
        lda     (S0), y
        cmp     #':'
        beq     @has_explicit_dev
        iny
        dex
        bne     @scan_colon
        bra     @no_explicit_dev
@has_explicit_dev:
        lda     $02E0                   ; IOCB 7 device byte: bits 6:3 = dev_idx << 3
        and     #$78
        lsr                             ; Device table byte offset (dev_idx * 4)
        tax
        lda     $0300, x                ; Resolved uppercase DeviceEntry::letter
        sta     load_device
@no_explicit_dev:

        ; Read into (__BSS_RUN__ + __BSS_SIZE__) up to (himem_ptr - start)
        sec
        lda     himem_ptr
        sbc     #<(__BSS_RUN__ + __BSS_SIZE__)
        sta     io_len
        lda     himem_ptr+1
        sbc     #>(__BSS_RUN__ + __BSS_SIZE__)
        sta     io_len+1

        lda     #<(__BSS_RUN__ + __BSS_SIZE__)
        sta     io_ptr
        lda     #>(__BSS_RUN__ + __BSS_SIZE__)
        sta     io_ptr+1
        stz     io_seg

        lda     #7
        jsr     API_READ                ; Returns bytes read in A (low) and X (high)
        bcc     @read_ok

        pha
        lda     #7
        jsr     API_CLOSE
        pla
        sec
        rts

@read_ok:
        sta     src_ptr
        stx     src_ptr+1
        lda     #7
        jsr     API_CLOSE

        ; Verify size >= 4 + sizeof(Line) = 4 + 3 = 7
        lda     src_ptr+1
        bne     @check_magic
        lda     src_ptr
        cmp     #7
        bcc     @load_format_err

@check_magic:
        ; Verify "VBAS" header
        ldy     #3
@magic_loop:
        lda     __BSS_RUN__ + __BSS_SIZE__, y
        cmp     vbas_header, y
        bne     @load_format_err
        dey
        bpl     @magic_loop

        ; Update variable_name_table_ptr = (__BSS_RUN__ + __BSS_SIZE__) + bytes_read
        clc
        lda     src_ptr
        adc     #<(__BSS_RUN__ + __BSS_SIZE__)
        sta     variable_name_table_ptr
        lda     src_ptr+1
        adc     #>(__BSS_RUN__ + __BSS_SIZE__)
        sta     variable_name_table_ptr+1

        ; Update DEFAULT_DEVICE if LOAD specified an explicit device prefix
        lda     load_device
        beq     @keep_default_dev
        cmp     DEFAULT_DEVICE
        beq     @keep_default_dev
        sta     DEFAULT_DEVICE
@keep_default_dev:

        jsr     reset_program
        clc
        rts

@load_format_err:
        jsr     initialize_program
        sec
        rts

; Opens channel 7 for writing a program listing to file.
; S0 = filename string, length in (BC)
; Returns carry clear on success, carry set on error.
list_open:
        lda     #7                      ; Unconditionally close channel 7 before reusing
        jsr     API_CLOSE
        lda     #7
        sta     channel
        lda     #OPEN_CREATE            ; Create / overwrite
        jsr     open_channel            ; Opens filename in S0 / (BC) on channel 7
        bcc     @open_ok
        stz     channel                 ; Restore console channel on open failure
        rts

@open_ok:
        mva     #1, list_file_open
        clc
        rts

; Closes channel 7 if opened by list_open, restoring channel 0.
; Returns carry clear on success (or if not open), carry set on error.
list_close:
        lda     list_file_open
        beq     @not_open
        stz     list_file_open
        stz     channel
        lda     #7
        jmp     API_CLOSE

@not_open:
        clc
        rts
