/* Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006.
 * Arena, growable string, UTF-8/UTF-16 conversion, status names, trace sink. */
#include <stdarg.h>
#include <stdlib.h>
#include <string.h>

#include "gold.h"

const char *gold_parse_status_name(GoldParseStatus status) {
    switch (status) {
    case GOLD_PARSE_ACCEPT: return "Accept";
    case GOLD_PARSE_LEXICAL_ERROR: return "LexicalError";
    case GOLD_PARSE_TOKEN_ERROR: return "TokenError";
    case GOLD_PARSE_SYNTAX_ERROR: return "SyntaxError";
    case GOLD_PARSE_COMMENT_ERROR: return "CommentError";
    case GOLD_PARSE_MEMORY_ERROR: return "MemoryError";
    }
    return "MemoryError";
}

const char *gold_lex_status_name(GoldLexStatus status) {
    switch (status) {
    case GOLD_LEX_OK: return "Ok";
    case GOLD_LEX_NEED_MORE: return "NeedMore";
    case GOLD_LEX_LEXICAL_ERROR: return "LexicalError";
    case GOLD_LEX_TOKEN_ERROR: return "TokenError";
    case GOLD_LEX_COMMENT_ERROR: return "CommentError";
    case GOLD_LEX_MEMORY_ERROR: return "MemoryError";
    }
    return "MemoryError";
}

/* ---- arena ---- */

struct GoldArenaChunk {
    GoldArenaChunk *next;
    size_t size;
    size_t used;
    max_align_t align; /* forces the data below to be suitably aligned */
};

#define ARENA_HEADER (offsetof(GoldArenaChunk, align))
#define ARENA_MIN_CHUNK ((size_t)64 * 1024)

void gold_arena_init(GoldArena *arena) { arena->head = NULL; }

void *gold_arena_alloc(GoldArena *arena, size_t size) {
    size = (size + 15u) & ~(size_t)15u;
    if (size == 0) size = 16;
    GoldArenaChunk *chunk = arena->head;
    if (chunk == NULL || chunk->size - chunk->used < size) {
        size_t want = size > ARENA_MIN_CHUNK ? size : ARENA_MIN_CHUNK;
        if (chunk != NULL && chunk->size < 8u * 1024 * 1024 && want == ARENA_MIN_CHUNK) {
            want = chunk->size * 2; /* chunks grow, so a big parse needs few of them */
        }
        GoldArenaChunk *fresh = malloc(sizeof(GoldArenaChunk) + want);
        if (fresh == NULL) return NULL;
        fresh->next = arena->head;
        fresh->size = want;
        fresh->used = 0;
        arena->head = fresh;
        chunk = fresh;
    }
    void *result = (char *)chunk + sizeof(GoldArenaChunk) + chunk->used;
    chunk->used += size;
    return result;
}

void *gold_arena_dup(GoldArena *arena, const void *data, size_t size) {
    void *copy = gold_arena_alloc(arena, size);
    if (copy != NULL && size > 0) memcpy(copy, data, size);
    return copy;
}

char *gold_arena_strndup(GoldArena *arena, const char *text, size_t length) {
    char *copy = gold_arena_alloc(arena, length + 1);
    if (copy == NULL) return NULL;
    memcpy(copy, text, length);
    copy[length] = '\0';
    return copy;
}

char *gold_arena_strdup(GoldArena *arena, const char *text) { return gold_arena_strndup(arena, text, strlen(text)); }

void gold_arena_free(GoldArena *arena) {
    GoldArenaChunk *chunk = arena->head;
    while (chunk != NULL) {
        GoldArenaChunk *next = chunk->next;
        free(chunk);
        chunk = next;
    }
    arena->head = NULL;
}

/* ---- growable string ---- */

void gold_buf_init(GoldBuf *buf) {
    buf->data = NULL;
    buf->length = 0;
    buf->capacity = 0;
    buf->failed = false;
}

void gold_buf_free(GoldBuf *buf) {
    free(buf->data);
    gold_buf_init(buf);
}

const char *gold_buf_cstr(const GoldBuf *buf) { return buf->data != NULL ? buf->data : ""; }

