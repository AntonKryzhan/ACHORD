<div align="center">

# ACHORD

**Hardware-inspired digital audio reconstruction · Native DLM · Stereo VST3**

[![Language](https://img.shields.io/badge/Language-DLM-168dba?style=flat-square)](https://github.com/AntonKryzhan/DLM)
![Format](https://img.shields.io/badge/Format-VST3%20x64-444d56?style=flat-square)
![DSP](https://img.shields.io/badge/DSP-2%C3%97--64%C3%97%20oversampling-168dba?style=flat-square)
![Version](https://img.shields.io/badge/Version-0.1.7-444d56?style=flat-square)

[Downloads](https://github.com/AntonKryzhan/ACHORD/releases) · [DLM compiler](https://github.com/AntonKryzhan/DLM) · [Build from source](#build-on-windows) · [Русский](README-RU.md)

<img src="docs/screenshots/main.png" alt="ACHORD main screen with the factory preset, native DLM renderer" width="900">

*Actual ACHORD editor rendered from the source with the factory settings.*

</div>

## What is ACHORD?

ACHORD is an independent stereo VST3 audio effect created by **[Anton Kryzhan](https://github.com/AntonKryzhan)**. It is designed for music playback, headphone listening and creative audio processing: shaping digital reconstruction, adding controlled DAC/valve coloration and expanding the perceived soundstage. On the brushed aluminium panels, each of the 24 knobs and 9 faders has a fixed hue inspired by the Hugo 2 LED palette. The scale and the glow around it brighten as the value rises.

The project is also a practical example of the **[DLM programming language](https://github.com/AntonKryzhan/DLM)**. Its DSP and complete editor are written in DLM. The small C adapter implements the host-facing VST3 and Win32 interfaces and the native software scene cache; it does not implement the audio algorithms. No JUCE or separately installed C++ runtime is required by the Windows plugin. DLM's native backend generates C and GCC compiles and links the resulting module.

ACHORD is a software effect, not a physical DAC, circuit-level hardware emulator or an official Chord Electronics product. The hardware references describe design inspiration, not measured hardware equivalence or affiliation.

## Five integrated pages

| 3-BAND — independent valve processing | COLOR — creative reconstruction |
| :---: | :---: |
| <img src="docs/screenshots/3-band.png" alt="Three-band valve controls and crossovers" width="460"> | <img src="docs/screenshots/color.png" alt="Reconstruction and DAC voicing controls" width="460"> |
| **SOUNDSTAGE — spatial processing** | **OUTPUT — level, limiter and analysis** |
| <img src="docs/screenshots/soundstage.png" alt="Binaural soundstage controls" width="460"> | <img src="docs/screenshots/output.png" alt="Output stage, presets and harmonic analyzer" width="460"> |

### Processing capabilities

| Area | Features |
| --- | --- |
| **Reconstruction** | 2×, 4×, 8×, 16×, 32× and 64× oversampling; polyphase FIR; linear/minimum/hybrid phase voicing; adaptive folded linear path where applicable. |
| **DAC voicing** | Pulse Array models, multibit/R-2R and sigma-delta-inspired modes, element mismatch, dithering and 5th/11th-order noise shaping. |
| **Valve modeling** | Six Koren-derived valve models: 12AX7, 12AU7, 6DJ8, 6L6, 6550 and KT88. Drive, bias, sag, wet mix; single-ended and balanced push-pull; independently adjustable low, mid and high bands. |
| **Soundstage** | Adaptive stereo width, synthetic ear delays, directional reflections and a finite diffuse field. Detail follows attacks, quiet overtones and phrase dynamics. Center Focus protects stable central sources. |
| **Output** | Dry/wet, gain, automatic level matching, four-phase interpolated peak estimator and lookahead limiting; offline valve harmonic analysis (H2–H10, THD). |
| **Stereo VU meters** | MAIN → TONE shows the final left and right output levels after gain and limiting. The meters track the audio in 5 ms steps so short accents survive large host buffers. The illuminated scales use 0 VU = −14 dBFS RMS. |
| **Host integration** | Stereo F32 VST3 input/output with F64 internal computation, 54 automation parameters, 173-sample reported latency and compatible binary/XML preset state. |

## Factory sound — Default

A new plugin instance starts with the author's [Default preset](presets/default.chordpreset). All 54 parameter defaults (including historical profile/custom-taps metadata retained for state compatibility) are compiled into the VST3 parameter table; loading the preset file at startup is not required.

| Setting | Factory value |
| --- | --- |
| Oversampling / valves | 64× / Fast Tubes 8× |
| Reconstruction | Hybrid / Warm |
| DAC | 10-cell Array 11th, 25% element mismatch |
| Low / Mid / High valve | 12AX7 SE / 12AX7 Push-Pull / 6L6 Push-Pull |
| Crossovers | 408.223 Hz / 6467.147 Hz |
| Soundstage | Live · On, Amount 50%, Width 60%, Depth 70%, Detail 100%, Center Focus 50% |
| Output | −7.6 dB; automatic level match and limiter enabled, ceiling −1 dB |

Use **OUTPUT → Reset to default** to restore all 54 factory settings, including the Live Soundstage values. This only changes the current instance. Saved preset files stay intact.

For a more spacious headphone presentation, load [Soundstage Wide](presets/soundstage-wide.chordpreset) from OUTPUT. It keeps all non-spatial settings at their factory values. Width moves from narrow to wide. Depth shifts the balance towards later reflections. Detail changes the contrast of attacks and decays in the stereo field. Set Amount to zero to compare with the original signal at this stage.

The original [Rock preset](presets/rock.chordpreset) remains available as an optional preset. Existing host states override factory defaults. Older incomplete states retain their historical missing-field defaults. The original VST3 class IDs, parameter IDs, and `.chordpreset` XML format are intentionally retained. Remove the former CHORD-like LIVE build from the host's scan paths before rescanning ACHORD; keeping two modules with the same class IDs may produce a duplicate or cached name.

## Download and install (Windows)

Open [GitHub Releases](https://github.com/AntonKryzhan/ACHORD/releases) and select the asset matching your system. The first release is prepared by the repository's [Windows release workflow](.github/workflows/release.yml); assets become available only after the build and smoke tests pass.

| Release asset | Use |
| --- | --- |
| `ACHORD-v0.1.7-windows-x86_64-Setup.exe` | Universal Windows x64 installer. Recommended for most users. |
| `ACHORD-v0.1.7-windows-x86_64.zip` | Universal portable VST3 bundle. |
| `ACHORD-v0.1.7-windows-x86_64-avx2.zip` | CPU-specific x86-64-v3 bundle (AVX2, FMA, BMI and other v3 features required). |
| `SHA256SUMS-v0.1.7.txt` | SHA-256 integrity verification of the three assets. |

The `.exe` is an **installer**, not a standalone player. It installs the universal plugin into `C:\Program Files\Common Files\VST3\ACHORD.vst3`. For a portable ZIP, extract the complete `ACHORD.vst3` folder into your host's VST3 directory, retaining its structure:

```text
ACHORD.vst3/
└── Contents/
    └── x86_64-win/
        └── ACHORD.vst3
```

Close the audio host before installing/upgrading, then rescan VST3 plugins. In foobar2000, use a VST3-capable adapter and add ACHORD in the DSP chain. The runtime plugin is self-contained; the DLM SDK, GCC and Python are not needed on the listening computer. Windows 10/11 x64 is the target. Release files are not code-signed. Install only assets you trust and verify their hashes.

## Architecture

```mermaid
flowchart TD
    H["VST3 host: stereo F32 / automation"] --> A["C ABI adapter: vst3/bridge.c"]
    A --> R["DLM: BlockDSP / polyphase reconstruction"]
    R --> V["DLM: single valve or three-band LR4 + valves"]
    V --> D["DLM: DAC coloration / noise shaping / downsampling"]
    D --> S["DLM: binaural Soundstage at base sample rate"]
    S --> O["DLM: level match / lookahead limiter"]
    O --> H
    A <--> E["DLM editor: five pages / Win32 child surface"]
```

| Source | Responsibility |
| --- | --- |
| [`src/live_core.dlm`](src/live_core.dlm) | Reconstruction FIR, folded path, block scheduling, valve LUTs, crossover filters, DAC, transitions, output processing, offline analysis and native ABI. |
| [`src/chordlike/spatial.dlm`](src/chordlike/spatial.dlm) | Spatial state, fractional delay taps, synthetic binaural/reflection processing and bounded stereo shaping. The historical module path is retained for compatibility. |
| [`src/live_editor.dlm`](src/live_editor.dlm) | Native DLM vector graphics, brushed metal panels, engraved typography, controls, geometry and hit testing. |
| [`vst3/bridge.c`](vst3/bridge.c) | VST3 factory/component/controller interfaces, parameter metadata and automation, state, host window lifecycle. |
| [`vst3/meter.h`](vst3/meter.h) | Per-instance stereo RMS and VST3 processor/controller meter transport. |
| [`vst3/preset_xml.h`](vst3/preset_xml.h) | Locale-independent, legacy-compatible XML preset handling. |
| [`include/`](include/) | C ABI headers shared by generated DLM code, the adapter and tests. |
| [`tests/`](tests/) · [`tools/`](tools/) | ABI/editor and DSP regression tests, performance profiling, build and installer tooling. C++ files are test-only reference harnesses, not runtime dependencies. |

The editor retains a DLM static display list and uses a window-owned raster cache. Only changed value groups are rasterized and composited into the previous frame, using the original DLM software rasterizer. `tools/prepare_editor.py` binds the cache adapter (`vst3/scene_cache.h`) to the pinned SDK's emitted native editor translation unit; no compiler fork or OpenGL context is required. The Win32 dirty-frame timer targets 16 ms. Resize, page changes and cache allocation failure use a full rebuild or the original rendering path. The audio path is unchanged.

The reconstruction hot path uses DLM's `dsp_polyphase_block_f64`, `dsp_fir_phase_f64` and stereo `dsp_biquad_bank_f64`. Up to eight source frames are processed in an internal block (up to 512 oversampled samples per channel at 64×). DSP objects use the optimized LTO/CPU build; the Win32 adapter and DLM editor use a separate conservative build profile. Parameter transitions preserve the established stateful path. Real-time safety is checked with native allocation and partition tests; it is not a formal deadline guarantee.

Select **3-BAND → Tube CPU Mode → Fast tubes 8x** to reduce CPU use in existing projects. The factory preset runs the valves and crossovers at 8× and completes reconstruction and DAC processing at 64×. Fast tubes 16x remains available for earlier projects. Both Fast modes cap the valve rate at the lower of the chosen cap and the MAIN oversampling factor. Full rate follows MAIN. At 48 kHz with 256 host frames the audio deadline is 5.333 ms. Actual headroom depends on CPU, sample rate, host buffering and active settings.

## Build on Windows

### Prerequisites

- [DLM v0.153.0-rc.1 Windows SDK](https://github.com/AntonKryzhan/DLM/releases/tag/v0.153.0-rc.1) or a compatible later compiler containing the Real-Time DSP primitives. The original v0.152.1 release is too old.
- MinGW-w64 GCC x64 (GCC 15 recommended; a compatible toolchain in `DLM-OUT\toolchain\mingw64` or GCC in `PATH`).
- PowerShell and Python 3 x64 for the required VST3 editor smoke test.

Extract the SDK into `DLM-OUT` beside the ACHORD source directory, or set `DLM_SDK` explicitly. The SDK release does not contain GCC.

```powershell
$env:DLM_SDK = 'C:\DLM\DLM-OUT' # adapt to your SDK path
$env:CHORD_BUILD_CPU = 'auto'                       # universal x64 build
$env:CHORD_TEST_GUI = '1'
.\tools\build-monolithic-windows.cmd
```

For an x86-64-v3 CPU (e.g. Intel Core i5-10400):

```powershell
$env:CHORD_BUILD_CPU = 'x86-64-v3'
.\tools\build-monolithic-windows.cmd
```

Outputs: `dist\vst3-windows-achord\ACHORD.vst3` or `dist\vst3-windows-achord-avx2\ACHORD.vst3`. The builder verifies system DLL imports and the essential VST3 exports, then opens and renders all five editor tabs in a disposable Win32 host. It refuses to overwrite a previous output directory. Set `CHORD_TEST_GUI=0` only for explicitly diagnostic/headless builds; do not use that mode to produce a release.

### Package an installer and release ZIPs

Install [Inno Setup 6.3+](https://jrsoftware.org/isinfo.php), then run from the source root:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\build-release-windows.ps1
```

This builds both variants, verifies the factory defaults against the Default preset, checks the VST3 ABI, compiles the universal `.exe` installer, and verifies the portable ZIPs and checksums. If both bundles are already built, add `-UseExistingBundles`. Outputs are in `release/`.

### Native Linux development

The DSP library and X11 native editor can be tested independently under Linux. `BUILD-VST3-LINUX.sh` builds an experimental audio-only Linux VST3; the full VST3 GUI adapter is currently Win32. The public release targets Windows, not a finished Linux GUI plugin.

```sh
export DLM_PATH=/path/to/DLM-SDK/lib
export PATH=/path/to/DLM-SDK/bin:$PATH
sh ./build-linux.sh
bash ./BUILD-VST3-LINUX.sh
python3 tests/vst3/test_factory_preset.py dist/vst3-linux/ACHORD.vst3/Contents/x86_64-linux/ACHORD.so
python3 tests/test_port.py
python3 tests/test_realtime_chunk.py --library dist/linux-x86_64/libchordlive.so --check-decay
```

The Linux SDK may require the glibc version of the machine that built it; build DLM from source for an older distribution if necessary.

## Validation and profiling

- `tests/vst3/test_factory_preset.py` verifies all 54 factory, controller and processor values, author information and retained VST3 class IDs through the actual binary ABI.
- `tools/test_vst3_editor_windows.py` tests the real native HWND editor (visibility, all tabs, per-control color and brightness, glow reset and detach/reopen). The standard Windows build invokes its open-only check automatically.
- `tests/test_port.py`, `tests/test_realtime_chunk.py`, `tests/test_soundstage.py` check native DSP state, block partition, allocation and spatial behavior.
- `tools/accept_vst3_realtime.py` measures processing time, missed deadlines and optional signal comparison against a compatible older VST3. See `--help` for the supported options.

For example:

```powershell
py -3 tests\vst3\test_factory_preset.py "dist\vst3-windows-achord-avx2\ACHORD.vst3\Contents\x86_64-win\ACHORD.vst3"
py -3 tools\accept_vst3_realtime.py --plugin "dist\vst3-windows-achord-avx2\ACHORD.vst3"
```

See [validation notes](docs/VALIDATION.md) for what has actually been tested. The project is not Steinberg-certified; independent host testing is encouraged.

## Author and related project

**Anton Kryzhan** · [GitHub profile](https://github.com/AntonKryzhan)

ACHORD and the DLM language are independent development projects. Learn more about the language, compiler and standard library in [AntonKryzhan/DLM](https://github.com/AntonKryzhan/DLM).

Copyright © 2026 Anton Kryzhan. A separate source-code license has not yet been declared for ACHORD. VST is a trademark of Steinberg Media Technologies GmbH; Chord and the referenced equipment names belong to their respective owners.
