/*
 * SPDX-FileCopyrightText: 2022-2026 Willis Blackburn
 *
 * SPDX-License-Identifier: MIT
 */

#include "test.h"
#include <fcntl.h>
#include <unistd.h>

void call_list_statement(const char* line_data, size_t line_data_length, const char* expect_buffer, int line) {
    fprintf(stderr, "  %s:%d: list_statement(): expecting \"%s\"\n", __FILE__, line, expect_buffer);
    set_line(0, line_data, line_data_length);
    // These values are initialized in list_line, which we're not calling here.
    buffer_pos = 0;
    string_flag = 0;
    list_statement();
    ASSERT_MEMORY_EQ(buffer, expect_buffer, strlen(expect_buffer));
    ASSERT_EQ(buffer_pos, strlen(expect_buffer));
}

void test_list_statement(void) {

    // The test cases here should mirror the ones in parser_test.c.
    // The next statement offset bytes are 0 because list_statement doesn't use them (it always lists everything).

    const char simple_line_data_1[] = { 0, TOK_RUN, 0 };
    const char number_line_data_1[] = { 0, TOK_PRINT, TOK_NUM, '1' | EOT, 0 };
    const char number_line_data_2[] = { 0, TOK_PRINT, TOK_NUM, '2', '5' | EOT, 0 };
    const char number_line_data_3[] = { 0, TOK_PRINT, TOK_NUM, '3', '.', '1', '4', '1', '5', '9' | EOT, 0 };
    const char number_line_data_4[] = { 0, TOK_PRINT, TOK_NUM, '1', '0', '.' | EOT, 0 };
    const char number_line_data_5[] = { 0, TOK_PRINT, TOK_NUM, '.', '1', '2', '5' | EOT, 0 };
    const char string_line_data_1[] = { 0, TOK_PRINT, TOK_STRING, 5, 'H', 'E', 'L', 'L', 'O', '"' | EOT, 0 };
    const char string_line_data_2[] = { 0, TOK_PRINT, TOK_STRING, 9, 'l', 'o', 'w', 'e', 'r', 'c', 'a', 's', 'e', '"' | EOT, 0 };
    const char variable_line_data_1[] = { 0, TOK_PRINT, TOK_NAME, 'I', 'D', 'X', '_', '2' | EOT, 0 };
    const char variable_line_data_2[] = { 0, TOK_PRINT, TOK_NAME, 'A', '$' | EOT, 0 };
    const char variable_line_data_3[] = { 0, TOK_PRINT, TOK_NAME, 'X' | EOT, TOK_LPAREN, TOK_NUM, '5' | EOT, TOK_RPAREN, 0 };
    const char variable_line_data_4[] = { 0, TOK_PRINT, TOK_NAME, 'X', 'Y', 'Z', 'Z', 'Y', '$' | EOT, TOK_LPAREN, TOK_NUM, '1' | EOT, TOK_COMMA, TOK_NUM, '1', '0' | EOT, TOK_RPAREN, 0 };
    const char function_line_data_1[] = { 0, TOK_PRINT, TOK_LEN, TOK_LPAREN, TOK_STRING, 5, 'H', 'E', 'L', 'L', 'O', '"' | EOT, TOK_RPAREN, 0 };
    const char function_line_data_2[] = { 0, TOK_PRINT, TOK_MID_S, TOK_LPAREN, TOK_STRING, 5, 'H', 'E', 'L', 'L', 'O', '"' | EOT, TOK_COMMA, TOK_NUM, '2' | EOT, TOK_COMMA, TOK_NUM, '3' | EOT, TOK_RPAREN, 0 };
    const char function_line_data_3[] = { 0, TOK_PRINT, TOK_VER_S, TOK_LPAREN, TOK_NUM, '0' | EOT, TOK_RPAREN, 0 };
    const char expression_line_data_1[] = { 0, TOK_PRINT, TOK_NUM, '1' | EOT, TOK_ADD, TOK_NUM, '1' | EOT, TOK_ADD, TOK_NUM, '1' | EOT, 0 };
    const char expression_line_data_2[] = { 0, TOK_PRINT, TOK_NUM, '1' | EOT, TOK_ADD, TOK_LPAREN, TOK_NUM, '1' | EOT, TOK_ADD, TOK_NUM, '1' | EOT, TOK_RPAREN, 0 };
    const char expression_line_data_3[] = { 0, TOK_PRINT, TOK_NUM, '3', '1', '4', '.', '1', '5' | EOT, TOK_DIV, TOK_NUM, '1', '0' | EOT, TOK_POW, TOK_NUM, '2' | EOT, TOK_MUL, TOK_NAME, 'X' | EOT, 0 };
    const char expression_line_data_4[] = { 0, TOK_PRINT, TOK_STRING, 5, 'H', 'E', 'L', 'L', 'O', '"' | EOT, TOK_CONCAT, TOK_STRING, 7, ',', ' ', 'W', 'O', 'R', 'L', 'D', '"' | EOT, 0 };
    const char print_line_data_1[] = { 0, TOK_PRINT, TOK_NAME, 'X' | EOT, TOK_COMMA, TOK_NAME, 'Y' | EOT, TOK_SEMI, TOK_NAME, 'Z' | EOT, 0 };
    const char print_line_data_2[] = { 0, TOK_ALT_PRINT, TOK_NAME, 'X' | EOT, TOK_COMMA, TOK_NAME, 'Y' | EOT, TOK_SEMI, TOK_NAME, 'Z' | EOT, 0 };
    const char for_line_data_1[] = { 0, TOK_FOR, TOK_NAME, 'X' | EOT, TOK_EQ, TOK_NUM, '1' | EOT, TOK_TO, TOK_NUM, '5' | EOT, 0 };
    const char for_line_data_2[] = { 0, TOK_FOR, TOK_NAME, 'X' | EOT, TOK_EQ, TOK_NUM, '1' | EOT, TOK_TO, TOK_NUM, '2', '0' | EOT, TOK_STEP, TOK_NUM, '2' | EOT, 0 };
    const char let_line_data_1[] = { 0, TOK_LET, TOK_NAME, 'X' | EOT, TOK_EQ, TOK_NUM, '1', '0', '0' | EOT, 0 };
    const char let_line_data_2[] = { 0, TOK_NAME, 'X' | EOT, TOK_EQ, TOK_NUM, '1', '0', '0' | EOT, 0 };
    const char if_line_data_1[] = { 0, TOK_IF, TOK_NAME, 'X' | EOT, TOK_EQ, TOK_NUM, '1' | EOT, TOK_THEN, TOK_GOTO, TOK_NUM, '1', '0' | EOT, 0 };
    const char if_line_data_2[] = { 0, TOK_IF, TOK_NAME, 'X' | EOT, TOK_EQ, TOK_NUM, '1' | EOT, TOK_THEN, TOK_NUM, '1', '0' | EOT, 0 };
    const char if_line_data_3[] = { 0, TOK_IF, TOK_NAME, 'X' | EOT, TOK_EQ, TOK_NUM, '1' | EOT, TOK_THEN, TOK_LET, TOK_NAME, 'X' | EOT, TOK_EQ, TOK_NAME, 'X' | EOT, TOK_ADD, TOK_NUM, '1' | EOT, 0 };
    const char if_line_data_4[] = { 0, TOK_IF, TOK_NAME, 'X' | EOT, TOK_EQ, TOK_NUM, '1' | EOT, TOK_THEN, TOK_NAME, 'X' | EOT, TOK_EQ, TOK_NAME, 'X' | EOT, TOK_ADD, TOK_NUM, '1' | EOT, 0 };
    const char input_line_data_1[] = { 0, TOK_INPUT, TOK_NAME, 'A' | EOT, 0 };
    const char input_line_data_2[] = { 0, TOK_INPUT, TOK_NAME, 'A' | EOT, TOK_COMMA, TOK_NAME, 'B' | EOT, TOK_COMMA, TOK_NAME, 'C' | EOT, 0 };
    const char on_line_data_1[] = { 0, TOK_ON, TOK_NUM, '1' | EOT, TOK_GOTO, TOK_NUM, '1', '0' | EOT, 0 };
    const char on_line_data_2[] = { 0, TOK_ON, TOK_NUM, '1' | EOT, TOK_GOSUB, TOK_NUM, '1', '0' | EOT, 0 };
    const char on_line_data_3[] = { 0, TOK_ON, TOK_NAME, 'X' | EOT, TOK_GOSUB, TOK_NUM, '1', '0' | EOT, TOK_COMMA, TOK_NUM, '2', '0' | EOT, TOK_COMMA, TOK_NUM, '3', '0' | EOT, 0 };
    const char next_line_data_1[] = { 0, TOK_NEXT, TOK_NAME, 'X' | EOT, 0 };
    const char list_line_data_1[] = { 0, TOK_LIST, 0 };
    const char list_line_data_2[] = { 0, TOK_LIST, TOK_NUM, '1', '0', '0' | EOT, 0 };
    const char list_line_data_3[] = { 0, TOK_LIST, TOK_NUM, '1', '0', '0' | EOT, TOK_COMMA, TOK_NUM, '5', '0', '0' | EOT, 0 };
    const char list_line_data_4[] = { 0, TOK_LIST, TOK_STRING, 7, 'O', 'U', 'T', '.', 'B', 'A', 'S', '"' | EOT, TOK_COMMA, TOK_NUM, '1', '0' | EOT, TOK_COMMA, TOK_NUM, '2', '0' | EOT, 0 };
    const char data_line_data_1[] = { 0, TOK_DATA, 'H', 'E', 'L', 'L', 'O', ',', '\"', 'X', ',', 'Y', '\"', ',', '5', 0 };
    const char extension_line_data_1[] = { 0, TOK_BYE, 0 };
    const char extension_line_data_2[] = { 0, TOK_OPEN, TOK_CHANNEL_1, TOK_STRING, 1, 'F', '"' | EOT, 0 };
    const char print_paren_line_data[] = { 0, TOK_PRINT, TOK_LPAREN, TOK_NUM, '1' | EOT, TOK_RPAREN, 0 };
    const char err_line_data_1[] = { 0, TOK_ERR, 'B', 'A', 'D', ' ', 'L', 'I', 'N', 'E', 0 };
    const char err_line_data_2[] = { 0, TOK_ERR, 0 };

    PRINT_TEST_NAME();

    initialize_program();

    call_list_statement(simple_line_data_1, sizeof simple_line_data_1, "RUN", __LINE__);
    call_list_statement(number_line_data_1, sizeof number_line_data_1, "PRINT 1", __LINE__);
    call_list_statement(number_line_data_2, sizeof number_line_data_2, "PRINT 25", __LINE__);
    call_list_statement(number_line_data_3, sizeof number_line_data_3, "PRINT 3.14159", __LINE__);
    call_list_statement(number_line_data_4, sizeof number_line_data_4, "PRINT 10.", __LINE__);
    call_list_statement(number_line_data_5, sizeof number_line_data_5, "PRINT .125", __LINE__);
    call_list_statement(string_line_data_1, sizeof string_line_data_1, "PRINT \"HELLO\"", __LINE__);
    call_list_statement(string_line_data_2, sizeof string_line_data_2, "PRINT \"lowercase\"", __LINE__);
    call_list_statement(variable_line_data_1, sizeof variable_line_data_1, "PRINT IDX_2", __LINE__);
    call_list_statement(variable_line_data_2, sizeof variable_line_data_2, "PRINT A$", __LINE__);
    call_list_statement(variable_line_data_3, sizeof variable_line_data_3, "PRINT X(5)", __LINE__);
    call_list_statement(variable_line_data_4, sizeof variable_line_data_4, "PRINT XYZZY$(1,10)", __LINE__);
    call_list_statement(function_line_data_1, sizeof function_line_data_1, "PRINT LEN(\"HELLO\")", __LINE__);
    call_list_statement(function_line_data_2, sizeof function_line_data_2, "PRINT MID$(\"HELLO\",2,3)", __LINE__);
    call_list_statement(function_line_data_3, sizeof function_line_data_3, "PRINT VER$(0)", __LINE__);
    call_list_statement(expression_line_data_1, sizeof expression_line_data_1, "PRINT 1+1+1", __LINE__);
    call_list_statement(expression_line_data_2, sizeof expression_line_data_2, "PRINT 1+(1+1)", __LINE__);
    call_list_statement(expression_line_data_3, sizeof expression_line_data_3, "PRINT 314.15/10^2*X", __LINE__);
    call_list_statement(expression_line_data_4, sizeof expression_line_data_4, "PRINT \"HELLO\"&\", WORLD\"", __LINE__);
    call_list_statement(print_line_data_1, sizeof print_line_data_1, "PRINT X,Y;Z", __LINE__);
    call_list_statement(print_line_data_2, sizeof print_line_data_2, "?X,Y;Z", __LINE__);
    call_list_statement(for_line_data_1, sizeof for_line_data_1, "FOR X=1 TO 5", __LINE__);
    call_list_statement(for_line_data_2, sizeof for_line_data_2, "FOR X=1 TO 20 STEP 2", __LINE__);
    call_list_statement(let_line_data_1, sizeof let_line_data_1, "LET X=100", __LINE__);
    call_list_statement(let_line_data_2, sizeof let_line_data_2, "X=100", __LINE__);
    call_list_statement(if_line_data_1, sizeof if_line_data_1, "IF X=1 THEN GOTO 10", __LINE__);
    call_list_statement(if_line_data_2, sizeof if_line_data_2, "IF X=1 THEN 10", __LINE__);
    call_list_statement(if_line_data_3, sizeof if_line_data_3, "IF X=1 THEN LET X=X+1", __LINE__);
    call_list_statement(if_line_data_4, sizeof if_line_data_4, "IF X=1 THEN X=X+1", __LINE__);
    call_list_statement(input_line_data_1, sizeof input_line_data_1, "INPUT A", __LINE__);
    call_list_statement(input_line_data_2, sizeof input_line_data_2, "INPUT A,B,C", __LINE__);
    call_list_statement(on_line_data_1, sizeof on_line_data_1, "ON 1 GOTO 10", __LINE__);
    call_list_statement(on_line_data_2, sizeof on_line_data_2, "ON 1 GOSUB 10", __LINE__);
    call_list_statement(on_line_data_3, sizeof on_line_data_3, "ON X GOSUB 10,20,30", __LINE__);
    call_list_statement(next_line_data_1, sizeof next_line_data_1, "NEXT X", __LINE__);
    call_list_statement(list_line_data_1, sizeof list_line_data_1, "LIST", __LINE__);
    call_list_statement(list_line_data_2, sizeof list_line_data_2, "LIST 100", __LINE__);
    call_list_statement(list_line_data_3, sizeof list_line_data_3, "LIST 100,500", __LINE__);
    call_list_statement(list_line_data_4, sizeof list_line_data_4, "LIST \"OUT.BAS\",10,20", __LINE__);
    call_list_statement(data_line_data_1, sizeof data_line_data_1, "DATA HELLO,\"X,Y\",5", __LINE__);
    call_list_statement(extension_line_data_1, sizeof extension_line_data_1, "BYE", __LINE__);
    call_list_statement(extension_line_data_2, sizeof extension_line_data_2, "OPEN #1 \"F\"", __LINE__);
    call_list_statement(print_paren_line_data, sizeof print_paren_line_data, "PRINT (1)", __LINE__);
    call_list_statement(err_line_data_1, sizeof err_line_data_1, "ERR BAD LINE", __LINE__);
    call_list_statement(err_line_data_2, sizeof err_line_data_2, "ERR", __LINE__);
}

