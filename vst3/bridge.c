/* ACHORD / DLM — VST3 host adapter (Steinberg VST3 C ABI subset).
 * DSP is implemented in DLM; this C file translates the host binary ABI.
 * No JUCE dependency. The custom editor is rendered by DLM.
 */
#include <stdint.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <stdatomic.h>
#include "CHORDlikeLiveDLM.h"
#ifdef _WIN32
#include <windows.h>
#include <commdlg.h>
#include <wchar.h>
#include "CHORDlikeLiveUI.h"
#endif
#ifdef _WIN32
#define CALL __stdcall
#define API __declspec(dllexport)
#define E_NOIF ((int32_t)0x80004002)
#define E_ARG ((int32_t)0x80070057)
#define E_NI ((int32_t)0x80004001)
#else
#define CALL
#define API __attribute__((visibility("default")))
#define E_NOIF -1
#define E_ARG 2
#define E_NI 3
#endif
#define OK 0
#define FAIL 1
enum { SPATIAL_ENABLED=48, SPATIAL_AMOUNT, SPATIAL_WIDTH, SPATIAL_DEPTH,
       SPATIAL_DETAIL, SPATIAL_CENTER, N };
#define MAGIC 0x334d4c44U
#define MAXCHUNK 8192

typedef int32_t R;
typedef uint16_t S16[128];
typedef char UID[16];
typedef struct {char vendor[64],url[256],email[128];int32_t flags;} FactoryInfo;
typedef struct {UID cid;int32_t cardinality;char category[32],name[64];} ClassInfo;
typedef struct {int32_t media,dir,channels;S16 name;int32_t type;uint32_t flags;} BusInfo;
typedef struct {uint32_t id;S16 title,shortTitle,units;int32_t steps;double normalDefault;int32_t unit,flags;} ParamInfo;
typedef struct {int32_t mode,sampleSize,maxBlock;double rate;} Setup;
typedef struct {int32_t channels;uint64_t silence;union{float **f32;double **f64;};} Bus;
typedef struct {int32_t mode,sampleSize,frames,inputCount,outputCount;Bus*in,*out;void*paramIn,*paramOut,*eventsIn,*eventsOut,*context;} Process;

/* Every VST3 interface is an object containing a vtable pointer. */
typedef struct {const void **vt;} Obj;
#define METHOD(x,idx,ret,...) ((ret (CALL *)(void*, ##__VA_ARGS__))(((Obj*)(x))->vt[idx]))
#define MC(x,idx,ret,...) METHOD(x,idx,ret, ##__VA_ARGS__)
/* Slots: IPluginFactory = 7, IComponent = 14, IAudioProcessor = 11,
   IEditController = 18. Their ordering follows the official VST3 C API. */

typedef struct {const char*name,*label,*unit;double lo,hi,def;int steps;} Def;
static const Def P[N]={
 {"profile","DSP Profile","",0,2,1,2},{"customTaps","Custom FIR Length","",0,4,2,4},
 {"oversampling","Oversampling","",0,5,5,5},{"filterMode","Hugo 2 Filter","",0,3,2,3},
 {"crossfeed","Headphone Crossfeed","%",0,100,0,0},{"character","Creative DAC Character","%",0,100,100,0},
 {"output","Output Gain","dB",-24,12,-7.6,0},{"mix","Dry Wet","%",0,100,100,0},
 {"pulseModel","Pulse Array Model","",0,2,2,2},{"reconstructionPhase","Reconstruction Phase","",0,2,2,2},
 {"liveOptimization","LIVE Linear Optimization","",0,1,1,1},{"dacArchitecture","DAC Architecture","",0,3,3,3},
 {"dacMismatch","DAC Element Mismatch","%",0,100,25,0},{"tubeType","Tube Valve Type","",0,6,0,6},
 {"tubeTopology","Tube Output Topology","",0,1,0,1},{"tubeDrive","Tube Drive","dB",0,36,0,0},
 {"tubeBias","Tube Bias","%",-100,100,0,0},{"tubeSag","Tube Cathode Sag","%",0,100,0,0},
 {"tubeWet","Tube Stage Mix","%",0,100,100,0},{"tubeRouting","Valve Routing","",0,1,1,1},
 {"tubeLowCrossover","Low / Mid Crossover","Hz",40,1400,408.223274394,0},
 {"tubeHighCrossover","Mid / High Crossover","Hz",900,12000,6467.146577382,0},
 {"tubeLowType","Low Valve","",0,6,1,6},{"tubeLowTopology","Low Topology","",0,1,0,1},
 {"tubeLowDrive","Low Drive","dB",0,36,10.2,0},{"tubeLowBias","Low Bias","%",-100,100,-50,0},
 {"tubeLowSag","Low Sag","%",0,100,100,0},{"tubeLowWet","Low Wet","%",0,100,58.888888889,0},
 {"tubeMidType","Mid Valve","",0,6,1,6},{"tubeMidTopology","Mid Topology","",0,1,1,1},
 {"tubeMidDrive","Mid Drive","dB",0,36,12,0},{"tubeMidBias","Mid Bias","%",-100,100,-11.111111111,0},
 {"tubeMidSag","Mid Sag","%",0,100,100,0},{"tubeMidWet","Mid Wet","%",0,100,37.777777778,0},
 {"tubeHighType","High Valve","",0,6,4,6},{"tubeHighTopology","High Topology","",0,1,1,1},
 {"tubeHighDrive","High Drive","dB",0,36,10,0},{"tubeHighBias","High Bias","%",-100,100,-95.555555555,0},
 {"tubeHighSag","High Sag","%",0,100,100,0},{"tubeHighWet","High Wet","%",0,100,100,0},
 {"tubeCpuMode","Fast Tube CPU","",0,1,.5,2},{"autoMatch","Auto Level Match","",0,1,1,1},
 {"peakLimiter","True Peak Limiter","",0,1,1,1},{"peakCeiling","Peak Ceiling","dB",-12,-0.1,-1,0},
 {"wtaFocus","WTA Focus","%",0,100,100,0},{"phaseMotion","Phase Motion","%",0,100,5,0},
 {"hfTone","HF Tone","%",0,100,5,0},{"pulseColor","Pulse Color","%",0,100,100,0},
 {"spatialEnabled","Soundstage Enabled","",0,1,1,1},
 {"spatialAmount","Soundstage Amount","%",0,100,50,0},
 {"spatialWidth","Soundstage Width","%",0,100,60,0},
 {"spatialDepth","Soundstage Depth","%",0,100,70,0},
 {"spatialDetail","Soundstage Detail","%",0,100,100,0},
 {"spatialCenter","Soundstage Center Focus","%",0,100,50,0}
};
static double clamp(double x){return !isfinite(x)?0:(x<0?0:(x>1?1:x));}
static int choice_step(int i,double x){return (int)floor(clamp(x)*P[i].steps+0.5);}
static double plain(int i,double x){
    double span=P[i].hi-P[i].lo;
    if(P[i].steps)return P[i].lo+choice_step(i,x)*(span/P[i].steps);
    return P[i].lo+clamp(x)*span;
}
static double norm(int i,double x){return clamp((x-P[i].lo)/(P[i].hi-P[i].lo));}
static uint32_t id(int i){const unsigned char*s=(const unsigned char*)P[i].name;uint32_t h=2166136261u;while(*s){h^=*s++;h*=16777619u;}return h;}
static int index_of(uint32_t x){for(int i=0;i<N;i++)if(id(i)==x)return i;return -1;}
static void defaults(double*values){for(int i=0;i<N;i++)values[i]=norm(i,P[i].def);}
/* Preserve the missing-field semantics of legacy v1 states and partial XML presets. */
static const double legacy_plain_defaults[N]={
    0,2,4,2,0,100,-7.5,100,2,
    2,1,3,25,0,0,12,0,0,
    100,0,403,6415,1,0,10.2,-52,100,
    100,1,0,12,-46.4,100,100,4,1,
    9.8,-96.8,100,100,1,1,1,-4.5,77.2,
    50.4,28.8,66.8,0,60,66,57,44,80
};
static void legacy_defaults(double*values){for(int i=0;i<N;i++)values[i]=norm(i,legacy_plain_defaults[i]);}
#include "choices.h"
#include "preset_xml.h"
static void u16(uint16_t*out,const char*in){memset(out,0,128*sizeof(*out));for(int j=0;j<127&&in[j];j++)out[j]=(unsigned char)in[j];}
static void uid(UID out,uint32_t a,uint32_t b,uint32_t c,uint32_t d){
#ifdef _WIN32
    out[0]=a;out[1]=a>>8;out[2]=a>>16;out[3]=a>>24;
    out[4]=b>>16;out[5]=b>>24;out[6]=b;out[7]=b>>8;
    for(int j=0;j<4;j++){out[j+8]=c>>(24-8*j);out[j+12]=d>>(24-8*j);}
#else
    uint32_t w[4]={a,b,c,d};
    for(int k=0;k<4;k++)for(int j=0;j<4;j++)out[k*4+j]=w[k]>>(24-8*j);
#endif
}
static void class_id(UID u,int controller){if(controller)uid(u,0xA64335A3,0x6D2F4C6B,0xAD6112AA,0x43108D02);else uid(u,0xB18E1991,0x60DD4B25,0x8D0A66C9,0xAB94D0A1);}
static int uidmatch(const char*data,uint32_t a,uint32_t b,uint32_t c,uint32_t d){UID q;uid(q,a,b,c,d);return data&&!memcmp(data,q,16);}
static int is_unknown(const char *x){return uidmatch(x,0,0,0xC0000000,0x46);}
static int is_factory(const char *x){return uidmatch(x,0x7A4D811C,0x52114A1F,0xAED9D2EE,0x0B43BF9F);}
static int is_component(const char *x){return uidmatch(x,0xE831FF31,0xF2D54301,0x928EBBEE,0x25697802);}
static int is_audio(const char *x){return uidmatch(x,0x42043F99,0xB7DA453C,0xA569E79D,0x9AAEC33D);}
static int is_ctrl(const char *x){return uidmatch(x,0xDCD7BBE3,0x7742448D,0xA874AACC,0x979C759E);}

