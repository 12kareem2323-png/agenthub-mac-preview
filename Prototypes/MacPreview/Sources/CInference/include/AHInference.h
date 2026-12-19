#ifndef AH_INFERENCE_H
#define AH_INFERENCE_H
#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct AHWork AHWork;
AHWork * ah_new(void);
void ah_cancel(AHWork *);
void ah_release(AHWork *);
bool ah_available(void);
uint64_t ah_headroom(void);
bool ah_pressure_ok(void);
uint64_t ah_peak_growth(const AHWork *);

// Borrow a verified, read-only descriptor. The caller owns it throughout the call.
// Return a positive byte count, or a negative error. No file path or network API.
enum { AH_UNAVAILABLE = -1, AH_CANCELLED = -2, AH_CAP = -3, AH_TIMEOUT = -4,
       AH_INPUT = -5, AH_LOAD = -6, AH_DECODE = -7, AH_LIMIT = -8, AH_BUSY = -9 };
int32_t ah_generate(AHWork *, int fd, const char *prompt, int32_t bytes, int32_t tokens,
                    int32_t threads, uint64_t growth_limit, int32_t seconds,
                    char *out, int32_t capacity);

#ifdef __cplusplus
}
#endif
#endif
