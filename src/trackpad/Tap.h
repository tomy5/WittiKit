#pragma once
#include <stdbool.h>
#include <math.h>

typedef struct { int id; float x, y; } Finger;
typedef struct {
    double start;
    Finger origin[3];
    int seen;
    bool three, rejected;
} Tap;

// Positions are fractions of the trackpad width and height.
static bool updateTap(Tap *tap, double time, const Finger *points, int count) {
    if (!tap->seen && !tap->rejected) tap->start = time;
    double age = time - tap->start;
    if (age < 0 || age > 0.25 || count > 3) tap->rejected = true;
    if (!count) {
        bool click = tap->three && !tap->rejected;
        *tap = (Tap){0};
        return click;
    }
    if (tap->rejected) return false;
    for (int i = 0; i < count; ++i) {
        Finger p = points[i];
        int j = 0;
        while (j < tap->seen && tap->origin[j].id != p.id) ++j;
        if (j == tap->seen) {
            if (j == 3 || age > 0.12) {
                tap->rejected = true;
                return false;
            }
            tap->origin[tap->seen++] = p;
        }
        if (hypotf(p.x - tap->origin[j].x, p.y - tap->origin[j].y) > 0.045f)
            tap->rejected = true;
    }
    if (count == 3 && tap->seen == 3) tap->three = true;
    return false;
}
