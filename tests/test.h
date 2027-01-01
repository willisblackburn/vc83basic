/*
 * SPDX-FileCopyrightText: 2022-2026 Willis Blackburn
 *
 * SPDX-License-Identifier: MIT
 */

#ifndef _TEST_H

#include <assert.h>
#include <stdio.h>
#include <string.h>
#include <ctype.h>
#include <stddef.h>
#include <stdlib.h>

#define enable_io_channels 1
#define enable_trig_functions 1

#include "../src/constants.h"

#define TOK_OPEN  0x80
#define TOK_BYE   0x82
#define TOK_VER_S 0x83

// Types
// These are not the actual types used by the interpeter! They are C structs that mirror the structures used in
// the assembly language code in order to make unit testing easier.

typedef struct Line {
    char next_line_offset;
    int number;
    char data[];
} Line;

typedef struct Float {
    unsigned long t;
    unsigned char e;
} Float;

typedef struct UnpackedFloat {
    unsigned long t;
    unsigned char e;
    unsigned char s;
} UnpackedFloat;

typedef struct String {
    char length;
    char data[];
} String;

// Zero Page

#include "../src/zeropage.h"

// References to exports defined in c_wrappers.s

extern int AX;
extern char A;
extern char X;
extern char Y;

extern char err;

extern int BC;
#pragma zpsym ("BC")
extern int DE;
#pragma zpsym ("DE")
extern unsigned long FP0t;
#pragma zpsym ("FP0t")
extern char FP0e;
#pragma zpsym ("FP0e")
extern char FP0s;
#pragma zpsym ("FP0s")
extern unsigned long FP1t;
#pragma zpsym ("FP1t")
extern char FP1e;
#pragma zpsym ("FP1e")
extern char FP1s;
#pragma zpsym ("FP1s")
extern int S0;
#pragma zpsym ("S0")
extern int S1;
#pragma zpsym ("S1")

extern char buffer[];
extern Line line_buffer;
extern char channel_fds[];

extern const char pvm_line[];
extern const char pvm_statement[];
extern const char pvm_expression[];
extern const char pvm_number[];
extern const char pvm_string[];
extern const char pvm_name[];

// Prototypes for C wrapper functions

// expression.s
void evaluate_number(void);
void evaluate_string(void);
void evaluate_expression(void);
signed char evaluate_argument_list(signed char expected_arguments);
void push_fp0(void);
void pop_fp0(void);
void push_string(void);
const String* pop_string(void);
char stack_alloc(/* A */ char size);
void stack_free(/* A */ char size);

// fp.s
void load_fp0(/* AY */ const Float* value);
void load_fp1(/* AY */ const Float* value);
void store_fp0(/* AY */ Float* value);
void swap_fp0_fp1(void);
void int_to_fp(/* AX */ int value);
void int32_to_fp(void);
int truncate_fp_to_int(void);
void truncate_fp_to_int32(void);
void round(void);
void floor(void);
void fp_to_string(void);
void string_to_fp(/* AX */ const char* ptr, /* Y */ char pos);
void adjust_exponent(/* A */ char add, /* Y */ char subtract);
void normalize(void);
void fadd(/* AY */ const Float* value);
void fsub(/* AY */ const Float* value);
void fmul(/* AY */ const Float* value);
void fdiv(/* AY */ const Float* value);
void fpow(/* AY */ const Float* value);
void fneg(void);
int fcmp(/* AY */ const Float* value);
void fpoly(const Float* coefficients, char n);
void fpoly_odd(const Float* coefficients, char n);
void flog(void);
void fexp(void);
void fcos(void);
void fsin(void);
void ftan(void);
void fatn(void);

// lexer.s
char next_token(void);

// list.s
void list_line(void);
void list_line_no_num(void);
void list_statement(void);
void exec_list(void);

// name.s
char find_name(/* AX */ const char* name_table_ptr);
void lookup_name(/* AX */ const char* name_table_ptr, /* Y */ char index);
void initialize_name_ptr(void* name_table_ptr);
void advance_name_ptr(void);
void get_name(void);
void add_variable(void);
void dimension_array(void);
void find_array_element(void);
int imul_16(/* AX */ int value);
void clear_memory(/* AX */ void* ptr, /* Y */ char size);

// parser.s
void parse_line(void);
unsigned char try_parse_line(void);
void parse_pvm(const char *start);
int match_token(unsigned char opcode);

// program.s
void initialize_target(void);
void initialize_program(void);
void reset_next_line_ptr(void);
void find_line(/* AX */ int line_number);
void advance_next_line_ptr(void);
void insert_or_update_line(void);
void insert_line_at(void);
void grow(/* Y */ void* ptr, /* AX */ size_t size);
void shrink(/* Y */ void* ptr, /* AX */ size_t size);

// string.s
char deref_s0_src(void);
char deref_src(/* AY */ const String* value);
char deref_dst(/* AY */ const String* value);
void read_string(/* AX */ const char* ptr, /* Y */ char pos);
const String* string_alloc(/* A */ char length);
void compact(void);

// util.s
char get_byte(void);
char peek_byte(void);
void copy(/* AX */ size_t size);
void reverse_copy(/* AX */ size_t size);
void skip_whitespace(char pos);

#define HEXDUMP(data, length) hexdump(#data, (char*)(data), (length))

#define PRINT_TEST_NAME() fprintf(stderr, "%s:\n", __func__);

