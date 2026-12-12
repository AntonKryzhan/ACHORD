"""Minimal synthetic VST3 host tests: ABI, processor, controller and audio."""
import ctypes as c, sys, math, struct
from pathlib import Path
module=Path(sys.argv[1]).resolve()
lib=c.CDLL(str(module));lib.GetPluginFactory.restype=c.c_void_p
p=c.c_void_p; i=c.c_int32;u=c.c_uint32
class CI(c.Structure):
    _fields_=[('cid',c.c_char*16),('cardinality',i),('category',c.c_char*32),('name',c.c_char*64)]
class Setup(c.Structure):
    _fields_=[('mode',i),('size',i),('maxBlock',i),('rate',c.c_double)]
class ParamInfo(c.Structure):
    _fields_=[('id',u),('title',c.c_uint16*128),('short',c.c_uint16*128),
              ('units',c.c_uint16*128),('steps',i),('default',c.c_double),('unit',i),('flags',i)]
fptr=c.POINTER(c.c_float)
class Bus(c.Structure):
    _fields_=[('channels',i),('silence',c.c_uint64),('data',c.POINTER(fptr))]
class Data(c.Structure):
    _fields_=[('mode',i),('size',i),('frames',i),('ni',i),('no',i),('input',c.POINTER(Bus)),('output',c.POINTER(Bus)),('paramIn',p),('paramOut',p),('inEvents',p),('outEvents',p),('context',p)]
def call(obj,slot,ret,*args):
    vt=c.cast(obj,c.POINTER(p))[0]
    address=c.cast(vt,c.POINTER(p))[slot]
    return c.CFUNCTYPE(ret,p,*args)(address)
def guid(a,b,d,e):return c.create_string_buffer(b''.join(x.to_bytes(4,'big') for x in (a,b,d,e)),16)
f=lib.GetPluginFactory();assert f
assert call(f,4,i)(f)==2
classes=[]
for j in range(2):
    ci=CI();assert call(f,5,i,i,p)(f,j,c.byref(ci))==0;classes.append(ci)
unk=guid(0,0,0xC0000000,0x46)
def instantiate(n):
    out=p();cid=c.create_string_buffer(bytes(classes[n].cid),16)
    assert call(f,6,i,p,p,p)(f,c.cast(cid,p),c.cast(unk,p),c.byref(out))==0
    return out
comp=instantiate(0);ctrl=instantiate(1)
assert call(comp,3,i,p)(comp,None)==0
assert call(ctrl,3,i,p)(ctrl,None)==0
assert call(ctrl,8,i)(ctrl)==54
indices=[]
for j in range(54):
    info=ParamInfo()
    assert call(ctrl,9,i,i,p)(ctrl,j,c.byref(info))==0
    indices.append(info.id)
    assert info.flags & 1
assert len(set(indices))==54
assert classes[0].name == b"ACHORD" and classes[1].name == b"ACHORD Controller"
assert call(ctrl,14,c.c_double,u)(ctrl,indices[48])==1.0
assert call(comp,7,i,i,i)(comp,0,0)==1
identity=guid(0x42043F99,0xB7DA453C,0xA569E79D,0x9AAEC33D)
audio=p();assert call(comp,0,i,p,p)(comp,c.cast(identity,p),c.byref(audio))==0
assert call(audio,5,i,i)(audio,0)==0
assert call(audio,6,u)(audio)==173
setup=Setup(0,0,1024,48000.0)
assert call(audio,7,i,p)(audio,c.byref(setup))==0
assert call(comp,11,i,c.c_uint8)(comp,1)==0
n=1024
left=(c.c_float*n)();right=(c.c_float*n)()
outl=(c.c_float*n)();outr=(c.c_float*n)()
left[0]=0.1;right[0]=-0.1
buffersIn=(fptr*2)(c.cast(left,fptr),c.cast(right,fptr))
buffersOut=(fptr*2)(c.cast(outl,fptr),c.cast(outr,fptr))
busIn=Bus(2,0,buffersIn);busOut=Bus(2,0,buffersOut)
data=Data(0,0,n,1,1,c.pointer(busIn),c.pointer(busOut),None,None,None,None,None)
assert call(audio,9,i,p)(audio,c.byref(data))==0
assert max(map(abs,outl))>1e-8
assert all(math.isfinite(x) for x in outl)

