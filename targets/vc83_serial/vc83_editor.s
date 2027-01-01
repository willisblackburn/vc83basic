; SPDX-FileCopyrightText: 2026 Willis Blackburn
;
; SPDX-License-Identifier: MIT

; ===========================================================================
; VC83 Full-Screen BASIC Program Editor (ED)
;
; Operates purely over the VC83 OS T: logical-line console XIO interface.
; Maintains the complete-logical-line viewport invariant, supports duplicate
; line-number groups with suffix renumbering and sorted relocation, TOK_ERR
; preservation for unparseable lines, and single-line clipboard operations.
; ===========================================================================

ED_MAX_ERR_RAW      = 230               ; 240 - strlen("32767 ERR ")
ED_COMMIT_IN_PLACE  = 0
ED_COMMIT_DELETED   = 1
ED_COMMIT_RELOCATED = 2

KEY_CTRL_C          = $03
KEY_BS_CTRL_H       = $08
KEY_ENTER           = $0A
KEY_CTRL_K          = $0B
KEY_CTRL_V          = $16
KEY_CTRL_X          = $18
KEY_ESC             = $1B
KEY_DEL             = $7F
KEY_UP              = $84
KEY_DOWN            = $85
KEY_LEFT            = $86
KEY_RIGHT           = $87
KEY_SHIFT_UP        = $94
KEY_SHIFT_DOWN      = $95
KEY_SHIFT_LEFT      = $96
KEY_SHIFT_RIGHT     = $97

.segment "BANK_C_BSS"

ed_top_ptr:         .res 2              ; First visible program line (or sentinel)
ed_cur_ptr:         .res 2              ; Active program line (or line after ed_new_line)
ed_vis_lines:       .res 1              ; Visible logical lines on screen (1..60)
ed_dirty:           .res 1              ; Non-zero if active screen line was edited
ed_new_line:        .res 1              ; Non-zero if active row is uncommitted new line
ed_cols:            .res 1              ; Screen columns (VCGA layer width >> 3)
ed_rows:            .res 1              ; Screen rows (VCGA layer height >> 3)
ed_clip_len:        .res 1              ; Clipboard length (0..240)
ed_clip_buf:        .res MAX_LINE_LENGTH ; Single-line clipboard (no line number)

; Editor working state (kept in BSS so core ZP calls never clobber it)
ed_target_num:      .res 2              ; Starting line number or new_num during commit
ed_old_num:         .res 2              ; Original line number before edit
ed_prev_num:        .res 2              ; Previous line's number during commit/render
ed_move_src:        .res 2              ; Relocation source pointer
ed_move_dst:        .res 2              ; Relocation destination pointer
ed_first_moved:     .res 2              ; Pointer to first relocated line
ed_move_count:      .res 2              ; Number of lines K in relocated group suffix
ed_render_ptr:      .res 2              ; Walking pointer in render / fill_bottom
ed_old_vis:         .res 1              ; Previous ed_vis_lines for ed_fill_bottom
ed_used_rows:       .res 1              ; Physical rows accumulated on screen
ed_render_line:     .res 1              ; Logical line index during render / fill_bottom
ed_saved_line:      .res 1              ; Saved cursor line across fill_bottom / moves
ed_saved_pos:       .res 1              ; Saved cursor column offset
ed_was_new:         .res 1              ; Saved ed_new_line during commit
ed_was_header:      .res 1              ; Non-zero if deleted line was group header
ed_old_len:         .res 1              ; Original byte length of line being committed
ed_lead_flag:       .res 1              ; Bit 0: '0'..'9'/'$' lead; bit 1: '+'/'-'/'.' lead
ed_tmp:             .res 1              ; Short-lived scratch byte

.segment "BANK_C"

; ===========================================================================
; exec_ed: ED [<line_number>]
; Validates optional argument, checks T: on channel 0, initializes editor
; state, renders initial screen, and runs interactive key loop until ESC.
; ===========================================================================
exec_ed:
        stz     ed_target_num           ; Default starting line number = 0
        stz     ed_target_num+1
        jsr     peek_byte               ; Optional <line_number> present?
        beq     @check_console
        jsr     evaluate_expression
        beq     @arg_num                ; Must be numeric (A=expr_type, Z=1)
        jmp     raise_type_mismatch
@arg_num:
        jsr     truncate_fp_to_int      ; Convert to signed 16-bit in AX
        txa
        bpl     @arg_ok                 ; Reject negative / >= 32768
        jmp     raise_out_of_range
@arg_ok:
        ldax    FP0t
        stax    ed_target_num

@check_console:
        lda     IOCB0_DEVICE            ; Is channel 0 open?
        bmi     @ch0_open
        lda     #0                      ; Open T: in mode 0
        tax
        jsr     exec_grmode
@ch0_open:
        jsr     ensure_console_visible  ; Must be T:, and Layer 2 must be visible
        bcc     @is_console
        jmp     raise_io_error

@is_console:
        mva     #$B0, BANK_SELECT_D     ; Read VCGA geometry for T: console layer
        lda     IOCB0_LAYER             ; Read T: console layer (0..3)
        and     #$03
        asl     a
        asl     a
        asl     a
        asl     a
        asl     a
        tax                             ; X = layer * 32
        lda     $D004,x                 ; Compute ed_cols = VCGA WIDTH >> 3
        ldy     $D005,x
        jsr     ed_shr3_ay
        sta     ed_cols
        lda     $D006,x                 ; Compute ed_rows = VCGA HEIGHT >> 3
        ldy     $D007,x
        jsr     ed_shr3_ay
        sta     ed_rows
        mva     #$E0, BANK_SELECT_D

        stz     ed_clip_len             ; Start with clean clipboard
        jsr     reset_line_pointers     ; Invalidate CONT and reset DATA pointer

        ldax    ed_target_num           ; Locate first line >= target_num
        jsr     find_line
        mvax    next_line_ptr, ed_top_ptr
        mvax    next_line_ptr, ed_cur_ptr
        jsr     ed_render_screen

; ---------------------------------------------------------------------------
; Main interactive editor key loop
; ---------------------------------------------------------------------------
ed_loop:
        lda     #0                      ; Blocking read from T: (channel 0)
        jsr     API_GET
        bcc     @got_key
        cmp     #ERR_BREAK              ; Treat Ctrl+C break like ESC exit
        beq     ed_exit
        jmp     raise_io_error

@got_key:
        ldx     #ED_KEY_COUNT - 1
@find_key:
        cmp     ed_key_codes,x
        beq     @dispatch_key
        dex
        bpl     @find_key

        cmp     #$20                    ; Printable ASCII $20..$7E?
        bcc     ed_loop
        cmp     #$7F
        bcs     ed_loop
        jsr     ed_insert_char_a
        bra     ed_loop

@dispatch_key:
        jsr     @invoke_key
        bra     ed_loop

@invoke_key:
        lda     ed_key_vectors_h,x
        pha
        lda     ed_key_vectors_l,x
        pha
        rts

ed_step_left:
        lda     #2
        bra     ed_cursor_step_jump
ed_step_right:
        lda     #3
        bra     ed_cursor_step_jump
ed_step_home:
        lda     #4
        bra     ed_cursor_step_jump
ed_step_end:
        lda     #5
ed_cursor_step_jump:
        jmp     ed_cursor_step

