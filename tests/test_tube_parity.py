#!/usr/bin/env python3
"""Run against the freshly built DSP library, not the bundled old binary."""
import argparse
import ctypes as C
import math
import os
from pathlib import Path
import subprocess
import tempfile

p=argparse.ArgumentParser()
p.add_argument('--library',type=Path,required=True)
p.add_argument('--reference-dir',type=Path,help='Original PLUGIN root with Source/DSP')
p.add_argument('--cxx',default='g++')
a=p.parse_args()
path=a.library.resolve()
assert path.is_file(),path
if os.name=='nt': dll_path=os.add_dll_directory(str(path.parent))
l=C.CDLL(str(path))
P,U,F,D,S,B=C.c_void_p,C.c_uint32,C.c_float,C.c_double,C.c_size_t,C.c_bool
A=C.POINTER(F)
def fn(name,args,ret):
    f=getattr(l,name);f.argtypes=args;f.restype=ret;return f
create=fn('live_create_ex',[D,U,U,U,F],P)
destroy=fn('live_destroy',[P],None)
cpu=fn('live_tube_cpu_mode',[P,U],U)
request=fn('live_request_mode',[P,U,U,U,F],U)
band=fn('live_band_config',[P,U,U,U,F,F,F,F],U)
frequency=fn('live_band_frequency',[P,F,F],U)
routing=fn('live_tube_routing',[P,U],U)
config=fn('live_tube_config',[P,U,U,F,F,F,F],U)
process=fn('live_process_full',[P,A,A,S,F,F,F,U,U,F,F,F,F,F],U)
alloc=fn('dlm_native_allocations',[],C.c_uint64)
last_error=fn('dlm_native_last_error',[],C.c_char_p)
fn('dlm_native_thread_init',[],None)()

def offset(record,field): return fn(f'dlm_native_offset_{record}_{field}',[],S)()
def get(h,record,field,t):return t.from_address(h+offset(record,field)).value

def run(h,n):
    left=(F*n)(*[.2*math.sin(i*.071)+.1*math.sin(i*.23) for i in range(n)])
    right=(F*n)(*[.2*math.cos(i*.037) for i in range(n)])
    before=alloc()
    assert process(h,left,right,n,0,1,0,0,0,0,0,0,0,0)==1,last_error()
    assert alloc()==before,'audio callback allocated'
    assert all(map(math.isfinite,left)) and all(map(math.isfinite,right))

def check_rate(h,sr,depth,fast):
    actual=sr*(2<<min(depth,(5,3,2)[fast]))
    bounded=min(6144000,max(16000,actual))
    bands=h+offset('Engine','threeBand')
    tube=h+offset('Engine','tube')
    assert get(h,'Engine','depth',S)==depth
    assert get(bands,'ThreeBand','rate',D)==bounded
    assert math.isclose(get(tube,'Tube','envelopeAttack',D),-math.expm1(-1/(.004*bounded)),rel_tol=1e-8)
    assert math.isclose(get(tube,'Tube','envelopeRelease',D),-math.expm1(-1/(.080*bounded)),rel_tol=1e-8)
    assert math.isclose(get(tube,'Tube','smoothing',D),-math.expm1(-1/(.015*bounded)),rel_tol=1e-8)
    assert math.isclose(get(h,'Engine','tubeRouteStep',D),1/(.025*actual),rel_tol=1e-12)
    size=fn('dlm_native_sizeof_Tube',[],S)()
    for i in range(3):
        stage=bands+offset('ThreeBand','stages')+i*size
        assert math.isclose(get(stage,'Tube','transitionStep',D),1/(.015*bounded),rel_tol=1e-12)

