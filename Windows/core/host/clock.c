#include <time.h>
/// Milliseconds of the clock that Swift uses for its deadlines
double kadr_now(void) {
    struct timespec time;
    clock_gettime(CLOCK_MONOTONIC, &time);
    return (double)time.tv_sec * 1e3 + (double)time.tv_nsec / 1e6;
}
