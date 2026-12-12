#!/usr/bin/env python3
import argparse
import ctypes as C
import math
import os
from pathlib import Path
import statistics
import time

P, U, F, D, S, B = C.c_void_p, C.c_uint32, C.c_float, C.c_double, C.c_size_t, C.c_bool
A = C.POINTER(F)
SCENARIOS = ('fir', 'threeband', 'full')


def open_library(path):
    path = path.resolve(strict=True)
    directory = os.add_dll_directory(str(path.parent)) if os.name == 'nt' else None
    lib = C.CDLL(str(path))
    def bind(name, args, result):
        fn = getattr(lib, name)
        fn.argtypes, fn.restype = args, result
        return fn
    api = {
        'lib': lib, 'directory': directory,
        'create': bind('live_create_ex', [D,U,U,U,F], P),
        'destroy': bind('live_destroy', [P], None),
        'fast': bind('live_fast_mode', [P,B], U),
        'cpu': bind('live_tube_cpu_mode', [P,U], U),
        'routing': bind('live_tube_routing', [P,U], U),
        'freq': bind('live_band_frequency', [P,F,F], U),
        'band': bind('live_band_config', [P,U,U,U,F,F,F,F], U),
        'full': bind('live_process_full', [P,A,A,S,F,F,F,U,U,F,F,F,F,F], U),
        'allocations': bind('dlm_native_allocations', [], C.c_uint64),
        'live': bind('dlm_native_live_allocations', [], C.c_uint64),
        'error': bind('dlm_native_last_error', [], C.c_char_p),
    }
    if hasattr(lib, 'dlm_native_thread_init'):
        bind('dlm_native_thread_init', [], C.c_uint64)()
    if hasattr(lib, 'live_spatial_create'):
        api.update({
            'stage_create': bind('live_spatial_create', [D], P),
            'stage_config': bind('live_spatial_config', [P,B,F,F,F,F,F], None),
            'stage_destroy': bind('live_spatial_destroy', [P], None),
            'final': bind('live_process_final_spatial', [P,P,A,A,S,F,F,F,U,U,F,F,F,F,F,B,B,F], U),
        })
    return api


def run(api, scenario, factor, args, capture):
    if scenario == 'full' and 'final' not in api:
        raise RuntimeError('full scenario requires the Binaural Soundstage DLL')
    rate, block = args.rate, args.block
    depth = factor.bit_length()-2
    before_live = api['live']()
    h = api['create'](rate, depth, 0, 2 if scenario == 'full' else 0, .25 if scenario == 'full' else 0.)
    if not h:
        raise RuntimeError(api['error']())
    stage = None
    try:
        def check(value):
            if value != 1:
                raise RuntimeError(api['error']())
        check(api['fast'](h, False))
        check(api['cpu'](h, 0))
        if scenario != 'fir':
            check(api['routing'](h, 1))
            check(api['freq'](h, 250., 3000.))
            for i, settings in enumerate(((2,0,14.1,.408,.2,.696),(1,0,14.8,.368,.2,.616),(3,0,27.6,.44,.2,1.))):
                check(api['band'](h,i,*settings))
        if scenario == 'full':
            stage = api['stage_create'](rate)
            if not stage:
                raise RuntimeError(api['error']())
            api['stage_config'](stage,True,.85,.8,.75,.65,.8)
        left, right = (F*block)(), (F*block)()
        size = C.sizeof(left)
        period = max(1, int(rate))
        n = period+block
        source_l = (F*n)(*(.25*math.sin(2*math.pi*220*i/rate)+.16*math.cos(2*math.pi*3200*i/rate) for i in range(n)))
        source_r = (F*n)(*(.24*math.sin(2*math.pi*440*i/rate+.4)+.14*math.cos(2*math.pi*1700*i/rate) for i in range(n)))
        controls = (.18,1.,0.,0,0,0.,0.,0.,.25 if scenario == 'full' else 0.,.25 if scenario == 'full' else 0.)
        timings, output = [], []
        allocation_start = api['allocations']()
        for i in range(args.warmup+args.blocks):
            offset = ((i*block)%period)*C.sizeof(F)
            C.memmove(left,C.byref(source_l,offset),size)
            C.memmove(right,C.byref(source_r,offset),size)
            start = time.perf_counter_ns()
            if scenario == 'full':
                status = api['final'](h,stage,left,right,block,*controls,False,True,-1.)
            else:
                status = api['full'](h,left,right,block,*controls)
            elapsed = time.perf_counter_ns()-start
            check(status)
            if i >= args.warmup:
                timings.append(elapsed)
                if capture:
                    output.extend(left);output.extend(right)
        allocations = api['allocations']()-allocation_start
        if capture and not all(map(math.isfinite,output)):
            raise RuntimeError('non-finite output')
        deadline = 1e9*block/rate
        times = sorted(timings)
        return {'mean':statistics.mean(times), 'p95':times[math.ceil(.95*len(times))-1],
                'max':times[-1], 'misses':sum(t>deadline for t in times), 'deadline':deadline,
                'allocations':allocations, 'output':output}
    finally:
        if stage: api['stage_destroy'](stage)
        api['destroy'](h)
        if api['live']() != before_live:
            raise RuntimeError('DSP allocation leak')


