/*
 * SPDX-FileCopyrightText: 2022-2026 Willis Blackburn
 *
 * SPDX-License-Identifier: MIT
 */

#include "test.h"

void init_buffer(const char *s, int line) {
    fprintf(stderr, "  %s:%d: init_buffer(\"%s\")\n", __FILE__, line, s);
    strcpy(buffer, s);
    buffer_pos = 0;
    line_pos = offsetof(Line, data);
}

void call_next_token(char expect_token, const char* expect_line_data, char expect_line_data_length, int line) {
    char token;

    fprintf(stderr, "  %s:%d: next_token()\n", __FILE__, line);
    token = next_token();
    ASSERT_EQ(token, expect_token);
    ASSERT_MEMORY_EQ(line_buffer.data, expect_line_data, expect_line_data_length);
    ASSERT_EQ(line_pos, offsetof(Line, data) + expect_line_data_length);
}

void test_lexer_strings(void) {

    const char line_data_1[] = { TOK_STRING, 15, 'C', 'A', 'L', 'L', ' ', 'M', 'E', ' ', 
        'I', 'S', 'H', 'M', 'A', 'E', 'L', '"' | EOT };
    const char line_data_2[] = { TOK_STRING, 3, 'O', 'N', 'E', '"' | EOT, TOK_STRING, 3, 'T', 'W', 'O', '"' | EOT };

    PRINT_TEST_NAME();

    init_buffer("", __LINE__);
    call_next_token(TOK_EOL, NULL, 0, __LINE__);
    init_buffer("  ", __LINE__);
    call_next_token(TOK_EOL, NULL, 0, __LINE__);

    init_buffer("\"CALL ME ISHMAEL\"", __LINE__);
    call_next_token(TOK_STRING, line_data_1, sizeof line_data_1, __LINE__);
    call_next_token(TOK_EOL, line_data_1, sizeof line_data_1, __LINE__);
    init_buffer("\"ONE\" \"TWO\"", __LINE__);
    call_next_token(TOK_STRING, line_data_2, 6, __LINE__);
    call_next_token(TOK_STRING, line_data_2, sizeof line_data_2, __LINE__);
    call_next_token(TOK_EOL, line_data_2, sizeof line_data_2, __LINE__);
}

void test_lexer_numbers(void) {
    const char line_data_1[] = { TOK_NUM, '0' | EOT };
    const char line_data_2[] = { TOK_NUM, '1', '2', '3' | EOT };
    const char line_data_5[] = { TOK_NUM, '0', '.', '5' | EOT };
    const char line_data_6[] = { TOK_NUM, '.', '2', '5' | EOT };
    const char line_data_8[] = { TOK_NUM, '1', '2', '3', '.', '4', '5', '6' | EOT };
    const char line_data_9[] = { TOK_NUM, '1', '0', '0', '.' | EOT };
    const char line_data_e1[] = { TOK_NUM, '1', 'E', '1', '0' | EOT };
    const char line_data_e2[] = { TOK_NUM, '1', '.', '5', 'E', '-', '5' | EOT };
    const char line_data_e4[] = { TOK_NUM, '.', '5', 'E', '3' | EOT };

    PRINT_TEST_NAME();

    init_buffer("0", __LINE__);
    call_next_token(TOK_NUM, line_data_1, sizeof line_data_1, __LINE__);
    call_next_token(TOK_EOL, line_data_1, sizeof line_data_1, __LINE__);

    init_buffer("123", __LINE__);
    call_next_token(TOK_NUM, line_data_2, sizeof line_data_2, __LINE__);
    call_next_token(TOK_EOL, line_data_2, sizeof line_data_2, __LINE__);

    init_buffer("0.5", __LINE__);
    call_next_token(TOK_NUM, line_data_5, sizeof line_data_5, __LINE__);
    call_next_token(TOK_EOL, line_data_5, sizeof line_data_5, __LINE__);

    init_buffer(".25", __LINE__);
    call_next_token(TOK_NUM, line_data_6, sizeof line_data_6, __LINE__);
    call_next_token(TOK_EOL, line_data_6, sizeof line_data_6, __LINE__);

    init_buffer("123.456", __LINE__);
    call_next_token(TOK_NUM, line_data_8, sizeof line_data_8, __LINE__);
    call_next_token(TOK_EOL, line_data_8, sizeof line_data_8, __LINE__);

    init_buffer("100.", __LINE__);
    call_next_token(TOK_NUM, line_data_9, sizeof line_data_9, __LINE__);
    call_next_token(TOK_EOL, line_data_9, sizeof line_data_9, __LINE__);

    init_buffer("1E10", __LINE__);
    call_next_token(TOK_NUM, line_data_e1, sizeof line_data_e1, __LINE__);
    call_next_token(TOK_EOL, line_data_e1, sizeof line_data_e1, __LINE__);

    init_buffer("1.5E-5", __LINE__);
    call_next_token(TOK_NUM, line_data_e2, sizeof line_data_e2, __LINE__);
    call_next_token(TOK_EOL, line_data_e2, sizeof line_data_e2, __LINE__);

    init_buffer(".5e3", __LINE__);
    call_next_token(TOK_NUM, line_data_e4, sizeof line_data_e4, __LINE__);
    call_next_token(TOK_EOL, line_data_e4, sizeof line_data_e4, __LINE__);
}