void call_list_line(const Line* test_line, const char* expect_buffer, int line) {
    fprintf(stderr, "  %s:%d: list_line(): expecting \"%s\"\n", __FILE__, line, expect_buffer);
    memcpy(&line_buffer, test_line, test_line->next_line_offset);
    line_ptr = &line_buffer;
    list_line();
    ASSERT_MEMORY_EQ(buffer + 1, expect_buffer, strlen(expect_buffer));
    ASSERT_EQ((unsigned char)buffer[0], strlen(expect_buffer));
    ASSERT_EQ(buffer_pos, strlen(expect_buffer) + 1);
}

void test_list_line(void) {

    const Line print_line_1 = { 14, 10, { 14, TOK_PRINT, TOK_NAME, 'X' | EOT, TOK_COMMA, TOK_NAME, 'Y' | EOT, TOK_SEMI, TOK_NAME, 'Z' | EOT, 0 } };
    const Line print_line_2 = { 14, 10, { 14, TOK_ALT_PRINT, TOK_NAME, 'X' | EOT, TOK_COMMA, TOK_NAME, 'Y' | EOT, TOK_SEMI, TOK_NAME, 'Z' | EOT, 0 } };
    const Line multi_line_1 = { 13, 10, { 13, TOK_LET, TOK_NAME, 'X' | EOT, TOK_EQ, TOK_NUM, '1', '0', '0' | EOT, 0 } };
    const Line multi_line_2 = { 18, 1000, { 13, TOK_LET, TOK_NAME, 'X' | EOT, TOK_EQ, TOK_NUM, '1', '0', '0' | EOT, 0, 18, TOK_PRINT, TOK_NAME, 'X' | EOT, 0 } };
    const Line multi_line_3 = { 11, 32767, { 8, TOK_PRINT, TOK_NUM, '1' | EOT, 0, 11, TOK_END, 0 } };
    const Line err_line_1 = { 18, 10, { 18, TOK_ERR, '1', '0', ' ', 'P', 'R', 'I', 'N', 'T', ' ', '?', '?', '?', 0 } };

    PRINT_TEST_NAME();

    initialize_program();

    call_list_line(&print_line_1, "10 PRINT X,Y;Z", __LINE__);
    call_list_line(&print_line_2, "10 ?X,Y;Z", __LINE__);
    call_list_line(&multi_line_1, "10 LET X=100", __LINE__);
    call_list_line(&multi_line_2, "1000 LET X=100:PRINT X", __LINE__);
    call_list_line(&multi_line_3, "32767 PRINT 1:END", __LINE__);
    call_list_line(&err_line_1, "10 ERR 10 PRINT ???", __LINE__);
}

