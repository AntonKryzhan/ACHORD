# ACHORD v0.1.2 — Illuminated controls

- Each of the 24 knobs and 9 faders has a distinct color inspired by the Hugo 2 LED palette. As the value rises, the scale brightens and casts a stronger glow onto the brushed metal.
- The pointer and fader marker keep their color at minimum. Shared controls keep the same hue across pages.
- Selector lamps, active tabs and switches, Soundstage markers and harmonic bars now use the same palette. Soundstage faders dim when processing is off.
- The native DLM renderer draws the glow inside the existing per-window cache. No OpenGL context or new runtime dependency is required.
- The Windows build checks all 33 scales for distinct colors, increasing brightness and clean redraws after reset.

The audio engine, 54 parameters, VST3 class IDs, presets and 173-sample latency are unchanged.

Close the host before upgrading and rescan VST3 plugins. The universal installer and portable ZIP work without a separate DLM installation. The AVX2 ZIP requires an x86-64-v3 CPU. The Windows binaries are unsigned.
