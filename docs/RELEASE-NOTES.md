# ACHORD v0.1.1 — GUI Performance Update

- Retain static DLM display lists and rasterized metal panels, knobs and labels per editor.
- Redraw only the old/new dirty bounds of changed control groups, including the Soundstage map. Keep the original software rasterizer and exact visual style.
- Reduce the Win32 dirty-frame interval from 40 ms to 16 ms; coalesce mouse-driven invalidations, preserving the existing HWND attach/detach path.
- Verify drag updates on all five tabs in the required Windows VST3 smoke test.
- Preserve the audio engine, all 54 factory parameters, VST3 class IDs, latency and preset compatibility.

Close the audio host before installing/upgrading, then rescan VST3 plugins. The universal Setup.exe and portable ZIP require no DLM installation; choose the x86-64-v3 ZIP only on compatible CPUs. The release remains gated on the Windows tests. A 16 ms timer is a target, not a universal performance guarantee; cold page changes and resize still require a full scene rebuild. The Windows binaries are not code-signed.
