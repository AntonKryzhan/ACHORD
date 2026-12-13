# ACHORD v0.1.6 — 64× oversampling

- Fixed a sustained CPU spike that could cause crackling several seconds after returning valve controls such as Bias and Sag to zero.
- Fast Tubes and Full Rate now process the stereo LR4 crossovers together, including during frequency changes and the fade into 3-BAND. Oversampling changes keep their original fade timing.
- The factory preset still uses 64× reconstruction with 16× Fast Tubes. Full Rate keeps the selected oversampling factor throughout the valve stages. All 54 parameters, saved states and 173-sample latency are unchanged.

Close the host before upgrading and rescan VST3 plugins. The universal installer and portable ZIP work without a separate DLM installation. The AVX2 ZIP requires an x86-64-v3 CPU. The Windows binaries are unsigned.
