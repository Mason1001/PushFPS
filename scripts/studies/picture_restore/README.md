# The picture restoration's measurements

`train.py` fits the 48 filters of `shaders/PushPictureFilters.hlsli` on game pictures (none are in the
repository: put 4K PNGs in the folder `lib.py` reads), `measure.py` runs the shipped shaders on a software
Vulkan card (dxc `-spirv`, `vk.py`, `gpu.py`) against pictures the fit never saw, `chroma.py` compares ways to
place colour, `steady.py` measures flicker and movement.

29 December 2026, four pictures kept out of the fit, brought down and up again by 0.7 to 0.9 with noise and
4:2:0 colour: luma +1.3 to +2.3 dB (an ordinary sharpening +0.1 to +2.0), colour +1.1 to +3.0 dB where there is
colour (one picture with hardly any lost 0.9 dB at 55 dB). `stable` at full: flicker of a still noisy picture
1.69 -> 0.59 of 255, and never further from the truth at 0.5, 2 and 12 pixels a frame. Not measured on a real
graphics card.
