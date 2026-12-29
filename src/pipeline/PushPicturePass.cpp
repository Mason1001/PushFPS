// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 DosukaSOL and the PushFPS contributors. Part of PushFPS, a modified version of Veyra.
#include "veyra/pipeline/PushPicturePass.h"
#include <bit>

namespace veyra::pipeline {
namespace {
constexpr DXGI_FORMAT kPicture = DXGI_FORMAT_R16G16B16A16_FLOAT;
constexpr DXGI_FORMAT kStatistics = DXGI_FORMAT_R32G32B32A32_FLOAT;   // a mean square needs the bits
constexpr UINT kConstants = 32;
// Heap places. low_: a source at every even place, its two targets after it (3 a set). clean_: 4 + 1 a set.
constexpr UINT kLowSets = 5, kLowStep = 3, kCleanStep = 5, kMainStep = 5;
enum LowSet : UINT { TargetToHalf, HalfToState, HalfToA, AToB, BToA };
}

bool PushPicturePass::prepare(ID3D12Device* device, ID3D12Resource* target)
{
    const auto desc = target->GetDesc();
    if (target == target_ && half_ && uint32_t(desc.Width) == width_ && desc.Height == height_) return true;
    close();
    if (desc.Format != kPicture) return false;
    width_ = uint32_t(desc.Width);
    height_ = desc.Height;
    lowWidth_ = (width_ + 15) / 16;
    lowHeight_ = (height_ + 15) / 16;
    half_ = makeTexture(device, (width_ + 1) / 2, (height_ + 1) / 2, kPicture, true);
    halfBefore_ = makeTexture(device, (width_ + 1) / 2, (height_ + 1) / 2, kPicture, true);
    moved_ = makeTexture(device, lowWidth_, lowHeight_, kStatistics, true);
    movedBefore_ = makeTexture(device, lowWidth_, lowHeight_, kStatistics, true);
    lowA_ = makeTexture(device, lowWidth_, lowHeight_, kStatistics, true);
    lowB_ = makeTexture(device, lowWidth_, lowHeight_, kStatistics, true);
    state_ = makeTexture(device, 8, 1, DXGI_FORMAT_R32_FLOAT, true);
    for (auto& p : picture_) p = makeTexture(device, width_, height_, kPicture, true);
    if (!half_ || !halfBefore_ || !moved_ || !movedBefore_ || !lowA_ || !lowB_ || !state_ || !picture_[0] || !picture_[1]) { close(); return false; }
    std::vector<uint8_t> cs;
    if (!low_.loadShader("PushPictureLow.dxil", cs) || !low_.create(device, cs, kLowSets * kLowStep, 1, 2, kConstants) ||
        !motion_.loadShader("PushPictureMotion.dxil", cs) || !motion_.create(device, cs, 4, 3, 1, kConstants) ||
        !clean_.loadShader("PushPictureClean.dxil", cs) || !clean_.create(device, cs, 2 * kCleanStep, 4, 1, kConstants) ||
        !main_.loadShader("PushPicture.dxil", cs) || !main_.create(device, cs, 2 * kMainStep, 4, 1, kConstants)) { close(); return false; }
    target_ = target;
    if (!views(device)) { close(); return false; }
    veyra::log::info("push-picture", std::format("created {}x{} low={}x{}", width_, height_, lowWidth_, lowHeight_));
    return true;
}

bool PushPicturePass::views(ID3D12Device* device)
{
    // SRVs through a non-visible staging heap (GpuPassUtils.h driver note); UAVs direct, as elsewhere.
    DescriptorStager stager;
    if (!stager.initialize(device, 32)) return false;
    auto srv = [&](ID3D12Resource* r, DXGI_FORMAT format, ID3D12DescriptorHeap* heap, UINT slot) {
        D3D12_SHADER_RESOURCE_VIEW_DESC d{};
        d.Format = format;
        d.ViewDimension = D3D12_SRV_DIMENSION_TEXTURE2D;
        d.Shader4ComponentMapping = D3D12_DEFAULT_SHADER_4_COMPONENT_MAPPING;
        d.Texture2D.MipLevels = 1;
        stager.stageSrv(r, &d, heap, slot);
    };
    auto lowSet = [&](UINT set, ID3D12Resource* from, DXGI_FORMAT fromFormat, ID3D12Resource* to, DXGI_FORMAT toFormat) {
        srv(from, fromFormat, low_.heap.Get(), set * kLowStep);
        makeUav(device, to, toFormat, cpuHandleOf(low_, set * kLowStep + 1));
        makeUav(device, state_.Get(), DXGI_FORMAT_R32_FLOAT, cpuHandleOf(low_, set * kLowStep + 2));
    };
    lowSet(TargetToHalf, target_, kPicture, half_.Get(), kPicture);
    lowSet(HalfToState, half_.Get(), kPicture, lowB_.Get(), kStatistics);
    lowSet(HalfToA, half_.Get(), kPicture, lowA_.Get(), kStatistics);
    lowSet(AToB, lowA_.Get(), kStatistics, lowB_.Get(), kStatistics);
    lowSet(BToA, lowB_.Get(), kStatistics, lowA_.Get(), kStatistics);
    srv(half_.Get(), kPicture, motion_.heap.Get(), 0);
    srv(halfBefore_.Get(), kPicture, motion_.heap.Get(), 1);
    srv(movedBefore_.Get(), kStatistics, motion_.heap.Get(), 2);
    makeUav(device, moved_.Get(), kStatistics, cpuHandleOf(motion_, 3));
    for (UINT now = 0; now < 2; ++now) {
        const UINT c = now * kCleanStep, m = now * kMainStep;
        srv(target_, kPicture, clean_.heap.Get(), c);
        srv(half_.Get(), kPicture, clean_.heap.Get(), c + 1);
        srv(picture_[1 - now].Get(), kPicture, clean_.heap.Get(), c + 2);
        srv(moved_.Get(), kStatistics, clean_.heap.Get(), c + 3);
        makeUav(device, picture_[now].Get(), kPicture, cpuHandleOf(clean_, c + 4));
        srv(picture_[now].Get(), kPicture, main_.heap.Get(), m);
        srv(half_.Get(), kPicture, main_.heap.Get(), m + 1);
        srv(lowB_.Get(), kStatistics, main_.heap.Get(), m + 2);
        srv(state_.Get(), DXGI_FORMAT_R32_FLOAT, main_.heap.Get(), m + 3);
        makeUav(device, target_, kPicture, cpuHandleOf(main_, m + 4));
    }
    return true;
}

bool PushPicturePass::run(ID3D12GraphicsCommandList* list, StateTracker& tracker, ID3D12Resource* target,
                          const picture::Settings& settings, bool reset)
{
    if (!list || !target || failed_ || !settings.any()) { history_ = false; return true; }
    ComPtr<ID3D12Device> device;
    if (FAILED(list->GetDevice(IID_PPV_ARGS(&device))) || !prepare(device.Get(), target)) {
        failed_ = true;
        veyra::log::error("push-picture", "the picture pass is not available; the picture goes on without it");
        return false;
    }
    if (reset) history_ = false;
    using namespace picture;
    const Look look = lookOf(settings);
    const auto& v = settings.value;
    float c[kConstants]{};
    auto constants = [&](uint32_t stage) {
        c[0] = std::bit_cast<float>(width_); c[1] = std::bit_cast<float>(height_);
        c[2] = std::bit_cast<float>(lowWidth_); c[3] = std::bit_cast<float>(lowHeight_);
        c[4] = std::bit_cast<float>(stage); c[5] = std::bit_cast<float>(uint32_t(history_ ? 1 : 0));
        c[6] = v[Deblur]; c[7] = v[ChromaFix]; c[8] = v[FarHaze]; c[9] = v[Clean]; c[10] = v[Stable]; c[11] = v[Light];
        c[12] = v[SmartColour]; c[13] = v[AutoWhite]; c[14] = v[Oled]; c[15] = v[Warmth];
        c[16] = look.contrast; c[17] = look.colour; c[18] = look.shadowCb; c[19] = look.shadowCr;
        c[20] = look.lightCb; c[21] = look.lightCr; c[22] = settings.follow ? 1.0f : 0.0f;
        c[23] = v[Ripple]; c[24] = v[Pinks]; c[25] = v[Reds]; c[26] = v[Oranges]; c[27] = v[Yellows];
        c[28] = v[Greens]; c[29] = v[Blues]; c[30] = v[Temperature];
        return c;
    };
    constexpr auto kRead = D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE;
    constexpr auto kWrite = D3D12_RESOURCE_STATE_UNORDERED_ACCESS;
    auto low = [&](uint32_t stage, UINT set, ID3D12Resource* from, ID3D12Resource* to, UINT w, UINT h) {
        tracker.queueTransition(list, from, kRead);
        tracker.queueUavAccess(list, to);
        tracker.flushBarriers(list);
        low_.bind(list, constants(stage), gpuHandleOf(low_, set * kLowStep).ptr, gpuHandleOf(low_, set * kLowStep + 1).ptr);
        list->Dispatch((w + 7) / 8, (h + 7) / 8, 1);
    };
    low(0, TargetToHalf, target, half_.Get(), (width_ + 1) / 2, (height_ + 1) / 2);
    if (v[AutoWhite] > 0.0f || settings.follow) low(7, HalfToState, half_.Get(), state_.Get(), 1, 1);
    if (v[Light] > 0.0f || v[FarHaze] > 0.0f) {
        low(1, HalfToA, half_.Get(), lowA_.Get(), lowWidth_, lowHeight_);
        low(2, AToB, lowA_.Get(), lowB_.Get(), lowWidth_, lowHeight_);
        low(3, BToA, lowB_.Get(), lowA_.Get(), lowWidth_, lowHeight_);
        low(4, AToB, lowA_.Get(), lowB_.Get(), lowWidth_, lowHeight_);
        low(5, BToA, lowB_.Get(), lowA_.Get(), lowWidth_, lowHeight_);
        low(6, AToB, lowA_.Get(), lowB_.Get(), lowWidth_, lowHeight_);
    }
    const bool steady = v[Stable] > 0.0f;
    if (steady) {
        tracker.queueTransition(list, half_.Get(), kRead);
        tracker.queueTransition(list, halfBefore_.Get(), kRead);
        tracker.queueTransition(list, movedBefore_.Get(), kRead);
        tracker.queueUavAccess(list, moved_.Get());
        tracker.flushBarriers(list);
        motion_.bind(list, constants(0), gpuHandleOf(motion_, 0).ptr, gpuHandleOf(motion_, 3).ptr);
        list->Dispatch((lowWidth_ + 7) / 8, (lowHeight_ + 7) / 8, 1);
    }
    ID3D12Resource* now = picture_[current_].Get();
    ID3D12Resource* before = picture_[1 - current_].Get();
    tracker.queueTransition(list, target, kRead);
    tracker.queueTransition(list, half_.Get(), kRead);
    tracker.queueTransition(list, before, kRead);
    tracker.queueTransition(list, moved_.Get(), kRead);
    tracker.queueTransition(list, now, kWrite);
    tracker.flushBarriers(list);
    clean_.bind(list, constants(0), gpuHandleOf(clean_, current_ * kCleanStep).ptr, gpuHandleOf(clean_, current_ * kCleanStep + 4).ptr);
    list->Dispatch((width_ + 7) / 8, (height_ + 7) / 8, 1);
    tracker.queueTransition(list, now, kRead);
    tracker.queueTransition(list, lowB_.Get(), kRead);
    tracker.queueTransition(list, state_.Get(), kRead);
    tracker.queueTransition(list, target, kWrite);
    tracker.flushBarriers(list);
    main_.bind(list, constants(0), gpuHandleOf(main_, current_ * kMainStep).ptr, gpuHandleOf(main_, current_ * kMainStep + 4).ptr);
    list->Dispatch((width_ + 7) / 8, (height_ + 7) / 8, 1);
    tracker.uavBarrier(list, target);
    if (steady) {
        // What the next frame's motion is looked for in.
        tracker.queueTransition(list, half_.Get(), D3D12_RESOURCE_STATE_COPY_SOURCE);
        tracker.queueTransition(list, moved_.Get(), D3D12_RESOURCE_STATE_COPY_SOURCE);
        tracker.queueTransition(list, halfBefore_.Get(), D3D12_RESOURCE_STATE_COPY_DEST);
        tracker.queueTransition(list, movedBefore_.Get(), D3D12_RESOURCE_STATE_COPY_DEST);
        tracker.flushBarriers(list);
        list->CopyResource(halfBefore_.Get(), half_.Get());
        list->CopyResource(movedBefore_.Get(), moved_.Get());
    }
    current_ = 1 - current_;
    history_ = steady;   // switched on again, it starts afresh
    return true;
}

void PushPicturePass::close()
{
    low_ = {}; motion_ = {}; clean_ = {}; main_ = {};
    half_.Reset(); halfBefore_.Reset(); moved_.Reset(); movedBefore_.Reset(); lowA_.Reset(); lowB_.Reset(); state_.Reset();
    for (auto& p : picture_) p.Reset();
    target_ = nullptr;
    width_ = height_ = lowWidth_ = lowHeight_ = 0;
    current_ = 0;
    history_ = failed_ = false;
}
}