ed_key_codes:
        .byte   KEY_ESC, KEY_ENTER, KEY_DEL, KEY_BS_CTRL_H
        .byte   KEY_CTRL_K, KEY_CTRL_C, KEY_CTRL_X, KEY_CTRL_V
        .byte   KEY_UP, KEY_DOWN, KEY_SHIFT_UP, KEY_SHIFT_DOWN
        .byte   KEY_LEFT, KEY_RIGHT, KEY_SHIFT_LEFT, KEY_SHIFT_RIGHT
ED_KEY_COUNT = * - ed_key_codes

ed_key_vectors_l:
        .byte   <(ed_exit-1), <(ed_key_enter-1), <(ed_key_backspace-1), <(ed_key_backspace-1)
        .byte   <(ed_key_ctrl_k-1), <(ed_key_ctrl_c-1), <(ed_key_ctrl_x-1), <(ed_key_ctrl_v-1)
        .byte   <(ed_key_up-1), <(ed_key_down-1), <(ed_key_page_up-1), <(ed_key_page_down-1)
        .byte   <(ed_step_left-1), <(ed_step_right-1), <(ed_step_home-1), <(ed_step_end-1)

ed_key_vectors_h:
        .byte   >(ed_exit-1), >(ed_key_enter-1), >(ed_key_backspace-1), >(ed_key_backspace-1)
        .byte   >(ed_key_ctrl_k-1), >(ed_key_ctrl_c-1), >(ed_key_ctrl_x-1), >(ed_key_ctrl_v-1)
        .byte   >(ed_key_up-1), >(ed_key_down-1), >(ed_key_page_up-1), >(ed_key_page_down-1)
        .byte   >(ed_step_left-1), >(ed_step_right-1), >(ed_step_home-1), >(ed_step_end-1)

; ---------------------------------------------------------------------------
; ESC / ERR_BREAK exit: commit dirty line, advance T: bottom past program, READY
; ---------------------------------------------------------------------------
ed_exit:
        lda     ed_dirty
        beq     @leave
        jsr     ed_commit_cur_line
        bcc     @leave
        jmp     ed_loop                 ; OOM: keep user on dirty line
@leave:
        ldx     ed_vis_lines            ; Ensure con_bot_line >= last visible line
        dex
        jsr     ed_move_col0
        lda     #$0A                    ; Advance past last visible line so READY is clean
        jsr     ed_put_ch
        stz     break_flag
        jmp     raise_ps_ready

; ===========================================================================
; Character Insert & Backspace
; ===========================================================================
ed_insert_char_a:
        sta     arg2
        lda     #XIO_CONSOLE_INSERT_CHAR
        jsr     ed_xio
        bcs     @full                   ; Full (240 chars or screen full): ignore
        ldx     #1
        stx     ed_dirty                ; Preserve A (0=none, 1=grew, 2=scrolled top)
        tay                             ; A=0: no row wrap?
        beq     @done
        cmp     #2                      ; A=2: top line scrolled off
        bne     @refill
        jsr     ed_advance_top_ptr
        dec     ed_vis_lines
@refill:
        jsr     ed_fill_bottom
@done:
        clc
@full:
        rts

ed_key_backspace:
        stz     arg2                    ; 0 = Backspace
        lda     #XIO_CONSOLE_DELETE_CHAR
        jsr     ed_xio
        bcs     @done
        cmp     #$80                    ; At start of line (nothing deleted)?
        beq     @done
        ldx     #1
        stx     ed_dirty                ; Preserve A ($FF = trailing physical row collapsed)
        cmp     #$FF                    ; Trailing physical row collapsed?
        bne     @done
        jmp     ed_fill_bottom
@done:
        rts

; ===========================================================================
; Vertical Navigation: Up, Down, Page Up, Page Down
; ===========================================================================
ed_key_up:
        mva     con_cur_pos, ed_saved_pos
        mva     con_line, ed_saved_line
        lda     #0                      ; XIO_CONSOLE_CURSOR Up
        jsr     ed_cursor_step
        cmp     #$FF                    ; Hit top of line 0?
        beq     @hit_top
        lda     con_line
        cmp     ed_saved_line
        beq     @done                   ; Intra-line row move within wrapped line

        ; Crossed upward to ed_saved_line - 1
        lda     ed_dirty
        beq     @clean_cross_up
        lda     con_cur_pos             ; Save target column on previous line across commit
        pha
        ldx     ed_saved_line
        jsr     ed_move_col0
        jsr     ed_commit_cur_line
        plx                             ; Target column in X (preserves C and A)
        bcs     @done                   ; OOM: stay on dirty line
        cmp     #ED_COMMIT_RELOCATED
        beq     @reloc_up
        cmp     #ED_COMMIT_DELETED
        bne     @in_place_up
        lda     ed_tmp                  ; Deleting last line already moved up onto prev?
        bne     @done
        jmp     ed_step_prev_clamped

@in_place_up:
        stx     ed_tmp
        jmp     ed_step_prev_clamped

@reloc_up:
        jmp     ed_apply_step_up

@clean_cross_up:
        lda     ed_new_line
        beq     @clean_up_ptr
        lda     ed_saved_line
        jsr     ed_drop_new_row

@clean_up_ptr:
        ldax    ed_cur_ptr
        jsr     ed_find_prev
        stax    ed_cur_ptr
@done:
        rts

@hit_top:
        jsr     ed_is_top_at_program
        beq     @done                   ; Already at start of program

@can_scroll_up:
        lda     ed_dirty
        beq     @chk_new_at_top
        mvax    ed_top_ptr, ed_render_ptr ; Detect if post-delete fixup already scrolled
        jsr     ed_commit_cur_line
        bcs     @done                   ; OOM
        cmp     #ED_COMMIT_RELOCATED
        bne     @chk_del_top
        jmp     ed_apply_step_up
@chk_del_top:
        cmp     #ED_COMMIT_DELETED
        bne     @scroll_up
        lda     ed_new_line             ; Post-delete fixup left empty blank line
        bne     @done
        lda     ed_top_ptr
        cmp     ed_render_ptr
        bne     @done                   ; Already backed up onto previous line
        lda     ed_top_ptr+1
        cmp     ed_render_ptr+1
        bne     @done
@scroll_up:
        jsr     ed_is_top_at_program
        beq     @done
@do_scroll_up:
        jmp     ed_scroll_up_one

@chk_new_at_top:
        lda     ed_new_line
        beq     @do_scroll_up
        lda     #0
        jsr     ed_drop_new_row
        bra     @scroll_up

; ---------------------------------------------------------------------------
; Down arrow ($85)
; ---------------------------------------------------------------------------
ed_key_down:
        mva     con_cur_pos, ed_saved_pos
        mva     con_line, ed_saved_line
        lda     #1                      ; XIO_CONSOLE_CURSOR Down
        jsr     ed_cursor_step
        cmp     #$01                    ; Hit bottom edge?
        beq     @hit_bottom
        lda     con_line
        cmp     ed_vis_lines            ; T: stepped into trailing blank rows?
        bcs     @hit_bottom
        cmp     ed_saved_line
        beq     @done                   ; Intra-line row move within wrapped line

        ; Crossed downward to ed_saved_line + 1 (< ed_vis_lines)
        lda     ed_dirty
        beq     @clean_cross_dn
        ldx     ed_saved_line
        jsr     ed_move_col0
        jsr     ed_commit_cur_line
        bcs     @done                   ; OOM
        cmp     #ED_COMMIT_DELETED
        beq     @done                   ; Next line slid into ed_saved_line
        jmp     ed_apply_step_down
