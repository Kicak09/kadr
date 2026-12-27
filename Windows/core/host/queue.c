// Swift hands every task to these hooks. They wait here until the window comes back, so nothing ever blocks.
#include "host.h"
#include <stdlib.h>
#include <stdbool.h>

#define SWIFTCALL __attribute__((swiftcall))
typedef struct { void *identity; void *implementation; } Executor;
SWIFTCALL void swift_job_run(void *job, Executor executor);
SWIFTCALL Executor swift_task_getMainExecutor(void);
double kadr_now(void);

extern void *swift_task_enqueueGlobal_hook;
extern void *swift_task_enqueueGlobalWithDelay_hook;
extern void *swift_task_enqueueGlobalWithDeadline_hook;
extern void *swift_task_enqueueMainExecutor_hook;

typedef struct Entry { void *job; bool isMain; double due; struct Entry *next; } Entry;
static Entry *first, *last, *later;
static bool isRunning, isAsked;

static void wake(double delay) { if (!isRunning && !isAsked) { isAsked = delay <= 0; kadr_js_wake(delay); } }

static void add(void *job, bool isMain) {
    Entry *entry = malloc(sizeof(Entry));
    *entry = (Entry){ job, isMain, 0, 0 };
    if (last) { last->next = entry; } else { first = entry; }
    last = entry;
    wake(0);
}

static void addLater(void *job, double delay) {
    Entry *entry = malloc(sizeof(Entry));
    *entry = (Entry){ job, false, kadr_now() + delay, 0 };
    Entry **place = &later;
    while (*place && (*place)->due <= entry->due) { place = &(*place)->next; }
    entry->next = *place;
    *place = entry;
    if (!isRunning) { kadr_js_wake(delay); }
}

SWIFTCALL static void onGlobal(void *job, void *original) { add(job, false); }
SWIFTCALL static void onMain(void *job, void *original) { add(job, true); }
SWIFTCALL static void onDelay(uint64_t nanoseconds, void *job, void *original) { addLater(job, (double)nanoseconds / 1e6); }
SWIFTCALL static void onDeadline(long long seconds, long long nanoseconds, long long toleranceSeconds, long long toleranceNanoseconds, int clock, void *job, void *original) {
    double due = (double)seconds * 1e3 + (double)nanoseconds / 1e6;
    addLater(job, due > kadr_now() ? due - kadr_now() : 0);
}

void kadr_install_queue(void) {
    swift_task_enqueueGlobal_hook = (void *)onGlobal;
    swift_task_enqueueGlobalWithDelay_hook = (void *)onDelay;
    swift_task_enqueueGlobalWithDeadline_hook = (void *)onDeadline;
    swift_task_enqueueMainExecutor_hook = (void *)onMain;
}

double kadr_run_tasks(double budget) {
    isRunning = true;
    isAsked = false;
    double end = kadr_now() + budget;
    while (true) {
        while (later && later->due <= kadr_now()) {
            Entry *entry = later;
            later = entry->next;
            entry->next = 0;
            if (last) { last->next = entry; } else { first = entry; }
            last = entry;
        }
        Entry *entry = first;
        if (!entry || kadr_now() > end) { break; }
        first = entry->next;
        if (!first) { last = 0; }
        void *job = entry->job;
        bool isMain = entry->isMain;
        free(entry);
        swift_job_run(job, isMain ? swift_task_getMainExecutor() : (Executor){ 0, 0 });
    }
    isRunning = false;
    if (first) { return 0; }
    if (!later) { return -1; }
    double wait = later->due - kadr_now();
    return wait > 0 ? wait : 0;
}