void call_list_line_no_num(const Line* test_line, const char* expect_buffer, int line) {
    fprintf(stderr, "  %s:%d: list_line_no_num(): expecting \"%s\"\n", __FILE__, line, expect_buffer);
    memcpy(&line_buffer, test_line, test_line->next_line_offset);
    line_ptr = &line_buffer;
    list_line_no_num();
    ASSERT_MEMORY_EQ(buffer + 1, expect_buffer, strlen(expect_buffer));
    ASSERT_EQ((unsigned char)buffer[0], strlen(expect_buffer));
    ASSERT_EQ(buffer_pos, strlen(expect_buffer) + 1);
}

void test_list_line_no_num(void) {
    const Line print_x = { 8, 10, { 8, TOK_PRINT, TOK_NAME, 'X' | EOT, 0 } };
    const Line let_a = { 11, 10, { 11, TOK_LET, TOK_NAME, 'A' | EOT, TOK_EQ, TOK_NUM, '1' | EOT, 0 } };
    const Line impl_let = { 10, 10, { 10, TOK_NAME, 'X' | EOT, TOK_EQ, TOK_NUM, '1' | EOT, 0 } };
    const Line alt_print = { 8, 10, { 8, TOK_ALT_PRINT, TOK_NUM, '1' | EOT, 0 } };
    const Line err_line = { 14, 10, { 14, TOK_ERR, 'B', 'A', 'D', ' ', 'L', 'I', 'N', 'E', 0 } };
    const Line multi_line = { 11, 10, { 8, TOK_PRINT, TOK_NUM, '1' | EOT, 0, 11, TOK_END, 0 } };
    const Line null_line = { 0, -1, { 0 } };

    PRINT_TEST_NAME();

    initialize_program();

    // Dirty buffer[0] with an alphanumeric byte ('A') to verify list_line_no_num zeros buffer[0]
    buffer[0] = 'A';
    buffer[1] = 'Z';
    buffer_pos = 10;
    call_list_line_no_num(&print_x, "PRINT X", __LINE__);

    // Prior list_line() producing length 48 ('0') must not cause a leading space in list_line_no_num()
    strcpy(buffer, "10 PRINT \"0123456789012345678901234567890123456\"");
    parse_line();
    ASSERT_EQ(err, 0);
    line_ptr = &line_buffer;
    list_line();
    ASSERT_EQ((unsigned char)buffer[0], '0');
    call_list_line_no_num(&let_a, "LET A=1", __LINE__);

    call_list_line_no_num(&impl_let, "X=1", __LINE__);
    call_list_line_no_num(&alt_print, "?1", __LINE__);
    call_list_line_no_num(&err_line, "ERR BAD LINE", __LINE__);
    call_list_line_no_num(&multi_line, "PRINT 1:END", __LINE__);

    memcpy(&line_buffer, &null_line, sizeof(Line));
    line_ptr = &line_buffer;
    list_line_no_num();
    ASSERT_EQ((unsigned char)buffer[0], 0);
}

