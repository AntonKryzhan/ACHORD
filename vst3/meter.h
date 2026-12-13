/* Included by bridge.c after the VST3 ABI helpers. Only the processor writes
 * the envelope. Each view reads a complete, non-destructive stereo snapshot. */
_Static_assert(ATOMIC_LLONG_LOCK_FREE==2,"The audio meter needs lock-free 64-bit stores");
typedef struct {
    atomic_ullong packet;
    double left,right,coefficient,ticks_per_sample;
    uint32_t serial;
} OutputMeter;

static void meter_reset(OutputMeter*m){
    m->left=m->right=0;
    atomic_store_explicit(&m->packet,0,memory_order_relaxed);
}
static void meter_setup(OutputMeter*m,double rate){
    meter_reset(m);
    m->coefficient=1.0-exp(-1.0/(0.035*rate));
    m->ticks_per_sample=250.0/rate; /* block duration in units of 4 ms per sample */
}
static void meter_measure(OutputMeter*m,const float*left,const float*right,int frames){
    double l=m->left,r=m->right,g=m->coefficient;
    for(int k=0;k<frames;k++){
        double a=left[k],b=right[k];
        l+=g*((isfinite(a)?a*a:0.0)-l);
        r+=g*((isfinite(b)?b*b:0.0)-r);
    }
    m->left=l<1e-20?0:l;m->right=r<1e-20?0:r;
    uint64_t a=(uint64_t)(65535.0*clamp(sqrt(m->left))+0.5);
    uint64_t b=(uint64_t)(65535.0*clamp(sqrt(m->right))+0.5);
    /* Allow one block plus scheduling jitter before falling back to silence
     * when a host suspends callbacks without calling setProcessing(false). */
    double duration=ceil(frames*m->ticks_per_sample)+12;
    uint64_t hold=(uint64_t)(duration<20?20:duration>255?255:duration);
    uint64_t sequence=++m->serial&0x7fffff;
    atomic_store_explicit(&m->packet,(sequence<<40)|(hold<<32)|(b<<16)|a,memory_order_relaxed);
}
static uint64_t meter_snapshot(OutputMeter*m){
    return atomic_load_explicit(&m->packet,memory_order_relaxed);
}

/* IConnectionPoint belongs to its component/controller. The host chooses the
 * peer, so two open tracks never have to guess which processor to poll.
 * All connection, IMessage and host calls below run on the UI thread. */
typedef struct {
    Obj iface;
    void *owner,*peer,*host;
    OutputMeter *source;
    uint64_t received;
} MeterLink;
static int is_meter_link(const char*name){return uidmatch(name,0x70A4156F,0x6E6E4026,0x989148BF,0xAA60D8D1);}
static R CALL link_query(void*i,const char*name,void**out){
    void*o=((MeterLink*)i)->owner;
    return MC(o,0,R,const char*,void**)(o,name,out);
}
static uint32_t CALL link_add(void*i){void*o=((MeterLink*)i)->owner;return MC(o,1,uint32_t)(o);}
static uint32_t CALL link_release(void*i){void*o=((MeterLink*)i)->owner;return MC(o,2,uint32_t)(o);}
static R CALL link_connect(void*i,void*peer){
    MeterLink*l=i;
    if(!peer||peer==i)return E_ARG;
    if(l->peer)return FAIL;
    MC(peer,1,uint32_t)(peer);
    l->peer=peer;l->received=0;
    return OK;
}
static R CALL link_disconnect(void*i,void*peer){
    MeterLink*l=i;
    if(!peer||peer!=l->peer)return E_ARG;
    l->peer=NULL;l->received=0;
    MC(peer,2,uint32_t)(peer);
    return OK;
}
static void link_host(MeterLink*l,void*context){
    UID iid;uid(iid,0x58E595CC,0xDB2D4969,0x8B6AAF8C,0x36A664E5);
    if(context&&!l->host)MC(context,0,R,const char*,void**)(context,iid,&l->host);
}
static void link_close(MeterLink*l){
    void*host=l->host;l->host=NULL;
    if(l->peer)link_disconnect(l,l->peer);
    if(host)MC(host,2,uint32_t)(host);
}
static R meter_send(MeterLink*l){
    if(!l->peer||!l->host)return FAIL;
    UID mid;uid(mid,0x936F033B,0xC6C047DB,0xBB0882F8,0x13C1E613);
    void*msg=NULL;
    if(MC(l->host,4,R,const char*,const char*,void**)(l->host,mid,mid,&msg)!=OK||!msg)return FAIL;
    MC(msg,4,void,const char*)(msg,l->source?"ACHORD.Meter.Level":"ACHORD.Meter.Read");
    R result=OK;
    if(l->source){
        void*attrs=MC(msg,5,void*)(msg);
        result=attrs?MC(attrs,3,R,const char*,int64_t)(attrs,"levels",(int64_t)meter_snapshot(l->source)):FAIL;
    }
    void*peer=l->peer;
    if(result==OK&&peer){
        MC(peer,1,uint32_t)(peer);
        result=MC(peer,5,R,void*)(peer,msg);
        MC(peer,2,uint32_t)(peer);
    }
    MC(msg,2,uint32_t)(msg);
    return result;
}
static R CALL link_notify(void*i,void*msg){
    MeterLink*l=i;
    if(!msg||!l->peer)return FAIL;
    const char*name=MC(msg,3,const char*)(msg);
    if(!name)return FAIL;
    if(l->source&&!strcmp(name,"ACHORD.Meter.Read"))return meter_send(l);
    if(!l->source&&!strcmp(name,"ACHORD.Meter.Level")){
        void*attrs=MC(msg,5,void*)(msg);int64_t packet=0;
        if(!attrs||MC(attrs,4,R,const char*,int64_t*)(attrs,"levels",&packet)!=OK||packet<0)return FAIL;
        l->received=(uint64_t)packet;
        return OK;
    }
    return FAIL;
}
static const void* meter_vt[6]={(void*)link_query,(void*)link_add,(void*)link_release,
    (void*)link_connect,(void*)link_disconnect,(void*)link_notify};
static uint64_t meter_read(MeterLink*l){
    if(!l->peer)return 0;
    if(((Obj*)l->peer)->vt==meter_vt){
        OutputMeter*source=((MeterLink*)l->peer)->source;
        return source?meter_snapshot(source):0;
    }
    /* Hosts may put proxies between both ends or deliver notifications later. */
    meter_send(l);
    return l->received;
}
typedef struct {uint64_t last;double remaining;int started;} MeterReader;
static void meter_levels(MeterReader*r,uint64_t packet,double dt,double*left,double*right){
    /* A first snapshot can predate opening the editor. Wait for a fresh block. */
    if(r->started&&packet!=r->last)r->remaining=0.004*((packet>>32)&255);
    else if(r->remaining>0)r->remaining-=dt;
    r->started=1;r->last=packet;
    *left=r->remaining>0?(packet&65535)/65535.0:0;
    *right=r->remaining>0?((packet>>16)&65535)/65535.0:0;
}