#include "meter.h"

typedef struct {Obj component,audio;atomic_uint refs;void*dsp,*spatial;double rate;double values[N],applied[N];OutputMeter meter;MeterLink link;} Processor;
typedef struct View View;
typedef struct {Obj iface;atomic_uint refs;double values[N];void*handler;View*views;MeterLink link;MeterHistory received;} Controller;
#define PROC(i) ((Processor*)(i))
#define FROM_AUDIO(i) ((Processor*)((char*)(i)-offsetof(Processor,audio)))
static const void* cvt[14], *avt[11], *evt[18], *fvt[7];
static void destroy_stages(Processor*p){
    if(p->spatial){live_spatial_destroy(p->spatial);p->spatial=NULL;}
    if(p->dsp){live_destroy(p->dsp);p->dsp=NULL;}
}
static uint32_t CALL add_p(void*i){return atomic_fetch_add(&PROC(i)->refs,1)+1;}
static uint32_t CALL release_p(void*i){Processor*p=PROC(i);unsigned n=atomic_fetch_sub(&p->refs,1);if(n==1){link_close(&p->link);destroy_stages(p);free(p);}return n-1;}
static uint32_t CALL add_a(void*i){return add_p(FROM_AUDIO(i));}
static uint32_t CALL release_a(void*i){return release_p(FROM_AUDIO(i));}
static R CALL qi_p(void*i,const char*name,void**out){Processor*p=PROC(i);if(!out)return E_ARG;*out=0;
    if(is_unknown(name)||is_component(name))*out=&p->component;else if(is_audio(name))*out=&p->audio;else if(is_meter_link(name))*out=&p->link;else return E_NOIF;add_p(p);return OK;}
static R CALL qi_a(void*i,const char*n,void**out){return qi_p(FROM_AUDIO(i),n,out);}
static R CALL init_p(void*i,void*ctx){link_host(&PROC(i)->link,ctx);return OK;}
static R CALL term_p(void*i){link_close(&PROC(i)->link);meter_reset(&PROC(i)->meter);destroy_stages(PROC(i));return OK;}
static R CALL controller_class(void*i,UID result){(void)i;if(!result)return E_ARG;class_id(result,1);return OK;}
static R CALL set_io(void*i,int32_t mode){(void)i;(void)mode;return OK;}
static int32_t CALL bus_count(void*i,int32_t media,int32_t direction){(void)i;return (media==0&&(direction==0||direction==1))?1:0;}
static R CALL bus_info(void*i,int32_t media,int32_t dir,int32_t idx,BusInfo*b){(void)i;if(media||idx||!b||(dir!=0&&dir!=1))return E_ARG;memset(b,0,sizeof(*b));b->media=0;b->dir=dir;b->channels=2;b->type=0;b->flags=1;u16(b->name,dir?"Stereo Output":"Stereo Input");return OK;}
static R CALL routing(void*i,void*a,void*b){(void)i;(void)a;(void)b;return E_NI;}
static R CALL activate_bus(void*i,int32_t m,int32_t dir,int32_t index,uint8_t active){(void)i;(void)active;return !m&&!index&&(dir==0||dir==1)?OK:FAIL;}
static R CALL active_p(void*i,uint8_t active){Processor*p=PROC(i);
    if(!active){meter_reset(&p->meter);if(p->dsp)live_reset(p->dsp);if(p->spatial)live_spatial_reset(p->spatial);for(int k=0;k<N;k++)p->applied[k]=-1;}
    return OK;}
static R read_stream(void*s,void*dst,int32_t size){if(!s)return FAIL;int32_t got=0;return MC(s,3,R,void*,int32_t,int32_t*)(s,dst,size,&got)==OK&&got==size?OK:FAIL;}
static R write_stream(void*s,void*src,int32_t size){if(!s)return FAIL;int32_t done=0;return MC(s,4,R,void*,int32_t,int32_t*)(s,src,size,&done)==OK&&done==size?OK:FAIL;}
static R load(void*s,double*values){
    uint32_t header[3];double temp[N];
    if(read_stream(s,header,sizeof header)!=OK||header[0]!=MAGIC)return FAIL;
    if(!((header[1]==1&&header[2]==SPATIAL_ENABLED)||(header[1]==2&&header[2]==N)))return FAIL;
    legacy_defaults(temp);
    if(read_stream(s,temp,(int32_t)(sizeof(double)*header[2]))!=OK)return FAIL;
    for(int j=0;j<N;j++)values[j]=clamp(temp[j]);
    return OK;
}
static R save(void*s,double*values){uint32_t header[3]={MAGIC,2,N};return write_stream(s,header,sizeof header)==OK?write_stream(s,values,sizeof(double)*N):FAIL;}
static R CALL get_state_p(void*i,void*s){return save(s,PROC(i)->values);}
static R CALL set_state_p(void*i,void*s){Processor*p=PROC(i);R r=load(s,p->values);if(!r)for(int n=0;n<N;n++)p->applied[n]=-1;return r;}
static R CALL set_arr(void*i,uint64_t*in,int32_t ni,uint64_t*out,int32_t no){(void)i;return in&&out&&ni==1&&no==1&&in[0]==3&&out[0]==3?OK:FAIL;}
static R CALL get_arr(void*i,int32_t dir,int32_t idx,uint64_t*arr){(void)i;if(!arr||idx||(dir!=0&&dir!=1))return E_ARG;*arr=3;return OK;}
static R CALL sample_type(void*i,int32_t sz){(void)i;return sz==0?OK:FAIL;}
static uint32_t CALL latency(void*i){(void)i;return 173;}
static R CALL setup(void*i,Setup*s){Processor*p=FROM_AUDIO(i);if(!s||s->sampleSize||!isfinite(s->rate)||s->rate<8000||s->maxBlock<0)return E_ARG;
    void*dsp=live_create_ex(s->rate,(uint32_t)plain(2,p->values[2]),(uint32_t)plain(8,p->values[8]),(uint32_t)plain(11,p->values[11]),(float)(plain(12,p->values[12])*0.01));
    if(!dsp)return FAIL;
    void*spatial=live_spatial_create(s->rate);
    if(!spatial){live_destroy(dsp);return FAIL;}
    destroy_stages(p);
    p->dsp=dsp;p->spatial=spatial;p->rate=s->rate;meter_setup(&p->meter,p->rate);
    for(int k=0;k<N;k++)p->applied[k]=-1;
    return OK;}