# Exercise both supported IBStream versions and use the audio processor's state
# path so changing a controller display value cannot stand in for processing.
stream_data=bytearray()
stream_pos=0
stream_fn=c.CFUNCTYPE(i,p,p,i,c.POINTER(i))
@stream_fn
def read(_,dst,count,done):
    global stream_pos
    part=bytes(stream_data[stream_pos:stream_pos+count])
    c.memmove(dst,part,len(part));done[0]=len(part);stream_pos+=len(part)
    return 0
@stream_fn
def write(_,src,count,done):
    stream_data.extend(c.string_at(src,count));done[0]=count
    return 0
stream_table=(p*5)(None,None,None,c.cast(read,p),c.cast(write,p))
stream_obj=(p*1)(c.cast(stream_table,p))
stream=c.cast(stream_obj,p)

def load_state(obj,slot,version,values):
    global stream_pos
    stream_pos=0
    stream_data[:]=struct.pack('<III',0x334d4c44,version,len(values))+struct.pack(f'<{len(values)}d',*values)
    assert call(obj,slot,i,p)(obj,stream)==0

def round_trip(obj,slot):
    stream_data.clear()
    assert call(obj,slot,i,p)(obj,stream)==0
    assert struct.unpack_from('<III',stream_data)==(0x334d4c44,2,54)
    return struct.unpack_from('<54d',stream_data,12)

legacy=[0.0]*48
legacy[7]=1.0;legacy[10]=1.0;legacy[12]=0.25
load_state(comp,12,1,legacy)
old=round_trip(comp,13)
assert old[:48]==tuple(legacy) and old[48]==0.0 and old[49]>0.0
for j in range(n):
    left[j]=math.sin(j*.19)*.19+math.cos(j*.267)*.15
    right[j]=math.sin(j*.19)*.19-math.cos(j*.267)*.15

def render(values):
    load_state(comp,12,2,values)
    assert call(audio,7,i,p)(audio,c.byref(setup))==0
    assert call(comp,11,i,c.c_uint8)(comp,1)==0
    for _ in range(6):
        assert call(audio,9,i,p)(audio,c.byref(data))==0
    return list(outl),list(outr)

wet_state=old[:48]+(1.,.8,.7,.7,.5,.75)
dry=render(old);wet=render(wet_state)
assert dry!=wet and all(math.isfinite(x) for channel in wet for x in channel)
assert max(abs((a+b)-(x+y)) for a,b,x,y in zip(*dry,*wet))<1e-6
assert round_trip(comp,13)==wet_state
load_state(ctrl,5,2,wet_state)
assert call(ctrl,14,c.c_double,u)(ctrl,indices[51])==0.7
assert round_trip(ctrl,7)==wet_state
load_state(ctrl,5,1,legacy)
assert round_trip(ctrl,7)==old

@c.CFUNCTYPE(u,p)
def enable_id(_): return indices[48]
@c.CFUNCTYPE(i,p)
def one_point(_): return 1
@c.CFUNCTYPE(i,p,i,c.POINTER(i),c.POINTER(c.c_double))
def enable_at(_,index,offset,value):
    assert index==0
    offset[0]=256;value[0]=1.0
    return 0
queue_table=(p*6)(None,None,None,c.cast(enable_id,p),c.cast(one_point,p),c.cast(enable_at,p))
queue_obj=(p*1)(c.cast(queue_table,p))
@c.CFUNCTYPE(p,p,i)
def get_queue(_,index): return c.addressof(queue_obj) if index==0 else None
changes_table=(p*5)(None,None,None,c.cast(one_point,p),c.cast(get_queue,p))
changes_obj=(p*1)(c.cast(changes_table,p))
load_state(comp,12,2,old)
assert call(audio,7,i,p)(audio,c.byref(setup))==0
assert call(comp,11,i,c.c_uint8)(comp,1)==0
for _ in range(5):
    assert call(audio,9,i,p)(audio,c.byref(data))==0
data.paramIn=c.cast(changes_obj,p)
assert call(audio,9,i,p)(audio,c.byref(data))==0
assert list(outl)[:272]==dry[0][:272]
assert list(outl)[272:]!=dry[0][272:]
assert round_trip(comp,13)[48]==1.0

call(audio,2,u)(audio);call(comp,4,i)(comp);call(comp,2,u)(comp)
call(ctrl,4,i)(ctrl);call(ctrl,2,u)(ctrl);call(f,2,u)(f)
print('PASS: VST3 factory, 54 parameters, 173 samples, Soundstage DSP, automation and v1/v2 state')
