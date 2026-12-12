# ACHORD validation — v0.1.0 preparation

The source was reconstructed from the latest user-provided CHORDlike-LIVE-DLM archive and the successive BlockDSP, GUI, VST icon, Material and HWND fixes. The author's previous Windows Material/HWND build reported `PASS: Win32 VST3 GUI visible, five tabs rendered, clean detach/reopen` and was confirmed working in foobar2000. That result predates the ACHORD name/default change.

## Rebranded source validation

The actual native compiler used locally was from DLM commit `f4e0ff1dc3b78e5eb7aeb99f67aff66c165a574a`. Its release artifact internally identifies as 0.152.1 but contains the five Real-Time DSP sprints. A separate diagnostic copy was adjusted to resolve `atan2f` against the local glibc 2.41 rather than the SDK's glibc 2.43. No modified compiler binary is distributed. The official DLM v0.153.0-rc.1 release uses the same compiler sources plus version/release metadata; its Linux, Windows and DLN jobs completed successfully. The Windows build workflow pins the published RC archive hash.

| Test in this preparation | Result |
| --- | --- |
| Native DLM DSP and editor shared-library compilation | PASS — Linux/GCC |
| ACHORD factory name, author, unchanged VST3 class IDs | PASS — actual Linux VST3 ABI |
| Factory / controller / processor defaults vs Default XML | PASS — 54 of 54, physical values within 1e-10 |
| Synthetic VST3 audio, Soundstage automation and v1/v2 states | PASS |
| Legacy XML preset parsing/round-trip and invalid-file rollback | PASS |
| Six oversampling levels, block splitting, reset, allocation counters | PASS |
| Stateful BlockDSP transitions, Full Rate/Fast Tubes and 1/7/8/17/257-frame partitioning | PASS |
| Soundstage 8–384 kHz, bypass, mono sum, bass/center protection and cleanup | PASS |
| Native editor five pages, multiple independent windows and resize | PASS — Xvfb |
| Actual five-tab screenshot capture with Default settings | PASS — 1024×736 each |
| Linux source-only build entrypoint | PASS |
| Windows bundle packager: PE/ZIP verification and extra-DLL rejection | PASS — prior PE fixture, not a new Windows build |
| New Windows monolithic binary and Setup.exe | Not built locally; release workflow must pass |
| Windows VST3 GUI after the name/default change | Not tested locally; build must pass the Win32 smoke test |
| Steinberg validator / comprehensive DAW certification | Not performed |

The DSP and spatial source files are byte-identical to the accepted BlockDSP + binaural versions. Only the VST3 factory defaults/metadata, GUI name and packaging have been changed. Legacy internal identifiers and XML roots are retained deliberately. The older C++ comparison harnesses are kept for regression work; they require a separate original reference tree and are not linked to the plugin.

The final Default preset was revalidated against the recompiled VST3 C adapter and the unchanged compiled DLM core. The first public release workflow requires successful Windows execution. No new Windows binary is represented as already validated by this local preparation.
