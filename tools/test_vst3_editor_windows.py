"""Real Win32 IPlugView / DLM vector-editor smoke test.

Run in an interactive Windows desktop (not a service or headless CI):
    py -3 tools\\test_vst3_editor_windows.py
The test creates a visible host parent HWND, checks rendered pixels and edits parameters.
"""
import ctypes as c
from pathlib import Path
import os
import statistics
import sys
import time

if os.name != 'nt':
    sys.exit('This test requires a Windows desktop')

# A blocked IPlugView callback cannot be interrupted by a Python message-loop
# deadline. Run the required build smoke test in a disposable host process.
if '--open-only' in sys.argv and '--worker' not in sys.argv:
    import subprocess
    try:
        result = subprocess.run([sys.executable, __file__, *sys.argv[1:], '--worker'], timeout=60)
        sys.exit(result.returncode)
    except subprocess.TimeoutExpired:
        sys.exit('GUI smoke test timed out: see %TEMP%\\ACHORD-GUI.log')

bundle = Path('dist/vst3-windows-achord/ACHORD.vst3/Contents/x86_64-win')
plugin = (Path(sys.argv[1]) if len(sys.argv) > 1 else bundle / 'ACHORD.vst3').resolve()
if not plugin.is_file():
    sys.exit(f'VST3 module not found: {plugin}')
path_guard = os.add_dll_directory(str(plugin.parent))
lib = c.CDLL(str(plugin))
if hasattr(lib, 'chord_ui_last_error'):
    ui_last_error = lib.chord_ui_last_error
else:
    ui_runtime = c.CDLL(str(plugin.parent / 'CHORDlike-LIVE-DLM-UI.dll'))
    ui_last_error = ui_runtime.dlm_native_last_error
ui_last_error.argtypes = []
ui_last_error.restype = c.c_char_p
lib.InitDll.argtypes = []
lib.InitDll.restype = c.c_int
lib.ExitDll.argtypes = []
lib.ExitDll.restype = c.c_int
assert lib.InitDll() == 1, 'InitDll failed'
lib.GetPluginFactory.restype = c.c_void_p
ptr, i32, u32 = c.c_void_p, c.c_int32, c.c_uint32

class ClassInfo(c.Structure):
    _fields_ = [('cid', c.c_char * 16), ('cardinality', i32), ('category', c.c_char * 32), ('name', c.c_char * 64)]

class ParamInfo(c.Structure):
    _fields_ = [('id', u32), ('title', c.c_uint16 * 128), ('shortTitle', c.c_uint16 * 128),
                ('units', c.c_uint16 * 128), ('steps', i32), ('default', c.c_double),
                ('unitId', i32), ('flags', i32)]

class Rect(c.Structure):
    _fields_ = [('left', i32), ('top', i32), ('right', i32), ('bottom', i32)]

def method(obj, index, ret, *args):
    table = c.cast(obj, c.POINTER(ptr))[0]
    address = c.cast(table, c.POINTER(ptr))[index]
    return c.WINFUNCTYPE(ret, ptr, *args)(address)

def uid(a, b, d, e):
    return c.create_string_buffer(a.to_bytes(4, 'little') + bytes((b >> 16 & 255, b >> 24 & 255, b & 255, b >> 8 & 255)) +
                                  d.to_bytes(4, 'big') + e.to_bytes(4, 'big'), 16)