@done:
        rts

@clean_cross_dn:
        lda     ed_new_line
        beq     @clean_dn_ptr
        ldx     ed_saved_line           ; Move cursor to target row before ed_fill_bottom
        jsr     ed_move_col0
        lda     ed_saved_line
        jmp     ed_drop_new_row

@clean_dn_ptr:
        ldax    ed_cur_ptr
        jsr     ed_next_from_ax
        stax    ed_cur_ptr
        bra     @done

@hit_bottom:
        lda     con_line
        cmp     ed_saved_line
        beq     @at_saved
        lda     ed_saved_pos
        ldx     ed_saved_line
        jsr     ed_move_cursor
@at_saved:
        lda     ed_dirty
        beq     @clean_bottom
        jsr     ed_commit_cur_line
        bcs     @done                   ; OOM
        cmp     #ED_COMMIT_DELETED
        beq     @done                   ; Post-delete fixup already positioned cursor
        jmp     ed_apply_step_down

@clean_bottom:
        lda     ed_new_line
        bne     @done                   ; Trailing blank ed_new_line: nowhere further down
        jmp     ed_apply_step_down

; ---------------------------------------------------------------------------
; Page Up (Shift+Up, $94) and Page Down (Shift+Down, $95)
; ---------------------------------------------------------------------------
ed_key_page_up:
        jsr     ed_commit_if_dirty
        bcc     @pgup_go
        rts                             ; OOM
@pgup_go:
        stz     ed_new_line
        jsr     ed_is_top_at_program
        beq     @top_done

@walk_back:
        stz     ed_used_rows
        mvax    ed_top_ptr, ed_render_ptr
@back_loop:
        ldax    ed_render_ptr
        jsr     ed_is_ax_program
        beq     @back_done
        ldax    ed_render_ptr
        jsr     ed_find_prev
        stax    ed_move_src             ; Candidate previous line
        jsr     ed_option_b_prev_num
        stax    prev_line_number
        mvax    ed_move_src, line_ptr
        jsr     ed_format_line_at_ptr
        jsr     ed_buf_rows
        clc
        adc     ed_used_rows
        ldx     ed_used_rows            ; Always move back at least 1 line
        beq     @take_back
        cmp     ed_rows
        beq     @take_back
        bcs     @back_done
@take_back:
        sta     ed_used_rows
        mvax    ed_move_src, ed_render_ptr
        lda     ed_used_rows
        cmp     ed_rows                 ; Reached full screen?
        bcc     @back_loop
@back_done:
        mvax    ed_render_ptr, ed_top_ptr
@top_done:
        mvax    ed_top_ptr, ed_cur_ptr
        jmp     ed_render_screen
@done:
        rts

ed_key_page_down:
        jsr     ed_commit_if_dirty
        bcs     @done                   ; OOM
        mvax    ed_top_ptr, next_line_ptr
        mvax    next_line_ptr, ed_move_src ; Track last valid line before sentinel
        mva     ed_vis_lines, ed_tmp
@fwd_loop:
        ldy     #Line::next_line_offset
        lda     (next_line_ptr),y
        beq     @hit_sentinel
        mvax    next_line_ptr, ed_move_src
        jsr     advance_next_line_ptr
        dec     ed_tmp
        bne     @fwd_loop

        ldy     #Line::next_line_offset ; Check if page target itself is sentinel
        lda     (next_line_ptr),y
        beq     @hit_sentinel
        stz     ed_new_line
        mvax    next_line_ptr, ed_top_ptr
        mvax    next_line_ptr, ed_cur_ptr
        jmp     ed_render_screen
@done:
        rts

@hit_sentinel:
        lda     ed_new_line
        bne     @done                   ; Keep uncommitted blank line if on last page / empty
        mvax    ed_move_src, ed_cur_ptr
        ldx     ed_vis_lines
        dex
        jmp     ed_move_col0

; ===========================================================================
; Enter ($0A): commit (if dirty) and insert blank line below without splitting
; ===========================================================================
ed_key_enter:
        lda     ed_new_line
        beq     @not_blank_new
        jsr     ed_read_cur_line
        bne     @not_blank_new          ; Non-empty new line -> commit normally
        stz     ed_dirty                ; Already blank ed_new_line: keep single blank row
        ldx     con_line
        jmp     ed_move_col0

@not_blank_new:
        lda     ed_dirty
        beq     @insert_below
        jsr     ed_commit_cur_line
        bcs     @done                   ; OOM
        cmp     #ED_COMMIT_DELETED
        bne     @insert_below
        lda     ed_new_line             ; Program became empty -> already on row 0 blank line
        bne     @done
        lda     ed_tmp                  ; Deleted last line and backed up onto prev line?
        bne     @insert_below
        lda     con_line                ; Deleted line at con_line: insert blank at con_line
        jsr     ed_insert_row
        inc     ed_vis_lines
        mva     #1, ed_new_line
        ldx     con_line
        jsr     ed_move_col0
        jmp     ed_fill_bottom
@done:
        rts

@insert_below:
        mva     con_line, ed_saved_line
        ldax    ed_cur_ptr              ; ed_cur_ptr advances to line after con_line
        jsr     ed_next_from_ax
        stax    ed_cur_ptr
        lda     con_line
        inc     a
        jsr     ed_insert_row
        lda     con_line
        cmp     ed_saved_line
        bcc     @scrolled               ; Top line scrolled off: +1 - 1 = net 0 ed_vis_lines
        inc     ed_vis_lines
        bra     @move_new
@scrolled:
        jsr     ed_advance_top_ptr
@move_new:
        mva     #1, ed_new_line
        stz     ed_dirty
        ldx     con_line
        inx
        jsr     ed_move_col0
        jmp     ed_fill_bottom

; ===========================================================================
; Clipboard Operations: Ctrl+K, Ctrl+C, Ctrl+X, Ctrl+V
; ===========================================================================
ed_key_ctrl_k:
        mva     con_cur_pos, ed_tmp
        jsr     ed_read_cur_line        ; A = length, buffer = NUL-terminated text
        cmp     ed_tmp
        beq     @nothing
        bcc     @nothing
        sec
        sbc     ed_tmp                  ; Clipboard length = len - cut_pos
        sta     ed_clip_len
        ldy     ed_tmp
        ldx     #0
@copy_tail:
        lda     buffer,y
        sta     ed_clip_buf,x
        iny
        inx
        cpx     ed_clip_len
        bcc     @copy_tail

        ; Shift buffer[0..cut_pos-1] up by 1 into buffer[1..cut_pos] BEFORE writing length
        ldx     ed_tmp
        beq     @set_len
@shift_prefix:
        lda     buffer-1,x
        sta     buffer,x
        dex
        bne     @shift_prefix
@set_len:
        mva     ed_tmp, buffer
@replace:
        jsr     ed_replace_cur_line
        lda     ed_tmp
        ldx     con_line
        jsr     ed_move_cursor
        mva     #1, ed_dirty
        jmp     ed_fill_bottom

@nothing:
        stz     ed_clip_len
        rts

ed_key_ctrl_c:
        jmp     ed_copy_line_to_clip