static R CALL processing(void*i,uint8_t b){if(!b)meter_reset(&FROM_AUDIO(i)->meter);return OK;}
static float vf(Processor*p,int i){return (float)plain(i,p->values[i]);}
static uint32_t vu(Processor*p,int i){return (uint32_t)plain(i,p->values[i]);}
static float pct(Processor*p,int i){return vf(p,i)*0.01f;}
static void apply(Processor*p){
  int changed[N];for(int k=0;k<N;k++)changed[k]=p->applied[k]!=p->values[k];
  if(changed[2]||changed[8]||changed[11]||changed[12])live_request_mode(p->dsp,vu(p,2),vu(p,8),vu(p,11),pct(p,12));
  if(changed[10])live_fast_mode(p->dsp,vu(p,10)!=0);
  if(changed[40]){
    /* Keep saved 0 = Full and 1 = Fast 16x. The midpoint selects native mode 2. */
    int step=choice_step(40,p->values[40]);
    live_tube_cpu_mode(p->dsp,step==1?2u:step==2?1u:0u);
  }
  int t=0;for(int k=13;k<=18;k++)t|=changed[k];
  if(t)live_tube_config(p->dsp,vu(p,13),vu(p,14),vf(p,15),pct(p,16),pct(p,17),pct(p,18));
  if(changed[19])live_tube_routing(p->dsp,vu(p,19));
  if(changed[20]||changed[21])live_band_frequency(p->dsp,vf(p,20),vf(p,21));
  for(uint32_t band=0;band<3;band++){
    int j=22+6*band;int any=0;for(int k=0;k<6;k++)any|=changed[j+k];
    if(any)live_band_config(p->dsp,band,vu(p,j),vu(p,j+1),vf(p,j+2),pct(p,j+3),pct(p,j+4),pct(p,j+5));
  }
  int spatial_changed=0;
  for(int j=SPATIAL_ENABLED;j<N;j++)spatial_changed|=changed[j];
  if(spatial_changed)live_spatial_config(p->spatial,vu(p,SPATIAL_ENABLED)!=0,pct(p,SPATIAL_AMOUNT),
      pct(p,SPATIAL_WIDTH),pct(p,SPATIAL_DEPTH),pct(p,SPATIAL_DETAIL),pct(p,SPATIAL_CENTER));
  memcpy(p->applied,p->values,sizeof p->values);
}
/* Host automation queues: IParameterChanges slots 3/4, IParamValueQueue 3/4/5. */
typedef struct {void*q;int idx,cursor,count;} Q;
static int get_point(Q*q,int32_t*offset,double*value){return MC(q->q,5,R,int32_t,int32_t*,double*)(q->q,q->cursor,offset,value)==OK;}
static R process_piece(Processor*p,Process*d,int begin,int end){
  if(end<=begin)return OK;
  if(!p->dsp||d->sampleSize||d->inputCount<1||d->outputCount<1||!d->in||!d->out)return FAIL;
  Bus *a=d->in,*b=d->out;
  if(a->channels<2||b->channels<2||!a->f32||!b->f32||!a->f32[0]||!a->f32[1]||!b->f32[0]||!b->f32[1])return FAIL;
  if(b->f32[0]==b->f32[1]||b->f32[0]==a->f32[1]||b->f32[1]==a->f32[0])return FAIL;
  apply(p);
  for(int pos=begin;pos<end;pos+=MAXCHUNK){size_t n=(size_t)(end-pos>MAXCHUNK?MAXCHUNK:end-pos);
    if(a->f32[0]!=b->f32[0])memmove(b->f32[0]+pos,a->f32[0]+pos,n*sizeof(float));
    if(a->f32[1]!=b->f32[1])memmove(b->f32[1]+pos,a->f32[1]+pos,n*sizeof(float));
    if(live_process_final_spatial(p->dsp,p->spatial,b->f32[0]+pos,b->f32[1]+pos,n,
       pct(p,4),pct(p,7),vf(p,6),vu(p,3),vu(p,9),pct(p,44),pct(p,45),pct(p,46),
       pct(p,5),pct(p,47),vu(p,41)!=0,vu(p,42)!=0,vf(p,43))!=1)return FAIL;
  }b->silence=0;return OK;
}
static R CALL process_audio(void*i,Process*d){Processor*p=FROM_AUDIO(i);if(!d||d->frames<0)return E_ARG;
  Q q[N];int count=0;
  if(d->paramIn){int num=MC(d->paramIn,3,int32_t)(d->paramIn);for(int j=0;j<num&&count<N;j++){
    void *queue=MC(d->paramIn,4,void*,int32_t)(d->paramIn,j);if(!queue)continue;
    int k=index_of(MC(queue,3,uint32_t)(queue));int points=MC(queue,4,int32_t)(queue);
    if(k>=0&&points>0)q[count++]=(Q){queue,k,0,points};
  }}
  int pos=0;
  for(;;){int next=d->frames+1;
    for(int j=0;j<count;j++)if(q[j].cursor<q[j].count){int32_t offset=0;double value=0;if(get_point(&q[j],&offset,&value)){
      if(offset<0)offset=0;
      if(offset<next)next=offset;
    }}
    if(next>d->frames){
      R rc=process_piece(p,d,pos,d->frames);
      if(rc==OK&&d->frames>0)meter_measure(&p->meter,d->out->f32[0],d->out->f32[1],d->frames);
      return rc;
    }
    R result=process_piece(p,d,pos,next);if(result!=OK)return result;
    int moved=0;for(int j=0;j<count;j++)while(q[j].cursor<q[j].count){
      int32_t offset=0;double value=0;if(!get_point(&q[j],&offset,&value)||offset>next)break;
      p->values[q[j].idx]=clamp(value);q[j].cursor++;moved=1;
    }
    if(!moved)return FAIL;
    pos=next;
  }
}
static uint32_t CALL tail(void*i){double rate=FROM_AUDIO(i)->rate;
    if(rate<8000)rate=48000;
    if(rate>384000)rate=384000;
    return 173u+(uint32_t)ceil(0.060*rate);}

static uint32_t CALL add_c(void*i){return atomic_fetch_add(&((Controller*)i)->refs,1)+1;}
static uint32_t CALL release_c(void*i){Controller*c=i;unsigned n=atomic_fetch_sub(&c->refs,1);if(n==1){link_close(&c->link);if(c->handler)MC(c->handler,2,uint32_t)(c->handler);free(c);}return n-1;}
static R CALL qi_c(void*i,const char*name,void**out){if(!out)return E_ARG;*out=NULL;if(is_meter_link(name))*out=&((Controller*)i)->link;else if(is_unknown(name)||is_ctrl(name))*out=i;else return E_NOIF;add_c(i);return OK;}
static R CALL init_c(void*i,void*ctx){link_host(&((Controller*)i)->link,ctx);return OK;}
static R CALL term_c(void*i){link_close(&((Controller*)i)->link);return OK;}
static void view_mark_dirty(Controller*c);
static R CALL set_c(void*i,void*s){Controller*c=i;R r=load(s,c->values);if(r==OK)view_mark_dirty(c);return r;}
static R CALL get_c(void*i,void*s){return save(s,((Controller*)i)->values);}
static int32_t CALL param_count(void*i){(void)i;return N;}
static R CALL param_info(void*i,int32_t index,ParamInfo*p){(void)i;if(!p||index<0||index>=N)return E_ARG;
   memset(p,0,sizeof *p);p->id=id(index);u16(p->title,P[index].label);u16(p->shortTitle,P[index].label);
   u16(p->units,P[index].unit);p->steps=P[index].steps;p->normalDefault=norm(index,P[index].def);p->flags=1;return OK;}
static R CALL param_to_text(void*i,uint32_t x,double v,uint16_t*out){(void)i;int j=index_of(x);if(j<0||!out)return E_ARG;
  const char *const *items=choice_items(j);if(items){u16(out,items[choice_step(j,v)]);return OK;}
  if(j==41||j==42||j==SPATIAL_ENABLED){u16(out,plain(j,v)>=0.5?"On":"Off");return OK;}
  char s[70];snprintf(s,sizeof s,P[j].steps?"%.0f":"%.3f",plain(j,v));u16(out,s);return OK;}
static R CALL text_to_param(void*i,uint32_t x,uint16_t*text,double*out){(void)i;int j=index_of(x);if(j<0||!text||!out)return E_ARG;char s[128];int k=0;for(;k<127&&text[k]&&text[k]<128;k++)s[k]=(char)text[k];s[k]=0;
    const char *const *items=choice_items(j);if(items)for(int a=0;items[a];a++)if(!strcmp(s,items[a])){*out=(double)a/P[j].steps;return OK;}
    if(j==41||j==42||j==SPATIAL_ENABLED){if(!strcmp(s,"On")){*out=1;return OK;}if(!strcmp(s,"Off")){*out=0;return OK;}}
    double p;if(!preset_number(s,&p))return FAIL;*out=norm(j,p);return OK;}
