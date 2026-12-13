#!/usr/bin/env python3
import argparse
import ctypes as C
import math
import statistics
import time
from pathlib import Path

from test_port import configured, render

P, U, F = C.c_void_p, C.c_uint32, C.c_float


def check_decay(lib):
    # A 15 ms smoother approaching zero reaches subnormal doubles after
    # about 10.6 s. Use a low host rate to exercise that many time constants
    # cheaply, measuring the audio thread independently of wall-clock stalls.
    rate, block = 8000, 1000
    h = lib.live_create_ex(rate, 5, 2, 3, .25)
    assert h
    try:
        assert lib.live_tube_routing(h, 1) == 1
        for b in range(3):
            assert lib.live_band_config(h, b, b + 1, b % 2, 12., -.5, 1., .8) == 1
        lib.live_reset(h)
        for b in range(3):
            assert lib.live_band_config(h, b, b + 1, b % 2, 12., 0., 0., .8) == 1
        signal = (F * block)(*(.25 * math.sin(2 * math.pi * 440 * i / rate) for i in range(block)))
        left, right = (F * block)(), (F * block)()
        before = lib.dlm_native_allocations()
        times = []
        for _second in range(15):
            start = time.thread_time_ns()
            for _ in range(rate // block):
                C.memmove(left, signal, C.sizeof(signal))
                C.memmove(right, signal, C.sizeof(signal))
                assert lib.live_process_full(h, left, right, block, 0., 1., 0., 0, 0, 0., 0., 0., 1., 1.) == 1
            times.append(time.thread_time_ns() - start)
            for channel in (left, right):
                assert all(map(math.isfinite, channel)) and max(map(abs, channel)) > 1e-4
        assert lib.dlm_native_allocations() == before
        early, late = statistics.median(times[4:9]), statistics.median(times[12:])
        assert early > 0 and 0 < late < 2 * early, (early, late)
        print(f'PASS 64x Full Rate Bias/Sag decay, late/early CPU ratio {late / early:.3f}')
    finally:
        lib.live_destroy(h)
        assert lib.dlm_native_live_allocations() == 0


def check_fast8(lib):
    # Compare the upper FIR stages with the original impulse response while
    # the bands are dry. A one-sample centering error also changes the peak.
    def impulse(depth, mode):
        h = lib.live_create_ex(48000., depth, 0, 0, .25)
        assert h
        try:
            assert lib.live_tube_cpu_mode(h, mode) == 1
            assert lib.live_tube_routing(h, 1) == 1
            lib.live_reset(h)
            n = 3072
            left, right = (F * n)(), (F * n)()
            left[2048], right[2048] = 1., -.5
            assert lib.live_process_full(h, left, right, n, 0., 1., 0., 0, 0, 0., 0., 0., 0., 0.) == 1
            assert max(range(n), key=lambda k: abs(left[k])) == 2048 + lib.live_latency()
            return list(left) + list(right)
        finally:
            lib.live_destroy(h)

    for depth in (2, 3, 4, 5):
        original, fast = impulse(depth, 0), impulse(depth, 2)
        assert max(abs(a - b) for a, b in zip(original, fast)) < 3e-6
        if depth == 2:
            assert original == fast
    assert lib.live_latency_final() == 173

    # A running Fast 8x -> Full switch must not replay old LR4 state at
    # eight times the rate. Reverse requests exactly at the fade boundary.
    h = lib.live_create_ex(48000., 5, 0, 0, .25)
    assert h
    try:
        assert lib.live_tube_cpu_mode(h, 2) == 1
        assert lib.live_tube_routing(h, 1) == 1
        for b, (typ, wet) in enumerate(((1, .58), (1, .377), (4, 1.))):
            assert lib.live_band_config(h, b, typ, int(b != 0), 11., -.5, 1., wet) == 1
        assert lib.live_band_frequency(h, 408., 6467.) == 1
        lib.live_reset(h)
        before = lib.dlm_native_allocations()
        at, signal = 0, []
        for mode, n in ((2, 8411), (0, 8411), (2, 128), (1, 257), (2, 17), (1, 7), (2, 2048)):
            assert lib.live_tube_cpu_mode(h, mode) == 1
            left = (F * n)(*(.32 * math.sin(i * math.pi / 20) for i in range(at, at + n)))
            right = (F * n)(*(.32 * math.sin(i * math.pi / 20 + .3) for i in range(at, at + n)))
            assert lib.live_process_full(h, left, right, n, 0., 1., 0., 0, 0, 0., 0., 0., 0., 0.) == 1
            signal.extend(left)
            at += n
        assert lib.dlm_native_allocations() == before
        assert all(map(math.isfinite, signal))
        assert .28 < max(map(abs, signal[8000:])) < .36
        assert max(abs(a - b) for a, b in zip(signal[8000:], signal[8001:])) < .065
    finally:
        lib.live_destroy(h)
        assert lib.dlm_native_live_allocations() == 0
    print('PASS Fast 8x impulse, latency and live valve rate changes')


def test(lib, decay=False):
    for name, args in (
        ('live_tube_cpu_mode', [P, U]),
        ('live_tube_routing', [P, U]),
        ('live_tube_config', [P, U, U, F, F, F, F]),
        ('live_band_config', [P, U, U, U, F, F, F, F]),
        ('live_band_frequency', [P, F, F]),
        ('live_request_mode', [P, U, U, U, F]),
    ):
        f = getattr(lib, name)
        f.argtypes, f.restype = args, U

    def scenario(depth, dac, pulse, route, fast, change, sweep=False, *, split):
        h = lib.live_create_ex(48000., depth, pulse, dac, .25)
        assert h
        try:
            assert lib.live_tube_cpu_mode(h, fast) == 1
            assert lib.live_tube_routing(h, route) == 1
            assert lib.live_tube_config(h, 6, 1, 21., -.3, .7, .8) == 1
            for b in range(3):
                assert lib.live_band_config(h, b, b + 1, b % 2, 17. + b, .2, .4, .75) == 1
            if sweep:
                # Start in the 25 ms routing fade with the crossover in motion.
                assert lib.live_band_frequency(h, 408.22, 6467.15) == 1
            else:
                lib.live_reset(h)
            n = 2048
            before = lib.dlm_native_allocations()
            assert lib.live_process_full(h, None, None, 0, .27, .76, -2., 3, 2, .52, .63, .49, .31, .66) == 1
            assert lib.dlm_native_allocations() == before
            out = [render(lib, h, n, split)]
            if change:
                assert lib.live_band_frequency(h, 770., 4200.) == 1
                assert lib.live_tube_config(h, 2, 0, 7., .6, .3, .9) == 1
                assert lib.live_band_config(h, 1, 5, 1, 25., -.6, .5, .6) == 1
                if sweep:
                    out.append(render(lib, h, 259, split))
                    assert lib.live_band_frequency(h, 40., 12000.) == 1
                    assert lib.live_request_mode(h, 4 if depth == 5 else 5, 2, 3, .25) == 1
                else:
                    assert lib.live_request_mode(h, 3 if depth == 5 else 5, 1, 2, .3) == 1
                out.append(render(lib, h, n, split))
                assert lib.live_tube_routing(h, 1-route) == 1
                assert lib.live_tube_cpu_mode(h, int(not fast)) == 1
                out.append(render(lib, h, n, split))
            return out
        finally:
            lib.live_destroy(h)
            assert lib.dlm_native_live_allocations() == 0

    for case in ((3, 0, 0, 0, 0, False), (4, 1, 0, 1, 0, False),
                 (5, 2, 0, 1, 0, True), (5, 3, 0, 1, 0, True),
                 (5, 3, 2, 1, 1, True, True), (4, 3, 2, 1, 0, True, True),
                 (5, 0, 1, 1, 1, True), (5, 0, 2, 0, 0, True),
                 (5, 3, 2, 1, 2, True, True), (4, 2, 0, 1, 2, True),
                 (3, 0, 1, 1, 2, True), (5, 1, 0, 0, 2, True)):
        expected = scenario(*case, split=1)
        for split in (7, 8, 17, 257):
            actual = scenario(*case, split=split)
            assert expected == actual, (case, split)
        print('PASS exact block partition, allocation and state parity:', case, flush=True)

    check_fast8(lib)
    if decay:
        check_decay(lib)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--library', type=Path, required=True)
    parser.add_argument('--check-decay', action='store_true', help='also time a 15-second 64x valve fade')
    args = parser.parse_args()
    test(configured(args.library), args.check_decay)
