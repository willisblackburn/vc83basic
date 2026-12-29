dnl SPDX-FileCopyrightText: 2022-2026 Willis Blackburn
dnl
dnl SPDX-License-Identifier: MIT

ifelse(
    OUTPUT, `s', `
.zeropage
define(`var', ``$1: .res $2
.export _$1 = $1'')
define(`comment', `;')
define(`block', ``$1 = *
$1_SIZE = $2
.assert $1_END - $1 = $2, error'')
define(`endblock', ``$1_END = *'')
define(`finalize', `.code')
    ',
    OUTPUT, `h', `
define(`var', ``extern $3 $1;
#pragma zpsym("$1")'')
define(`comment', `//')
define(`block', `')
define(`endblock', `')
define(`finalize', `')
    ')

define(`byte', `var($1, 1, ifelse($2, `', `char', $2))')
define(`word', `var($1, 2, ifelse($2, `', `int', $2))')

comment Generated from __file__

comment Additional general-purpose "registers." Register rules apply; don't expect them to be preserved unless a
comment function declares B SAFE etc. Can be used as the 16-bit pairs BC and DE. Don't alias these.

byte(B)
byte(C)
byte(D)
byte(E)

var(FP0, .sizeof(UnpackedFloat), UnpackedFloat)
var(FP1, .sizeof(UnpackedFloat), UnpackedFloat)
var(FPX, .sizeof(UnpackedFloat::t), unsigned long)

comment Source and destination pointers for memory opreations
word(src_ptr, void*)
word(dst_ptr, void*)

comment Size for memory operations
word(size, size_t)

comment Scratch pointer often used for jumping to handlers
word(vector_ptr, void**)

comment A pointer to the start of the program
word(program_ptr, Line*)

comment A pointer to the current program line
word(line_ptr, Line*)

comment The value that line_ptr should take after we finish executing the current line.
comment May be modified by control statements like GOTO, GOSUB, RETURN, NEXT, etc.
word(next_line_ptr, Line*)

comment The start of the variable name table
word(variable_name_table_ptr, char*)

comment The start of the array name table
word(array_name_table_ptr, char*)

comment The start of free space past the variable name table
word(free_ptr, void*)

comment The start of the string space, and the address of the most-recently-allocated string
word(string_ptr, String*)

comment The address of "high memory" that will not be touched by the interpreter
word(himem_ptr, void*)

comment The line number sought by find_line
word(line_number)

comment Previous line number printed by LIST (used to suppress duplicate line numbers)
word(prev_line_number)

comment Pointer to current name table entry
word(name_ptr, char*)

comment Pointer to the next name table entry
word(next_name_ptr, const char*)

comment Index of name in name table
byte(name_index)

comment Read/write position in buffer
byte(buffer_pos)

comment Read/write position in line
byte(line_pos)

comment The next value of line_pos (analogous to next_line_ptr)
byte(next_line_pos)

comment VAR_NAME_STATE is the set of zero page fields that describe a name in a program line
block(VAR_NAME_STATE, 5)

comment Pointer to a name in the program line
word(var_name_ptr, const char*)

comment Length of the name referred to by var_name_ptr
byte(var_name_length)

comment The type of the name referred to by var_name_ptr
byte(var_name_type)

comment The number of indexes for an array varible
byte(arity, signed char)

endblock(VAR_NAME_STATE)

comment Whether the program is not running, running, stopped, or awaiting reset
byte(program_state)

comment Pointer to the source of data when reading a value
word(read_ptr, const char*)

comment Op stack position; points to last-used position and initialized to OP_STACK_SIZE
byte(op_stack_pos)

comment Primary stack position; same behavior as op_stack_pos but initialized to PRIMARY_STACK_SIZE
byte(stack_pos)

comment The position after the last statement executed w/o exception (restored after exception)
byte(reset_stack_pos)

comment Minimum operator precedence used in process_operators
byte(min_precedence)

comment The type of the most recently evaluated expression value (0=number, 1=string)
byte(expr_type)

comment Where to resume execution after STOP
word(resume_line_ptr, Line*)

comment Position of resume statement
byte(resume_line_pos)

comment DATA statement we're reading
word(data_line_ptr, Line*)

comment Position we're reading within the DATA line
byte(data_line_pos)

comment The size of the array element. Used to calculate array offsets.
word(array_element_size)

comment The offset of an element in the array
word(array_element_offset)

comment PVM instruction pointer
word(pvm_program_ptr, const char*)

comment True if we're parsing or LISTing a string
byte(string_flag)

comment Active I/O channel for current statement (bit 7 set if channel was set by command)
byte(channel)

comment Saved hardware stack pointer for non-raising try_parse_line (0 = uncaught)
byte(parse_catch_sp)

comment State of the pseudo-random number generator
var(rnd_value, .sizeof(UnpackedFloat::t), unsigned long)

finalize()
