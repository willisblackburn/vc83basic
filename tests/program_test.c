/*
 * SPDX-FileCopyrightText: 2022-2026 Willis Blackburn
 *
 * SPDX-License-Identifier: MIT
 */

#include "test.h"

void test_initalize_program(void) {
    PRINT_TEST_NAME();

    initialize_program();

    ASSERT_PTR_EQ(variable_name_table_ptr, (char*)program_ptr + sizeof (Line));
    ASSERT_EQ(*variable_name_table_ptr, 0);
    ASSERT_PTR_EQ(array_name_table_ptr, variable_name_table_ptr + 1);
    ASSERT_EQ(*array_name_table_ptr, 0);
    ASSERT_PTR_EQ(free_ptr, array_name_table_ptr + 1);
    ASSERT_PTR_LT(free_ptr, himem_ptr);
}

void test_reset_next_line_ptr(void) {
    PRINT_TEST_NAME();

    initialize_program();

    // After altering next_line_ptr, reset_next_line_ptr should set it back.
    next_line_ptr = NULL;
    reset_next_line_ptr();

    ASSERT_PTR_EQ(next_line_ptr, program_ptr);
}

void test_advance_next_line_ptr(void) {
    PRINT_TEST_NAME();

    // Calling advance_next_line_ptr on the empty program should not advance next_line_ptr.
    initialize_program();
    reset_next_line_ptr();
    advance_next_line_ptr();
    ASSERT_PTR_EQ(next_line_ptr, program_ptr);

    // If we put in a fake lines with various lengths then line_ptr should advance by the size of each.
    // Note that we're charging into unallocated memory here, but that's okay since we own memory space after the BSS.
    initialize_program();
    reset_next_line_ptr();
    next_line_ptr->next_line_offset = 10;
    advance_next_line_ptr();
    ASSERT_PTR_EQ(next_line_ptr, (char*)program_ptr + 10);
    next_line_ptr->next_line_offset = 250;
    advance_next_line_ptr();
    ASSERT_PTR_EQ(next_line_ptr, (char*)program_ptr + 10 + 250);
}

void test_grow(void) {

    PRINT_TEST_NAME();

    initialize_program();
    reset_next_line_ptr();

    // Add 3 bytes to the program space by adding to line_ptr.
    // First make sure line_ptr points to the beginning of the program.
    ASSERT_PTR_EQ(next_line_ptr, program_ptr);

    // Add 3 bytes.
    grow(&next_line_ptr, sizeof (Line));
    ASSERT_EQ(err, 0);

    // Set line_ptr back to program_ptr. There should now be 3 bytes where we can put stuff.
    next_line_ptr = program_ptr;
    next_line_ptr->next_line_offset = sizeof (Line);
    next_line_ptr->number = 20;

    // Now move it up 3 again.
    grow(&next_line_ptr, sizeof (Line));
    ASSERT_EQ(err, 0);
    next_line_ptr = program_ptr;
    next_line_ptr->next_line_offset = sizeof (Line);
    next_line_ptr->number = 10;

    // Other pointers should be at their correct positions.

    ASSERT_PTR_EQ(next_line_ptr, program_ptr);
    ASSERT_PTR_EQ(variable_name_table_ptr, (char*)next_line_ptr + sizeof (Line) * 3);
    ASSERT_EQ(*variable_name_table_ptr, 0);
    ASSERT_PTR_EQ(array_name_table_ptr, variable_name_table_ptr + 1);
    ASSERT_EQ(*array_name_table_ptr, 0);
    ASSERT_PTR_EQ(free_ptr, array_name_table_ptr + 1);

    // Verify the program contents.
    ASSERT_EQ(next_line_ptr->next_line_offset, sizeof (Line));
    ASSERT_EQ(next_line_ptr->number, 10);
    next_line_ptr = (Line*)((char*)next_line_ptr + next_line_ptr->next_line_offset);
    ASSERT_EQ(next_line_ptr->next_line_offset, sizeof (Line));
    ASSERT_EQ(next_line_ptr->number, 20);
    next_line_ptr = (Line*)((char*)next_line_ptr + next_line_ptr->next_line_offset);
    ASSERT_EQ(next_line_ptr->next_line_offset, 0);
    ASSERT_EQ(next_line_ptr->number, -1);

    // Now grow free_ptr by 1K.
    // Nothing should change except free_ptr.

    next_line_ptr = program_ptr;
    grow(&free_ptr, 0x400);
    ASSERT_EQ(err, 0);

    ASSERT_PTR_EQ(next_line_ptr, program_ptr);
    ASSERT_PTR_EQ(variable_name_table_ptr, (char*)next_line_ptr + sizeof (Line) * 3);
    ASSERT_EQ(*variable_name_table_ptr, 0);
    ASSERT_PTR_EQ(array_name_table_ptr, variable_name_table_ptr + 1);
    ASSERT_EQ(*array_name_table_ptr, 0);
    ASSERT_PTR_EQ(free_ptr, array_name_table_ptr + 1 + 0x400);

    // Grow by 16K 4 times. The last one should definitely fail.
    grow(&free_ptr, 0x4000);
    grow(&free_ptr, 0x4000);
    grow(&free_ptr, 0x4000);
    grow(&free_ptr, 0x4000);
    ASSERT_EQ(err, ERR_OUT_OF_MEMORY);
}