static double CALL param_plain(void*i,uint32_t x,double val){(void)i;int j=index_of(x);return j<0?0:plain(j,val);}
static double CALL param_norm(void*i,uint32_t x,double val){(void)i;int j=index_of(x);return j<0?0:norm(j,val);}
static double CALL get_param(void*i,uint32_t x){int j=index_of(x);return j<0?0:((Controller*)i)->values[j];}
static R CALL set_param(void*i,uint32_t x,double val){int j=index_of(x);if(j<0)return E_ARG;Controller*c=i;c->values[j]=clamp(val);view_mark_dirty(c);return OK;}
static R CALL handler(void*i,void*x){Controller*c=i;if(x)MC(x,1,uint32_t)(x);if(c->handler)MC(c->handler,2,uint32_t)(c->handler);c->handler=x;return OK;}
#ifdef _WIN32
/* Host-facing VST3 IPlugView; all pixels and layout originate in live_editor.dlm.
 * This adapter owns only the Steinberg/Win32 lifecycle and parameter gestures. */
typedef struct {int32_t left,top,right,bottom;} ViewRect;
typedef struct {
    HWND window;
    unsigned refs;
    HICON small,big,old_small,old_big;
} ViewIcons;
struct View {
    Obj iface;
    atomic_uint refs;
    Controller *controller; /* strong reference; controller's list is non-owning */
    View *next;
    void *editor;
    HWND hwnd;
    HWND owned_hwnd;
    ViewIcons *icons;
    WNDPROC oldproc;
    void *frame;
    int32_t width,height;
    int drag,focused,drag_y;
    double drag_value;
    int dirty,painting,detach_pending,first_frame,attaching;
    DWORD last_frame_tick;
    MeterReader meter;
    LARGE_INTEGER meter_tick,meter_frequency;
    int32_t render_width,render_height;
    uint32_t page,preset_status;
    int harmonic_status;
    double harmonic_settings[27],harmonics[36];
};
static const void* vvt[15];
static uint32_t CALL view_add(void*i);
static uint32_t CALL view_release(void*i);
static void view_detach(View*v);
static const wchar_t view_key[]=L"CHORDlike-LIVE-DLM-IPlugView";
static int valid_view_platform(const char *type){return type&&strcmp(type,"HWND")==0;}
#ifdef CHORD_MONOLITHIC
extern void *live_ui_attach(size_t surface);
/* Use a dedicated child with an ordinary Win32 default procedure. DLM is
 * attached to this surface, rather than registering and opening its own
 * window during the host's IPlugView::attached callback. */
static ATOM view_surface_class;
static HINSTANCE view_surface_module;
static wchar_t view_surface_name[80];
static HWND view_create_surface(HWND parent,int width,int height){
    if(!view_surface_class){
        if(!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                              (LPCWSTR)(uintptr_t)&view_surface_class,&view_surface_module))return NULL;
        swprintf(view_surface_name,80,L"CHORDlike_Surface_%p",(void*)&view_surface_class);
        WNDCLASSW cls={0};cls.style=CS_OWNDC;cls.lpfnWndProc=DefWindowProcW;
        cls.hInstance=view_surface_module;cls.hCursor=LoadCursorW(NULL,MAKEINTRESOURCEW(32512));cls.lpszClassName=view_surface_name;
        view_surface_class=RegisterClassW(&cls);if(!view_surface_class)return NULL;
    }
    return CreateWindowExW(0,view_surface_name,L"ACHORD",
                           WS_CHILD|WS_CLIPSIBLINGS|WS_CLIPCHILDREN,0,0,width,height,
                           parent,NULL,view_surface_module,NULL);
}
static void view_unregister_surface(void){
    if(view_surface_class&&UnregisterClassW(view_surface_name,view_surface_module))view_surface_class=0;
}
#endif
#define CHORD_FIRST_FRAME (WM_APP+0x1A3)
#define CHORD_HIDE_ICONS (WM_APP+0x1A4)
#define CHORD_GUI_FRAME_MS 16u
static const wchar_t view_icons_key[]=L"CHORDlike-LIVE-DLM-DialogIcons";
/* A NULL icon allows Windows to fall back to the host class/application icon.
 * Supply an explicit transparent AND/XOR icon for both caption and taskbar. */
