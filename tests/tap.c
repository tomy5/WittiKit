#include "../src/trackpad/Tap.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
    Tap tap = {0};
    Finger p[] = {{1,.2,.5},{2,.3,.5},{3,.4,.5},{4,.5,.5}};
    #define frame(t,n) updateTap(&tap,t,p,n)
    assert(!frame(0,1) && !frame(.04,3) && !frame(.09,2));
    assert(frame(.12,0) && !frame(.13,0));
    for (int n = 1; n <= 4; ++n) {
        assert(!frame(0,n));
        assert(frame(.1,0) == (n == 3));
    }
    assert(!frame(0,3) && !frame(.4,0));
    assert(!frame(0,2) && !frame(.16,3) && !frame(.2,0));
    assert(!frame(0,3) && !frame(.02,4) && !frame(.08,3) && !frame(.1,0));
    assert(!frame(0,3));
    p[1].x += .08;
    assert(!frame(.04,3) && !frame(.1,0));
    assert(!frame(0,3));
    p[1].id = 5;
    assert(!frame(.05,3) && !frame(.1,0));
    puts("Tap tests passed");
}
