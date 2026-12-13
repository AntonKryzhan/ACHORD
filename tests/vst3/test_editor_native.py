"""Native DLM vector-editor smoke test under Xvfb on Linux (no VST3 host required).

Run from project root after building the UI shared library:
    xvfb-run -a python3 tests/vst3/test_editor_native.py dist/linux-x86_64/libchordliveui.so
"""
import ctypes as c
from pathlib import Path
import sys

module = Path(sys.argv[1]).resolve()
u = c.CDLL(str(module))
u.dlm_native_last_error.restype = c.c_char_p
u.dlm_native_last_error.argtypes = []
u.dlm_native_runtime_init.restype = c.c_bool
u.dlm_native_runtime_shutdown.restype = c.c_bool
assert u.dlm_native_runtime_init()
def check_ui():
    error = u.dlm_native_last_error()
    assert not error, f"DLM editor error: {error!r}"
for name, result, args in (
    ('live_ui_create', c.c_void_p, [c.c_size_t]),
    ('live_ui_handle', c.c_size_t, [c.c_void_p]),
    ('live_ui_resize', None, [c.c_void_p, c.c_size_t, c.c_size_t]),
    ('live_ui_draw', None, [c.c_void_p, c.POINTER(c.c_double), c.c_size_t]),
    ('live_ui_draw_page', None, [c.c_void_p, c.POINTER(c.c_double), c.c_size_t, c.c_uint32]),
    ('live_ui_meter_tick', c.c_bool, [c.c_void_p] + [c.c_double] * 3),
    ('live_ui_hit', c.c_int32, [c.c_size_t] * 4),
    ('live_ui_tab_at', c.c_int32, [c.c_size_t] * 4),
    ('live_ui_page_hit', c.c_int32, [c.c_uint32]+[c.c_size_t] * 4),
    ('live_ui_slider_value', c.c_double, [c.c_size_t] * 3),
    ('live_ui_destroy', None, [c.c_void_p]),
):
    f = getattr(u, name)
    f.restype, f.argtypes = result, args