static HICON view_blank_icon(int size){
    unsigned char and_mask[128],xor_mask[128];
    memset(and_mask,0xff,sizeof and_mask);memset(xor_mask,0,sizeof xor_mask);
    return CreateIcon(GetModuleHandleW(NULL),size,size,1,1,and_mask,xor_mask);
}
static void view_hide_host_icons(View*v,HWND parent){
    HWND window=GetAncestor(parent,GA_ROOT);
    DWORD pid=0;
    wchar_t title[128];
    /* The editor is a child HWND. Change only the dedicated effect dialog,
     * never the host's main window, its class icons or its executable. */
    if(v->icons||!window||GetWindowThreadProcessId(window,&pid)!=GetCurrentThreadId()||
       pid!=GetCurrentProcessId()||!GetWindowTextW(window,title,128)||
       wcscmp(title,L"VST Effect Configuration"))return;
    ViewIcons*icons=(ViewIcons*)GetPropW(window,view_icons_key);
    if(icons){icons->refs++;v->icons=icons;return;}
    icons=calloc(1,sizeof *icons);if(!icons)return;
    icons->window=window;icons->refs=1;
    icons->small=view_blank_icon(16);icons->big=view_blank_icon(32);
    if(!icons->small||!icons->big||!SetPropW(window,view_icons_key,(HANDLE)icons)){
        if(icons->small)DestroyIcon(icons->small);
        if(icons->big)DestroyIcon(icons->big);
        free(icons);return;
    }
    v->icons=icons;
    icons->old_small=(HICON)SendMessageW(window,WM_SETICON,ICON_SMALL,(LPARAM)icons->small);
    icons->old_big=(HICON)SendMessageW(window,WM_SETICON,ICON_BIG,(LPARAM)icons->big);
}
static void view_restore_host_icons(View*v){
    ViewIcons*icons=v->icons;v->icons=NULL;
    if(!icons||--icons->refs)return;
    HWND window=icons->window;
    /* The host may destroy the dialog before removing the editor, or replace
     * its icons itself. Only restore the icon slots still owned by this view. */
    if(IsWindow(window)&&GetPropW(window,view_icons_key)==(HANDLE)icons){
        RemovePropW(window,view_icons_key);
        if((HICON)SendMessageW(window,WM_GETICON,ICON_SMALL,0)==icons->small)
            SendMessageW(window,WM_SETICON,ICON_SMALL,(LPARAM)icons->old_small);
        if((HICON)SendMessageW(window,WM_GETICON,ICON_BIG,0)==icons->big)
            SendMessageW(window,WM_SETICON,ICON_BIG,(LPARAM)icons->old_big);
    }
    DestroyIcon(icons->small);DestroyIcon(icons->big);free(icons);
}
#ifdef CHORD_MONOLITHIC
extern bool chord_ui_dlm_native_runtime_init(void);
extern const char *chord_ui_dlm_native_last_error(void);
static _Thread_local char view_error[768];
static const char *view_runtime_error(void){return chord_ui_dlm_native_last_error();}
static void view_clear_error(void){view_error[0]=0;}
#else
static const char *view_runtime_error(void){return NULL;}
static void view_clear_error(void){}
#endif
static void view_log(const char*stage,const char*detail,DWORD code,int error){
    char message[768];
    snprintf(message,sizeof message,"ACHORD GUI [material-hwnd]: %s: %s (Win32=%lu, thread=%lu)\r\n",
             stage,detail?detail:"failed",(unsigned long)code,(unsigned long)GetCurrentThreadId());
#ifdef CHORD_MONOLITHIC
    if(error)snprintf(view_error,sizeof view_error,"%s",message);
#endif
    OutputDebugStringA(message);
    /* UI lifecycle and errors only; no file I/O in the audio processing path. */
    wchar_t path[MAX_PATH];DWORD n=GetTempPathW(MAX_PATH,path);
    static const wchar_t filename[]=L"ACHORD-GUI.log";
    if(n&&n<MAX_PATH&&n+sizeof(filename)/sizeof(filename[0])<=MAX_PATH){
        memcpy(path+n,filename,sizeof filename);
        HANDLE f=CreateFileW(path,FILE_APPEND_DATA,FILE_SHARE_READ|FILE_SHARE_WRITE,NULL,OPEN_ALWAYS,FILE_ATTRIBUTE_NORMAL,NULL);
        if(f!=INVALID_HANDLE_VALUE){DWORD written;WriteFile(f,message,(DWORD)strlen(message),&written,NULL);CloseHandle(f);}
    }
}
static void view_report_error(const char*stage,const char*detail,DWORD code){view_log(stage,detail,code,1);}
static int view_check_runtime(const char*stage){
    const char*error=view_runtime_error();
    if(!error||!*error)return 1;
    view_report_error(stage,error,0);return 0;
}
static void view_mark_dirty(Controller*c){for(View*v=c->views;v;v=v->next)v->dirty=1;}
static int view_paint(View*v){
    if(!v->editor||!v->hwnd||!IsWindow(v->hwnd)||v->detach_pending||v->attaching)return 0;
    /* UpdateWindow and host callbacks can re-enter onSize while painting.
     * Keep the current editor alive and defer nested draws to its next tick. */
    if(v->painting){v->dirty=1;return 1;}
    view_add(v);v->painting=1;v->dirty=0;v->last_frame_tick=GetTickCount();
    int ok=0;
    if(!v->first_frame)view_log("first frame","begin",0,0);
    int32_t width=v->width,height=v->height;
    uint32_t page=v->page;
    if(width<=0||height<=0)goto finished;
    if(width!=v->render_width||height!=v->render_height){
        live_ui_resize(v->editor,(size_t)width,(size_t)height);
        if(!view_check_runtime("resize")||v->detach_pending)goto finished;
        v->render_width=width;v->render_height=height;
    }
    /* The DLM renderer runs exclusively on the host's UI thread. */
    live_ui_preset_status(v->editor,v->preset_status);
    if(!view_check_runtime("preset status")||v->detach_pending)goto finished;
    if(page==3){
        double values[N+37];memcpy(values,v->controller->values,N*sizeof(double));
        if(v->harmonic_status&&memcmp(v->harmonic_settings,values+13,sizeof v->harmonic_settings))v->harmonic_status=0;
        values[N]=v->harmonic_status;
        memcpy(values+N+1,v->harmonics,sizeof v->harmonics);
        live_ui_draw_page(v->editor,values,N+37,page);
    }else{
        double values[N];memcpy(values,v->controller->values,sizeof values);
        live_ui_draw_page(v->editor,values,N,page);
    }
    if(!view_check_runtime("draw page")||v->detach_pending)goto finished;
    view_clear_error();ok=1;
    if(!v->first_frame){
        v->first_frame=1;view_log("first frame","painted",0,0);
        /* Do not send synchronous icon messages while the renderer is active. */
        PostMessageW(v->hwnd,CHORD_HIDE_ICONS,0,0);
    }
finished:
    v->painting=0;
    if(v->detach_pending)view_detach(v);
    view_release(v);
    return ok;
}
static void view_timer(View*v){
    if(v->painting||v->attaching||v->detach_pending)return;
    if(v->page!=0||!v->first_frame||!v->editor||!IsWindowVisible(v->hwnd)){
        if(v->dirty)view_paint(v);
        return;
    }
    /* A proxy can re-enter the host during notify, including removing the view. */
    view_add(v);v->painting=1;
    const MeterHistory*history=meter_read(&v->controller->link);
    if(!v->detach_pending&&v->page==0){
        LARGE_INTEGER now;QueryPerformanceCounter(&now);
        double dt=v->meter_tick.QuadPart?(double)(now.QuadPart-v->meter_tick.QuadPart)/v->meter_frequency.QuadPart:0.016;
        v->meter_tick=now;
        double left,right;
        meter_levels(&v->meter,history,dt,&left,&right);
        if(live_ui_meter_tick(v->editor,left,right,dt))v->dirty=1;
    }
    v->painting=0;
    if(v->detach_pending)view_detach(v);
    else if(v->dirty)view_paint(v);
    view_release(v);
}
static double view_quantize(int i,double value){
    value=clamp(value);
    if(P[i].steps>0)value=floor(value*P[i].steps+0.5)/P[i].steps;
    return clamp(value);
}
static void view_begin(View*v,int index){
    if(v->drag>=0)return;
    v->drag=index;v->focused=index;
    if(v->controller->handler)MC(v->controller->handler,3,R,uint32_t)(v->controller->handler,id(index));
}
static void view_set(View*v,int index,double value){
    if(index<0||index>=N)return;
    Controller*c=v->controller;value=view_quantize(index,value);
    if(c->values[index]==value)return;
    c->values[index]=value;view_mark_dirty(c);
    /* Invalidation is coalesced by Win32. The timer guarantees delivery of
     * the final value; never render synchronously in a mouse callback. */
    if(v->hwnd&&v->first_frame&&!v->painting&&!v->detach_pending&&
       (DWORD)(GetTickCount()-v->last_frame_tick)>=CHORD_GUI_FRAME_MS)
        InvalidateRect(v->hwnd,NULL,FALSE);
    if(c->handler)MC(c->handler,4,R,uint32_t,double)(c->handler,id(index),value);
}
static void view_end(View*v){
    int index=v->drag;
    if(index<0)return;
    v->drag=-1;
    if(v->controller->handler)MC(v->controller->handler,5,R,uint32_t)(v->controller->handler,id(index));
}
static void view_select_tab(View*v,uint32_t page){
    if(v->page==page)return;
    view_end(v);
    if(GetCapture()==v->hwnd)ReleaseCapture();
    v->focused=-1;v->page=page;v->dirty=1;view_paint(v);
}
static int view_is_toggle(int index){return index==SPATIAL_ENABLED||index==41||index==42;}
static void view_edit(View*v,int index,double value){
    if(v->drag>=0||index<0||index>=N)return;
    view_begin(v,index);view_set(v,index,value);view_end(v);
}
static void view_toggle(View*v,int index){view_edit(v,index,v->controller->values[index]<0.5?1.0:0.0);}
static void view_popup(View*v,int index,int x,int y){
    const char *const *items=choice_items(index);if(!items)return;
    HMENU menu=CreatePopupMenu();if(!menu)return;
    const int current=choice_step(index,v->controller->values[index]);
    for(int j=0;items[j];j++)if(!AppendMenuA(menu,MF_STRING|(j==current?MF_CHECKED:0),(UINT_PTR)(j+1),items[j])){DestroyMenu(menu);return;}
    POINT point={x,y};ClientToScreen(v->hwnd,&point);
    /* TrackPopupMenu can dispatch host messages. Keep this view alive. */
    view_add(v);HWND owner=v->hwnd;
    UINT command=TrackPopupMenuEx(menu,TPM_RETURNCMD|TPM_NONOTIFY|TPM_LEFTALIGN|TPM_TOPALIGN,point.x,point.y,owner,NULL);
    DestroyMenu(menu);
    if(command>0&&command<=(UINT)P[index].steps+1&&v->hwnd==owner&&v->editor)view_edit(v,index,(double)(command-1)/P[index].steps);
    view_release(v);
}
static int preset_file_read(const wchar_t *path,double *values){
    FILE *f=_wfopen(path,L"rb");if(!f)return 0;
    char *text=malloc(PRESET_MAX_BYTES+1);int ok=0;
    if(text){size_t size=fread(text,1,PRESET_MAX_BYTES+1,f);
        if(!ferror(f)&&size<=PRESET_MAX_BYTES&&!memchr(text,0,size)){text[size]=0;ok=preset_read_xml(text,values);}
        free(text);
    }
    fclose(f);return ok;
}
static int preset_file_write(const wchar_t *path,const double *values){
    /* Write a sibling temporary file then atomically replace the target. */
    wchar_t directory[MAX_PATH],temporary[MAX_PATH];
    size_t n=wcslen(path);if(n>=MAX_PATH)return 0;
    wcscpy(directory,path);wchar_t *slash=wcsrchr(directory,L'\\');
    if(!slash)slash=wcsrchr(directory,L'/');
    if(!slash)return 0;
    slash[1]=0;
    if(!GetTempFileNameW(directory,L"chd",0,temporary))return 0;
    FILE *f=_wfopen(temporary,L"wb");int ok=0;
    if(f){ok=preset_write_xml(f,values);if(fflush(f)!=0)ok=0;if(fclose(f)!=0)ok=0;}
    if(ok)ok=MoveFileExW(temporary,path,MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH)!=0;
    if(!ok)DeleteFileW(temporary);
    return ok;
}
static void view_apply_preset(View*v,const double *values){
    for(int j=0;j<N;j++)if(v->controller->values[j]!=view_quantize(j,values[j]))view_edit(v,j,values[j]);
    /* Notify the DAW to refresh cached parameter values as well as automation. */
    if(v->controller->handler)MC(v->controller->handler,6,R,int32_t)(v->controller->handler,1<<2);
}
static void view_laptop(View*v,int safer){
    double values[N];memcpy(values,v->controller->values,sizeof values);
    const struct {int index;double value;} settings[]={
        {0,1},{2,3},{3,3},{10,1},{8,2},{11,2},{12,4.6},{4,0},{5,100},
        {6,12},{7,100},{13,0},{19,1},{20,440},{21,3232},
        {22,2},{23,0},{24,14.1},{25,40.8},{26,0},{27,69.6},
        {28,1},{29,0},{30,14.8},{31,36.8},{32,0},{33,61.6},
        {34,3},{35,0},{36,27.6},{37,44.0},{38,0},{39,100},{43,-1}
    };
    for(size_t j=0;j<sizeof settings/sizeof settings[0];j++)values[settings[j].index]=norm(settings[j].index,settings[j].value);
    values[41]=values[42]=safer?1.0:0.0;
    view_apply_preset(v,values);v->preset_status=safer?6:5;
}
static void view_preset_action(View*v,int action){
    if(action==59){
        double values[N];defaults(values);
        view_apply_preset(v,values);
        v->harmonic_status=0;v->preset_status=8;v->focused=-1;v->dirty=1;return;
    }
    if(action==58){
        /* Calibration uses a private DLM Tube; never the audio-thread engine. */
        double settings[18];const double *values=v->controller->values;
        memcpy(v->harmonic_settings,values+13,sizeof v->harmonic_settings);
        for(int b=0;b<3;b++){
            int k=plain(19,values[19])==1?22+6*b:13;
            for(int j=0;j<6;j++)settings[b*6+j]=((float)plain(k+j,values[k+j]))*(j>=3?0.01f:1.0f);
        }
        v->harmonic_status=live_tube_analyze(settings,v->harmonics)==1?1:-1;
        v->dirty=1;view_paint(v);return;
    }
    if(action==54||action==55){view_laptop(v,action==55);v->dirty=1;return;}
    if(action!=56&&action!=57)return;
    wchar_t path[MAX_PATH]=L"";
    OPENFILENAMEW dialog={0};dialog.lStructSize=sizeof dialog;dialog.hwndOwner=v->hwnd;
    dialog.lpstrFilter=L"ACHORD preset (*.chordpreset)\0*.chordpreset\0All files (*.*)\0*.*\0";
    dialog.lpstrFile=path;dialog.nMaxFile=MAX_PATH;dialog.lpstrDefExt=L"chordpreset";
    dialog.lpstrTitle=action==56?L"Save ACHORD preset":L"Load ACHORD preset";
    dialog.Flags=OFN_EXPLORER|OFN_PATHMUSTEXIST|OFN_NOCHANGEDIR|OFN_HIDEREADONLY|
        (action==56?OFN_OVERWRITEPROMPT:OFN_FILEMUSTEXIST);
    view_add(v);HWND owner=v->hwnd;
    BOOL selected=action==56?GetSaveFileNameW(&dialog):GetOpenFileNameW(&dialog);
    if(v->editor&&v->hwnd==owner){
        if(selected){
            if(action==56)v->preset_status=preset_file_write(path,v->controller->values)?1:3;
            else{double values[N];if(preset_file_read(path,values)){view_apply_preset(v,values);v->preset_status=2;}else v->preset_status=4;}
        }else if(CommDlgExtendedError())v->preset_status=7;
        v->dirty=1;
    }
    view_release(v);
}
static int view_is_fader(int index){
    return index==12||index==20||index==21||index==43||index>=SPATIAL_AMOUNT;
}
static void view_drag_update(View*v,int x,int y){
    if(v->drag<0)return;
    if(view_is_fader(v->drag)){
        view_set(v,v->drag,live_ui_slider_value((size_t)(x<0?0:x),(size_t)v->width,(size_t)v->drag));
    }else{
        /* A rotary control does not jump to the mouse position on click. */
        double distance=(double)(v->drag_y-y)*736.0/v->height;
        double sensitivity=(GetKeyState(VK_CONTROL)&0x8000)?1000.0:180.0;
        view_set(v,v->drag,v->drag_value+distance/sensitivity);
    }
}
static int view_resize_window(View*v){
    if(v->width<=0||v->height<=0)return 0;
    /* Resize the actual child immediately; render after host negotiation. */
    if(v->hwnd&&IsWindow(v->hwnd)&&!SetWindowPos(v->hwnd,NULL,0,0,v->width,v->height,SWP_NOZORDER|SWP_NOACTIVATE)){
        view_report_error("SetWindowPos",NULL,GetLastError());return 0;
    }
    v->dirty=1;
    if(v->hwnd&&IsWindow(v->hwnd)){InvalidateRect(v->hwnd,NULL,FALSE);PostMessageW(v->hwnd,CHORD_FIRST_FRAME,0,0);}
    return 1;
}
static LRESULT CALLBACK view_window_proc(HWND hwnd,UINT message,WPARAM wp,LPARAM lp){
    View*v=(View*)GetPropW(hwnd,view_key);
    if(!v||!v->oldproc)return DefWindowProcW(hwnd,message,wp,lp);
    WNDPROC next=v->oldproc;
    switch(message){
        case CHORD_FIRST_FRAME:
            if(v->dirty&&!v->painting&&!v->attaching)view_paint(v);
            return 0;
        case CHORD_HIDE_ICONS:
            if(v->first_frame&&!v->painting&&!v->detach_pending){
                view_add(v);v->painting=1;
                view_hide_host_icons(v,hwnd);
                v->painting=0;if(v->detach_pending)view_detach(v);view_release(v);
            }
            return 0;
        case WM_PAINT:
            if(v->dirty&&!v->painting&&!v->attaching){
                view_add(v);
                view_paint(v);
                /* A nested WM_PAINT in window_scene presents the DLM pixels.
                 * If detached during that callback, never use the old HWND. */
                if(v->hwnd==hwnd&&IsWindow(hwnd)&&!v->detach_pending)CallWindowProcW(next,hwnd,message,wp,lp);
                view_release(v);return 0;
            }
            break;
        case WM_TIMER:
            if(wp==0xD1A3){view_timer(v);return 0;}
            break;
        case WM_LBUTTONDOWN:{
            LRESULT result=CallWindowProcW(next,hwnd,message,wp,lp);
            int x=(int)(short)LOWORD(lp),y=(int)(short)HIWORD(lp);
            if(x>=0&&y>=0){
                int tab=live_ui_tab_at((size_t)x,(size_t)y,(size_t)v->width,(size_t)v->height);
                if(tab>=0){SetFocus(hwnd);view_select_tab(v,(uint32_t)tab);return result;}
                int index=live_ui_page_hit(v->page,(size_t)x,(size_t)y,(size_t)v->width,(size_t)v->height);
                if(index>=N){SetFocus(hwnd);v->focused=-1;view_preset_action(v,index);return result;}
                if(index>=0){
                    SetFocus(hwnd);v->focused=index;
                    if(view_is_toggle(index)){view_toggle(v,index);return result;}
                    if(choice_items(index)){view_popup(v,index,x,y);return result;}
                    SetCapture(hwnd);view_begin(v,index);v->drag_y=y;v->drag_value=v->controller->values[index];
                    view_drag_update(v,x,y);
                }
            }return result;
        }
        case WM_MOUSEMOVE:
            if(v->drag>=0)view_drag_update(v,(int)(short)LOWORD(lp),(int)(short)HIWORD(lp));
            break;
        case WM_LBUTTONUP:
            if(v->drag>=0){view_drag_update(v,(int)(short)LOWORD(lp),(int)(short)HIWORD(lp));
                view_end(v);if(GetCapture()==hwnd)ReleaseCapture();}
            break;
        case WM_CAPTURECHANGED:
            view_end(v);break;
        case WM_MOUSEWHEEL:{
            POINT pt={(int)(short)LOWORD(lp),(int)(short)HIWORD(lp)};ScreenToClient(hwnd,&pt);
            if(pt.x>=0&&pt.y>=0){
                int index=live_ui_page_hit(v->page,(size_t)pt.x,(size_t)pt.y,(size_t)v->width,(size_t)v->height);
                if(index>=0&&index<N&&!view_is_toggle(index)&&v->drag<0){int delta=(short)HIWORD(wp);double step=P[index].steps?1.0/P[index].steps:0.02;
                    view_begin(v,index);view_set(v,index,v->controller->values[index]+step*(delta/120.0));view_end(v);
                    return 0;}
            }break;
        }
        case WM_KEYDOWN:
            if(wp==VK_TAB&&(GetKeyState(VK_CONTROL)&0x8000)){
                if(((uint32_t)lp&0x40000000u)==0){static const uint32_t next[]={2,3,4,0,1};view_select_tab(v,next[v->page]);}
                return 0;
            }
            if(wp==VK_SPACE&&v->focused>=0&&v->focused<N&&view_is_toggle(v->focused)){
                if(((uint32_t)lp&0x40000000u)==0)view_toggle(v,v->focused);
                return 0;
            }
            if(v->drag<0&&v->focused>=0&&v->focused<N&&(wp==VK_LEFT||wp==VK_RIGHT||wp==VK_HOME||wp==VK_END)){
                int index=v->focused;double step=P[index].steps?1.0/P[index].steps:0.01;
                double value=wp==VK_HOME?0.0:wp==VK_END?1.0:
                    v->controller->values[index]+(wp==VK_LEFT?-step:step);
                view_begin(v,index);view_set(v,index,value);view_end(v);return 0;
            }break;
        default:break;
    }
    return CallWindowProcW(next,hwnd,message,wp,lp);
}
static void view_detach(View*v){
    if(v->painting){
        v->detach_pending=1;
        if(v->hwnd&&IsWindow(v->hwnd))KillTimer(v->hwnd,0xD1A3);
        return;
    }
    v->detach_pending=0;v->first_frame=0;v->attaching=0;
    v->render_width=0;v->render_height=0;
    view_end(v);
    view_restore_host_icons(v);
    if(v->hwnd&&IsWindow(v->hwnd)){
        KillTimer(v->hwnd,0xD1A3);
        if(GetCapture()==v->hwnd)ReleaseCapture();
        if(v->oldproc)SetWindowLongPtrW(v->hwnd,GWLP_WNDPROC,(LONG_PTR)v->oldproc);
        RemovePropW(v->hwnd,view_key);
    }
    HWND owned=v->owned_hwnd;v->owned_hwnd=NULL;
    v->hwnd=NULL;v->oldproc=NULL;
    if(v->editor){live_ui_destroy(v->editor);v->editor=NULL;}
    if(owned&&IsWindow(owned))DestroyWindow(owned);
}
static uint32_t CALL view_add(void*i){View*v=i;return atomic_fetch_add(&v->refs,1)+1;}
static uint32_t CALL view_release(void*i){
    View*v=i;unsigned n=atomic_fetch_sub(&v->refs,1);
    if(n==1){
        view_detach(v);
        View**p=&v->controller->views;
        while(*p&&*p!=v)p=&(*p)->next;
        if(*p==v)*p=v->next;
        if(v->frame)MC(v->frame,2,uint32_t)(v->frame);
        release_c(v->controller);free(v);
    }return n-1;
}
static R CALL view_qi(void*i,const char*iid,void**out){
    if(!out)return E_ARG;
    *out=NULL;
    if(is_unknown(iid)||uidmatch(iid,0x5BC32507,0xD06049EA,0xA6151B52,0x2B755B29)){
        *out=i;view_add(i);return OK;
    }return E_NOIF;
}
static R CALL view_platform(void*i,const char*platform){(void)i;return valid_view_platform(platform)?OK:FAIL;}
static R CALL view_attached(void*i,void*parent,const char*platform){
    View*v=i;
    view_clear_error();
    view_log("attach","begin",0,0);
    HMODULE module=NULL;
    if(GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                         (LPCWSTR)(uintptr_t)&view_attached,&module)){
        wchar_t path[1024];char utf8_path[3072];
        DWORD length=GetModuleFileNameW(module,path,1024);
        if(length&&length<1024&&WideCharToMultiByte(CP_UTF8,0,path,-1,utf8_path,sizeof utf8_path,NULL,NULL))
            view_log("module",utf8_path,0,0);
    }
    if(!parent||!valid_view_platform(platform)||v->editor){view_report_error("attach","invalid parent, platform or existing editor",0);return FAIL;}
    HWND host=(HWND)parent;
    if(!IsWindow(host)){view_report_error("attach","invalid host HWND",ERROR_INVALID_WINDOW_HANDLE);return FAIL;}
    if(GetWindowThreadProcessId(host,NULL)!=GetCurrentThreadId()){view_report_error("attach","host HWND belongs to another thread",0);return FAIL;}