void test_shrink(void) {

    const char variable_name_table_data[] = { 
        4, 'A' | EOT, 0x10, 0x11, 
        4, 'B' | EOT, 0x12, 0x13,
        8, 'X', 'Y' | EOT, 0x14, 0x15, 0x16, 0x17, 0x18,
        0 };

    // To test shrink, we first grow some sections, write some data to them, then make sure that data is
    // preserved when we shrink. We know that grow works because it's been separately tested.

    PRINT_TEST_NAME();

    initialize_program();
    reset_next_line_ptr();

    // Create some program space.
    grow(&variable_name_table_ptr, 0x400);
    ASSERT_EQ(err, 0);

    // Expand the variable name table.
    // The variable name table already contains 1 byte, so subtract 1 from the size of the data we want to write.
    grow(&array_name_table_ptr, sizeof variable_name_table_data - 1);
    ASSERT_EQ(err, 0);
    // Fill in some variable data.
    memcpy(variable_name_table_ptr, variable_name_table_data, sizeof variable_name_table_data);

    // Make sure all the pointers are where they should be.

    ASSERT_PTR_EQ(next_line_ptr, program_ptr);
    ASSERT_PTR_EQ(variable_name_table_ptr, (char*)next_line_ptr + sizeof (Line) + 0x400);
    ASSERT_PTR_EQ(array_name_table_ptr, variable_name_table_ptr + sizeof variable_name_table_data);
    ASSERT_PTR_EQ(free_ptr, array_name_table_ptr + 1);

    // Now shrink each section, each time checking that no data is corrupted.

    shrink(&variable_name_table_ptr, 0x10);
    ASSERT_PTR_EQ(variable_name_table_ptr, (char*)next_line_ptr + sizeof (Line) + 0x400 - 0x10);
    ASSERT_MEMORY_EQ(variable_name_table_ptr, variable_name_table_data, sizeof variable_name_table_data);
    ASSERT_PTR_EQ(array_name_table_ptr, variable_name_table_ptr + sizeof variable_name_table_data);
    ASSERT_PTR_EQ(free_ptr, array_name_table_ptr + 1);

    shrink(&array_name_table_ptr, 4);
    ASSERT_PTR_EQ(variable_name_table_ptr, (char*)next_line_ptr + sizeof (Line) + 0x400 - 0x10);
    ASSERT_MEMORY_EQ(variable_name_table_ptr, variable_name_table_data, sizeof variable_name_table_data - 4);
    ASSERT_PTR_EQ(array_name_table_ptr, variable_name_table_ptr + sizeof variable_name_table_data - 4);
    ASSERT_PTR_EQ(free_ptr, array_name_table_ptr + 1);
}