def main():
    parser=argparse.ArgumentParser(description='Measure actual DLM DSP block latency, with optional baseline signal comparison.')
    parser.add_argument('--library',type=Path,required=True,help='DSP DLL from the bundle build, not the monolithic VST3')
    parser.add_argument('--baseline',type=Path,help='previous DSP DLL built with the same settings')
    parser.add_argument('--rate',type=int,default=48000)
    parser.add_argument('--block',type=int,default=256)
    parser.add_argument('--blocks',type=int,default=100)
    parser.add_argument('--warmup',type=int,default=12)
    parser.add_argument('--depths',nargs='+',type=int,choices=(2,4,8,16,32,64),default=[8,16,32,64])
    parser.add_argument('--scenario',nargs='+',choices=SCENARIOS,default=list(SCENARIOS))
    args=parser.parse_args()
    if not 8000 <= args.rate <= 384000 or not 1 <= args.block <= 8192 or args.blocks < 1 or args.warmup < 0:
        parser.error('invalid rate/block/count')
    new=open_library(args.library)
    old=open_library(args.baseline) if args.baseline else None
    print(f'{args.rate} Hz, {args.block} frames, {args.blocks} measured blocks, deadline {1000*args.block/args.rate:.3f} ms')
    print('mode          OS      mean ms    p95 ms    max ms   deadline misses   RT load   allocs')
    def show(label, factor, result):
        print(f'{label:12} {factor:3}x {result["mean"]/1e6:10.3f} {result["p95"]/1e6:9.3f} {result["max"]/1e6:9.3f} '
              f'{result["misses"]:8}/{args.blocks:<6} {100*result["mean"]/result["deadline"]:8.1f}% {result["allocations"]:7}')
    for scenario in args.scenario:
        for factor in args.depths:
            previous=run(old,scenario,factor,args,True) if old else None
            current=run(new,scenario,factor,args,old is not None)
            if previous: show(scenario+' old',factor,previous)
            show(scenario,factor,current)
            if previous:
                diff=[a-b for a,b in zip(current['output'],previous['output'])]
                peak=max(map(abs,diff),default=0.)
                rms=math.sqrt(sum(x*x for x in diff)/max(1,len(diff)))
                print(f'  speedup {previous["mean"]/max(1,current["mean"]):.3f}x; signal max |delta|={peak:.8g}, RMS={rms:.8g}')
            if current['allocations']:
                raise RuntimeError('DSP processing allocated memory')


if __name__ == '__main__':
    main()