#ifdef CHORD_MONOLITHIC
    if(!chord_ui_dlm_native_runtime_init()){view_report_error("runtime init",view_runtime_error(),0);return FAIL;}
#endif
#ifdef CHORD_MONOLITHIC
    v->owned_hwnd=view_create_surface(host,v->width,v->height);
    if(!v->owned_hwnd){view_report_error("create Win32 surface",NULL,GetLastError());return FAIL;}
    view_log("surface","Win32 child created",0,0);
    v->editor=live_ui_attach((size_t)(uintptr_t)v->owned_hwnd);
#else
    v->editor=live_ui_create((size_t)(uintptr_t)parent);
#endif
    if(!v->editor){view_report_error("attach DLM renderer",view_runtime_error(),0);view_detach(v);return FAIL;}
    view_log("surface","DLM renderer attached",0,0);
    v->hwnd=(HWND)(uintptr_t)live_ui_handle(v->editor);
    if(!v->hwnd||!IsWindow(v->hwnd)){view_report_error("editor HWND",view_runtime_error(),0);view_detach(v);return FAIL;}
    if(!SetPropW(v->hwnd,view_key,(HANDLE)v)){view_report_error("SetPropW",NULL,GetLastError());view_detach(v);return FAIL;}
    SetLastError(0);
    v->oldproc=(WNDPROC)(LONG_PTR)SetWindowLongPtrW(v->hwnd,GWLP_WNDPROC,(LONG_PTR)view_window_proc);
    if(!v->oldproc){view_report_error("subclass",NULL,GetLastError());view_detach(v);return FAIL;}
    v->render_width=1024;v->render_height=736;
    v->first_frame=0;v->detach_pending=0;v->attaching=1;
    if(!view_resize_window(v)){view_report_error("attach size","invalid editor size",0);view_detach(v);return FAIL;}
    v->meter=(MeterReader){0};v->meter_tick.QuadPart=0;
    QueryPerformanceFrequency(&v->meter_frequency);
    if(!SetTimer(v->hwnd,0xD1A3,CHORD_GUI_FRAME_MS,NULL))view_log("SetTimer","using posted frame and WM_PAINT",GetLastError(),0);
    ShowWindow(v->hwnd,SW_SHOWNA);
    v->attaching=0;
    InvalidateRect(v->hwnd,NULL,FALSE);
    PostMessageW(v->hwnd,CHORD_FIRST_FRAME,0,0);
    /* No synchronous first frame in attached(); a visible HWND has a posted
     * frame, normal WM_PAINT and the periodic dirty-check timer. */
    view_log("attach","child HWND ready; first frame queued",0,0);
    return OK;
}
static R CALL view_removed(void*i){View*v=i;if(!v->editor)return OK;view_detach(v);return OK;}
static R CALL view_wheel(void*i,float dist){View*v=i;int j=v->focused;
    if(j<0||j>=N||view_is_toggle(j)||v->drag>=0)return FAIL;
    double step=P[j].steps?1.0/P[j].steps:0.02;
    view_begin(v,j);view_set(v,j,v->controller->values[j]+dist*step);view_end(v);return OK;
}
static R CALL view_key_down(void*i,uint16_t key,int16_t code,int16_t modifiers){
    (void)modifiers;View*v=i;int j=v->focused;if(j<0||j>=N||v->drag>=0)return FAIL;
    if(key==37||key==39||code==37||code==39){double step=P[j].steps?1.0/P[j].steps:0.01;
        view_begin(v,j);view_set(v,j,v->controller->values[j]+((key==37||code==37)?-step:step));view_end(v);return OK;}
    return FAIL;
}
static R CALL view_key_up(void*i,uint16_t key,int16_t code,int16_t modifiers){(void)i;(void)key;(void)code;(void)modifiers;return FAIL;}
static R CALL view_get_size(void*i,ViewRect*out){if(!out)return E_ARG;View*v=i;
    out->left=0;out->top=0;out->right=v->width;out->bottom=v->height;return OK;}