void test_lexer_operators(void) {

    const char line_data_1[] = { TOK_ADD };
    const char line_data_2[] = { TOK_ADD, TOK_DIV };
    const char line_data_3[] = { TOK_SHL };
    const char line_data_4[] = { TOK_SHR };

    init_buffer("+", __LINE__);
    call_next_token(TOK_ADD, line_data_1, sizeof line_data_1, __LINE__);
    call_next_token(TOK_EOL, line_data_1, sizeof line_data_1, __LINE__);
    init_buffer("  +", __LINE__);
    call_next_token(TOK_ADD, line_data_1, sizeof line_data_1, __LINE__);
    call_next_token(TOK_EOL, line_data_1, sizeof line_data_1, __LINE__);

    init_buffer("+/", __LINE__);
    call_next_token(TOK_ADD, line_data_2, 1, __LINE__);
    call_next_token(TOK_DIV, line_data_2, sizeof line_data_2, __LINE__);
    call_next_token(TOK_EOL, line_data_2, sizeof line_data_2, __LINE__);

    init_buffer("<<", __LINE__);
    call_next_token(TOK_SHL, line_data_3, sizeof line_data_3, __LINE__);
    call_next_token(TOK_EOL, line_data_3, sizeof line_data_3, __LINE__);

    init_buffer(">>", __LINE__);
    call_next_token(TOK_SHR, line_data_4, sizeof line_data_4, __LINE__);
    call_next_token(TOK_EOL, line_data_4, sizeof line_data_4, __LINE__);
}

void test_lexer_symbols(void) {

    const char line_data_1[] = { TOK_COMMA };
    const char line_data_2[] = { TOK_LPAREN, TOK_RPAREN };

    init_buffer(",", __LINE__);
    call_next_token(TOK_COMMA, line_data_1, sizeof line_data_1, __LINE__);
    call_next_token(TOK_EOL, line_data_1, sizeof line_data_1, __LINE__);
    init_buffer("()", __LINE__);
    call_next_token(TOK_LPAREN, line_data_2, 1, __LINE__);
    call_next_token(TOK_RPAREN, line_data_2, sizeof line_data_2, __LINE__);
    call_next_token(TOK_EOL, line_data_2, sizeof line_data_2, __LINE__);
}

