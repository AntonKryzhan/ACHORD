/* The audio thread writes only lock-free stereo measurements. The UI follows
 * the audio timeline even when the host renders several blocks in a burst. */
_Static_assert(ATOMIC_LLONG_LOCK_FREE==2,"The audio meter needs lock-free 64-bit stores");
enum { METER_HZ=200, METER_SLOTS=256, METER_MASK=0x7fffffff };
typedef struct {
    atomic_ullong packet;
    atomic_ullong slots[METER_SLOTS];
} MeterHistory;
typedef struct {
    MeterHistory history;
    double left,right,coefficient,rate,phase;
    uint32_t serial;
} OutputMeter;

static void meter_init(MeterHistory*h){
    atomic_init(&h->packet,0);
    for(int i=0;i<METER_SLOTS;i++)atomic_init(&h->slots[i],0);
}
static void meter_reset(OutputMeter*m){
    m->left=m->right=m->phase=0;
    /* Skip a ring on reset so no old measurement can match a fresh sequence. */
    m->serial=(m->serial+METER_SLOTS)&METER_MASK;
    atomic_store_explicit(&m->history.packet,0,memory_order_release);
}
static void meter_setup(OutputMeter*m,double rate){
    meter_reset(m);
    m->coefficient=1.0-exp(-1.0/(0.035*rate));
    m->rate=rate;
}
static uint64_t meter_pack(uint32_t serial,double left,double right){
    uint64_t a=(uint64_t)(65535.0*clamp(sqrt(left))+0.5);
    uint64_t b=(uint64_t)(65535.0*clamp(sqrt(right))+0.5);
    return ((uint64_t)serial<<32)|(b<<16)|a;
}
static void meter_measure(OutputMeter*m,const float*left,const float*right,int frames){
    double l=m->left,r=m->right,g=m->coefficient,phase=m->phase;
    for(int k=0;k<frames;k++){
        double a=left[k],b=right[k];
        l+=g*((isfinite(a)?a*a:0.0)-l);
        r+=g*((isfinite(b)?b*b:0.0)-r);
        phase+=METER_HZ;
        if(phase>=m->rate){
            phase-=m->rate;
            if(l<1e-20)l=0;
            if(r<1e-20)r=0;
            m->serial=(m->serial+1)&METER_MASK;
            atomic_store_explicit(&m->history.slots[m->serial%METER_SLOTS],
                                  meter_pack(m->serial,l,r),memory_order_relaxed);
        }
    }
    m->phase=phase;m->left=l;m->right=r;
    atomic_store_explicit(&m->history.packet,meter_pack(m->serial,l,r),memory_order_release);
}
static uint64_t meter_snapshot(const MeterHistory*h){
    return atomic_load_explicit(&h->packet,memory_order_acquire);
}

/* IConnectionPoint belongs to its component/controller. The host chooses the
 * peer, so two open tracks never have to guess which processor to poll.
 * All connection, IMessage and host calls below run on the UI thread. */