static R CALL view_on_size(void*i,ViewRect*size){View*v=i;
    if(!size||size->right<=size->left||size->bottom<=size->top)return E_ARG;
    v->width=size->right-size->left;v->height=size->bottom-size->top;
    return view_resize_window(v)?OK:FAIL;
}
static R CALL view_focus(void*i,uint8_t enabled){View*v=i;
    if(enabled&&v->hwnd&&IsWindow(v->hwnd))SetFocus(v->hwnd);
    return OK;}
static R CALL view_set_frame(void*i,void*frame){View*v=i;
    if(frame)MC(frame,1,uint32_t)(frame);
    if(v->frame)MC(v->frame,2,uint32_t)(v->frame);
    v->frame=frame;return OK;
}
static R CALL view_can_resize(void*i){(void)i;return OK;}
static R CALL view_constraint(void*i,ViewRect*rect){(void)i;
    if(!rect)return E_ARG;
    int64_t w=(int64_t)rect->right-rect->left;
    if(w<640)w=640;
    if(w>1600)w=1600;
    int64_t h=(w*736+512)/1024;
    rect->right=rect->left+(int32_t)w;
    rect->bottom=rect->top+(int32_t)h;
    return OK;
}
static const void* vvt[15]={(void*)view_qi,(void*)view_add,(void*)view_release,
    (void*)view_platform,(void*)view_attached,(void*)view_removed,
    (void*)view_wheel,(void*)view_key_down,(void*)view_key_up,
    (void*)view_get_size,(void*)view_on_size,(void*)view_focus,
    (void*)view_set_frame,(void*)view_can_resize,(void*)view_constraint};