static bool buf_reserve(GoldBuf *buf, size_t extra) {
    if (buf->failed) return false;
    size_t need = buf->length + extra + 1;
    if (need <= buf->capacity) return true;
    size_t capacity = buf->capacity < 64 ? 64 : buf->capacity;
    while (capacity < need) capacity *= 2;
    char *grown = realloc(buf->data, capacity);
    if (grown == NULL) {
        buf->failed = true;
        return false;
    }
    buf->data = grown;
    buf->capacity = capacity;
    return true;
}

void gold_buf_put(GoldBuf *buf, const char *text, size_t length) {
    if (!buf_reserve(buf, length)) return;
    memcpy(buf->data + buf->length, text, length);
    buf->length += length;
    buf->data[buf->length] = '\0';
}

void gold_buf_putc(GoldBuf *buf, char c) { gold_buf_put(buf, &c, 1); }

void gold_buf_puts(GoldBuf *buf, const char *text) { gold_buf_put(buf, text, strlen(text)); }

void gold_buf_pad(GoldBuf *buf, size_t count, char c) {
    if (!buf_reserve(buf, count)) return;
    memset(buf->data + buf->length, c, count);
    buf->length += count;
    buf->data[buf->length] = '\0';
}

void gold_buf_printf(GoldBuf *buf, const char *format, ...) {
    va_list args;
    va_start(args, format);
    va_list again;
    va_copy(again, args);
    int needed = vsnprintf(NULL, 0, format, args);
    va_end(args);
    if (needed >= 0 && buf_reserve(buf, (size_t)needed)) {
        vsnprintf(buf->data + buf->length, (size_t)needed + 1, format, again);
        buf->length += (size_t)needed;
    }
    va_end(again);
}

void gold_buf_put_utf16(GoldBuf *buf, const uint16_t *units, size_t count) {
    size_t i = 0;
    while (i < count) {
        uint32_t scalar = units[i++];
        if (scalar >= 0xD800 && scalar <= 0xDBFF && i < count && units[i] >= 0xDC00 && units[i] <= 0xDFFF) {
            scalar = 0x10000 + ((scalar - 0xD800) << 10) + (uint32_t)(units[i] - 0xDC00);
            i++;
        } else if (scalar >= 0xD800 && scalar <= 0xDFFF) {
            scalar = 0xFFFD;
        }
        char encoded[4];
        size_t n;
        if (scalar < 0x80) {
            encoded[0] = (char)scalar;
            n = 1;
        } else if (scalar < 0x800) {
            encoded[0] = (char)(0xC0 | (scalar >> 6));
            encoded[1] = (char)(0x80 | (scalar & 0x3F));
            n = 2;
        } else if (scalar < 0x10000) {
            encoded[0] = (char)(0xE0 | (scalar >> 12));
            encoded[1] = (char)(0x80 | ((scalar >> 6) & 0x3F));
            encoded[2] = (char)(0x80 | (scalar & 0x3F));
            n = 3;
        } else {
            encoded[0] = (char)(0xF0 | (scalar >> 18));
            encoded[1] = (char)(0x80 | ((scalar >> 12) & 0x3F));
            encoded[2] = (char)(0x80 | ((scalar >> 6) & 0x3F));
            encoded[3] = (char)(0x80 | (scalar & 0x3F));
            n = 4;
        }
        gold_buf_put(buf, encoded, n);
    }
}

/* ---- UTF-8 to UTF-16 ---- */

/* Decodes one scalar; returns the bytes used, or 0 for an invalid sequence (overlong, surrogate, too large, cut off). */
static size_t decode_utf8(const unsigned char *bytes, size_t length, uint32_t *scalar) {
    unsigned char first = bytes[0];
    size_t need;
    uint32_t value;
    uint32_t minimum;
    if (first < 0x80) {
        *scalar = first;
        return 1;
    } else if (first >= 0xC0 && first <= 0xDF) {
        need = 2;
        value = first & 0x1Fu;
        minimum = 0x80;
    } else if (first >= 0xE0 && first <= 0xEF) {
        need = 3;
        value = first & 0x0Fu;
        minimum = 0x800;
    } else if (first >= 0xF0 && first <= 0xF7) {
        need = 4;
        value = first & 0x07u;
        minimum = 0x10000;
    } else {
        return 0;
    }
    if (need > length) return 0;
    for (size_t i = 1; i < need; i++) {
        if ((bytes[i] & 0xC0u) != 0x80u) return 0;
        value = (value << 6) | (bytes[i] & 0x3Fu);
    }
    if (value < minimum || value > 0x10FFFF || (value >= 0xD800 && value <= 0xDFFF)) return 0;
    *scalar = value;
    return need;
}