ed_key_ctrl_x:
        jsr     ed_copy_line_to_clip
        lda     ed_new_line
        bne     @delete_uncommitted
        jsr     ed_get_cur_offset
        beq     @delete_uncommitted     ; Sentinel guard: never shrink_a sentinel
        jmp     ed_delete_line_at_cur

@delete_uncommitted:
        lda     con_line
        bne     @del_row
        lda     ed_vis_lines
        cmp     #1
        bne     @del_row
        stz     buffer                  ; Only row on screen: clear it in place
        jsr     ed_replace_cur_line
        stz     ed_dirty
        mva     #1, ed_new_line
        rts

@del_row:
        jmp     ed_discard_new_row

ed_key_ctrl_v:
        ldx     #0
@paste_loop:
        cpx     ed_clip_len
        bcs     @done
        phx
        lda     ed_clip_buf,x
        jsr     ed_insert_char_a
        plx
        bcs     @done                   ; Line/screen full: stop pasting
        inx
        bra     @paste_loop
@done:
        rts

; Copies statement text (excluding any leading line number) into ed_clip_buf.
ed_copy_line_to_clip:
        jsr     ed_read_cur_line        ; A = len, buffer[len] = 0
        ldy     #0
        jsr     ed_skip_buf_spaces
        beq     @empty
        jsr     ed_is_digit
        bcc     @copy_from_y            ; Does not start with a line number
        sty     ed_clip_len             ; Temporarily save digit start
@digits:
        iny
        lda     buffer,y
        jsr     ed_is_digit
        bcs     @digits
        cmp     #0                      ; Bare line number (e.g. "100")?
        beq     @empty
        cmp     #' '                    ; Followed by space?
        beq     @skip_after_num
        ldy     ed_clip_len             ; Not a line number separator: keep text
        bra     @copy_from_y
@skip_after_num:
        jsr     ed_skip_buf_spaces
        beq     @empty
@copy_from_y:
        ldx     #0
@copy_loop:
        lda     buffer,y
        beq     @finish
        sta     ed_clip_buf,x
        iny
        inx
        bra     @copy_loop
@empty:
        ldx     #0
@finish:
        stx     ed_clip_len
        rts

; ===========================================================================
; Line Commit, OOM Check, Suffix Renumbering & K-Line Relocation
; ===========================================================================

; Helper for Page Up / Page Down: commits only if ed_dirty != 0.
ed_commit_if_dirty:
        lda     ed_dirty
        beq     @clean
        jmp     ed_commit_cur_line
@clean:
        clc
        rts

; Commits con_line from T: into program memory.
; Returns C=1 on OOM refusal (program & screen untouched, ed_dirty=1),
; or C=0 with A = ED_COMMIT_IN_PLACE / ED_COMMIT_DELETED / ED_COMMIT_RELOCATED.
ed_commit_cur_line:
        jsr     ed_read_cur_line        ; A = trimmed length, buffer[len] = 0
        bne     @non_empty

        ; Empty line: delete existing line or uncommitted new row
        lda     ed_new_line
        bne     @del_new_row
        jsr     ed_get_cur_offset
        beq     @del_done               ; Sentinel: nothing to delete
        jsr     ed_delete_line_at_cur
        bra     @del_done

@del_new_row:
        jsr     ed_discard_new_row
@del_done:
        lda     #ED_COMMIT_DELETED
        clc
        rts

@non_empty:
        jsr     ed_parse_buffer         ; Tokenizes buffer -> line_buffer

        ; Compute prev_num (0 at program_ptr, else prev->number) for inheritance
        jsr     ed_commit_prev_num
        stax    ed_prev_num

        ; Determine ed_was_new, ed_old_len, ed_old_num
        lda     ed_new_line
        bne     @is_new
        jsr     ed_get_cur_offset
        bne     @is_existing
@is_new:
        mva     #1, ed_was_new
        stz     ed_old_len
        mvax    ed_prev_num, ed_old_num
        bra     @check_oom
@is_existing:
        stz     ed_was_new
        sta     ed_old_len
        ldy     #Line::number
        lda     (line_ptr),y
        sta     ed_old_num
        iny
        lda     (line_ptr),y
        sta     ed_old_num+1

@check_oom:
        lda     line_buffer+Line::next_line_offset
        sec
        sbc     ed_old_len
        bcc     @mem_ok                 ; Shrinking or equal size cannot OOM
        beq     @mem_ok
        sta     ed_tmp                  ; Net positive byte growth (1..240)
        jsr     ed_has_room_tmp
        bcs     @mem_ok
        jsr     compact                 ; Reclaim unused string heap space and recheck
        jsr     ed_has_room_tmp
        bcs     @mem_ok
        sec                             ; OOM: refuse commit, keep ed_dirty = 1
        rts

@mem_ok:
        ; Determine final line number new_num -> ed_target_num & line_buffer+Line::number
        lda     line_buffer+Line::number+1
        bmi     @no_explicit_num
        mvax    line_buffer+Line::number, ed_target_num
        lda     ed_was_new
        beq     @apply_edit
        inc     ed_was_new              ; 2 = new line with explicit line number
        bra     @apply_edit

@no_explicit_num:
        lda     ed_was_new
        bne     @inherit_prev           ; New line inherits prev_num
        jsr     ed_is_cur_at_program
        beq     @inherit_prev           ; At program_ptr: inherits 0
        lda     ed_old_num
        cmp     ed_prev_num
        bne     @inherit_prev           ; Deleted header of group: merge into prev_num
        lda     ed_old_num+1
        cmp     ed_prev_num+1
        bne     @inherit_prev
        mvax    ed_old_num, ed_target_num ; Continuation line keeps old_num
        bra     @store_new_num
@inherit_prev:
        mvax    ed_prev_num, ed_target_num
@store_new_num:
        mvax    ed_target_num, line_buffer+Line::number

@apply_edit:
        lda     ed_was_new
        beq     @replace_existing
        mvax    ed_cur_ptr, next_line_ptr
        jsr     insert_line_at
        stz     ed_new_line
        bra     @after_edit

@replace_existing:
        jsr     ed_shrink_cur_line
        mvax    ed_cur_ptr, next_line_ptr
        jsr     insert_line_at

@after_edit:
        ; Walk suffix of ed_old_num (when !ed_was_new and new_num != old_num)
        mvax    ed_cur_ptr, ed_move_src
        mvax    ed_cur_ptr, next_line_ptr
        jsr     advance_next_line_ptr
        mvaa    #1, ed_move_count       ; K >= 1
        lda     ed_was_new
        beq     @chk_same_num
        dec     a
        beq     @in_place               ; Unnumbered new line commits in place
        bra     @count_done             ; Explicit-numbered new line sorts via find_line

@chk_same_num:
        lda     ed_target_num
        cmp     ed_old_num
        bne     @renum_suffix
        lda     ed_target_num+1
        cmp     ed_old_num+1
        beq     @in_place               ; Unchanged line number commits in place

@renum_suffix:
        ldy     #Line::next_line_offset
        lda     (next_line_ptr),y
        beq     @count_done             ; Sentinel ends group
        ldy     #Line::number
        lda     (next_line_ptr),y
        cmp     ed_old_num
        bne     @count_done
        iny
        lda     (next_line_ptr),y
        cmp     ed_old_num+1
        bne     @count_done

        lda     ed_target_num+1         ; Renumber suffix line in place to ed_target_num
        sta     (next_line_ptr),y
        dey
        lda     ed_target_num
        sta     (next_line_ptr),y
        inc     ed_move_count
        bne     @no_count_hi
        inc     ed_move_count+1
