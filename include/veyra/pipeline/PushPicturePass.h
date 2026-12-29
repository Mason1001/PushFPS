#pragma once
// SPDX-License-Identifier: GPL-3.0-or-later
// Part of PushFPS. The graphics half of pipeline/PushPicture.h.
#include "veyra/pipeline/GpuPassUtils.h"
#include "veyra/pipeline/PushPicture.h"

namespace veyra::pipeline {
class PushPicturePass {
public:
    // `target` is the RGBA16F picture (linear, 1 = SDR white); it is read and written again in place and
    // is left in the unordered access state. `reset`: the frame does not follow the one before.
    bool run(ID3D12GraphicsCommandList* list, StateTracker& tracker, ID3D12Resource* target,
             const picture::Settings& settings, bool reset);
    void close();
private:
    bool prepare(ID3D12Device* device, ID3D12Resource* target);
    bool views(ID3D12Device* device);
    ComputePass low_, motion_, clean_, main_;
    ComPtr<ID3D12Resource> half_, halfBefore_, moved_, movedBefore_, lowA_, lowB_, state_, picture_[2];
    ID3D12Resource* target_ = nullptr;
    uint32_t width_ = 0, height_ = 0, lowWidth_ = 0, lowHeight_ = 0;
    unsigned current_ = 0;
    bool history_ = false, failed_ = false;
};
}