size_t gold_utf8_to_utf16(const char *bytes, size_t length, uint16_t *out) {
    const unsigned char *in = (const unsigned char *)bytes;
    size_t i = 0, count = 0;
    while (i < length) {
        uint32_t scalar;
        size_t used = decode_utf8(in + i, length - i, &scalar);
        if (used == 0) {
            scalar = 0xFFFD;
            used = 1;
        }
        i += used;
        if (scalar >= 0x10000) {
            if (out) {
                out[count] = (uint16_t)(0xD800 + ((scalar - 0x10000) >> 10));
                out[count + 1] = (uint16_t)(0xDC00 + ((scalar - 0x10000) & 0x3FF));
            }
            count += 2;
        } else {
            if (out) out[count] = (uint16_t)scalar;
            count++;
        }
    }
    return count;
}

GoldError gold_text_from_utf8(GoldText *text, const char *bytes, size_t length) {
    size_t count = gold_utf8_to_utf16(bytes, length, NULL);
    uint16_t *units = malloc((count > 0 ? count : 1) * sizeof(uint16_t));
    if (units == NULL) return GOLD_ERROR_NO_MEMORY;
    gold_utf8_to_utf16(bytes, length, units);
    text->units = units;
    text->length = count;
    return GOLD_OK;
}

GoldError gold_text_from_bytes(GoldText *text, const unsigned char *bytes, size_t length) {
    if (length >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF) {
        return gold_text_from_utf8(text, (const char *)bytes + 3, length - 3);
    }
    if (length >= 2 && ((bytes[0] == 0xFF && bytes[1] == 0xFE) || (bytes[0] == 0xFE && bytes[1] == 0xFF))) {
        bool big = bytes[0] == 0xFE;
        size_t count = (length - 2) / 2;
        uint16_t *units = malloc((count > 0 ? count : 1) * sizeof(uint16_t));
        if (units == NULL) return GOLD_ERROR_NO_MEMORY;
        for (size_t i = 0; i < count; i++) {
            uint16_t a = bytes[2 + 2 * i], b = bytes[3 + 2 * i];
            units[i] = big ? (uint16_t)((a << 8) | b) : (uint16_t)((b << 8) | a);
        }
        text->units = units;
        text->length = count;
        return GOLD_OK;
    }
    return gold_text_from_utf8(text, (const char *)bytes, length);
}

GoldError gold_text_from_file(GoldText *text, const char *path) {
    FILE *file = fopen(path, "rb");
    if (file == NULL) return GOLD_ERROR_IO;
    size_t capacity = 4096, length = 0;
    unsigned char *bytes = malloc(capacity);
    if (bytes == NULL) {
        fclose(file);
        return GOLD_ERROR_NO_MEMORY;
    }
    for (;;) {
        if (length == capacity) {
            unsigned char *grown = realloc(bytes, capacity * 2);
            if (grown == NULL) {
                free(bytes);
                fclose(file);
                return GOLD_ERROR_NO_MEMORY;
            }
            bytes = grown;
            capacity *= 2;
        }
        size_t got = fread(bytes + length, 1, capacity - length, file);
        if (got == 0) break;
        length += got;
    }
    bool failed = ferror(file) != 0;
    fclose(file);
    GoldError error = failed ? GOLD_ERROR_IO : gold_text_from_bytes(text, bytes, length);
    free(bytes);
    return error;
}

void gold_text_free(GoldText *text) {
    free(text->units);
    text->units = NULL;
    text->length = 0;
}

void gold_trace_to_file(void *context, const char *line) {
    fputs(line, (FILE *)context);
    fputc('\n', (FILE *)context);
}