@no_count_hi:
        jsr     advance_next_line_ptr
        bra     @renum_suffix

@count_done:
        ; Save end of K-line run (ed_after_src) in ed_first_moved temporarily
        mvax    next_line_ptr, ed_first_moved

        ; Find sorted insertion point: first line strictly > new_num
        lda     ed_target_num
        clc
        adc     #1
        pha
        lda     ed_target_num+1
        adc     #0
        tax
        pla
        jsr     find_line               ; Sets next_line_ptr = dst
        mvax    next_line_ptr, ed_move_dst

        ; If dst == ed_after_src, group is already in sorted position
        lda     ed_move_dst
        cmp     ed_first_moved
        bne     @need_relocate
        lda     ed_move_dst+1
        cmp     ed_first_moved+1
        bne     @need_relocate

@in_place:
        ; In-place refresh of con_line (and con_line + 1 if next line merged)
        jsr     ed_refresh_cur_on_screen
        jsr     ed_maybe_hide_next_header
        jsr     ed_fill_bottom
        stz     ed_dirty
        lda     #ED_COMMIT_IN_PLACE
        clc
        rts

@need_relocate:
        jsr     ed_relocate_k_lines
        mvax    ed_first_moved, ed_cur_ptr
        jsr     ed_ensure_cur_in_view
        jsr     ed_render_screen
        stz     ed_dirty
        lda     #ED_COMMIT_RELOCATED
        clc
        rts

; Returns carry set iff (string_ptr - free_ptr) >= ed_tmp.
ed_has_room_tmp:
        sec
        lda     string_ptr
        sbc     free_ptr
        tax
        lda     string_ptr+1
        sbc     free_ptr+1
        bcc     @no_room                ; string_ptr < free_ptr (defensive)
        bne     @ok                     ; >= 256 bytes available
        cpx     ed_tmp                  ; Sets C=1 iff X >= ed_tmp
        rts
@ok:
        sec
        rts
@no_room:
        clc
        rts

; ===========================================================================
; Line Parsing & TOK_ERR Wrapping
; ===========================================================================

; Parses NUL-terminated buffer into line_buffer.
; Rejects invalid line numbers (>= 32768, negative, +/./$FF..) and bare
; line numbers without statements by wrapping as TOK_ERR.
ed_parse_buffer:
        stz     ed_lead_flag
        ldy     #0
        jsr     ed_skip_buf_spaces
        cmp     #'+'
        beq     @lead_sign_dot
        cmp     #'-'
        beq     @lead_sign_dot
        cmp     #'.'
        bne     @chk_num_char
@lead_sign_dot:
        mva     #$02, ed_lead_flag      ; Force invalid line number -> wrap full buffer
        bra     @wrap_err_no_num

@chk_num_char:
        cmp     #'$'
        beq     @set_num_lead
        jsr     ed_is_digit
        bcc     @try_parse
@set_num_lead:
        mva     #$01, ed_lead_flag

@try_parse:
        jsr     try_parse_line
        bcs     @parse_failed

        ; Parse succeeded: verify line number and statement length
        lda     line_buffer+Line::number+1
        bmi     @check_unnumbered
        lda     line_buffer+Line::next_line_offset
        cmp     #.sizeof(Line) + 2      ; Bare line number (e.g. "10")?
        bcc     @wrap_bare_num
        rts                             ; Valid numbered line

@check_unnumbered:
        lda     line_buffer+Line::number
        and     line_buffer+Line::number+1
        cmp     #$FF                    ; Number != $FFFF (e.g. 32768..65534)?
        bne     @wrap_err_no_num
        lda     ed_lead_flag            ; Number == $FFFF with numeric/hex lead?
        bne     @wrap_err_no_num
        rts                             ; Valid unnumbered line

@parse_failed:
        lda     line_buffer+Line::number+1
        bmi     @wrap_err_no_num

        ; Valid leading line number 0..32767 followed by syntax error: skip number
        ldy     #0
        jsr     ed_skip_buf_spaces
        cmp     #'$'
        bne     @skip_dec
        iny                             ; Skip '$' and hex digits
@skip_hex:
        lda     buffer,y
        jsr     ed_is_hex
        bcs     @skip_hex_next
        bra     @skip_post_num
@skip_hex_next:
        iny
        bne     @skip_hex
@skip_dec:
        lda     buffer,y
        jsr     ed_is_digit
        bcc     @skip_post_num
        iny
        bne     @skip_dec
@skip_post_num:
        jsr     ed_skip_buf_spaces
        bra     @build_tok_err

@wrap_bare_num:
        lda     #0                      ; Empty raw text for "<num> ERR"
        bra     @write_tok_err

@wrap_err_no_num:
        lda     #$FF
        sta     line_buffer+Line::number
        sta     line_buffer+Line::number+1
        ldy     #0
        jsr     ed_skip_buf_spaces

@build_tok_err:
        ; Copy buffer[Y..] into line_buffer[5..], capping at ED_MAX_ERR_RAW
        ldx     #0
@copy_raw:
        lda     buffer,y
        beq     @done_raw
        cpx     #ED_MAX_ERR_RAW
        bcs     @done_raw
        sta     line_buffer+.sizeof(Line)+2,x
        iny
        inx
        bra     @copy_raw
@done_raw:
        txa
@write_tok_err:
        tax                             ; X = raw text length (0..ED_MAX_ERR_RAW)
        mva     #TOK_ERR, line_buffer+.sizeof(Line)+1
        stz     line_buffer+.sizeof(Line)+2,x ; TOK_EOL
        txa
        clc
        adc     #.sizeof(Line) + 3
        sta     line_buffer+Line::next_line_offset
        sta     line_buffer+.sizeof(Line) ; Single statement offset = EOL
        rts

; ===========================================================================
; K-Line Relocation & Line Deletion Helpers
; ===========================================================================

; Relocates ed_move_count lines starting at ed_move_src to ed_move_dst,
; updating their line numbers to ed_target_num and setting ed_first_moved.
ed_relocate_k_lines:
        lda     ed_move_dst+1
        cmp     ed_move_src+1
        bcc     @move_backward
        bne     @move_forward
        lda     ed_move_dst
        cmp     ed_move_src
        bcc     @move_backward

@move_forward:
        stz     ed_tmp                  ; 0 = first line not yet placed
@fwd_loop:
        jsr     @copy_src_to_line_buf
        jsr     @delete_src_line
        lda     ed_move_dst             ; dst -= len
        sec
        sbc     ed_old_len
        sta     ed_move_dst
        bcs     @no_dst_bor
        dec     ed_move_dst+1
@no_dst_bor:
        lda     ed_tmp
        bne     @adj_first
        mvax    ed_move_dst, ed_first_moved
        inc     ed_tmp
        bra     @ins_fwd
@adj_first:
        lda     ed_first_moved          ; first_moved -= len (src < first_moved)
        sec
        sbc     ed_old_len
        sta     ed_first_moved
        bcs     @ins_fwd
        dec     ed_first_moved+1