#define ASSERT(x) do { fprintf(stderr, "  %s:%u: assert %s: ", __FILE__, __LINE__, #x); assert(x); fputs("OK\n", stderr); } while (0)
#define ASSERT_OP(a, b, op) do { fprintf(stderr, "  %s:%u: assert %s (%ld, $%lX) %s %s (%ld, $%lX): ", __FILE__, __LINE__, #a, (long)(a), (long)(a), #op, #b, (long)(b), (long)(b)); assert((a) op (b)); fputs("OK\n", stderr); } while (0)
#define ASSERT_EQ(a, b) ASSERT_OP(a, b, ==)
#define ASSERT_NE(a, b) ASSERT_OP(a, b, !=)
#define ASSERT_LT(a, b) ASSERT_OP(a, b, <)
#define ASSERT_LE(a, b) ASSERT_OP(a, b, <=)
#define ASSERT_GT(a, b) ASSERT_OP(a, b, >)
#define ASSERT_GE(a, b) ASSERT_OP(a, b, >=)
#define ASSERT_PTR_OP(a, b, op) do { fprintf(stderr, "  %s:%u: assert %s ($%04X) %s %s ($%04X): ", __FILE__, __LINE__, #a, (a), #op, #b, (b)); assert((void*)(a) op (void*)(b)); fputs("OK\n", stderr); } while (0)
#define ASSERT_PTR_EQ(a, b) ASSERT_PTR_OP(a, b, ==)
#define ASSERT_PTR_NE(a, b) ASSERT_PTR_OP(a, b, !=)
#define ASSERT_PTR_LT(a, b) ASSERT_PTR_OP(a, b, <)
#define ASSERT_PTR_LE(a, b) ASSERT_PTR_OP(a, b, <=)
#define ASSERT_PTR_GT(a, b) ASSERT_PTR_OP(a, b, >)
#define ASSERT_PTR_GE(a, b) ASSERT_PTR_OP(a, b, >=)
#define ASSERT_STRING_EQ(a, b)  do { fprintf(stderr, "  %s:%u: assert \"%s\" == \"%s\": ", __FILE__, __LINE__, (a), (b)); assert(strcmp((a), (b)) == 0); fputs("OK\n", stderr); } while (0)
#define ASSERT_MEMORY_EQ(a, b, length)  do { fprintf(stderr, "  %s:%u: assert %u byte(s) memory equals:\n", __FILE__, __LINE__, (length)); HEXDUMP(a, length); HEXDUMP(b, length); assert(memcmp((a), (b), (length)) == 0); fputs("OK\n", stderr); } while (0)
#define ASSERT_IS_OR_IS_NOT_NULL(a, s, op) do { fprintf(stderr, "  %s:%u: assert %s ($%04X) %s NULL: ", __FILE__, __LINE__, #a, (a), s); assert((a) op NULL); fputs("OK\n", stderr); } while (0)
#define ASSERT_NULL(a) ASSERT_IS_OR_IS_NOT_NULL(a, "is", ==)
#define ASSERT_NOT_NULL(a) ASSERT_IS_OR_IS_NOT_NULL(a, "is not", !=)

#define DEBUG(x) fprintf(stderr, #x "=%d\n", (x))
#define DEBUG_PTR(x) fprintf(stderr, #x "=%X\n", (x))

#define HERE() fprintf(stderr, "%s:%d\n", __FILE__, __LINE__)

#define POSITIVE ((char)0x00)
#define NEGATIVE ((char)0x80)

#define SET_FP_FIELDS(fp, s_value, e_value, t_value) do { \
    fp.s = (s_value); \
    fp.e = (e_value); \
    fp.t = (t_value); \
} while (0)

#define ASSERT_FP_FIELDS_EQ(fp, s_value, e_value, t_value) do { \
    ASSERT_EQ(fp.s, s_value); \
    ASSERT_EQ(fp.e, e_value); \
    ASSERT_EQ(fp.t, t_value); \
} while (0)

#define ASSERT_FLOAT_EQ(a, b) do { \
    ASSERT_EQ((a).e, (b).e); \
    ASSERT_EQ((a).t, (b).t); \
} while (0)

// Common functions and definitions used in tests

void hexdump(const char* name, const char* data, size_t length) {
    unsigned i, j;
    const char* p;
    fprintf(stderr, "        %s ($%04X):\n", name, data);
    for (i = 0; i < length; i += j) {
        fprintf(stderr, "        %04X %04X  ", i, data + i);
        p = data + i;
        for (j = 0; j < 16; j++, p++) {
            if (i + j < length) fprintf(stderr, "%02X ", *p);
            else fprintf(stderr, "   ");
        }
        fprintf(stderr, " ");
        p = data + i;
        for (j = 0; j < 16; j++, p++) {
            if (i + j < length) fputc(isprint(*p) ? *p : '.', stderr);
            else fputc(' ', stderr);
        }
        printf("\n");
    }
}

void set_line(int line, const char* data, size_t length) {
    line_buffer.number = line;
    line_buffer.next_line_offset = (char)(length + offsetof(Line, data));
    memcpy(line_buffer.data, data, length);
    line_ptr = &line_buffer;
    line_pos = (char)offsetof(Line, data);
}

void parse_and_get_name(const char* name) {
    // Parse given name, then gets it from line_buffer, in order to set up var_name_ptr, var_name_length,
    // and high bit on final character.
    size_t length = strlen(name);
    memcpy(line_buffer.data, name, length);
    line_buffer.data[length - 1] |= EOT; 
    line_ptr = &line_buffer;
    line_pos = offsetof(Line, data);
    get_name();
}

#endif