void test_lexer_names(void) {
    const char line_data_1[] = { TOK_PRINT };
    const char line_data_2[] = { TOK_GOTO };
    const char line_data_3[] = { TOK_FOR };
    const char line_data_4[] = { TOK_NEXT };
    const char line_data_5[] = { TOK_IF };
    const char line_data_6[] = { TOK_THEN };
    const char line_data_7[] = { TOK_ALT_PRINT };

    const char line_data_foo[] = { TOK_NAME, 'F', 'O', 'O' | 0x80 };
    const char line_data_var123[] = { TOK_NAME, 'V', 'A', 'R', '1', '2', '3' | 0x80 };
    const char line_data_myvar[] = { TOK_NAME, 'M', 'Y', '_', 'V', 'A', 'R' | 0x80 };

    const char line_data_non_terminal[] = { TOK_NON_TERMINAL };

    PRINT_TEST_NAME();

    init_buffer("PRINT", __LINE__);
    call_next_token(TOK_PRINT, line_data_1, 1, __LINE__);
    call_next_token(TOK_EOL, line_data_1, sizeof line_data_1, __LINE__);

    init_buffer("GOTO", __LINE__);
    call_next_token(TOK_GOTO, line_data_2, 1, __LINE__);
    call_next_token(TOK_EOL, line_data_2, sizeof line_data_2, __LINE__);

    init_buffer("FOR", __LINE__);
    call_next_token(TOK_FOR, line_data_3, 1, __LINE__);
    call_next_token(TOK_EOL, line_data_3, sizeof line_data_3, __LINE__);

    init_buffer("NEXT", __LINE__);
    call_next_token(TOK_NEXT, line_data_4, 1, __LINE__);
    call_next_token(TOK_EOL, line_data_4, sizeof line_data_4, __LINE__);

    init_buffer("IF", __LINE__);
    call_next_token(TOK_IF, line_data_5, 1, __LINE__);
    call_next_token(TOK_EOL, line_data_5, sizeof line_data_5, __LINE__);

    init_buffer("THEN", __LINE__);
    call_next_token(TOK_THEN, line_data_6, 1, __LINE__);
    call_next_token(TOK_EOL, line_data_6, sizeof line_data_6, __LINE__);

    // Lowercase keywords (should be case-insensitive and match TOK_PRINT etc.)
    init_buffer("print", __LINE__);
    call_next_token(TOK_PRINT, line_data_1, 1, __LINE__);
    call_next_token(TOK_EOL, line_data_1, sizeof line_data_1, __LINE__);

    init_buffer("goto", __LINE__);
    call_next_token(TOK_GOTO, line_data_2, 1, __LINE__);
    call_next_token(TOK_EOL, line_data_2, sizeof line_data_2, __LINE__);

    // '?' is an alternative syntax for PRINT
    init_buffer("?", __LINE__);
    call_next_token(TOK_ALT_PRINT, line_data_7, 1, __LINE__);
    call_next_token(TOK_EOL, line_data_7, sizeof line_data_7, __LINE__);

    // Lowercase variable names (should convert to uppercase in line_buffer with EOT set)
    init_buffer("foo", __LINE__);
    call_next_token(TOK_NAME, line_data_foo, 4, __LINE__);
    call_next_token(TOK_EOL, line_data_foo, sizeof line_data_foo, __LINE__);

    // Variable names (not in keyword table) should return TOK_NAME with EOT set on the last character
    init_buffer("FOO", __LINE__);
    call_next_token(TOK_NAME, line_data_foo, 4, __LINE__);
    call_next_token(TOK_EOL, line_data_foo, sizeof line_data_foo, __LINE__);

    init_buffer("VAR123", __LINE__);
    call_next_token(TOK_NAME, line_data_var123, 7, __LINE__);
    call_next_token(TOK_EOL, line_data_var123, sizeof line_data_var123, __LINE__);

    init_buffer("MY_VAR", __LINE__);
    call_next_token(TOK_NAME, line_data_myvar, 7, __LINE__);
    call_next_token(TOK_EOL, line_data_myvar, sizeof line_data_myvar, __LINE__);

    // Invalid character input should return TOK_NON_TERMINAL
    init_buffer("!", __LINE__);
    call_next_token(TOK_NON_TERMINAL, line_data_non_terminal, sizeof line_data_non_terminal, __LINE__);

    // Core functions, I/O channels, and extension tokens ($80+)
    {
        const char line_data_len[] = { TOK_LEN };
        const char line_data_err[] = { TOK_ERR };
        const char line_data_atn[] = { TOK_ATN };
        const char line_data_ch0[] = { TOK_CHANNEL_0 };
        const char line_data_ch7[] = { TOK_CHANNEL_7 };
        const char line_data_bye[] = { TOK_BYE };
        const char line_data_ver[] = { TOK_VER_S };

        init_buffer("ERR", __LINE__);
        call_next_token(TOK_ERR, line_data_err, 1, __LINE__);
        init_buffer("LEN", __LINE__);
        call_next_token(TOK_LEN, line_data_len, 1, __LINE__);
        init_buffer("ATN", __LINE__);
        call_next_token(TOK_ATN, line_data_atn, 1, __LINE__);
        init_buffer("#0", __LINE__);
        call_next_token(TOK_CHANNEL_0, line_data_ch0, 1, __LINE__);
        init_buffer("#7", __LINE__);
        call_next_token(TOK_CHANNEL_7, line_data_ch7, 1, __LINE__);
        init_buffer("BYE", __LINE__);
        call_next_token(TOK_BYE, line_data_bye, 1, __LINE__);
        init_buffer("VER$", __LINE__);
        call_next_token(TOK_VER_S, line_data_ver, 1, __LINE__);
    }
}

int main(void) {
    initialize_target();
    test_lexer_strings();
    test_lexer_numbers();
    test_lexer_symbols();
    test_lexer_operators();
    test_lexer_names();
    return 0;
}