@ins_fwd:
        mvax    ed_move_dst, next_line_ptr
        jsr     insert_line_at
        ldax    ed_move_dst             ; dst += len for next line
        jsr     ed_add_old_len_to_ax
        stax    ed_move_dst
        jsr     @dec_k
        bne     @fwd_loop
        rts

@move_backward:
        mvax    ed_move_dst, ed_first_moved
@bwd_loop:
        jsr     @copy_src_to_line_buf
        jsr     @delete_src_line
        mvax    ed_move_dst, next_line_ptr
        jsr     insert_line_at
        ldax    ed_move_dst
        jsr     ed_add_old_len_to_ax
        stax    ed_move_dst
        ldax    ed_move_src
        jsr     ed_add_old_len_to_ax
        stax    ed_move_src
        jsr     @dec_k
        bne     @bwd_loop
        rts

@copy_src_to_line_buf:
        mvax    ed_move_src, line_ptr
        ldy     #Line::next_line_offset
        lda     (line_ptr),y
        sta     ed_old_len
        tay
@cp:
        dey
        lda     (line_ptr),y
        sta     line_buffer,y
        tya
        bne     @cp
        mvax    ed_target_num, line_buffer+Line::number
        rts

@delete_src_line:
        ldax    ed_move_src
        jmp     ed_shrink_line_ax

@dec_k:
        lda     ed_move_count
        bne     @k_lo
        dec     ed_move_count+1
@k_lo:
        dec     ed_move_count
        lda     ed_move_count
        ora     ed_move_count+1
        rts

; Deletes existing program line at ed_cur_ptr, updates screen, reveals next
; group header if needed, and runs ed_post_delete_fixup.
ed_delete_line_at_cur:
        jsr     ed_get_cur_offset
        sta     ed_old_len
        ldy     #Line::number
        lda     (line_ptr),y
        sta     ed_old_num
        iny
        lda     (line_ptr),y
        sta     ed_old_num+1

        ; Record whether ed_cur_ptr was the header of its group
        mva     #1, ed_was_header
        jsr     ed_is_cur_at_program
        beq     @do_shrink
        ldax    ed_cur_ptr
        jsr     ed_find_prev
        ldy     #Line::number
        lda     (line_ptr),y
        cmp     ed_old_num
        bne     @do_shrink
        iny
        lda     (line_ptr),y
        cmp     ed_old_num+1
        bne     @do_shrink
        stz     ed_was_header

@do_shrink:
        jsr     ed_shrink_cur_line

        lda     con_line
        jsr     ed_delete_row
        dec     ed_vis_lines
        stz     ed_dirty
        ldx     con_line
        jsr     ed_move_col0            ; Reset column before ed_fill_bottom / next line

        ; Reveal group header number if deleted line was header and next matches old_num
        lda     ed_was_header
        beq     ed_post_delete_fixup
        lda     con_line
        cmp     ed_vis_lines
        bcs     ed_post_delete_fixup
        jsr     ed_get_cur_offset
        beq     ed_post_delete_fixup
        ldy     #Line::number
        lda     (line_ptr),y
        cmp     ed_old_num
        bne     ed_post_delete_fixup
        iny
        lda     (line_ptr),y
        cmp     ed_old_num+1
        bne     ed_post_delete_fixup

        jsr     list_line
        mva     con_line, ed_saved_line
        jsr     ed_replace_cur_line
        jsr     ed_sync_top_after_replace

; Ensures cursor and ed_cur_ptr stay valid and visible after line deletion.
ed_post_delete_fixup:
        stz     ed_tmp                  ; 1 iff cursor backed up onto preceding line
        lda     ed_vis_lines
        bne     @have_vis
        jsr     ed_get_cur_offset
        beq     @no_vis                 ; Sentinel and 0 visible lines -> empty or scrolled
        jmp     ed_render_screen        ; Non-sentinel with 0 visible lines -> render ed_cur_ptr

@have_vis:
        jsr     ed_fill_bottom
        stz     ed_tmp
        jsr     ed_get_cur_offset
        beq     @at_sentinel

        ; More lines exist: scroll top off until ed_cur_ptr fits on screen
@pull_loop:
        lda     con_line
        cmp     ed_vis_lines
        bcc     @done
        jsr     ed_scroll_top_one
        stz     ed_tmp
        bra     @pull_loop

@at_sentinel:
        lda     con_line
        cmp     ed_vis_lines
        bcc     @done
        mva     #1, ed_tmp              ; Record that cursor already stepped back onto prev line
        ldax    ed_cur_ptr
        jsr     ed_find_prev
        stax    ed_cur_ptr
        ldx     ed_vis_lines
        dex
        jmp     ed_move_col0

@no_vis:
        jsr     ed_is_top_at_program
        bne     @scrolled_empty
        mva     #1, ed_new_line         ; Program is empty: blank row 0
        mva     #1, ed_vis_lines
        ldx     #0
        jmp     ed_move_col0

@scrolled_empty:
        ldax    ed_top_ptr
        jsr     ed_find_prev
        stax    ed_top_ptr
        stax    ed_cur_ptr
        jsr     ed_render_screen
        mva     #1, ed_tmp
        rts

@done:
        rts

; ===========================================================================
; Viewport Rendering, Bottom-Fill & Scroll Helpers
; ===========================================================================

; Clears screen and renders complete logical lines from ed_top_ptr.
; Positions cursor at (0, line matching ed_cur_ptr), or sets ed_new_line=1 at
; (0, 0) if ed_top_ptr points to the $FFFF sentinel.
ed_render_screen:
        lda     #$0C                    ; Clear T: screen
        jsr     ed_put_ch
        stz     ed_vis_lines
        stz     ed_dirty
        stz     ed_new_line
        ldax    ed_top_ptr
        jsr     ed_get_offset_ax
        bne     @has_lines
        mva     #1, ed_vis_lines
        mva     #1, ed_new_line
        mvax    ed_top_ptr, ed_cur_ptr
        ldx     #0
        jmp     ed_move_col0

@has_lines:
        jsr     ed_init_top_walk
        stz     ed_saved_line           ; Default cursor line = 0
@loop:
        mvax    ed_render_ptr, line_ptr
        jsr     ed_format_line_at_ptr
        beq     @done
        jsr     ed_buf_rows
        clc
        adc     ed_used_rows
        cmp     ed_rows
        beq     @fits
        bcs     @done
@fits:
        sta     ed_used_rows
        ldx     ed_render_line
        jsr     ed_move_col0
        jsr     ed_replace_cur_line
        lda     ed_render_ptr           ; Track cursor row matching ed_cur_ptr
        cmp     ed_cur_ptr
        bne     @next
        lda     ed_render_ptr+1
        cmp     ed_cur_ptr+1
        bne     @next
        mva     ed_render_line, ed_saved_line
@next:
        inc     ed_render_line
        ldax    ed_render_ptr
        jsr     ed_next_from_ax
        stax    ed_render_ptr
        jmp     @loop

@done:
        mva     ed_render_line, ed_vis_lines
        ldx     ed_saved_line
        jmp     ed_move_col0

; Recomputes ed_vis_lines from ed_top_ptr and draws any newly-fitting lines at
; the bottom without disturbing lines < ed_vis_lines. Preserves cursor position.
ed_fill_bottom:
        mva     con_line, ed_saved_line
        mva     con_cur_pos, ed_saved_pos
        mva     ed_vis_lines, ed_old_vis
        jsr     ed_init_top_walk
        stz     ed_tmp                  ; Non-zero if cursor was moved to draw bottom

