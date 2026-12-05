CC ?= cc
CFLAGS ?= -std=c11 -O2 -Wall -Wextra -Wpedantic
SRC = $(wildcard src/*.c)

all: sample_c

sample_c: $(SRC) sample/sample.c sample/sum_grammar.h include/gold.h
	$(CC) $(CFLAGS) -Iinclude -Isample $(SRC) sample/sample.c -o $@

sample: sample_c
	./sample_c

lib: libgold.a

libgold.a: $(SRC:.c=.o)
	$(AR) rcs $@ $^

src/%.o: src/%.c include/gold.h
	$(CC) $(CFLAGS) -Iinclude -c $< -o $@

clean:
	rm -f sample_c libgold.a src/*.o