for sr in (8000,44100,48000,96000,192000):
    h=create(sr,4,0,0,.25);assert h
    try:
        assert cpu(h,2)==1
        assert cpu(h,3)==0
        check_rate(h,sr,4,2)
        assert cpu(h,0)==1
        assert routing(h,1)==1
        for i in range(3):assert band(h,i,i+4,0,12,.25,.5,.75)==1
        assert frequency(h,123,2530)==1
        assert config(h,0,0,12,0,0,1)==1
        assert get(h,'Engine','tubeActive',B),'single-valve edit bypassed three-band valves'
        check_rate(h,sr,4,False)
        assert request(h,2,0,0,.25)==1
        run(h,127);check_rate(h,sr,4,False)
        run(h,1);check_rate(h,sr,2,False)
        # Request while fading up; newest selection must not be dropped.
        assert request(h,5,1,2,.25)==1
        run(h,128);run(h,128);check_rate(h,sr,5,False)
        assert get(h,'Engine','pulseMode',S)==1
        assert get(h,'Engine','dacMode',S)==2
        run(h,128);assert not get(h,'Engine','transitioning',B)
        assert cpu(h,2)==1
        run(h,127);check_rate(h,sr,5,False)
        run(h,1);check_rate(h,sr,5,2)
        run(h,128)
        assert cpu(h,1)==1
        run(h,128);check_rate(h,sr,5,True)
        run(h,128)
        assert request(h,4,0,0,.25)==1
        run(h,32)
        assert request(h,1,0,0,.25)==1
        run(h,96);check_rate(h,sr,1,True)
        run(h,128);assert not get(h,'Engine','transitioning',B)
        assert frequency(h,1400,12000)==1
        bands=h+offset('Engine','threeBand')
        assert get(bands,'ThreeBand','targetUpper',D)<=min(12000,sr*.45)
        assert frequency(h,float('nan'),1000)==0
    finally:destroy(h)
    print(f'PASS rate/queue/crossover: {sr} Hz')

analyze=fn('live_tube_analyze',[C.POINTER(D),C.POINTER(D)],U)
rows=[]
for typ in range(1,7):
    for topology in (0,1):
        for bias,sag,drive,wet in ((.408,0,14.1,.696),(-.7,.8,24,1)):
            vals=[float(F(z).value) for z in (typ,topology,drive,bias,sag,wet)]*3
            result=(D*36)()
            assert analyze((D*18)(*vals),result)==1,last_error()
            for i in range(3):
                b=i*12;assert result[b]==1
                assert all(map(math.isfinite,result[b:b+12]))
                assert 0<=result[b+10]<=result[b+11]+1e-12
            rows.append((vals,list(result)))
assert analyze((D*18)(),result)==1
assert all(result[i*12]==0 for i in range(3))
print('PASS: 24 calibration settings, six valves, both topologies, H2-H10 and THD')

if a.reference_dir:
    source=a.reference_dir.resolve()/'Source/DSP'
    with tempfile.TemporaryDirectory() as tmp:
        exe=Path(tmp)/('reference_harmonics.exe' if os.name=='nt' else 'reference_harmonics')
        subprocess.run([a.cxx,'-std=c++17','-O2','-I',str(source),str(Path(__file__).with_name('reference_harmonics.cpp')),str(source/'TubeStage.cpp'),str(source/'TubeHarmonics.cpp'),'-o',str(exe)],check=True)
        inputs='\n'.join(' '.join(map(str,[int(v[0]),int(v[1]),*v[2:6]])) for v,_ in rows)+'\n'
        ref=subprocess.check_output([str(exe)],input=inputs,text=True).splitlines()
        assert len(ref)==len(rows)
        max_db=0;max_thd=0
        for line,(_,actual) in zip(ref,rows):
            expected=list(map(float,line.split()));assert len(expected)==36
            for i in range(3):
                b=i*12
                for h in range(1,10):max_db=max(max_db,abs(expected[b+h]-actual[b+h]))
                for h in (10,11):max_thd=max(max_thd,abs(expected[b+h]-actual[b+h]))
        print(f'C++ calibration: max dBc difference {max_db:.8g}, max THD difference {max_thd:.8g} percentage points')
        assert max_db<.02 and max_thd<.001
assert fn('dlm_native_live_allocations',[],C.c_uint64)()==0
