#!/usr/bin/env python3
"""Measure the actual VST3 host ABI, not the underlying DSP DLL."""
import argparse
from array import array
import ctypes as C
import hashlib
import json
import math
import os
from pathlib import Path
import platform
import statistics
import struct
import subprocess
import sys
import tempfile
import time

P, I, U, D, F = C.c_void_p, C.c_int32, C.c_uint32, C.c_double, C.c_float
FP = C.POINTER(F)
CALL = C.WINFUNCTYPE if os.name == 'nt' else C.CFUNCTYPE
SCENARIOS = ('fir', 'folded', 'threeband', 'full')


class ClassInfo(C.Structure):
    _fields_ = [('cid', C.c_char * 16), ('cardinality', I), ('category', C.c_char * 32), ('name', C.c_char * 64)]


class ParamInfo(C.Structure):
    _fields_ = [('id', U), ('title', C.c_uint16 * 128), ('shortTitle', C.c_uint16 * 128),
                ('units', C.c_uint16 * 128), ('steps', I), ('default', D), ('unit', I), ('flags', I)]


class Setup(C.Structure):
    _fields_ = [('mode', I), ('size', I), ('maxBlock', I), ('rate', D)]


class Bus(C.Structure):
    _fields_ = [('channels', I), ('silence', C.c_uint64), ('data', C.POINTER(FP))]


class Data(C.Structure):
    _fields_ = [('mode', I), ('size', I), ('frames', I), ('ni', I), ('no', I),
                ('input', C.POINTER(Bus)), ('output', C.POINTER(Bus)),
                ('paramIn', P), ('paramOut', P), ('inEvents', P), ('outEvents', P), ('context', P)]


def method(obj, slot, result, *args):
    if not obj:
        raise RuntimeError('null VST3 interface')
    table = C.cast(obj, C.POINTER(P))[0]
    address = C.cast(table, C.POINTER(P))[slot]
    if not address:
        raise RuntimeError(f'missing VST3 vtable slot {slot}')
    return CALL(result, P, *args)(address)


def ok(code, what):
    if code != 0:
        raise RuntimeError(f'{what}: VST3 status {code}')


def uid(a, b, d, e):
    if os.name == 'nt':
        data = a.to_bytes(4, 'little') + bytes((b >> 16 & 255, b >> 24 & 255, b & 255, b >> 8 & 255))
        data += d.to_bytes(4, 'big') + e.to_bytes(4, 'big')
    else:
        data = b''.join(x.to_bytes(4, 'big') for x in (a, b, d, e))
    return C.create_string_buffer(data, 16)


def load_state(component, values):
    raw = struct.pack('<III54d', 0x334d4c44, 2, 54, *values)
    position = 0
    stream_fn = CALL(I, P, P, I, C.POINTER(I))

    @stream_fn
    def read(_, dst, count, done):
        nonlocal position
        if count < 0 or position + count > len(raw):
            done[0] = 0
            return 1
        C.memmove(dst, raw[position:position + count], count)
        position += count
        done[0] = count
        return 0

    received = bytearray()

    @stream_fn
    def write(_, src, count, done):
        if count < 0 or len(received) + count > len(raw):
            done[0] = 0
            return 1
        received.extend(C.string_at(src, count))
        done[0] = count
        return 0

    table = (P * 5)(None, None, None, C.cast(read, P), C.cast(write, P))
    obj = (P * 1)(C.cast(table, P))
    stream = C.cast(obj, P)
    ok(method(component, 12, I, P)(component, stream), 'setState')
    ok(method(component, 13, I, P)(component, stream), 'getState')
    if received != raw:
        raise RuntimeError('VST3 state round trip differs')


def parameters(scenario, factor, tube_rate="full"):
    p = [0.] * 54
    p[2] = (factor.bit_length() - 2) / 5
    p[4], p[6], p[7] = .18, 2 / 3, 1.
    p[10] = float(scenario == 'folded')
    p[12] = .25
    p[16], p[18] = .5, 1.
    p[20], p[21] = (250. - 40.) / 1360., (3000. - 900.) / 11100.
    for i, (valve, topology, drive, bias, sag, wet) in enumerate(((2, 0, 14.1, .408, .2, .696),
                                                                  (1, 0, 14.8, .368, .2, .616),
                                                                  (3, 0, 27.6, .44, .2, 1.))):
        j = 22 + 6 * i
        p[j:j + 6] = [valve / 6, topology, drive / 36, (bias + 1) / 2, sag, wet]
    if scenario in ('threeband', 'full'):
        p[19] = 1.
        p[40] = .5 if tube_rate == "fast8" else float(tube_rate == "fast")
    if scenario == 'full':
        p[5], p[8], p[11], p[42], p[43], p[47] = .25, 1., 1., 1., 11. / 11.9, .25
        p[48:54] = [1., .85, .8, .75, .65, .8]
    return p


