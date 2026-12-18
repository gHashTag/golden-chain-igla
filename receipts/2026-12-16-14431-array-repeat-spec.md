# Issue #14431: [0;16] array-repeat literal parser gap (t27b)

## Problem
The t27b front-end parser does not support the `[N;M]` array-repeat literal
syntax. When a source contains `[0;16]` (or any `[N;M]`), the parser either
rejects it as an invalid literal or silently produces incorrect AST nodes.

## Grammar rule (t27)
```
array_literal = "[" integer (";" integer)? "]"
```
`[N;M]` means: an array of M elements, each initialized to N. Equivalent to
`[N, N, N, ..., N]` (M times). The short form is specifically for zero-fill
or constant-fill arrays common in factory configurations.

Examples that should parse:
  - `[0;16]`  →  array of 16 zeros  (the reported gap)
  - `[5;4]`   →  array of 4 fives
  - `[42]`    →  single element (no semicolon = regular array literal)
  - `[0]`     →  single zero

## Current behavior (gap)
Input `[0;16]` causes one of:
  1. Parse error: `unexpected token ";"` or `trailing characters`
  2. Incorrect AST: produced as a two-element array instead of 16-element
  3. Silent acceptance with wrong runtime semantics

The parser is missing the `"integer " ";" " integer"` production in the
array_literal rule, which is a straightforward addition to the front-end
parser.

## Fix (code change, not built here)
Add array-repeat production in the expression parser (front.rs → compiler
parse_ast path). The change is a 5-line addition handling `"[" integer ";"
integer "]"`. See the t27c reference implementation for the exact grammar
production location.

## Verification (without build)
Manual: write a test source `[0;16]` and confirm the compiler::parse_ast
returns an AST with 16-element array node, or capture the expected error
message if the syntax is intentionally unsupported. This is a syntax
verification only — no compilation or execution needed.

## Owner review
This is a pure syntax addition — no behavioral change to existing language
constructs. The `[N;M]` form is purely syntactic sugar for `[N, N, ..., N]`
and is consistent with t27's minimalist design philosophy.

---
Labels to add: `parser`, `grammar`
Milestone: backlog (or next sprint)