factory = lib.GetPluginFactory()
assert factory
assert method(factory, 4, i32)(factory) == 2
cl = ClassInfo()
assert method(factory, 5, i32, i32, ptr)(factory, 1, c.byref(cl)) == 0
controller = ptr()
unknown = uid(0, 0, 0xC0000000, 0x46)
class_id = c.create_string_buffer(bytes(cl.cid), 16)
assert method(factory, 6, i32, ptr, ptr, ptr)(factory, c.cast(class_id, ptr), c.cast(unknown, ptr), c.byref(controller)) == 0
view = ptr()
user32 = c.windll.user32
user32.CreateWindowExW.restype = ptr
user32.CreateWindowExW.argtypes = [u32, c.c_wchar_p, c.c_wchar_p, u32, i32, i32, i32, i32, ptr, ptr, ptr, ptr]
user32.GetWindow.restype = ptr
user32.GetWindow.argtypes = [ptr, u32]
user32.SendMessageW.restype = c.c_ssize_t
user32.SendMessageW.argtypes = [ptr, u32, c.c_size_t, c.c_ssize_t]
user32.DestroyWindow.argtypes = [ptr]
user32.SetWindowTextW.argtypes = [ptr, c.c_wchar_p]
user32.SetWindowTextW.restype = c.c_int
user32.LoadIconW.argtypes = [ptr, ptr]
user32.LoadIconW.restype = ptr
class Msg(c.Structure):
    _fields_ = [('hwnd',ptr),('message',u32),('wParam',c.c_size_t),('lParam',c.c_ssize_t),
                ('time',u32),('x',i32),('y',i32),('lPrivate',u32)]
user32.PeekMessageW.argtypes = [ptr,ptr,u32,u32,u32]
user32.TranslateMessage.argtypes = [ptr]
user32.DispatchMessageW.argtypes = [ptr]
user32.DispatchMessageW.restype = c.c_ssize_t
user32.ShowWindow.argtypes = [ptr,i32]
user32.IsWindowVisible.argtypes = [ptr]
user32.IsWindowVisible.restype = i32
user32.GetParent.argtypes = [ptr]
user32.GetParent.restype = ptr

def pump():
    msg = Msg()
    while user32.PeekMessageW(c.byref(msg),None,0,0,1):
        user32.TranslateMessage(c.byref(msg))
        user32.DispatchMessageW(c.byref(msg))

def wait_painted(child, tab):
    deadline = time.monotonic() + 10
    while True:
        pump()
        error = ui_last_error()
        if error: raise RuntimeError(f'DLM UI error: {error!r}')
        try:
            assert user32.IsWindowVisible(child), 'Editor HWND is hidden'
            assert_painted(child,tab)
            return
        except AssertionError:
            if time.monotonic() >= deadline: raise
        time.sleep(0.02)

WM_GETICON, WM_SETICON = 0x007f, 0x0080
ICON_SMALL, ICON_BIG = 0, 1
user32.GetDC.argtypes = [ptr]
user32.GetDC.restype = ptr
user32.ReleaseDC.argtypes = [ptr, ptr]
user32.ReleaseDC.restype = c.c_int
gdi32 = c.windll.gdi32
gdi32.GetPixel.argtypes = [ptr, i32, i32]
gdi32.GetPixel.restype = u32


def assert_painted(child, active_tab):
    error = ui_last_error()
    assert not error, f'DLM UI render error: {error!r}'
    dc = user32.GetDC(child)
    assert dc, 'Cannot read editor client pixels'
    try:
        background = gdi32.GetPixel(dc, 5, 80)
        assert background == 0x332c22, f'Editor background was not painted: {background:#010x}'
        for tab in (402, 510, 618, 726, 906):
            pixel = gdi32.GetPixel(dc, tab + 25, 20)
            expected = 0x5d523e if tab == active_tab else 0xe1ddd8
            assert pixel == expected, f'Tab {tab} pixel {pixel:#010x}, expected {expected:#010x}'
    finally:
        user32.ReleaseDC(child, dc)

def click(child, x, y):
    coords = (y << 16) | x
    user32.SendMessageW(child, 0x0201, 1, coords)
    user32.SendMessageW(child, 0x0202, 0, coords)
    user32.SendMessageW(child, 0x0113, 0xD1A3, 0)


