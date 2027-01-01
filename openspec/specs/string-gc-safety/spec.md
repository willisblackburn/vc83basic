# string-gc-safety Specification

## Purpose

Defines the garbage-collection safety contract for string heap allocation in VC83 BASIC so that string heap compaction never discards or invalidates live source strings during expression evaluation, built-in functions, or platform extensions.

## Requirements

### Requirement: Live source strings remain rooted across string allocation
Whenever an operator, built-in function, or extension allocates space on the string heap (which MAY invoke string heap compaction), every live string that will be read after the allocation SHALL remain rooted in a BASIC variable, string array element, or entry on the expression value stack for the entire duration of the allocation call.

#### Scenario: String concatenation triggers compaction
- **WHEN** a BASIC expression evaluates `A & B` where either operand is an unstored temporary string and allocating the concatenated result triggers heap compaction
- **THEN** both source strings survive compaction intact and the concatenated result contains the exact characters of `A` followed by `B`

#### Scenario: Substring function triggers compaction on a temporary string
- **WHEN** a BASIC expression evaluates `LEFT$(expr$, n)`, `RIGHT$(expr$, n)`, or `MID$(expr$, pos [, n])` where `expr$` is an unstored temporary string and allocating the substring triggers heap compaction
- **THEN** the source string survives compaction intact and the returned substring contains the exact requested slice of `expr$`

#### Scenario: Nested temporary string expressions in a tight loop
- **WHEN** a program repeatedly evaluates nested temporary string expressions such as `RIGHT$("     " & STR$(N), 6)` while other strings are stored in variables or arrays, forcing repeated heap compactions
- **THEN** every evaluation produces the exact formatted string without leaking length bytes, newlines, or characters from unrelated compacted strings

### Requirement: Pre-allocation inspection reads stacked strings in place
When an operator, built-in function, or extension must inspect a string argument on the expression value stack (such as validating its type or reading its length) before allocating output string space, it SHALL inspect the value directly on the expression stack rather than popping it before allocation and SHALL NOT pop and re-push an already-stacked string solely to keep it rooted.

#### Scenario: Substring length clamping before allocation
- **WHEN** `LEFT$`, `RIGHT$`, or `MID$` validates that its source argument is a string and clamps the requested length against the source string's length before allocating the result
- **THEN** the source string remains at its slot on the expression stack throughout validation and allocation, and is popped only after the result string has been allocated

#### Scenario: Type mismatch detected without corrupting stack
- **WHEN** `LEFT$`, `RIGHT$`, `MID$`, or `&` receives a numeric argument where a string is expected
- **THEN** the interpreter raises a type mismatch error before allocating any result string

### Requirement: Cached raw string pointers are never trusted across allocation
After any call to the string allocator, callers SHALL NOT dereference raw string pointers cached in `S0`, `S1`, or scratch pointers prior to the allocation, and SHALL instead reload or pop the updated pointer from its GC-tracked root (expression stack, variable, or array) after the allocation returns.

#### Scenario: Compaction relocates both operands of concatenation
- **WHEN** `A & B` triggers compaction that moves both `A` and `B` to new addresses on the string heap
- **THEN** concatenation reads the post-compaction addresses of `A` and `B` from the expression stack before copying their bytes into the newly allocated result

#### Scenario: Compaction relocates the source string of a substring function
- **WHEN** `LEFT$`, `RIGHT$`, or `MID$` triggers compaction that moves the source string to a new address on the string heap
- **THEN** the function pops or reloads the post-compaction address of the source string from the expression stack before copying the slice into the newly allocated result