static void* create_view(Controller*c,const char*name){
    if(!name||strcmp(name,"editor")){view_log("createView rejected",name?name:"NULL",0,0);return NULL;}
    view_log("createView","editor requested",0,0);
    View*v=calloc(1,sizeof *v);if(!v){view_report_error("createView","out of memory",0);return NULL;}
    v->iface.vt=vvt;atomic_init(&v->refs,1);v->controller=c;add_c(c);
    v->width=1024;v->height=736;v->drag=-1;v->focused=-1;v->dirty=1;
    v->next=c->views;c->views=v;
    return v;
}
#else
static void view_mark_dirty(Controller*c){(void)c;}
static void* create_view(Controller*c,const char*name){(void)c;(void)name;return NULL;}
#endif

static void*CALL view(void*i,const char*name){return create_view((Controller*)i,name);}

/* Static vtables, slots exactly match Steinberg's IUnknown-derived ordering. */
static const void* cvt[14]={(void*)qi_p,(void*)add_p,(void*)release_p,(void*)init_p,(void*)term_p,(void*)controller_class,(void*)set_io,(void*)bus_count,(void*)bus_info,(void*)routing,(void*)activate_bus,(void*)active_p,(void*)set_state_p,(void*)get_state_p};
static const void* avt[11]={(void*)qi_a,(void*)add_a,(void*)release_a,(void*)set_arr,(void*)get_arr,(void*)sample_type,(void*)latency,(void*)setup,(void*)processing,(void*)process_audio,(void*)tail};
static const void* evt[18]={(void*)qi_c,(void*)add_c,(void*)release_c,(void*)init_c,(void*)term_c,(void*)set_c,(void*)set_c,(void*)get_c,(void*)param_count,(void*)param_info,(void*)param_to_text,(void*)text_to_param,(void*)param_plain,(void*)param_norm,(void*)get_param,(void*)set_param,(void*)handler,(void*)view};
static atomic_uint refs=1;
static uint32_t CALL add_f(void*i){(void)i;return atomic_fetch_add(&refs,1)+1;}
static uint32_t CALL release_f(void*i){(void)i;unsigned n=atomic_load(&refs);while(n>1&&!atomic_compare_exchange_weak(&refs,&n,n-1)){}return n>1?n-1:1;}
static R CALL qi_f(void*i,const char*name,void**out){if(!out)return E_ARG;*out=NULL;if(!is_unknown(name)&&!is_factory(name))return E_NOIF;*out=i;add_f(i);return OK;}
static R CALL factory_info(void*i,FactoryInfo*out){(void)i;if(!out)return E_ARG;memset(out,0,sizeof *out);strncpy(out->vendor,"Anton Kryzhan",sizeof(out->vendor)-1);strncpy(out->url,"https://github.com/AntonKryzhan/ACHORD",sizeof(out->url)-1);out->flags=16;return OK;}
static int32_t CALL class_count(void*i){(void)i;return 2;}
static R CALL class_info(void*i,int32_t idx,ClassInfo*out){(void)i;if(!out||idx<0||idx>1)return E_ARG;memset(out,0,sizeof *out);
   class_id(out->cid,idx);out->cardinality=0x7fffffff;
   strcpy(out->category,idx?"Component Controller Class":"Audio Module Class");
   strcpy(out->name,idx?"ACHORD Controller":"ACHORD");return OK;}
static R CALL create(void*i,const char*cid,const char*name,void**out){(void)i;if(!cid||!name||!out)return E_ARG;*out=NULL;UID comp,ctrl;class_id(comp,0);class_id(ctrl,1);
  if(!memcmp(cid,comp,16)){
    if(!is_unknown(name)&&!is_component(name)&&!is_audio(name)&&!is_meter_link(name))return E_NOIF;
    Processor*p=calloc(1,sizeof *p);if(!p)return FAIL;p->component.vt=cvt;p->audio.vt=avt;atomic_init(&p->refs,1);
    defaults(p->values);for(int j=0;j<N;j++)p->applied[j]=-1;p->rate=48000;
    meter_init(&p->meter.history);
    p->link=(MeterLink){.iface={meter_vt},.owner=p,.source=&p->meter.history};
    *out=is_meter_link(name)?(void*)&p->link:is_audio(name)?(void*)&p->audio:(void*)&p->component;return OK;
  }
  if(!memcmp(cid,ctrl,16)){
    if(!is_unknown(name)&&!is_ctrl(name)&&!is_meter_link(name))return E_NOIF;
    Controller*c=calloc(1,sizeof *c);if(!c)return FAIL;c->iface.vt=evt;atomic_init(&c->refs,1);defaults(c->values);
    meter_init(&c->received);
    c->link=(MeterLink){.iface={meter_vt},.owner=c,.received=&c->received};
    *out=is_meter_link(name)?(void*)&c->link:(void*)c;return OK;
  }return E_NOIF;
}
static const void* fvt[7]={(void*)qi_f,(void*)add_f,(void*)release_f,(void*)factory_info,(void*)class_count,(void*)class_info,(void*)create};
static Obj factory={fvt};
API void *GetPluginFactory(void){add_f(&factory);return &factory;}
API int ModuleEntry(void*handle){(void)handle;return 1;}
API int ModuleExit(void){return 1;}
#if defined(_WIN32) && defined(CHORD_MONOLITHIC)
/* The two DLM translation units have independent runtime state. */
extern bool chord_ui_dlm_native_runtime_init(void);
extern bool chord_ui_dlm_native_runtime_shutdown(void);
extern const char *chord_ui_dlm_native_last_error(void);
API const char *chord_ui_last_error(void){return view_error[0]?view_error:chord_ui_dlm_native_last_error();}
API int InitDll(void){
    if(!dlm_native_runtime_init())return 0;
    if(!chord_ui_dlm_native_runtime_init()){dlm_native_runtime_shutdown();return 0;}
    return 1;
}
API int ExitDll(void){
    if(!chord_ui_dlm_native_runtime_shutdown())return 0;
    if(!dlm_native_runtime_shutdown()){chord_ui_dlm_native_runtime_init();return 0;}
    view_unregister_surface();
    return 1;
}
#else
API int InitDll(void){return 1;}
API int ExitDll(void){return 1;}
#endif