# Sample the LED centre and neighbouring metal at 1024 x 736.
def light_probes(tab):
    if tab == 402:
        knobs = [(4+k,x,364) for k,x in enumerate((146,273,751,869))] + [(15+k,430+158*k,610) for k in range(4)]
        faders = [(12,50,608)]
    elif tab == 510:
        knobs = [(24+6*b+k,106+330*b+151*(k%2),500+126*(k//2)) for b in range(3) for k in range(4)]
        faders = [(20,532,167),(21,773,167)]
    elif tab == 906:
        knobs, faders = [], [(43,735,408)]
    elif tab == 618:
        knobs, faders = [(44+k,146+241*k,248) for k in range(4)], []
    else:
        knobs, faders = [], [(49+k,615,224+106*k) for k in range(5)]
    radius = 58 if tab == 618 else 38
    return ([(i,x-radius,y,x-radius-6,y) for i,x,y in knobs] +
            [(i,x+20,y,x+20,y-7) for i,x,y in faders])


def pixel(dc, x, y):
    raw = gdi32.GetPixel(dc, x, y)
    assert raw != 0xffffffff, ('GetPixel failed', x, y)
    return (raw & 255, (raw >> 8) & 255, (raw >> 16) & 255)


def check_lights(child, controller, tab, palette):
    probes = light_probes(tab)
    get = method(controller, 14, c.c_double, u32)
    set_value = method(controller, 15, i32, u32, c.c_double)
    saved, samples = {}, {}
    for index, *_ in probes:
        info = ParamInfo()
        assert method(controller, 9, i32, i32, ptr)(controller, index, c.byref(info)) == 0
        saved[info.id] = get(controller, info.id)
        samples[index] = []
    try:
        for value in (0.0, 0.25, 0.5, 0.75, 1.0, 0.0):
            for identifier in saved:
                assert set_value(controller, identifier, value) == 0
            user32.SendMessageW(child, 0x0113, 0xD1A3, 0)
            assert_painted(child, tab)
            dc = user32.GetDC(child)
            assert dc
            try:
                for index, x, y, ax, ay in probes:
                    samples[index].append((pixel(dc, x, y), pixel(dc, ax, ay)))
            finally:
                user32.ReleaseDC(child, dc)
    finally:
        for identifier, original in saved.items():
            assert set_value(controller, identifier, original) == 0
        user32.SendMessageW(child, 0x0113, 0xD1A3, 0)
    for index, levels in samples.items():
        assert levels[0] == levels[-1], (index, 'residual glow after reset')
        base = levels[0][1]
        peak = [max(face) for face, _ in levels[:-1]]
        spill = [sum(abs(a-b) for a,b in zip(metal, base)) for _, metal in levels[:-1]]
        assert all(a < b for a,b in zip(peak, peak[1:])), (index, 'LED brightness', peak)
        assert all(a < b for a,b in zip(spill, spill[1:])), (index, 'glow on metal', spill)
        color = levels[-2][0]
        assert max(color) - min(color) > 80 and color not in palette, (index, 'LED color', color)
        palette.add(color)


def assert_fader(child, controller, index, left, right, y, tab):
    info = ParamInfo()
    assert method(controller, 9, i32, i32, ptr)(controller, index, c.byref(info)) == 0
    get = method(controller, 14, c.c_double, u32)
    for x in (left, (left + right) // 2, right):
        click(child, x, y)
        expected = (x - left) / (right - left)
        if index in (20, 21): expected = expected ** 2.5
        assert abs(get(controller, info.id) - expected) < 1e-8, (index, x, get(controller, info.id), expected)
        assert_painted(child, tab)
        dc = user32.GetDC(child)
        assert dc
        try:
            # Track samples well away from the handle and rounded endpoints.
            a = gdi32.GetPixel(dc, left + 20, y)
            b = gdi32.GetPixel(dc, right - 20, y)
            track = 0x221b12
            assert a != 0xffffffff and b != 0xffffffff
            assert (a == track) == (x == left), (index, x, a)
            assert (b == track) == (x != right), (index, x, b)
            if x == right:
                assert a == b, (index, 'uneven fill')
        finally:
            user32.ReleaseDC(child, dc)
    # The metal thumb marker matches the unhighlighted edge of the filled track.
    middle = (left + right) // 2
    click(child, middle, y)
    dc = user32.GetDC(child)
    assert dc
    try:
        marker = pixel(dc, middle, y)
        assert marker == pixel(dc, left + 20, y + 1) and max(marker) > 120, (index, 'metal thumb marker')
    finally:
        user32.ReleaseDC(child, dc)


def check_drag_latency(child, controller, index, x, y, tab, right=None):
    info = ParamInfo()
    assert method(controller, 9, i32, i32, ptr)(controller, index, c.byref(info)) == 0
    get = method(controller, 14, c.c_double, u32)
    set_value = method(controller, 15, i32, u32, c.c_double)
    assert set_value(controller, info.id, 0.25) == 0
    user32.SendMessageW(child, 0x0113, 0xD1A3, 0)  # warm cached scene
    user32.SendMessageW(child, 0x0201, 1, (y << 16) | x)
    times = []
    final = 0
    try:
        for k in range(1, 25):
            px, py = (x, y - 3*k) if right is None else (x+(right-x)*k//24, y)
            final = (py << 16) | px
            t = time.perf_counter()
            user32.SendMessageW(child, 0x0200, 1, final)
            user32.SendMessageW(child, 0x0113, 0xD1A3, 0)
            times.append((time.perf_counter()-t)*1000)
            assert not ui_last_error(), ui_last_error()
    finally:
        user32.SendMessageW(child, 0x0202, 0, final)
    assert get(controller, info.id) > 0.5, (tab, index, get(controller, info.id))
    assert_painted(child, tab)
    median = statistics.median(times)
    p95 = sorted(times)[22]
    print(f'GUI drag: tab={tab}, parameter={index}, median={median:.2f} ms, p95={p95:.2f} ms, max={max(times):.2f} ms', flush=True)
    # The shared Windows CI runner is not a real-time benchmark. Reject a
    # return to full-page redraws, without asserting a 60 Hz deadline there.
    assert median < 50.0 and p95 < 100.0, (tab, index, median, p95)
    assert set_value(controller, info.id, info.default) == 0
    user32.SendMessageW(child, 0x0113, 0xD1A3, 0)


def check_reset(child):
    # Exercise all parameters, including those hidden on the current page.
    defaults, edits, refresh = {}, [], []
    for index in range(54):
        info = ParamInfo()
        assert method(controller, 9, i32, i32, ptr)(controller, index, c.byref(info)) == 0
        defaults[info.id] = info.default
        assert method(controller, 15, i32, u32, c.c_double)(controller, info.id, float(info.default < .5)) == 0
    assert list(defaults.values())[48:] == [1, .5, .6, .7, 1, .5]
    ref = c.WINFUNCTYPE(u32, ptr)(lambda _: 1)
    gesture = c.WINFUNCTYPE(i32, ptr, u32)(lambda _, key: 0)
    edit = c.WINFUNCTYPE(i32, ptr, u32, c.c_double)(lambda _, k, v: edits.append((k,v)) or 0)
    restart = c.WINFUNCTYPE(i32, ptr, i32)(lambda _, flags: refresh.append(flags) or 0)
    table = (ptr*7)(*(c.cast(f, ptr) for f in (None, ref, ref, gesture, edit, gesture, restart)))
    handler = (ptr*1)(c.cast(table, ptr))
    attach = method(controller, 16, i32, ptr)
    assert attach(controller, handler) == 0
    try:
        click(child, 956, 29)
        wait_painted(child, 906)
        click(child, 882, 188)
        assert edits == list(defaults.items()) and refresh == [4], (edits, refresh)
        for key, value in defaults.items():
            assert method(controller, 14, c.c_double, u32)(controller, key) == value
        click(child, 882, 188)
        assert len(edits) == 54, 'second reset changed parameter values'
        print('PASS: OUTPUT reset, 54 factory values, host edits, cache refresh and repeat click', flush=True)
    finally:
        assert attach(controller, None) == 0
        click(child, 449, 29)
        wait_painted(child, 402)


def check_soundstage_edits(child, component, audio, setup, data):
    import math
    from accept_vst3_realtime import load_state

    # Forward the editor's actual performEdit ID and normalized value through
    # a one-point IParameterChanges queue, just as a VST3 host would.
    ids, values, events = [], [], []
    for index in range(54):
        info = ParamInfo()
        assert method(controller, 9, i32, i32, ptr)(controller, index, c.byref(info)) == 0
        ids.append(info.id)
        values.append(method(controller, 14, c.c_double, u32)(controller, info.id))

    ref = c.WINFUNCTYPE(u32, ptr)(lambda _: 1)
    gesture = c.WINFUNCTYPE(i32, ptr, u32)(lambda _, key: 0)
    @c.WINFUNCTYPE(i32, ptr, u32, c.c_double)
    def edit(_, key, value):
        events.append((key, value))
        return 0
    @c.WINFUNCTYPE(i32, ptr, i32, c.POINTER(i32), c.POINTER(c.c_double))
    def point(_, index, offset, value):
        offset[0], value[0] = 0, events[-1][1]
        return 0
    def interface(*slots):
        table = (ptr*len(slots))(*(c.cast(fn, ptr) for fn in slots))
        return (ptr*1)(c.cast(table, ptr))
    handler = interface(None, ref, ref, gesture, edit, gesture)
    count = c.WINFUNCTYPE(i32, ptr)(lambda _: 1)
    identifier = c.WINFUNCTYPE(u32, ptr)(lambda _: events[-1][0])
    queue = interface(None, ref, ref, identifier, count, point)
    get_queue = c.WINFUNCTYPE(ptr, ptr, i32)(lambda _, index: c.addressof(queue))
    changes = interface(None, ref, ref, count, get_queue)
    active = method(component, 11, i32, c.c_uint8)
    processing = method(audio, 8, i32, c.c_uint8)
    process = method(audio, 9, i32, ptr)
    for i in range(data.frames):
        t = 2*math.pi*i/data.frames
        center = .13*math.sin(9*t) + .061*math.sin(37*t)
        side = .046*math.sin(17*t) + .025*math.cos(119*t)*(.5+.5*math.cos(t))
        data.input[0].buffers[0][i], data.input[0].buffers[1][i] = center+side, center-side

    def render():
        assert active(component, 0) == 0
        load_state(component, values)
        assert method(audio, 7, i32, ptr)(audio, c.byref(setup)) == 0
        assert active(component, 1) == 0 and processing(audio, 1) == 0
        data.paramIn = c.cast(changes, ptr)
        for _ in range(7):
            assert process(audio, c.byref(data)) == 0
            data.paramIn = None
        assert processing(audio, 0) == 0
        samples = [v for k in range(2) for v in data.output[0].buffers[k][:data.frames]]
        length = math.sqrt(sum(x*x for x in samples))
        assert math.isfinite(length) and length > .01
        return [v/length for v in samples]

    attach = method(controller, 16, i32, ptr)
    assert attach(controller, handler) == 0
    try:
        click(child, 812, 29)
        wait_painted(child, 726)
        for k, label in enumerate(('Amount', 'Width', 'Depth', 'Detail', 'Center Focus')):
            index = 49+k
            pair = []
            for value in (0, 1):
                events.clear()
                click(child, 615+320*value, 224+106*k)
                assert events and events[-1] == (ids[index], value), (label, events)
                pair.append(render())
            delta = math.sqrt(sum((a-b)**2 for a,b in zip(*pair)))
            assert delta > .012, (label, 'no effective change after level matching', delta)
            print(f'PASS: Soundstage {label} GUI to audio, normalized difference {20*math.log10(delta):.1f} dB', flush=True)
            assert method(controller, 15, i32, u32, c.c_double)(controller, ids[index], values[index]) == 0
    finally:
        assert attach(controller, None) == 0
        click(child, 449, 29)
        wait_painted(child, 402)


def check_output_meters(child):
    import math
    class Setup(c.Structure):
        _fields_ = [('mode', i32), ('size', i32), ('maxBlock', i32), ('rate', c.c_double)]
    fptr = c.POINTER(c.c_float)
    class Bus(c.Structure):
        _fields_ = [('channels', i32), ('silence', c.c_uint64), ('buffers', c.POINTER(fptr))]
    class Process(c.Structure):
        _fields_ = [('mode', i32), ('size', i32), ('frames', i32), ('ni', i32), ('no', i32),
                    ('input', c.POINTER(Bus)), ('output', c.POINTER(Bus)), ('paramIn', ptr), ('paramOut', ptr),
                    ('eventsIn', ptr), ('eventsOut', ptr), ('context', ptr)]

    def rest_pixels():
        user32.SendMessageW(child, 0x0113, 0xD1A3, 0)
        assert not ui_last_error(), ui_last_error()
        dc = user32.GetDC(child)
        assert dc
        try:
            return tuple(pixel(dc, x, 361) for x in (406, 560))
        finally:
            user32.ReleaseDC(child, dc)

    def query(obj, iid):
        result = ptr()
        assert method(obj, 0, i32, ptr, ptr)(obj, iid, c.byref(result)) == 0 and result
        return result

    # A real, separately instantiated IComponent drives the two needles via IConnectionPoint.
    info, component = ClassInfo(), ptr()
    assert method(factory, 5, i32, i32, ptr)(factory, 0, c.byref(info)) == 0
    assert method(factory, 6, i32, ptr, ptr, ptr)(factory, c.byref(info), unknown, c.byref(component)) == 0
    assert method(component, 3, i32, ptr)(component, None) == 0
    audio = query(component, uid(0x42043F99, 0xB7DA453C, 0xA569E79D, 0x9AAEC33D))
    link = uid(0x70A4156F, 0x6E6E4026, 0x989148BF, 0xAA60D8D1)
    source, sink = query(component, link), query(controller, link)
    assert method(source, 3, i32, ptr)(source, sink) == 0
    assert method(sink, 3, i32, ptr)(sink, source) == 0
    n = 1024
    setup = Setup(0, 0, n, 48000)
    assert method(audio, 7, i32, ptr)(audio, c.byref(setup)) == 0
    assert method(component, 11, i32, c.c_uint8)(component, 1) == 0
    assert method(audio, 8, i32, c.c_uint8)(audio, 1) == 0
    try:
        baseline = rest_pixels()
        assert all(rgb[0] > 170 for rgb in baseline), baseline
        inputs = [(c.c_float*n)(*(a*math.sin(2*math.pi*k*j/n) for j in range(n))) for a,k in ((.24,11),(.16,17))]
        bus_in = Bus(2, 0, (fptr*2)(*inputs))
        bus_out = Bus(2, 0, (fptr*2)((c.c_float*n)(), (c.c_float*n)()))
        data = Process(0, 0, n, 1, 1, c.pointer(bus_in), c.pointer(bus_out))
        for _ in range(10):
            assert method(audio, 9, i32, ptr)(audio, c.byref(data)) == 0
            time.sleep(.016)
            moving = rest_pixels()
        assert all(rgb[0] < 60 for rgb in moving), moving
        assert method(audio, 8, i32, c.c_uint8)(audio, 0) == 0
        deadline = time.monotonic() + 2
        while rest_pixels() != baseline:
            assert time.monotonic() < deadline, 'VU needles did not return to rest'
            time.sleep(.016)
        print('PASS: VST3 output moves both VU needles and restores the idle display on stop', flush=True)
        check_soundstage_edits(child, component, audio, setup, data)
    finally:
        assert method(component, 11, i32, c.c_uint8)(component, 0) == 0
        assert method(sink, 4, i32, ptr)(sink, source) == 0
        assert method(source, 4, i32, ptr)(source, sink) == 0
        for obj in (source, sink, audio):
            method(obj, 2, u32)(obj)
        assert method(component, 4, i32)(component) == 0
        assert method(component, 2, u32)(component) == 0


parent = ptr()
try:
    assert method(controller, 3, i32, ptr)(controller, None) == 0
    view = method(controller, 17, ptr, c.c_char_p)(controller, b'editor')
    assert view, 'createView did not return an editor'
    assert method(view, 3, i32, c.c_char_p)(view, b'HWND') == 0
    size = Rect()
    assert method(view, 9, i32, ptr)(view, c.byref(size)) == 0
    assert (size.right - size.left, size.bottom - size.top) == (1024, 736)
    parent = user32.CreateWindowExW(0x00000008, 'STATIC', 'DLM GUI host fixture', 0x00CF0000,
                                    0, 0, 1100, 800, None, None, None, None)
    assert parent, 'Could not create Win32 parent HWND'
    original_icon = user32.LoadIconW(None, ptr(32512))  # IDI_APPLICATION, shared handle
    assert original_icon
    for slot in (ICON_SMALL, ICON_BIG):
        user32.SendMessageW(parent, WM_SETICON, slot, original_icon)
        assert user32.SendMessageW(parent, WM_GETICON, slot, 0) == original_icon
    assert method(view, 4, i32, ptr, c.c_char_p)(view, parent, b'HWND') == 0, f'IPlugView::attached failed: {ui_last_error()!r}'
    for slot in (ICON_SMALL, ICON_BIG):
        assert user32.SendMessageW(parent, WM_GETICON, slot, 0) == original_icon, 'Unrelated host icon changed'
    child = user32.GetWindow(parent, 5)  # GW_CHILD
    assert child, 'DLM GUI did not create child HWND'
    for w, h in ((800,575),(1024,736)):
        rect = Rect(0,0,w,h)
        assert method(view, 10, i32, ptr)(view, c.byref(rect)) == 0
    assert user32.GetParent(child) == parent
    user32.ShowWindow(parent,5)
    wait_painted(child,402)
    check_reset(child)
    check_output_meters(child)
    if '--open-only' in sys.argv:
        palette = set()
        check_lights(child, controller, 402, palette)
        check_drag_latency(child,controller,4,146,364,402)
        for x,tab,index,px,py,right in ((555,510,24,106,500,None),
                                        (665,618,44,146,248,None),
                                        (812,726,50,615,326,935),
                                        (956,906,43,735,408,951)):
            click(child,x,29)
            wait_painted(child,tab)
            check_lights(child, controller, tab, palette)
            check_drag_latency(child,controller,index,px,py,tab,right)
        assert len(palette) == 33
        print('PASS: 24 knobs and 9 faders, distinct hues, rising LED and halo intensity, clean reset', flush=True)
        assert method(view,5,i32)(view) == 0
        assert not user32.GetWindow(parent,5), 'Child was not destroyed on detach'
        user32.ShowWindow(parent,0)
        assert method(view,4,i32,ptr,c.c_char_p)(view,parent,b'HWND') == 0, f'Reopen failed: {ui_last_error()!r}'
        child = user32.GetWindow(parent,5)
        assert child
        user32.ShowWindow(parent,5)
        wait_painted(child,906)
        assert method(view,5,i32)(view) == 0
        print('PASS: Win32 VST3 GUI visible, five tabs rendered, drag latency checked, clean detach/reopen')
        sys.exit(0)
    assert method(controller, 8, i32)(controller) == 54
    info = ParamInfo()
    assert method(controller, 9, i32, i32, ptr)(controller, 4, c.byref(info)) == 0
    original = method(controller, 14, c.c_double, u32)(controller, info.id)
    assert original <= 0.00001
    # Crossfeed rotary control: drag upward without jumping on mouse-down.
    x, y = 146, 364
    coords = (y << 16) | x
    user32.SendMessageW(child, 0x0201, 1, coords)  # WM_LBUTTONDOWN
    assert method(controller, 14, c.c_double, u32)(controller, info.id) == original
    coords = ((y - 90) << 16) | x
    user32.SendMessageW(child, 0x0200, 1, coords)  # WM_MOUSEMOVE
    user32.SendMessageW(child, 0x0202, 0, coords)  # WM_LBUTTONUP
    updated = method(controller, 14, c.c_double, u32)(controller, info.id)
    assert updated > 0.25, f'Mouse gesture did not update parameter: {updated}'
    # Navigate the old page groups and then exercise Soundstage.
    user32.SendMessageW(child, 0x0113, 0xD1A3, 0)  # repaint after the rotary gesture
    assert_painted(child, 402)
    assert_fader(child, controller, 12, 50, 314, 608, 402)
    for x, tab in ((555, 510), (665, 618), (812, 726), (956, 906)):
        click(child, x, 29)
        assert_painted(child, tab)
        if tab == 510:
            assert_fader(child, controller, 20, 532, 731, 167, tab)
            assert_fader(child, controller, 21, 773, 972, 167, tab)
        if tab == 906:
            assert_fader(child, controller, 43, 735, 951, 408, tab)
            click(child, 850, 568)  # Analyze valves, isolated DSP calibration
            assert_painted(child, tab)
    click(child, 812, 29)
    wait_painted(child, 726)
    # The factory preset starts with Soundstage enabled. Exercise enabling from off.
    assert method(controller, 9, i32, i32, ptr)(controller, 48, c.byref(info)) == 0
    assert method(controller, 15, i32, u32, c.c_double)(controller, info.id, 0.0) == 0
    for x, y in ((954, 111), (900, 328)):
        coords = (y << 16) | x
        user32.SendMessageW(child, 0x0201, 1, coords)
        user32.SendMessageW(child, 0x0202, 0, coords)
    assert method(controller, 9, i32, i32, ptr)(controller, 48, c.byref(info)) == 0
    assert method(controller, 14, c.c_double, u32)(controller, info.id) == 1.0
    assert method(controller, 9, i32, i32, ptr)(controller, 50, c.byref(info)) == 0
    assert method(controller, 14, c.c_double, u32)(controller, info.id) > 0.8
    for index in range(49, 54):
        assert_fader(child, controller, index, 615, 935, 224 + (index - 49) * 106, 726)
    user32.SendMessageW(child, 0x0113, 0xD1A3, 0)
    assert_painted(child, 726)
    assert method(view, 5, i32)(view) == 0
    assert user32.SetWindowTextW(parent, 'VST Effect Configuration')
    assert method(view, 4, i32, ptr, c.c_char_p)(view, parent, b'HWND') == 0, f'Editor reopen failed: {ui_last_error()!r}'
    child = user32.GetWindow(parent, 5)
    assert child, 'Editor reopen did not create HWND'
    wait_painted(child,726)
    pump()
    for slot in (ICON_SMALL, ICON_BIG):
        changed = user32.SendMessageW(parent, WM_GETICON, slot, 0)
        assert changed and changed != original_icon, 'Effect dialog still has host icon'
    assert method(view, 5, i32)(view) == 0
    for slot in (ICON_SMALL, ICON_BIG):
        assert user32.SendMessageW(parent, WM_GETICON, slot, 0) == original_icon, 'Host icon not restored'
    print('PASS: VST3 editor attached to HWND, five tabs visibly painted, nine faders at min/mid/max with filled tracks and metal thumb markers, mouse interaction, release, scoped effect dialog icons')
finally:
    if view:
        method(view, 2, u32)(view)
    if parent:
        user32.DestroyWindow(parent)
    if controller:
        method(controller, 4, i32)(controller)
        method(controller, 2, u32)(controller)
    method(factory, 2, u32)(factory)
    assert lib.ExitDll() == 1, "ExitDll failed"
