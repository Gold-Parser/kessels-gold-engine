cmake_minimum_required(VERSION 3.16)
project(kessels_gold_engine LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

add_library(kessels_gold
    src/grammar.cpp
    src/utf16_text.cpp
    src/console_trace.cpp
    src/flat_tables.cpp
    src/tokenizer.cpp
    src/lexer.cpp
    src/lalr_machine.cpp
    src/parser.cpp
    src/diagnostics.cpp)
target_include_directories(kessels_gold PUBLIC include)
if(MSVC)
    target_compile_options(kessels_gold PRIVATE /W4 /utf-8)
else()
    target_compile_options(kessels_gold PRIVATE -Wall -Wextra -Wpedantic)
endif()

add_executable(gold_sample sample/main.cpp)
target_link_libraries(gold_sample PRIVATE kessels_gold)

# Real-world sample: parser + evaluator for the "Basic Calculator" GOLD grammar.
add_executable(gold_calc sample/calc.cpp)
target_link_libraries(gold_calc PRIVATE kessels_gold)

# Real interpreter for the "Simple" grammar (visitor over the typed AST); see sample/simple/README.md.
add_executable(simple sample/simple/main.cpp sample/simple/real_simple_visitor.cpp sample/simple/simple_debugger.cpp sample/simple/x64_generator.cpp)
target_include_directories(simple PRIVATE sample/simple)
target_link_libraries(simple PRIVATE kessels_gold)