static void insert_parsed_dup(int num, const char* text) {
    strcpy(buffer, text);
    parse_line();
    ASSERT_EQ(err, 0);
    ASSERT_EQ(line_buffer.number, num);
    find_line(num + 1);
    insert_line_at();
    ASSERT_EQ(err, 0);
}

static void run_exec_list_cmd(const char* cmd, char* out, size_t out_size) {
    const char* tmp_path = "/tmp/vc83_list_test.txt";
    int fd;
    int n;

    strcpy(buffer, cmd);
    parse_line();
    ASSERT_EQ(err, 0);

    fd = open(tmp_path, O_WRONLY | O_CREAT | O_TRUNC, 0x1FF);
    ASSERT_GE(fd, 0);
    channel_fds[1] = (char)fd;
    channel = 1;

    line_ptr = &line_buffer;
    line_pos = offsetof(Line, data) + 2;
    exec_list();
    ASSERT_EQ(err, 0);

    channel = 0;
    channel_fds[1] = (char)-1;
    close(fd);

    fd = open(tmp_path, O_RDONLY);
    ASSERT_GE(fd, 0);
    n = read(fd, out, out_size - 1);
    ASSERT_GE(n, 0);
    out[n] = '\0';
    close(fd);
    unlink(tmp_path);
}

