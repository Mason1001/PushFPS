// SPDX-License-Identifier: GPL-3.0-or-later
#include "veyra/engine/PushVfgLock.h"
#include "veyra/engine/FgRecoveryBudget.h"
#include <cstdio>
using namespace veyra::engine;
static int bad = 0;
static void check(bool ok, const char* what) { if (!ok) { ++bad; std::printf("FAIL %s\n", what); } }
// A minute of 30 FPS pairs on the reported card: the chosen model takes 36 ms, the faster one 7, the rest 17.
// Counts pairs that got no generated frame, by the engine's two rules that turned them away.
static int lost(bool withLock) {
    FgCostSettling settling;
    PushVfgLock lock;
    int skipped = 0;
    long long lastChosen = -1000000000;
    unsigned long long measured = 0;
    double late = 0;
    for (int i = 0; i < 1800; ++i) {
        const long long now = 10000000000LL + i * 333333LL;
        const bool locked = withLock && lock.update(17, measured ? 36 : 0, 0.5, 33.33, measured);
        const bool stale = now - lastChosen >= 20000000;   // its measurement aged out: it looks affordable
        bool chosen = false, fast = false;
        if (late > 10) { }                                  // still busy with the pair before
        else if (locked) fast = true;
        else if (settling.holding(now)) { }
        else if (stale || now - lastChosen < 1500000 * 2) chosen = stale || i % 2 == 0;
        else fast = true;
        if (!chosen && !fast) ++skipped;
        late = std::max(0.0, late + (chosen ? 53.5 : fast ? 24.5 : 17.5) - 33.33);
        settling.observe(!chosen && !fast, chosen, now);
        if (chosen) { lastChosen = now; ++measured; }
    }
    return skipped;
}
int main() {
    PushVfgLock l;
    check(!l.update(17, 0, .5, 33.3, 5), "nothing measured, nothing locked");
    check(!l.update(17, 36, .5, 33.3, 1), "one measurement is not enough");
    check(l.update(17, 36, .5, 33.3, 2), "far too slow is locked out");
    check(l.update(17, 17, .5, 33.3, 3), "stays out until it fits");
    check(!l.update(12, 17, .5, 33.3, 3), "comes back when it fits");
    check(!l.update(15, 20, .5, 33.3, 9), "just over is left to the engine's own rules");
    check(!l.update(15, 7, .5, 33.3, 9), "a model that fits is never locked");
    const int before = lost(false), after = lost(true);
    std::printf("INFO a minute: pairs without a generated frame %d -> %d of 1800\n", before, after);
    check(before > 200 && after < 20, "no more seconds at the game's own frame rate");
    std::printf("%s\n", bad ? "FAILED" : "OK");
    return bad != 0;
}