void test_find_line(void) {

    PRINT_TEST_NAME();

    initialize_program();
    reset_next_line_ptr();

    ASSERT_PTR_EQ(next_line_ptr, program_ptr);

    // Add three lines: 10, 256, and 10000.
    // It doesn't matter what the actual line data is since we're not going to execute it.
    next_line_ptr->next_line_offset = 5;
    next_line_ptr->number = 10;

    // Since we know advance_next_line_ptr works, we can use it to move to the next space in memory.
    advance_next_line_ptr();
    next_line_ptr->next_line_offset = 250;
    next_line_ptr->number = 256;
    advance_next_line_ptr();
    next_line_ptr->next_line_offset = 10;
    next_line_ptr->number = 10000;
    advance_next_line_ptr();
    next_line_ptr->next_line_offset = 0;
    next_line_ptr->number = -1;
    // Patch up the program end.
    advance_next_line_ptr();
    variable_name_table_ptr = (char*)next_line_ptr;
    free_ptr = variable_name_table_ptr + 1;

    // Test if we can find each line separately.
    find_line(10);
    ASSERT_EQ(err, 0);
    ASSERT_EQ(next_line_ptr->number, 10);
    find_line(256);
    ASSERT_EQ(err, 0);
    ASSERT_EQ(next_line_ptr->number, 256);
    find_line(10000);
    ASSERT_EQ(err, 0);
    ASSERT_EQ(next_line_ptr->number, 10000);

    // Test not finding a line at all.
    // In this case line_ptr should point to where the line would have been, i.e., line 256.
    find_line(15);
    ASSERT_NE(err, 0);
    ASSERT_EQ(next_line_ptr->number, 256);

    // Test finding a line that occurs earlier in the program.
    find_line(10000);
    ASSERT_EQ(err, 0);
    ASSERT_EQ(next_line_ptr->number, 10000);
    find_line(10);
    ASSERT_EQ(err, 0);
    ASSERT_EQ(next_line_ptr->number, 10);
}

void test_insert_or_update_line(void) {

    const char line_5_data[] = { 'E', 'N', 'D' };
    const char line_10_data[] = { 'P', 'R', 'I', 'N', 'T', ' ', '1' };
    const char line_200_data[] = { 'P', 'R', 'I', 'N', 'T', ' ', '3', '.', '1', '4', '1', '5', '9' };
    const char line_n_data[240];
    int n;

    PRINT_TEST_NAME();

    initialize_program();

    set_line(10, line_10_data, sizeof line_10_data);
    insert_or_update_line();
    ASSERT_EQ(err, 0);
    reset_next_line_ptr();
    ASSERT_EQ(next_line_ptr->next_line_offset, sizeof (Line) + sizeof line_10_data);  
    ASSERT_EQ(next_line_ptr->number, 10);    
    ASSERT_MEMORY_EQ(next_line_ptr->data, line_10_data, sizeof line_10_data);  
    
    advance_next_line_ptr();
    ASSERT_EQ(next_line_ptr->next_line_offset, 0);    
    ASSERT_EQ(next_line_ptr->number, -1);    

    set_line(200, line_200_data, sizeof line_200_data);
    insert_or_update_line();
    ASSERT_EQ(err, 0);
    reset_next_line_ptr();
    ASSERT_EQ(next_line_ptr->next_line_offset, sizeof (Line) + sizeof line_10_data);    
    ASSERT_EQ(next_line_ptr->number, 10);    
    advance_next_line_ptr();
    ASSERT_EQ(next_line_ptr->next_line_offset, sizeof (Line) + sizeof line_200_data);    
    ASSERT_EQ(next_line_ptr->number, 200);    
    advance_next_line_ptr();
    ASSERT_EQ(next_line_ptr->next_line_offset, 0);    
    ASSERT_EQ(next_line_ptr->number, -1);    

    // Test inserting a line before the other two.
    set_line(5, line_5_data, sizeof line_5_data);
    insert_or_update_line();
    ASSERT_EQ(err, 0);
    reset_next_line_ptr();
    ASSERT_EQ(next_line_ptr->next_line_offset, sizeof (Line) + sizeof line_5_data);    
    ASSERT_EQ(next_line_ptr->number, 5);    
    advance_next_line_ptr();
    ASSERT_EQ(next_line_ptr->next_line_offset, sizeof (Line) + sizeof line_10_data);    
    ASSERT_EQ(next_line_ptr->number, 10);    
    advance_next_line_ptr();
    ASSERT_EQ(next_line_ptr->next_line_offset, sizeof (Line) + sizeof line_200_data);    
    ASSERT_EQ(next_line_ptr->number, 200);    
    advance_next_line_ptr();
    ASSERT_EQ(next_line_ptr->next_line_offset, 0);    
    ASSERT_EQ(next_line_ptr->number, -1);    

    // Test deleting a line.
    set_line(200, line_200_data, 0);
    insert_or_update_line();
    ASSERT_EQ(err, 0);
    reset_next_line_ptr();
    ASSERT_EQ(next_line_ptr->next_line_offset, sizeof (Line) + sizeof line_5_data);    
    ASSERT_EQ(next_line_ptr->number, 5);    
    advance_next_line_ptr();
    ASSERT_EQ(next_line_ptr->next_line_offset, sizeof (Line) + sizeof line_10_data);    
    ASSERT_EQ(next_line_ptr->number, 10);    
    advance_next_line_ptr();
    ASSERT_EQ(next_line_ptr->number, -1);    
    ASSERT_EQ(next_line_ptr->next_line_offset, 0);
    
    // Add enough lines to fill up memory.
    for (n = 0; n < 256; n++) {
        set_line(n, line_n_data, sizeof line_n_data);
        insert_or_update_line();
    }
    ASSERT_EQ(err, ERR_OUT_OF_MEMORY);
}