void test_exec_list_duplicates_and_ranges(void) {
    char out[256];

    PRINT_TEST_NAME();

    initialize_program();
    insert_parsed_dup(0, "0 PRINT 0");
    insert_parsed_dup(0, "0 PRINT 1");
    insert_parsed_dup(10, "10 A=1");
    insert_parsed_dup(10, "10 B=2");
    insert_parsed_dup(10, "10 C=3");
    insert_parsed_dup(20, "20 PRINT \"END\"");
    insert_parsed_dup(30, "30 END");

    run_exec_list_cmd("LIST", out, sizeof out);
    ASSERT_STRING_EQ(out, "0 PRINT 0\nPRINT 1\n10 A=1\nB=2\nC=3\n20 PRINT \"END\"\n30 END\n");

    run_exec_list_cmd("LIST 10,20", out, sizeof out);
    ASSERT_STRING_EQ(out, "10 A=1\nB=2\nC=3\n20 PRINT \"END\"\n");

    run_exec_list_cmd("LIST 10,10", out, sizeof out);
    ASSERT_STRING_EQ(out, "10 A=1\nB=2\nC=3\n");

    run_exec_list_cmd("LIST 0,0", out, sizeof out);
    ASSERT_STRING_EQ(out, "0 PRINT 0\nPRINT 1\n");

    run_exec_list_cmd("LIST 15,25", out, sizeof out);
    ASSERT_STRING_EQ(out, "20 PRINT \"END\"\n");
}