typedef struct {
    Obj iface;
    void *owner,*peer,*host;
    MeterHistory *source,*received;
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
    l->peer=peer;
    if(l->received)atomic_store(&l->received->packet,0);
    return OK;
}
static R CALL link_disconnect(void*i,void*peer){
    MeterLink*l=i;
    if(!peer||peer!=l->peer)return E_ARG;
    l->peer=NULL;
    if(l->received)atomic_store(&l->received->packet,0);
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
        uint64_t packet=meter_snapshot(l->source);
        result=attrs?MC(attrs,3,R,const char*,int64_t)(attrs,"levels",(int64_t)packet):FAIL;
        /* IAttributeList copies the binary data. A host without binary
         * attributes still receives the most recent stereo level. */
        if(result==OK&&packet){
            uint64_t slots[METER_SLOTS];
            for(int j=0;j<METER_SLOTS;j++)slots[j]=atomic_load_explicit(&l->source->slots[j],memory_order_relaxed);
            MC(attrs,9,R,const char*,const void*,uint32_t)(attrs,"history",slots,(uint32_t)sizeof slots);
        }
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
    if(l->received&&!strcmp(name,"ACHORD.Meter.Level")){
        void*attrs=MC(msg,5,void*)(msg);int64_t packet=0;
        if(!attrs||MC(attrs,4,R,const char*,int64_t*)(attrs,"levels",&packet)!=OK||packet<0)return FAIL;
        const void*bytes=NULL;uint32_t size=0;
        if(packet&&MC(attrs,10,R,const char*,const void**,uint32_t*)(attrs,"history",&bytes,&size)==OK&&
           bytes&&size==METER_SLOTS*sizeof(uint64_t)){
            for(int j=0;j<METER_SLOTS;j++){
                uint64_t sample;
                memcpy(&sample,(const unsigned char*)bytes+j*sizeof sample,sizeof sample);
                atomic_store_explicit(&l->received->slots[j],sample,memory_order_relaxed);
            }
        }
        atomic_store_explicit(&l->received->packet,(uint64_t)packet,memory_order_release);
        return OK;
    }
    return FAIL;
}
static const void* meter_vt[6]={(void*)link_query,(void*)link_add,(void*)link_release,
    (void*)link_connect,(void*)link_disconnect,(void*)link_notify};
static const MeterHistory* meter_read(MeterLink*l){
    if(!l->peer)return NULL;
    if(((Obj*)l->peer)->vt==meter_vt)return ((MeterLink*)l->peer)->source;
    /* Hosts may put proxies between both ends or deliver notifications later. */
    meter_send(l);
    return l->received;
}
typedef struct {uint64_t last;double lag,hold;int started;} MeterReader;
static uint64_t meter_slot(const MeterHistory*h,uint32_t serial){
    uint64_t word=atomic_load_explicit(&h->slots[serial%METER_SLOTS],memory_order_relaxed);
    return (word>>32)==serial?word:0;
}
static void meter_levels(MeterReader*r,const MeterHistory*h,double dt,double*left,double*right){
    uint64_t packet=h?meter_snapshot(h):0;
    *left=*right=0;
    /* Never replay a previous session on open. An explicit stop cancels
     * queued audio immediately; the DLM needle then coasts down to rest. */
    if(!r->started||!packet){
        *r=(MeterReader){.last=packet,.started=1};return;
    }
    uint32_t latest=(uint32_t)(packet>>32);
    uint32_t ticks=(latest-(uint32_t)(r->last>>32))&METER_MASK;
    double elapsed=dt*METER_HZ;
    if(packet!=r->last){
        if(ticks>=METER_SLOTS||!r->last){
            /* A reset, overrun or first callback. Only consume contiguous
             * samples from this run. A stalled editor skips to live audio. */
            r->lag=0;
            if(dt<0.25)while(r->lag<METER_SLOTS-2&&
                meter_slot(h,(latest-(uint32_t)r->lag-1)&METER_MASK))r->lag++;
        }else if(r->hold<=0){
            r->lag=ticks>0?ticks-1:0;
        }else{
            r->lag+=ticks-elapsed;
        }
        if(r->lag<0||r->lag>METER_SLOTS-2||dt>=0.25)r->lag=0;
        r->hold=0.095;
    }else{
        /* Only count inactivity once playback has consumed the entire burst. */
        r->lag-=elapsed;
        if(r->lag<0){r->hold+=r->lag/METER_HZ;r->lag=0;}
    }
    r->last=packet;
    if(r->hold<=0)return;
    uint32_t offset=(uint32_t)r->lag;
    uint64_t a=meter_slot(h,(latest-offset)&METER_MASK);
    uint64_t b=meter_slot(h,(latest-offset-1)&METER_MASK);
    if(!a){a=packet;r->lag=0;offset=0;}
    if(!b)b=a;
    double f=r->lag-offset;
    *left=((1-f)*(a&65535)+f*(b&65535))/65535.0;
    *right=((1-f)*((a>>16)&65535)+f*((b>>16)&65535))/65535.0;
}
