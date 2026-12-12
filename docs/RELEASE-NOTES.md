# ACHORD v0.1.0 — initial public release

ACHORD is Anton Kryzhan's independent stereo VST3 processor and a practical demonstration of the [DLM programming language](https://github.com/AntonKryzhan/DLM).

- Native DLM DSP and brushed-metal five-tab editor, with a thin C VST3/Win32 adapter.
- 2x–64x reconstruction, BlockDSP, SIMD FIR, DAC coloration and three-band valve modeling.
- Binaural Soundstage, output level matching, lookahead peak limiter and offline harmonic analysis.
- All 54 factory settings initialized from the author's Default preset (64x reconstruction, Fast Tubes 16x, three-band valves, Soundstage on).
- Single self-contained Windows x64 VST3 module in a standard bundle; original VST3 class IDs and `.chordpreset` compatibility preserved.

## Downloads

The **Setup.exe** installs the universal Windows x64 VST3. The ZIP assets provide the same bundle for manual installation, including an optional CPU-specific x86-64-v3 build for compatible AVX2/FMA/BMI CPUs. Close the host before upgrading. No DLM SDK is required to run the plugin. The installer is not a standalone audio player.

The release workflow verifies the Windows build, native editor open/reopen, the VST3 ABI and all factory preset parameters before publication. This is not a certification by Steinberg; high oversampling remains CPU/host dependent. Windows binaries are not code-signed. See the project README for compilation and compatibility details.