class Host:
    def __init__(self, path):
        self.directory = os.add_dll_directory(str(path.parent)) if os.name == 'nt' else None
        self.lib = C.CDLL(str(path))
        self.factory = self.comp = self.ctrl = self.audio = None
        self.active = self.processing = False
        self.initialized = False
        try:
            if os.name == 'nt':
                self.lib.InitDll.argtypes, self.lib.InitDll.restype = [], I
                self.lib.ExitDll.argtypes, self.lib.ExitDll.restype = [], I
                self.initialized = bool(self.lib.InitDll())
            else:
                self.lib.ModuleEntry.argtypes, self.lib.ModuleEntry.restype = [P], I
                self.lib.ModuleExit.argtypes, self.lib.ModuleExit.restype = [], I
                self.initialized = bool(self.lib.ModuleEntry(None))
            if not self.initialized:
                raise RuntimeError('VST3 module initialization failed')
            self.lib.GetPluginFactory.argtypes, self.lib.GetPluginFactory.restype = [], P
            self.factory = self.lib.GetPluginFactory()
            if method(self.factory, 4, I)(self.factory) != 2:
                raise RuntimeError('expected two VST3 classes')
            self.classes = []
            for i in range(2):
                ci = ClassInfo()
                ok(method(self.factory, 5, I, I, P)(self.factory, i, C.byref(ci)), 'getClassInfo')
                self.classes.append(C.string_at(C.addressof(ci) + ClassInfo.cid.offset, 16))
            self.ctrl = self.create(1)
            ok(method(self.ctrl, 3, I, P)(self.ctrl, None), 'initialize controller')
            if method(self.ctrl, 8, I)(self.ctrl) != 54:
                raise RuntimeError('expected 54 parameters; use a compatible Soundstage build')
            self.ids = []
            for i in range(54):
                pi = ParamInfo()
                ok(method(self.ctrl, 9, I, I, P)(self.ctrl, i, C.byref(pi)), 'getParameterInfo')
                self.ids.append(pi.id)
            if len(set(self.ids)) != 54:
                raise RuntimeError('duplicate parameter IDs')
        except BaseException:
            self.close()
            raise

    def create(self, index):
        result = P()
        cid = C.create_string_buffer(self.classes[index], 16)
        unknown = uid(0, 0, 0xC0000000, 0x46)
        ok(method(self.factory, 6, I, P, P, P)(self.factory, C.cast(cid, P), C.cast(unknown, P), C.byref(result)), 'createInstance')
        if not result:
            raise RuntimeError('empty instance')
        return result

    def start(self, scenario, factor, rate, block, tube_rate="full"):
        self.comp = self.create(0)
        ok(method(self.comp, 3, I, P)(self.comp, None), 'initialize component')
        load_state(self.comp, parameters(scenario, factor, tube_rate))
        self.audio = P()
        iid = uid(0x42043F99, 0xB7DA453C, 0xA569E79D, 0x9AAEC33D)
        ok(method(self.comp, 0, I, P, P)(self.comp, C.cast(iid, P), C.byref(self.audio)), 'query IAudioProcessor')
        if method(self.audio, 6, U)(self.audio) != 173:
            raise RuntimeError('reported latency is not 173 samples')
        ok(method(self.audio, 7, I, P)(self.audio, C.byref(Setup(0, 0, block, rate))), 'setupProcessing')
        for direction in (0, 1):
            ok(method(self.comp, 10, I, I, I, I, C.c_uint8)(self.comp, 0, direction, 0, 1), 'activateBus')
        ok(method(self.comp, 11, I, C.c_uint8)(self.comp, 1), 'setActive')
        self.active = True
        ok(method(self.audio, 8, I, C.c_uint8)(self.audio, 1), 'setProcessing')
        self.processing = True

    def stop(self):
        if self.processing:
            ok(method(self.audio, 8, I, C.c_uint8)(self.audio, 0), 'stopProcessing')
            self.processing = False
        if self.active:
            ok(method(self.comp, 11, I, C.c_uint8)(self.comp, 0), 'setInactive')
            self.active = False
        if self.audio:
            method(self.audio, 2, U)(self.audio)
            self.audio = None
        if self.comp:
            ok(method(self.comp, 4, I)(self.comp), 'terminate component')
            method(self.comp, 2, U)(self.comp)
            self.comp = None

    def close(self):
        self.stop()
        if self.ctrl:
            ok(method(self.ctrl, 4, I)(self.ctrl), 'terminate controller')
            method(self.ctrl, 2, U)(self.ctrl)
            self.ctrl = None
        if self.factory:
            method(self.factory, 2, U)(self.factory)
            self.factory = None
        if self.initialized:
            status = self.lib.ExitDll() if os.name == 'nt' else self.lib.ModuleExit()
            self.initialized = False
            if not status:
                raise RuntimeError('VST3 module shutdown failed (possible live resources)')
        if self.directory:
            self.directory.close()
            self.directory = None


