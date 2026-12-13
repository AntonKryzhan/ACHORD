# ACHORD v0.1.4 — Soundstage

- Width now moves from a narrow image to a wide stage. The processor adapts to channel balance and existing stereo separation. Mono sources can also acquire spatial cues.
- Depth blends early reflections with a seven-stage feed-forward diffuser. Center Focus keeps stable sounds anchored while the surrounding field responds to the music.
- Detail tracks short attacks, quiet upper partials, decays and longer phrases. The processor works with the recorded signal. It cannot recover missing source information or reproduce a listener’s individual HRTF.
- Load [Soundstage Wide](https://raw.githubusercontent.com/AntonKryzhan/ACHORD/v0.1.4/presets/soundstage-wide.chordpreset) via OUTPUT for a stronger effect. It uses factory settings outside Soundstage. Turn Soundstage off or set Amount to zero for a direct comparison.
- Crossfeed and crossover filters now clear inaudible residuals to avoid CPU spikes when playback falls silent at high oversampling ratios.
- Existing projects retain their settings. Enabled Soundstage processing now sounds different. Factory defaults, the editor, 54 automation parameters, VST3 IDs, preset formats and 173-sample latency are unchanged.

Close the host before upgrading and rescan VST3 plugins. The universal installer and portable ZIP work without a separate DLM installation. The AVX2 ZIP requires an x86-64-v3 CPU. The Windows binaries are unsigned.
