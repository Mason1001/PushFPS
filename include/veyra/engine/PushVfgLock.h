#pragma once
// SPDX-License-Identifier: GPL-3.0-or-later
// Part of PushFPS. NVIDIA VFG at 2X on a card the chosen quality is too slow for.
//
// The engine runs such pairs with the next faster model, but about every two seconds, when its
// measurement of the chosen one had aged, it ran the chosen one again to look. On an RTX 3060 Ti with
// a 4K picture that is 36 ms on top of 15 to 19 of processing against 33 between two frames: the pair
// after it was late and FgCostSettling then turned every pair away, the faster model's too, for 2 to 8
// seconds: 60 frames a second fell to 30, 11 000 pairs in half an hour (log of 29 December 2026).
// A chosen model that has been measured and is far over the time there is stays out until something
// that decides its cost changes (reset) or the rest of the work gets that much lighter.
namespace veyra::engine {
class PushVfgLock {
    bool locked_ = false;
public:
    static constexpr double kLock = 1.15, kRelease = 1.0;
    static constexpr unsigned long long kMeasured = 2;
    void reset() { locked_ = false; }
    // Milliseconds; measured: how many steady pairs the chosen model has been timed on.
    bool update(double base, double chosen, double present, double interval, unsigned long long measured) {
        if (!(chosen > 0.0) || !(interval > 0.0) || measured < kMeasured) return locked_ = false;
        const double share = (base + chosen + present) / interval;
        return locked_ = share > (locked_ ? kRelease : kLock);
    }
    bool locked() const { return locked_; }
};
}