@loop:
        lda     ed_render_line
        cmp     ed_old_vis              ; Only skip already-drawn lines < ed_old_vis
        bcs     @not_active
        cmp     ed_saved_line
        bne     @not_active

        ; Active con_line: query T: for exact current physical row count
        ldx     ed_saved_line
        lda     ed_tmp
        beq     @query_active
        jsr     ed_move_col0
@query_active:
        stz     io_len
        stz     io_len+1
        stz     arg2
        lda     #XIO_CONSOLE_READ_LINE
        jsr     ed_xio
        lda     arg2                    ; phys_rows
        clc
        adc     ed_used_rows
        sta     ed_used_rows
        lda     ed_new_line
        bne     @advance_line_only
        mvax    ed_render_ptr, line_ptr
        ldy     #Line::number           ; Keep prev_line_number synced to program line
        lda     (line_ptr),y
        sta     prev_line_number
        iny
        lda     (line_ptr),y
        sta     prev_line_number+1
        ldax    ed_render_ptr
        jsr     ed_next_from_ax
        stax    ed_render_ptr
@advance_line_only:
        inc     ed_render_line
        jmp     @loop

@not_active:
        mvax    ed_render_ptr, line_ptr
        jsr     ed_format_line_at_ptr
        beq     @done
        jsr     ed_buf_rows
        clc
        adc     ed_used_rows
        cmp     ed_rows
        beq     @fits
        bcs     @done
@fits:
        sta     ed_used_rows
        lda     ed_render_line
        cmp     ed_old_vis
        bcc     @skip_draw
        ldx     ed_render_line
        jsr     ed_move_col0
        jsr     ed_replace_cur_line
        mva     #1, ed_tmp
@skip_draw:
        inc     ed_render_line
        ldax    ed_render_ptr
        jsr     ed_next_from_ax
        stax    ed_render_ptr
        jmp     @loop

@done:
        mva     ed_render_line, ed_vis_lines
        lda     ed_tmp
        beq     @ret
        lda     ed_saved_pos
        ldx     ed_saved_line
        jmp     ed_move_cursor
@ret:
        rts

; Advances ed_top_ptr until ed_cur_ptr fits on screen from ed_top_ptr.
ed_ensure_cur_in_view:
        lda     ed_cur_ptr+1
        cmp     ed_top_ptr+1
        bcc     @snap_top
        bne     @check_fit
        lda     ed_cur_ptr
        cmp     ed_top_ptr
        bcc     @snap_top

@check_fit:
        jsr     ed_init_top_walk
@fit_loop:
        mvax    ed_render_ptr, line_ptr
        jsr     ed_format_line_at_ptr
        beq     @snap_top               ; Safety fallback
        jsr     ed_buf_rows
        clc
        adc     ed_used_rows
        cmp     ed_rows
        beq     @row_ok
        bcs     @advance_top
@row_ok:
        sta     ed_used_rows
        lda     ed_render_ptr
        cmp     ed_cur_ptr
        bne     @next
        lda     ed_render_ptr+1
        cmp     ed_cur_ptr+1
        beq     @done
@next:
        ldax    ed_render_ptr
        jsr     ed_next_from_ax
        stax    ed_render_ptr
        bra     @fit_loop

@advance_top:
        jsr     ed_advance_top_ptr
        bra     @check_fit

@snap_top:
        mvax    ed_cur_ptr, ed_top_ptr
@done:
        rts

; Scrolls screen up 1 line when ed_top_ptr > program_ptr.
ed_scroll_up_one:
        ldax    ed_top_ptr
        jsr     ed_find_prev
        stax    ed_top_ptr
        stax    ed_cur_ptr
        jsr     ed_option_b_prev_num
        stax    prev_line_number
        mvax    ed_top_ptr, line_ptr
        jsr     list_line_or_no_num
        lda     #0
        jsr     ed_insert_row
        ldx     #0
        jsr     ed_move_col0
        jsr     ed_replace_cur_line
        inc     ed_vis_lines
        jsr     ed_fill_bottom
        ldx     #0
        jmp     ed_move_col0

; Steps directly to the previous logical line (used after Up commit/relocate).
ed_apply_step_up:
        stz     ed_tmp
ed_step_prev_clamped:
        lda     con_line
        bne     @move_up
        jsr     ed_is_top_at_program
        beq     @at_top
@scroll:
        jmp     ed_scroll_up_one
@at_top:
        ldx     #0
        jmp     ed_move_col0
@move_up:
        ldax    ed_cur_ptr
        jsr     ed_find_prev
        stax    ed_cur_ptr
        ldx     con_line
        dex
        jsr     ed_move_col0
ed_clamp_cur_col_tmp:
        lda     ed_tmp
        beq     @done
        jsr     ed_read_cur_line        ; A = length of target line
        cmp     ed_tmp
        bcc     @use_len
        lda     ed_tmp
@use_len:
        ldx     con_line
        jmp     ed_move_cursor
@done:
        rts

; Steps directly to next(ed_cur_ptr) (used after Down commit/relocate/bottom).
ed_apply_step_down:
        ldax    ed_cur_ptr
        jsr     ed_next_from_ax
        stax    ed_move_src
        jsr     ed_get_offset_ax
        beq     @at_last                ; Sentinel: clamp at last program line
        mvax    ed_move_src, ed_cur_ptr
        lda     con_line
        inc     a
        cmp     ed_vis_lines
        bcc     @in_view

@scroll_loop:
        jsr     ed_scroll_top_one
        lda     con_line
        inc     a
        cmp     ed_vis_lines
        bcs     @scroll_loop
@in_view:
        tax
        jmp     ed_move_col0
@at_last:
        rts

; Refreshes con_line from ed_cur_ptr via REPLACE_LINE and updates ed_top_ptr
; if T: scrolled top line(s) off.
ed_refresh_cur_on_screen:
        ldax    ed_cur_ptr
        jsr     ed_option_b_prev_num
        stax    prev_line_number
        mvax    ed_cur_ptr, line_ptr
        jsr     ed_format_line_at_ptr
        mva     con_line, ed_saved_line
        jsr     ed_replace_cur_line
ed_sync_top_after_replace:
        sec
        lda     ed_saved_line
        sbc     con_line
        beq     @done
        bcc     @done
        sta     ed_tmp
@adv:
        jsr     ed_advance_top_ptr
        dec     ed_vis_lines
        dec     ed_tmp
        bne     @adv
@done:
        rts

; If con_line + 1 is on screen and shares ed_target_num, re-render without header.
ed_maybe_hide_next_header:
        lda     con_line
        inc     a
        cmp     ed_vis_lines
        bcs     @done
        ldax    ed_cur_ptr
        jsr     ed_next_from_ax
        stax    line_ptr
        ldy     #Line::next_line_offset
        lda     (line_ptr),y
        beq     @done
        ldy     #Line::number
        lda     (line_ptr),y
        cmp     ed_target_num
        bne     @done
        iny
        lda     (line_ptr),y
        cmp     ed_target_num+1
        bne     @done

        mva     con_line, ed_saved_line
        jsr     list_line_no_num
        ldx     ed_saved_line
        inx
        jsr     ed_move_col0
        jsr     ed_replace_cur_line
        ldx     ed_saved_line
        jmp     ed_move_col0
