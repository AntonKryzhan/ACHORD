#!/usr/bin/env python3
"""Exercise the spatial stage through the real compiled DLM DSP library."""
import argparse
import ctypes as C
import math
import os
from pathlib import Path

p=argparse.ArgumentParser()
p.add_argument('--library',type=Path,required=True)
a=p.parse_args()
path=a.library.resolve()
assert path.is_file(),path
if os.name=='nt': dll_path=os.add_dll_directory(str(path.parent))
lib=C.CDLL(str(path))
P,U,F,D,S,B=C.c_void_p,C.c_uint32,C.c_float,C.c_double,C.c_size_t,C.c_bool
A=C.POINTER(F)
def fn(name,args,ret):
    f=getattr(lib,name);f.argtypes=args;f.restype=ret;return f
create=fn('live_create_ex',[D,U,U,U,F],P)
destroy=fn('live_destroy',[P],None)
fast=fn('live_fast_mode',[P,B],U)
stage_create=fn('live_spatial_create',[D],P)
stage_config=fn('live_spatial_config',[P,B,F,F,F,F,F],None)
stage_destroy=fn('live_spatial_destroy',[P],None)
process=fn('live_process_final_spatial',[P,P,A,A,S,F,F,F,U,U,F,F,F,F,F,B,B,F],U)
alloc=fn('dlm_native_allocations',[],C.c_uint64)
last_error=fn('dlm_native_last_error',[],C.c_char_p)
fn('dlm_native_thread_init',[],C.c_uint64)()

def rms(values):
    return math.sqrt(sum(x*x for x in values)/len(values))

def render(sr,left,right,params,blocks=(1024,)):
    core=create(sr,0,0,0,0.0);stage=stage_create(sr)
    assert core and stage,last_error()
    try:
        assert fast(core,True)==1
        stage_config(stage,*params)
        n=len(left);lb=(F*n)(*left);rb=(F*n)(*right)
        off=0;k=0
        before=alloc()
        while off<n:
            count=min(blocks[k%len(blocks)],n-off);k+=1
            l=C.cast(C.byref(lb,off*C.sizeof(F)),A)
            r=C.cast(C.byref(rb,off*C.sizeof(F)),A)
            # Dry mix and both output processors off: isolate Soundstage; retain fixed latency.
            assert process(core,stage,l,r,count,0,0,0,0,0,0,0,0,0,0,False,False,-1)==1,last_error()
            off+=count
        assert alloc()==before,'audio callback allocated'
        return list(lb),list(rb)
    finally:
        stage_destroy(stage);destroy(core)

wet=(True,1,1,1,1,.8)
off=(False,1,1,1,1,.8)
for sr in (8000,44100,48000,96000,192000,384000):
    # Use a quiet preroll so the rest of the original engine settles to the dry path.
    pre=sr//5;n=sr//4
    l=[0.0]*pre+[.18*math.sin(2*math.pi*440*i/sr)+.21*math.cos(2*math.pi*1701*i/sr) for i in range(n)]
    r=[0.0]*pre+[.18*math.sin(2*math.pi*440*i/sr)-.19*math.sin(2*math.pi*2101*i/sr) for i in range(n)]
    dl,dr=render(sr,l,r,off)
    zl,zr=render(sr,l,r,(True,0,1,1,1,.8))
    assert (dl,dr)==(zl,zr),'Amount=0 differs from disabled stage'
    wl,wr=render(sr,l,r,wet)
    vl,vr=render(sr,l,r,wet,(17,511,128,1000))
    assert (wl,wr)==(vl,vr),'spatial result depends on block size'
    assert all(map(math.isfinite,wl)) and all(map(math.isfinite,wr))
    error=max(abs((a+b)-(c+d)) for a,b,c,d in zip(dl,dr,wl,wr))
    assert error<1e-6,error
    assert max(max(abs(c),abs(d))-max(.985,abs(a),abs(b)) for a,b,c,d in zip(dl,dr,wl,wr))<1e-6
    start=pre+n//2
    change=rms([a-b for a,b in zip(wl[start:],dl[start:])]);assert change>.015,change
    print(f'PASS {sr} Hz: mono sum error={error:.3g}, spatial correction RMS={change:.4f}, exact bypass / block parity')

sr=48000;pre=sr//5;n=sr//2
for freq,maximum,minimum in ((40,.07,0),(1000,1.0,.3)):
    x=[0.0]*pre+[.18*math.sin(2*math.pi*freq*i/sr) for i in range(n)];y=[-v for v in x]
    dl,dr=render(sr,x,y,off);wl,wr=render(sr,x,y,(True,1,1,0,1,.8))
    start=pre+n//2
    ratio=rms([a-b for a,b in zip(wl[start:],dl[start:])])/rms(dl[start:])
    assert minimum<=ratio<=maximum,(freq,ratio)
    print(f'PASS {freq} Hz correction/input: {ratio:.4f}')

x=[0.0]*pre+[.18*math.sin(2*math.pi*1031*i/sr)+.1*math.cos(2*math.pi*2713*i/sr) for i in range(n)]
l,r=render(sr,x,x,(True,1,1,1,1,0));c,d=render(sr,x,x,(True,1,1,1,1,1))
start=pre+n//2
open_side=rms([(a-b)*.5 for a,b in zip(l[start:],r[start:])]);focused=rms([(a-b)*.5 for a,b in zip(c[start:],d[start:])])
assert open_side>.01 and focused/open_side<.15,(open_side,focused)
print(f'PASS Center Focus: side energy amplitude ratio {focused/open_side:.4f}')

