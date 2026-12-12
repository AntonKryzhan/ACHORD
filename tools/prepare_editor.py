"""Install the ACHORD scene-cache adapter into the emitted DLM editor TU.

The DLM SDK is pinned by release.yml. Fail closed if its native runtime
integration points change. The original software renderer remains the fallback.
"""
from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text(encoding='utf-8')
header = Path(__file__).resolve().parents[1] / 'vst3' / 'scene_cache.h'
close = 'static void dn_ui_close_slot(size_t i){'
insert = 'static void dn_legacy_shutdown(void){'
if (source.count(close) != 1 or source.count(insert) != 1 or
        source.count('static uint8_t dn_window_scene(') != 1 or
        source.count('static uint8_t dn_window_pixels(') != 1 or
        source.count('dn_window_scene(') != 2 or
        source.index(insert) < source.index('static uint8_t dn_window_pixels(')):
    raise SystemExit('Unsupported DLM native editor runtime; use the pinned DLM SDK.')
source = source.replace(close, 'static void achord_cache_close(size_t i);\n' + close + 'achord_cache_close(i);', 1)
source = source.replace(insert, header.read_text(encoding='utf-8') +
                        '\n#define dn_window_scene achord_window_scene_cached\n' + insert, 1)
path.write_text(source, encoding='utf-8', newline='\n')