@done:
        rts

; ===========================================================================
; Shared Viewport & Deletion Consolidation Helpers
; ===========================================================================
ed_is_top_at_program:
        ldax    ed_top_ptr
        bra     ed_is_ax_program
ed_is_cur_at_program:
        ldax    ed_cur_ptr
ed_is_ax_program:
        cpx     program_ptr+1
        bne     @done
        cmp     program_ptr
@done:
        rts

ed_drop_new_row:
        jsr     ed_delete_row
        dec     ed_vis_lines
        stz     ed_new_line
        jmp     ed_fill_bottom

ed_discard_new_row:
        lda     con_line
        jsr     ed_delete_row
        dec     ed_vis_lines
        stz     ed_new_line
        stz     ed_dirty
        ldx     con_line
        jsr     ed_move_col0
        jmp     ed_post_delete_fixup

ed_init_top_walk:
        ldax    ed_top_ptr
        jsr     ed_option_b_prev_num
        stax    prev_line_number
        mvax    ed_top_ptr, ed_render_ptr
        stz     ed_used_rows
        stz     ed_render_line
        rts

ed_shrink_cur_line:
        ldax    ed_cur_ptr
ed_shrink_line_ax:
        stax    next_line_ptr
        jsr     advance_next_line_ptr
        lda     ed_old_len
        ldy     #next_line_ptr
        jmp     shrink_a

ed_scroll_top_one:
        lda     #0
        jsr     ed_delete_row
        jsr     ed_advance_top_ptr
        dec     ed_vis_lines
        jmp     ed_fill_bottom

; ===========================================================================
; Low-Level T: XIO & Pointer/Format Helpers
; ===========================================================================
ed_put_ch:
        sta     arg1
        lda     #0
        jmp     API_PUT

ed_move_col0:
        lda     #0
ed_move_cursor:
        sta     arg2
        stx     arg4
        lda     #XIO_MOVE
        bra     ed_xio

ed_cursor_step:
        sta     arg2
        lda     #XIO_CONSOLE_CURSOR
        bra     ed_xio

ed_insert_row:
        sta     arg2
        lda     #XIO_CONSOLE_INSERT_ROW
        bra     ed_xio

ed_delete_row:
        sta     arg2
        mva     #1, arg3
        lda     #XIO_CONSOLE_DELETE_ROW
ed_xio:
        sta     arg1
        lda     #0
        jmp     API_XIO

ed_read_cur_line:
        mvax    #buffer, io_ptr
        stz     io_seg
        mva     #MAX_LINE_LENGTH, io_len
        stz     io_len+1
        stz     arg2
        lda     #XIO_CONSOLE_READ_LINE
        jsr     ed_xio
        tay
        lda     #0
        sta     buffer,y                ; NUL-terminate for try_parse_line
        tya
        rts

ed_replace_cur_line:
        mvax    #buffer+1, io_ptr
        stz     io_seg
        lda     buffer
        cmp     #MAX_LINE_LENGTH + 1    ; Clamp >240 chars so T: never throws ERR_ARGUMENT
        bcc     @len_ok
        lda     #MAX_LINE_LENGTH
@len_ok:
        sta     io_len
        stz     io_len+1
        lda     #XIO_CONSOLE_REPLACE_LINE
        bra     ed_xio

; Formats line_ptr into buffer using prev_line_number (Option B).
; Returns Z=1 if sentinel, else Z=0.
ed_format_line_at_ptr:
list_line_or_no_num:
        ldy     #Line::next_line_offset
        lda     (line_ptr),y
        beq     @sentinel
        ldy     #Line::number
        lda     (line_ptr),y
        tax
        cmp     prev_line_number
        bne     @new_num
        iny
        lda     (line_ptr),y
        cmp     prev_line_number+1
        bne     @new_num_hi
        jmp     list_line_no_num
@new_num:
        iny
        lda     (line_ptr),y
@new_num_hi:
        stx     prev_line_number
        sta     prev_line_number+1
        jmp     list_line
@sentinel:
        rts

; Returns physical row count (1..5) for buffer[0] (clamped <= 240).
ed_buf_rows:
        lda     buffer
        cmp     #MAX_LINE_LENGTH + 1
        bcc     @ok
        lda     #MAX_LINE_LENGTH
@ok:
        ldx     #1
        cmp     #0
        beq     @done
        dec     a
@loop:
        cmp     ed_cols
        bcc     @done
        sbc     ed_cols
        inx
        bra     @loop
@done:
        txa
        rts

; Returns Option B prev_num for pointer in AX ($FFFF at program_ptr).
ed_option_b_prev_num:
        cpx     program_ptr+1
        bne     ed_lookup_prev
        cmp     program_ptr
        bne     ed_lookup_prev
        lda     #$FF
        tax
        rts

; Returns commit-inheritance prev_num for ed_cur_ptr (0 at program_ptr).
ed_commit_prev_num:
        ldax    ed_cur_ptr
        cpx     program_ptr+1
        bne     ed_lookup_prev
        cmp     program_ptr
        bne     ed_lookup_prev
        lda     #0
        tax
        rts

ed_lookup_prev:
        jsr     ed_find_prev
        ldy     #Line::number
        lda     (line_ptr),y
        pha
        iny
        lda     (line_ptr),y
        tax
        pla
        rts

; Finds line immediately before AX (> program_ptr). Returns in AX and line_ptr.
ed_find_prev:
        stax    DE
        jsr     reset_next_line_ptr
@loop:
        mvax    next_line_ptr, line_ptr
        jsr     advance_next_line_ptr
        lda     next_line_ptr
        cmp     D
        bne     @loop
        lda     next_line_ptr+1
        cmp     E
        bne     @loop
        ldax    line_ptr
        rts

ed_get_cur_offset:
        ldax    ed_cur_ptr
ed_get_offset_ax:
        stax    line_ptr
        ldy     #Line::next_line_offset
        lda     (line_ptr),y
        rts

ed_advance_top_ptr:
        ldax    ed_top_ptr
        jsr     ed_next_from_ax
        stax    ed_top_ptr
        rts

ed_next_from_ax:
        stax    next_line_ptr
        jsr     advance_next_line_ptr
        ldax    next_line_ptr
        rts

ed_add_old_len_to_ax:
        clc
        adc     ed_old_len
        bcc     @done
        inx
@done:
        rts

ed_skip_buf_spaces:
        lda     buffer,y
        beq     @done
        cmp     #' '
        bne     @done
        iny
        bne     ed_skip_buf_spaces
@done:
        rts

ed_is_hex:
        jsr     ed_is_digit
        bcs     @yes
        and     #$DF
        cmp     #'A'
        bcc     @no
        cmp     #'G'
        bcs     @no
@yes:
        sec
        rts
@no:
        clc
        rts

ed_is_digit:
        cmp     #'0'
        bcc     @no
        cmp     #'9' + 1
        bcs     @no
        sec
        rts
@no:
        clc
        rts

; Shifts 16-bit value (Y:A) right by 3 bits. Returns low byte in A. X SAFE.
ed_shr3_ay:
        sty     ed_tmp
        ldy     #3
@loop:
        lsr     ed_tmp
        ror     a
        dey
        bne     @loop
        rts

.code

bank_stub exec_ed