static void read_file_contents(const char* path, char* out, size_t out_size) {
    int fd;
    int n;

    fd = open(path, O_RDONLY);
    ASSERT_GE(fd, 0);
    n = read(fd, out, out_size - 1);
    ASSERT_GE(n, 0);
    out[n] = '\0';
    close(fd);
}

static void run_list_stmt(const char* cmd, char expect_err) {
    strcpy(buffer, cmd);
    parse_line();
    ASSERT_EQ(err, 0);
    line_ptr = &line_buffer;
    line_pos = offsetof(Line, data) + 2;
    channel = 0;
    exec_list();
    ASSERT_EQ(err, expect_err);
}

void test_exec_list_to_file(void) {
    static char out[256];
    const char* out_path = "/tmp/vc83_list_to_file_test.bas";
    const char* bad_path = "/tmp/vc83_list_to_file_bad.bas";
    const char* ch7_path = "/tmp/vc83_list_to_file_ch7.txt";
    int fd;

    PRINT_TEST_NAME();

    unlink(out_path);
    unlink(bad_path);
    unlink(ch7_path);

    initialize_program();
    insert_parsed_dup(10, "10 A=1");
    insert_parsed_dup(10, "10 B=2");
    insert_parsed_dup(20, "20 PRINT A+B");
    insert_parsed_dup(30, "30 END");
    insert_parsed_dup(100, "100 REM END");

    // Full listing to file (line 100 > filename length verifies string_alloc did not clobber line_number)
    run_list_stmt("LIST \"/tmp/vc83_list_to_file_test.bas\"", 0);
    ASSERT_EQ(channel, 0);
    ASSERT_EQ(channel_fds[7], (char)-1);
    read_file_contents(out_path, out, sizeof out);
    ASSERT_STRING_EQ(out, "10 A=1\nB=2\n20 PRINT A+B\n30 END\n100 REM END\n");

    // Single line number (overwrites file, includes continuation lines)
    run_list_stmt("LIST \"/tmp/vc83_list_to_file_test.bas\", 10", 0);
    read_file_contents(out_path, out, sizeof out);
    ASSERT_STRING_EQ(out, "10 A=1\nB=2\n");

    // Line range
    run_list_stmt("LIST \"/tmp/vc83_list_to_file_test.bas\", 20, 30", 0);
    read_file_contents(out_path, out, sizeof out);
    ASSERT_STRING_EQ(out, "20 PRINT A+B\n30 END\n");

    // Empty range creates 0-byte file
    run_list_stmt("LIST \"/tmp/vc83_list_to_file_test.bas\", 200, 300", 0);
    read_file_contents(out_path, out, sizeof out);
    ASSERT_STRING_EQ(out, "");

    // Reclaims an already-open channel 7
    fd = open(ch7_path, O_WRONLY | O_CREAT | O_TRUNC, 0x1FF);
    ASSERT_GE(fd, 0);
    channel_fds[7] = (char)fd;
    run_list_stmt("LIST \"/tmp/vc83_list_to_file_test.bas\", 30", 0);
    ASSERT_EQ(channel, 0);
    ASSERT_EQ(channel_fds[7], (char)-1);
    read_file_contents(out_path, out, sizeof out);
    ASSERT_STRING_EQ(out, "30 END\n");

    // Argument validation happens before opening/creating file
    run_list_stmt("LIST \"/tmp/vc83_list_to_file_bad.bas\", \"X\"", ERR_TYPE_MISMATCH);
    ASSERT_LT(open(bad_path, O_RDONLY), 0);

    run_list_stmt("LIST \"/tmp/vc83_list_to_file_bad.bas\", 10, \"Y\"", ERR_TYPE_MISMATCH);
    ASSERT_LT(open(bad_path, O_RDONLY), 0);

    run_list_stmt("LIST 10, 20, 30", ERR_SYNTAX_ERROR);

    // Empty program creates 0-byte file
    initialize_program();
    run_list_stmt("LIST \"/tmp/vc83_list_to_file_test.bas\"", 0);
    read_file_contents(out_path, out, sizeof out);
    ASSERT_STRING_EQ(out, "");

    unlink(out_path);
    unlink(bad_path);
    unlink(ch7_path);
}

int main(void) {

    initialize_target();
    test_list_statement();
    test_list_line();
    test_list_line_no_num();
    test_exec_list_duplicates_and_ranges();
    test_exec_list_to_file();

    return 0;
}
