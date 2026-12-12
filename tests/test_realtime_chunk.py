#!/usr/bin/env python3
import argparse
import ctypes as C
from pathlib import Path

from test_port import configured, render

P, U, F = C.c_void_p, C.c_uint32, C.c_float


def test(lib):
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

    def scenario(depth, dac, pulse, route, fast, change, split):
        h = lib.live_create_ex(48000., depth, pulse, dac, .25)
        assert h
        try:
            assert lib.live_tube_cpu_mode(h, fast) == 1
            assert lib.live_tube_routing(h, route) == 1
            assert lib.live_tube_config(h, 6, 1, 21., -.3, .7, .8) == 1
            for b in range(3):
                assert lib.live_band_config(h, b, b + 1, b % 2, 17. + b, .2, .4, .75) == 1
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
                assert lib.live_request_mode(h, 3 if depth == 5 else 5, 1, 2, .3) == 1
                out.append(render(lib, h, n, split))
                assert lib.live_tube_routing(h, 1-route) == 1
                assert lib.live_tube_cpu_mode(h, 1-fast) == 1
                out.append(render(lib, h, n, split))
            return out
        finally:
            lib.live_destroy(h)
            assert lib.dlm_native_live_allocations() == 0

    for case in ((3, 0, 0, 0, 0, False), (4, 1, 0, 1, 0, False),
                 (5, 2, 0, 1, 0, True), (5, 3, 0, 1, 0, True),
                 (5, 0, 1, 1, 1, True), (5, 0, 2, 0, 0, True)):
        expected = scenario(*case, 1)
        for split in (7, 8, 17, 257):
            actual = scenario(*case, split)
            assert expected == actual, (case, split)
        print('PASS exact block partition, allocation and state parity:', case, flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--library', type=Path, required=True)
    test(configured(parser.parse_args().library))
