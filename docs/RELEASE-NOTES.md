# ACHORD v0.1.3 — Stereo VU meters

- MAIN → TONE now has a pair of illuminated meters between DAC Character and Output Gain. Each needle follows its own output channel after gain and limiting.
- The black dial faces have yellow-green scales with amber markings above 0 VU. The meters show RMS level with 0 VU at −14 dBFS RMS and a +6 VU upper stop.
- The needles rise and settle smoothly, including when playback stops. Only moving parts are redrawn during metering.
- The Windows build feeds stereo audio through the VST3 processor and checks needle motion and return to rest in the editor.

The audio engine, 54 parameters, VST3 class IDs, presets and 173-sample latency are unchanged.

Close the host before upgrading and rescan VST3 plugins. The universal installer and portable ZIP work without a separate DLM installation. The AVX2 ZIP requires an x86-64-v3 CPU. The Windows binaries are unsigned.