def measure(host, args, scenario, factor, signal_path):
    host.start(scenario, factor, args.rate, args.block, args.tube_rate)
    try:
        block, rate = args.block, args.rate
        left, right, ol, or_ = ((F * block)() for _ in range(4))
        ip, op = (FP * 2)(left, right), (FP * 2)(ol, or_)
        bi, bo = Bus(2, 0, ip), Bus(2, 0, op)
        data = Data(0, 0, block, 1, 1, C.pointer(bi), C.pointer(bo), None, None, None, None, None)
        process = method(host.audio, 9, I, P)
        src_l = (F * (rate + block))(*(.25 * math.sin(2 * math.pi * 220 * i / rate) + .16 * math.cos(2 * math.pi * 3200 * i / rate) for i in range(rate + block)))
        src_r = (F * (rate + block))(*(.24 * math.sin(2 * math.pi * 440 * i / rate + .4) + .14 * math.cos(2 * math.pi * 1700 * i / rate) for i in range(rate + block)))
        size = C.sizeof(left)
        silence = (F * block)()
        times, peak, energy = [], 0., 0.
        with signal_path.open('wb') as stream:
            for i in range(args.warmup + args.blocks):
                # Include silence and quiet tails; the timed part is only the native host call.
                offset = ((i * block) % rate) * C.sizeof(F)
                quiet = i >= args.warmup + args.blocks * 3 // 4
                C.memmove(left, silence if quiet else C.byref(src_l, offset), size)
                C.memmove(right, silence if quiet else C.byref(src_r, offset), size)
                start = time.perf_counter_ns()
                status = process(host.audio, C.byref(data))
                elapsed = time.perf_counter_ns() - start
                ok(status, 'process')
                if i < args.warmup:
                    continue
                times.append(elapsed)
                for channel in (ol, or_):
                    if not all(map(math.isfinite, channel)):
                        raise RuntimeError('nonfinite VST3 output')
                    peak = max(peak, max(map(abs, channel)))
                    energy += sum(x * x for x in channel)
                    stream.write(bytes(channel))
        if peak <= 1e-8:
            raise RuntimeError('VST3 output is silent')
        deadline = 1e9 * block / rate
        times.sort()
        return {'scenario': scenario, 'factor': factor, 'mean_ms': statistics.mean(times) / 1e6,
                'p95_ms': times[math.ceil(.95 * len(times)) - 1] / 1e6, 'max_ms': times[-1] / 1e6,
                'deadline_ms': deadline / 1e6, 'misses': sum(t > deadline for t in times),
                'peak': peak, 'rms': math.sqrt(energy / (2 * block * args.blocks))}
    finally:
        host.stop()


def worker(args):
    if C.sizeof(P) != 8 or sys.byteorder != 'little':
        raise RuntimeError('64-bit little-endian host required')
    path = args.plugin.resolve(strict=True)
    host = Host(path)
    rows = []
    try:
        for scenario in args.scenario:
            for factor in args.depths:
                signal = args.worker / f'{scenario}-{factor}.f32'
                row = measure(host, args, scenario, factor, signal)
                rows.append(row)
                print(f'{path.name}: {scenario:10} {factor:2}x p95={row["p95_ms"]:.3f} ms misses={row["misses"]}', flush=True)
    finally:
        host.close()
    result = {'plugin': str(path), 'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
              'class_ids': [x.hex() for x in host.classes], 'parameter_ids': host.ids,
              'latency': 173, 'tube_rate': args.tube_rate, 'rows': rows, 'shutdown': 'PASS'}
    (args.worker / 'result.json').write_text(json.dumps(result), encoding='utf-8')


def compare(a, b):
    peak = total = 0.
    count = 0
    with a.open('rb') as fa, b.open('rb') as fb:
        while True:
            ba, bb = fa.read(65536), fb.read(65536)
            if len(ba) != len(bb):
                raise RuntimeError('signal lengths differ')
            if not ba:
                break
            x, y = array('f'), array('f')
            x.frombytes(ba)
            y.frombytes(bb)
            for u, v in zip(x, y):
                delta = u - v
                peak = max(peak, abs(delta))
                total += delta * delta
                count += 1
    if not count:
        raise RuntimeError('empty signal')
    return peak, math.sqrt(total / count)


