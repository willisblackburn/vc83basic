; SPDX-FileCopyrightText: 2022-2026 Willis Blackburn
;
; SPDX-License-Identifier: MIT

H2          := $2C
V2          := $2D
PROMPT      := $33      ; GETLN prompt character
COUTMASK    := $50
HIMEM       := $73      ; Highest available memory address+1

DOSWARM     := $03D0    ; DOS warmstart vector
BRKVEC      := $03F0    ; Break vector
SOFTEV      := $03F2    ; Vector for warm start
PWREDUP     := $03F4    ; This must be = EOR #$A5 of SOFTEV+1

LCRAMWP     := $C080    ; Select RAM + write protect RAM
LCROM       := $C081    ; Select ROM
LCROMWP     := $C082    ; Select ROM + write protect RAM
LCRAM       := $C083    ; Select RAM (read twice to write-enable RAM)

PLOT        := $F800
HLINE       := $F819
VLINE       := $F828
CLRSCR      := $F832
CLRTOP      := $F836
SETCOL      := $F864
SCRN        := $F871
SETTXT      := $FB39
PREAD       := $FB1E
SETGR       := $FB40
HOME        := $FC58
KEYIN       := $FD1B
GETLN       := $FD6A
GETLNNOPMPT := $FD6F
CROUT       := $FD8E
PRBYTE      := $FDDA
COUT        := $FDED

TOK_AT    = $20

TOK_GR    = $80
TOK_TEXT  = $81
TOK_HOME  = $82
TOK_COLOR = $83
TOK_PLOT  = $84
TOK_HLIN  = $85
TOK_VLIN  = $86
TOK_PDL   = $87
TOK_SCRN  = $88

.macro extension_custom_keywords
:       name_table_entry "AT"
.endmacro

.macro extension_keywords
:       name_table_entry "GR"
:       name_table_entry "TEXT"
:       name_table_entry "HOME"
:       name_table_entry "COLOR"
:       name_table_entry "PLOT"
:       name_table_entry "HLIN"
:       name_table_entry "VLIN"
:       name_table_entry "PDL"
:       name_table_entry "SCRN"
.endmacro

.macro extension_pvm_statements
        BRANCH_IF_RANGE TOK_GR, 3, @done       ; GR, TEXT, HOME
        BRANCH_IF TOK_COLOR, pvm_expression
        BRANCH_IF TOK_PLOT, pvm_arg_2
        BRANCH_IF TOK_HLIN, pvm_hlin_vlin
        BRANCH_IF TOK_VLIN, pvm_hlin_vlin
.endmacro

.macro extension_pvm_functions
        BRANCH_IF TOK_PDL, pvm_fun_1
        BRANCH_IF TOK_SCRN, pvm_fun_2
.endmacro

.macro extension_vectors_l
        .byte   <(SETGR-1)
        .byte   <(SETTXT-1)
        .byte   <(HOME-1)
        .byte   <(exec_color-1)
        .byte   <(exec_plot-1)
        .byte   <(exec_hlin-1)
        .byte   <(exec_vlin-1)
        .byte   <(fun_pdl-1)
        .byte   <(fun_scrn-1)
.endmacro

.macro extension_vectors_h
        .byte   >(SETGR-1)
        .byte   >(SETTXT-1)
        .byte   >(HOME-1)
        .byte   >(exec_color-1)
        .byte   >(exec_plot-1)
        .byte   >(exec_hlin-1)
        .byte   >(exec_vlin-1)
        .byte   >(fun_pdl-1)
        .byte   >(fun_scrn-1)
.endmacro

.macro extension_flags
        .byte   0                                                                               ; GR, TEXT
        .byte   0                                                                               ; HOME, COLOR
        .byte   0                                                                               ; PLOT, HLIN
        .byte   0 | ((PROLOG_POP_INT | EPILOG_PUSH_INT) << 4)                                   ; VLIN, PDL
        .byte   (PROLOG_POP_INT | EPILOG_PUSH_INT) | (0 << 4)                                   ; SCRN + padding
.endmacro

.macro extension_pvm_code
pvm_hlin_vlin:
        CALL    pvm_arg_2
        MATCH   TOK_AT
        JUMP    pvm_expression
.endmacro