static void insert_dup_line(int num, const char* data, size_t len) {
    find_line(num + 1);
    set_line(num, data, len);
    insert_line_at();
    ASSERT_EQ(err, 0);
}

static void assert_program_lines(const int* nums, const char* const* tags, size_t count) {
    size_t i;
    reset_next_line_ptr();
    for (i = 0; i < count; i++) {
        ASSERT_EQ(next_line_ptr->number, nums[i]);
        ASSERT_EQ(next_line_ptr->next_line_offset, sizeof(Line) + strlen(tags[i]));
        ASSERT_MEMORY_EQ(next_line_ptr->data, tags[i], strlen(tags[i]));
        advance_next_line_ptr();
    }
    ASSERT_EQ(next_line_ptr->next_line_offset, 0);
    ASSERT_EQ(next_line_ptr->number, -1);
}

void test_insert_line_at_and_find_duplicates(void) {
    const int expected_nums[] = { 0, 0, 10, 10, 10, 10, 20 };
    const char* const expected_tags[] = { "A1", "B1", "B2", "C1", "D1", "E1", "F1" };

    PRINT_TEST_NAME();

    initialize_program();

    insert_dup_line(10, "C1", 2);
    insert_dup_line(10, "D1", 2);
    insert_dup_line(10, "E1", 2);
    insert_dup_line(20, "F1", 2);
    insert_dup_line(0, "A1", 2);
    insert_dup_line(0, "B1", 2);

    // Insert at the front of an existing duplicate group via find_line(10) + insert_line_at()
    find_line(10);
    ASSERT_EQ(err, 0);
    set_line(10, "B2", 2);
    insert_line_at();
    ASSERT_EQ(err, 0);

    assert_program_lines(expected_nums, expected_tags, 7);

    // find_line returns the first line in each group (including line 0)
    find_line(0);
    ASSERT_EQ(err, 0);
    ASSERT_PTR_EQ(next_line_ptr, program_ptr);
    ASSERT_EQ(next_line_ptr->number, 0);
    ASSERT_MEMORY_EQ(next_line_ptr->data, "A1", 2);

    find_line(10);
    ASSERT_EQ(err, 0);
    ASSERT_EQ(next_line_ptr->number, 10);
    ASSERT_MEMORY_EQ(next_line_ptr->data, "B2", 2);

    // Missing line returns err != 0 and points to first line > target
    find_line(15);
    ASSERT_NE(err, 0);
    ASSERT_EQ(next_line_ptr->number, 20);

    find_line(20);
    ASSERT_EQ(err, 0);
    ASSERT_EQ(next_line_ptr->number, 20);
    ASSERT_MEMORY_EQ(next_line_ptr->data, "F1", 2);
}

