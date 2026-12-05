/* Internal: formatted trace lines. */
#ifndef GOLD_TRACE_H
#define GOLD_TRACE_H

#include <stdio.h>

#include "gold.h"

static inline void gold_trace_line(const GoldTrace *trace, const char *line) {
    if (trace->write != NULL) trace->write(trace->context, line);
}

#define GOLD_TRACE(trace, ...)                                                                                        \
    do {                                                                                                              \
        if ((trace)->write != NULL) {                                                                                 \
            char gold_trace_small[512];                                                                               \
            int gold_trace_n = snprintf(gold_trace_small, sizeof gold_trace_small, __VA_ARGS__);                      \
            if (gold_trace_n >= 0 && (size_t)gold_trace_n < sizeof gold_trace_small) {                                \
                (trace)->write((trace)->context, gold_trace_small);                                                   \
            } else if (gold_trace_n >= 0) {                                                                           \
                char *gold_trace_big = malloc((size_t)gold_trace_n + 1);                                              \
                if (gold_trace_big != NULL) {                                                                         \
                    snprintf(gold_trace_big, (size_t)gold_trace_n + 1, __VA_ARGS__);                                  \
                    (trace)->write((trace)->context, gold_trace_big);                                                 \
                    free(gold_trace_big);                                                                             \
                }                                                                                                     \
            }                                                                                                         \
        }                                                                                                             \
    } while (0)

#endif