# Pure layout tests for the MAIN, 3-BAND, COLOR, SOUNDSTAGE and OUTPUT tabs.
assert u.live_ui_hit(38, 160, 1024, 736) == 2
assert u.live_ui_hit(145, 364, 1024, 736) == 4
for index, x0 in enumerate((146, 273, 751, 869), 4):
    assert u.live_ui_hit(x0, 364, 1024, 736) == index
    assert u.live_ui_hit(x0//2, 182, 512, 368) == index
for x0 in range(343, 681):
    assert u.live_ui_hit(x0, 364, 1024, 736) == -1
assert not u.live_ui_meter_tick(None, 0.1, 0.2, 0.016)
assert u.live_ui_hit(0, 0, 1024, 736) == -1
assert u.live_ui_page_hit(2, 90, 333, 1024, 736) == 22
assert u.live_ui_page_hit(2, 900, 620, 1024, 736) == 39
for index, x0 in zip((54, 55, 56, 57, 59), (124, 310, 496, 682, 882)):
    assert u.live_ui_page_hit(3, x0, 188, 1024, 736) == index
    assert u.live_ui_page_hit(3, x0//2, 94, 512, 368) == index
assert u.live_ui_page_hit(3, 775, 188, 1024, 736) == -1
assert u.live_ui_page_hit(3, 800, 565, 1024, 736) == 58
assert u.live_ui_page_hit(3, 55, 390, 1024, 736) == 41
assert u.live_ui_page_hit(4, 145, 195, 1024, 736) == 44
assert u.live_ui_tab_at(220, 18, 512, 368) == 0
assert u.live_ui_tab_at(280, 18, 512, 368) == 2
assert u.live_ui_tab_at(330, 18, 512, 368) == 4
assert u.live_ui_tab_at(380, 18, 512, 368) == 1
assert u.live_ui_tab_at(448, 18, 512, 368) == 1
assert u.live_ui_tab_at(450, 18, 512, 368) == -1
assert u.live_ui_tab_at(453, 18, 512, 368) == 3
assert u.live_ui_tab_at(600, 18, 512, 368) == -1
assert u.live_ui_page_hit(1, 960, 118, 1024, 736) == 48
assert u.live_ui_page_hit(1, 700, 328, 1024, 736) == 50
assert u.live_ui_page_hit(1, 700, 296, 1024, 736) == -1
assert u.live_ui_page_hit(1, 700, 652, 1024, 736) == 53
assert u.live_ui_page_hit(1, 270, 400, 1024, 736) == -1
assert u.live_ui_slider_value(775, 1024, 50) == 0.5
# Original horizontal controls and Soundstage share one track geometry with their hit tests.
for page, index, left, right, y in ((0, 12, 50, 314, 608), (2, 20, 532, 731, 167),
                                    (2, 21, 773, 972, 167), (3, 43, 735, 951, 408)):
    middle = (left + right) // 2
    for x, value in ((left, 0.0), (middle, (middle-left)/(right-left)), (right, 1.0)):
        assert u.live_ui_page_hit(page, x, y, 1024, 736) == index
        expected = value ** 2.5 if index in (20, 21) else value
        assert abs(u.live_ui_slider_value(x, 1024, index) - expected) < 1e-10
    assert u.live_ui_page_hit(page, middle, y - 40, 1024, 736) == -1
    assert u.live_ui_slider_value(0, 1024, index) == 0.0
    assert u.live_ui_slider_value(1024, 1024, index) == 1.0
# Renderer scales by width, even when a host gives a nonstandard client height.
assert u.live_ui_page_hit(1, 700, 328, 1024, 900) == 50
assert u.live_ui_page_hit(1, 350, 164, 512, 460) == 50

x = c.CDLL('libX11.so.6')
x.XOpenDisplay.argtypes = [c.c_char_p]
x.XOpenDisplay.restype = c.c_void_p
x.XDefaultScreen.argtypes = [c.c_void_p]
x.XDefaultScreen.restype = c.c_int
x.XRootWindow.argtypes = [c.c_void_p, c.c_int]
x.XRootWindow.restype = c.c_ulong
x.XCreateSimpleWindow.argtypes = [c.c_void_p, c.c_ulong, c.c_int, c.c_int, c.c_uint, c.c_uint, c.c_uint, c.c_ulong, c.c_ulong]
x.XCreateSimpleWindow.restype = c.c_ulong
x.XMapWindow.argtypes = [c.c_void_p, c.c_ulong]
x.XFlush.argtypes = [c.c_void_p]
x.XDestroyWindow.argtypes = [c.c_void_p, c.c_ulong]
x.XCloseDisplay.argtypes = [c.c_void_p]
d = x.XOpenDisplay(None)
assert d, 'DISPLAY/Xvfb is required'
root = x.XRootWindow(d, x.XDefaultScreen(d))
parent = x.XCreateSimpleWindow(d, root, 0, 0, 1080, 800, 0, 0, 0)
assert parent
x.XMapWindow(d, parent)
x.XFlush(d)
windows = []
try:
    for k in range(2):
        ui = u.live_ui_create(parent)
        assert ui, f'DLM window_child failed: {u.dlm_native_last_error()!r}'
        check_ui()
        windows.append(ui)
        hwnd = u.live_ui_handle(ui)
        assert hwnd
        check_ui()
        values = (c.c_double * 48)(*[float(i + k) / 49 for i in range(48)])
        u.live_ui_draw(ui, values, 48)
        check_ui()
        u.live_ui_resize(ui, 1024, 736)
        check_ui()
        u.live_ui_draw(ui, values, 48)
        check_ui()
        assert not u.live_ui_meter_tick(ui, 0, 0, .016)
        assert u.live_ui_meter_tick(ui, .2, .08, .016)
        u.live_ui_draw(ui, values, 48)
        assert not u.live_ui_meter_tick(ui, .2, .08, float('nan'))
        for _ in range(90):
            u.live_ui_meter_tick(ui, 0, 0, .016)
        assert not u.live_ui_meter_tick(ui, 0, 0, .016)
        check_ui()
        spatial = (c.c_double * 54)(*values, float(k), .6, .66, .57, .44, .8)
        for page in (0, 2, 3, 4, 1):
            u.live_ui_draw_page(ui, spatial, len(spatial), page)
            check_ui()
    for ui in reversed(windows):
        u.live_ui_destroy(ui)
    windows.clear()
    check_ui()
    assert u.dlm_native_runtime_shutdown(), u.dlm_native_last_error()
finally:
    for ui in windows:
        u.live_ui_destroy(ui)
    x.XDestroyWindow(d, parent)
    x.XCloseDisplay(d)
print('PASS: DLM vector GUI, five tabs including Soundstage, resize, two editors, independent destruction')