x=[0.0]*(pre+n);x[pre]=.75
l,r=render(sr,x,x,(True,1,0,1,0,0));dl,dr=render(sr,x,x,off)
peak=max(range(len(dl)),key=lambda i:abs(dl[i]));assert peak==pre+173
assert abs(l[peak]-dl[peak])<1e-6 and abs(r[peak]-dr[peak])<1e-6
side=[(a-b)*.5 for a,b in zip(l,r)]
assert max(map(abs,side[peak+int(.0032*sr):peak+int(.04*sr)]))>.001
assert max(map(abs,side[peak+int(.06*sr):]))<1e-5
print('PASS impulse: direct latency 173 samples, bounded early reflections, tail below 1e-5 at 60 ms')

# Vary one slider at a time on the same centre, lateral notes and quiet decays.
# Compare normalized signals so extra gain alone cannot pass.
def relative_change(a,b):
    x=a[0][pre:]+a[1][pre:]
    y=b[0][pre:]+b[1][pre:]
    ax=rms(x);by=rms(y)
    return rms([v/ax-w/by for v,w in zip(x,y)])

def side_level(x,start,end=None):
    return rms([.5*(l-r) for l,r in zip(x[0][start:end],x[1][start:end])])

# Keep the original full-strength sweep independent of the Live blend.
factory=[True,.5,.6,.7,1,.5]
def ends(x,y,index):
    args=[True,1,.8875,.703125,.503125,1]
    args[index]=0
    low=render(sr,x,y,args)
    args[index]=1
    return low,render(sr,x,y,args)

music_l=[0.0]*pre;music_r=[0.0]*pre
for i in range(n):
    t=i/sr
    env=math.exp(-23*(t%.12))
    lead=.115*math.sin(2*math.pi*371*t)+.052*math.sin(2*math.pi*751*t)
    key=env*(.038*math.sin(2*math.pi*1913*t)+.018*math.sin(2*math.pi*6149*t))
    bed=.032*math.cos(2*math.pi*557*t)
    music_l.append(lead+bed+.22*key)
    music_r.append(lead+.08*bed+key)
# At moderate levels Live is the midpoint between dry and fully processed.
dry=render(sr,music_l,music_r,off)
live=render(sr,music_l,music_r,factory)
full=render(sr,music_l,music_r,[True,1]+factory[2:])
assert relative_change(live,dry)>.05
for a,b,c in zip(dry,live,full):
    assert max(abs(x+z-2*y) for x,y,z in zip(a,b,c))<1e-6
print('PASS Live: 50% blend, 60% width, 70% depth, 100% detail, 50% center')

for index,name in enumerate(('Amount','Width','Depth','Detail','Focus'),1):
    a,b=ends(music_l,music_r,index)
    change=relative_change(a,b)
    assert change>(.035 if index==4 else .10),(name,change)
    if index==2:assert side_level(b,pre)>3*side_level(a,pre)
    print(f'PASS {name}: normalized difference {20*math.log10(change):.2f} dB')

a,b=ends(music_l,music_l,2)
assert relative_change(a,b)>.035 and side_level(b,pre)>2*side_level(a,pre)
a,b=ends(music_l,music_l,3)
assert relative_change(a,b)>.07

# Project the decaying upper partial onto its recorded frequency in the side
# signal. The stronger lower note is shared by both channels. No room taps.
left=[0.0]*pre;right=[0.0]*pre
for i in range(n):
    t=i/sr
    direct=.12*math.sin(2*math.pi*630*t)
    breath=.016*math.exp(-10*t)*math.sin(2*math.pi*5370*t)
    left.append(direct+.1*breath)
    right.append(direct+breath)
a=render(sr,left,right,(True,1,.5,0,0,1))
b=render(sr,left,right,(True,1,.5,0,1,1))
def overtone(x):
    start=pre+173+sr//5
    stop=start+sr//5
    signal=[.5*(l-r) for l,r in zip(x[0][start:stop],x[1][start:stop])]
    w=2*math.pi*5370/sr
    return math.hypot(sum(v*math.sin(i*w) for i,v in enumerate(signal)),
                      sum(v*math.cos(i*w) for i,v in enumerate(signal)))
lift=20*math.log10(overtone(b)/overtone(a))
assert 2.5<lift<8,lift
print(f'PASS Detail: recorded side partial at 5370 Hz, 200–400 ms, {lift:+.2f} dB')

impulse=[0.0]*(pre+n)
impulse[pre]=.42
a=render(sr,impulse,impulse,(True,1,1,0,0,0))
b=render(sr,impulse,impulse,(True,1,1,1,0,0))
start=pre+173
u=start+int(.034*sr);v=start+int(.050*sr)
assert side_level(a,u,v)<1e-6 and side_level(b,u,v)>.0005
assert max(abs(x) for channel in b for x in channel[start+int(.060*sr):])<1e-5
assert b==render(sr,impulse,impulse,(True,1,1,1,0,0),(1,23,149,257))
print('PASS: mono imaging and diffuse returns within the advertised tail')
assert fn('dlm_native_live_allocations',[],C.c_uint64)()==0
print('PASS Soundstage library: no live allocations after cleanup')