def run_worker(path, directory, args):
    directory.mkdir()
    cmd = [sys.executable, str(Path(__file__).resolve()), '--plugin', str(path.resolve(strict=True)),
           '--worker', str(directory), '--rate', str(args.rate), '--block', str(args.block),
           '--blocks', str(args.blocks), '--warmup', str(args.warmup),
           '--depths', *map(str, args.depths), '--scenario', *args.scenario, '--tube-rate', args.tube_rate]
    # Separate processes are essential when two DLL bundles have the same dependency names.
    subprocess.run(cmd, check=True)
    return json.loads((directory / 'result.json').read_text(encoding='utf-8'))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--plugin', required=True, type=Path)
    parser.add_argument('--baseline', type=Path, help='previous compatible 54-parameter VST3 binary')
    parser.add_argument('--rate', type=int, default=48000)
    parser.add_argument('--block', type=int, default=256)
    parser.add_argument('--blocks', type=int, default=300)
    parser.add_argument('--warmup', type=int, default=32)
    parser.add_argument('--depths', type=int, nargs='+', choices=(2, 4, 8, 16, 32, 64), default=[8, 16, 32, 64])
    parser.add_argument('--scenario', nargs='+', choices=SCENARIOS, default=list(SCENARIOS))
    parser.add_argument('--tube-rate', choices=('full', 'fast', 'fast8'), default='full',
                        help='full uses the selected factor, fast caps tubes at 16x, fast8 caps them at 8x')
    parser.add_argument('--max-load', type=float, default=.8, help='maximum P95 fraction of block deadline')
    parser.add_argument('--peak-tolerance', type=float, default=2e-5)
    parser.add_argument('--rms-tolerance', type=float, default=2e-6)
    parser.add_argument('--report', type=Path, default=Path('realtime-acceptance.json'))
    parser.add_argument('--worker', type=Path, help=argparse.SUPPRESS)
    args = parser.parse_args()
    if not 8000 <= args.rate <= 384000 or not 1 <= args.block <= 8192 or args.blocks < 4 or args.warmup < 0:
        parser.error('invalid rate/block/count')
    if not all(math.isfinite(x) and x >= 0 for x in (args.peak_tolerance, args.rms_tolerance)) or not 0 < args.max_load <= 1:
        parser.error('invalid acceptance thresholds')
    if len(set(args.depths)) != len(args.depths) or len(set(args.scenario)) != len(args.scenario):
        parser.error('duplicate depth/scenario')
    if args.worker:
        worker(args)
        return 0
    report = {'format': 'CHORDlike-REALTIME-ACCEPTANCE-v1', 'host': platform.platform(), 'machine': platform.machine(),
              'processor': platform.processor() or os.environ.get('PROCESSOR_IDENTIFIER', ''),
              'rate': args.rate, 'block': args.block, 'blocks': args.blocks, 'warmup': args.warmup,
              'max_p95_load': args.max_load, 'tube_rate': args.tube_rate, 'peak_tolerance': args.peak_tolerance,
              'rms_tolerance': args.rms_tolerance, 'status': 'FAIL'}
    try:
        with tempfile.TemporaryDirectory(prefix='chord-vst3-accept-') as tmp:
            work = Path(tmp)
            candidate = run_worker(args.plugin, work / 'candidate', args)
            report['candidate'] = candidate
            old = run_worker(args.baseline, work / 'baseline', args) if args.baseline else None
            report['baseline'] = old
            if old and (candidate['class_ids'], candidate['parameter_ids']) != (old['class_ids'], old['parameter_ids']):
                raise RuntimeError('VST3 class or parameter IDs changed')
            if old and candidate['sha256'] == old['sha256']:
                raise RuntimeError('baseline and candidate binaries are identical')
            passed = True
            for i, row in enumerate(candidate['rows']):
                row['realtime'] = row['misses'] == 0 and row['p95_ms'] <= row['deadline_ms'] * args.max_load
                passed &= row['realtime']
                if old:
                    key = f'{row["scenario"]}-{row["factor"]}.f32'
                    peak, rms = compare(work / 'candidate' / key, work / 'baseline' / key)
                    row.update({'delta_peak': peak, 'delta_rms': rms, 'parity': peak <= args.peak_tolerance and rms <= args.rms_tolerance,
                                'speedup': old['rows'][i]['mean_ms'] / max(1e-12, row['mean_ms'])})
                    passed &= row['parity']
                else:
                    row['parity'] = 'NOT_RUN'
                print(f'{row["scenario"]:10} {row["factor"]:2}x RT={row["realtime"]} parity={row["parity"]}')
            report['status'] = 'PASS' if passed and old else 'INCOMPLETE' if passed else 'FAIL'
    except (OSError, RuntimeError, subprocess.CalledProcessError, ValueError) as e:
        report['error'] = str(e)
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(report, indent=2, allow_nan=False) + '\n', encoding='utf-8')
    print(f'{report["status"]}: {args.report.resolve()}')
    return {'PASS': 0, 'FAIL': 1, 'INCOMPLETE': 2}[report['status']]


if __name__ == '__main__':
    sys.exit(main())