void test_insert_or_update_duplicate_group(void) {
    const int after_replace_nums[] = { 0, 0, 10, 20 };
    const char* const after_replace_tags[] = { "A1", "B1", "NEW10", "F1" };
    const int after_del0_nums[] = { 10, 20 };
    const char* const after_del0_tags[] = { "NEW10", "F1" };
    const int after_del10_nums[] = { 20 };
    const char* const after_del10_tags[] = { "F1" };

    PRINT_TEST_NAME();

    initialize_program();

    insert_dup_line(0, "A1", 2);
    insert_dup_line(0, "B1", 2);
    insert_dup_line(10, "C1", 2);
    insert_dup_line(10, "D1", 2);
    insert_dup_line(10, "E1", 2);
    insert_dup_line(20, "F1", 2);

    // Replacing line 10 deletes all three existing line 10 records and inserts the new one
    set_line(10, "NEW10", 5);
    insert_or_update_line();
    ASSERT_EQ(err, 0);
    assert_program_lines(after_replace_nums, after_replace_tags, 4);

    // Bare line number (next_line_offset = sizeof(Line) + 1) deletes entire line 0 group
    line_buffer.number = 0;
    line_buffer.next_line_offset = sizeof(Line) + 1;
    insert_or_update_line();
    ASSERT_EQ(err, 0);
    assert_program_lines(after_del0_nums, after_del0_tags, 2);

    // Zero-data line deletes line 10
    set_line(10, "", 0);
    insert_or_update_line();
    ASSERT_EQ(err, 0);
    assert_program_lines(after_del10_nums, after_del10_tags, 1);

    // Deleting a non-existent line leaves remaining program intact
    set_line(99, "", 0);
    insert_or_update_line();
    ASSERT_EQ(err, 0);
    assert_program_lines(after_del10_nums, after_del10_tags, 1);
}

void test_insert_line_at_short_line_guard(void) {
    const unsigned char short_offsets[] = { 0, sizeof(Line), sizeof(Line) + 1 };
    const int initial_nums[] = { 10, 20 };
    const char* const initial_tags[] = { "C1", "F1" };
    const int final_nums[] = { 5, 10, 20 };
    const char* const final_tags[] = { "XY", "C1", "F1" };
    void* old_free;
    char* old_var;
    size_t i;

    PRINT_TEST_NAME();

    initialize_program();
    insert_dup_line(10, "C1", 2);
    insert_dup_line(20, "F1", 2);

    old_free = free_ptr;
    old_var = variable_name_table_ptr;

    for (i = 0; i < sizeof(short_offsets); i++) {
        reset_next_line_ptr();
        line_buffer.number = 5;
        line_buffer.next_line_offset = short_offsets[i];
        insert_line_at();
        ASSERT_EQ(err, 0);
        ASSERT_PTR_EQ(free_ptr, old_free);
        ASSERT_PTR_EQ(variable_name_table_ptr, old_var);
    }
    assert_program_lines(initial_nums, initial_tags, 2);

    // Minimum valid line (sizeof(Line) + 2 = 5 bytes) IS inserted
    reset_next_line_ptr();
    set_line(5, "XY", 2);
    ASSERT_EQ(line_buffer.next_line_offset, sizeof(Line) + 2);
    insert_line_at();
    ASSERT_EQ(err, 0);
    assert_program_lines(final_nums, final_tags, 3);
}

int main(void) {
    initialize_target();
    test_initalize_program();
    test_reset_next_line_ptr();
    test_advance_next_line_ptr();
    test_grow();
    test_shrink();
    test_find_line();
    test_insert_or_update_line();
    test_insert_line_at_and_find_duplicates();
    test_insert_or_update_duplicate_group();
    test_insert_line_at_short_line_guard();
    return 0;
}