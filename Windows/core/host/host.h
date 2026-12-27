// What the window gives to the shared code, and the queue of its tasks. There is one thread.
#ifndef KADR_HOST_H
#define KADR_HOST_H
#include <stdint.h>
#include "ShaderTypes.h"

#define KADR_IMPORT(name) __attribute__((import_module("kadr"), import_name(name)))

/// A question that is answered later with `kadr_resume`.
KADR_IMPORT("ask") void kadr_js_ask(int32_t number, const void *_Nonnull text, int32_t length);
/// Wakes the queue of tasks after some milliseconds.
KADR_IMPORT("wake") void kadr_js_wake(double milliseconds);
KADR_IMPORT("log") void kadr_js_log(const void *_Nonnull text, int32_t length);
/// Width of a text at 100 pixels; the font is a CSS description without its size.
KADR_IMPORT("measure") double kadr_js_measure(const void *_Nonnull font, int32_t fontLength, const void *_Nonnull text, int32_t length);
/// Draws a list of commands and writes premultiplied BGRA to the target. -> 0 when a picture in it is not there yet
KADR_IMPORT("draw") int32_t kadr_js_draw(const double *_Nonnull words, int32_t count, const void *_Nonnull texts, int32_t length, int32_t width, int32_t height, void *_Nonnull target);
/// Opens a picture file. -> 1 = its size is in the target, 0 = it is being read, -1 = it cannot be read
KADR_IMPORT("picture") int32_t kadr_js_picture(const void *_Nonnull key, int32_t keyLength, const void *_Nullable data, int32_t length, int32_t limit, int32_t isAhead, int32_t *_Nonnull size);
/// Premultiplied BGRA of an open picture
KADR_IMPORT("pixels") void kadr_js_pixels(const void *_Nonnull key, int32_t keyLength, void *_Nonnull target);

/// Pixels of the shared code under a name; no pixels = forget them
KADR_IMPORT("keep") void kadr_js_keep(const void *_Nonnull key, int32_t keyLength, const void *_Nullable pixels, int32_t width, int32_t height);

/// Runs what is waiting. -> milliseconds until something is due, negative when nothing waits
double kadr_run_tasks(double now);
void kadr_install_queue(void);
#endif
