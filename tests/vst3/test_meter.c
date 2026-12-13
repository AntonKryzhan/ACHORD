/* Run after BUILD-VST3-LINUX.sh:
 * gcc -std=gnu11 -Iinclude tests/vst3/test_meter.c -Ldist/linux-x86_64 -lchordlive -Wl,-rpath,"$PWD/dist/linux-x86_64" -lm -o test_meter
 */
#include <assert.h>
#include "../../vst3/bridge.c"

static void check_levels(uint64_t packet,double l,double r){
    assert(fabs((packet&65535)/65535.0-l)<1.0/65535);
    assert(fabs(((packet>>16)&65535)/65535.0-r)<1.0/65535);
}

static void check_detector(void){
    OutputMeter m={0};meter_init(&m.history);
    float left[1024],right[1024];
    for(int k=0;k<1024;k++){left[k]=-.25f;right[k]=.125f;}
    const int rates[]={8000,44100,48000,96000,192000,384000};
    for(size_t j=0;j<sizeof rates/sizeof rates[0];j++){
        for(int block=1;block<=1024;block*=4){
            meter_setup(&m,rates[j]);
            for(int n=rates[j]/10;n>0;n-=block)meter_measure(&m,left,right,n>block?block:n);
            double rms=sqrt(1-exp(-0.1/0.035));
            check_levels(meter_snapshot(&m.history),.25*rms,.125*rms);
        }
    }
    left[0]=NAN;right[0]=INFINITY;meter_measure(&m,left,right,1);
    assert(isfinite(m.left)&&isfinite(m.right));
    meter_reset(&m);assert(!meter_snapshot(&m.history));
    meter_setup(&m,48000);
    for(int k=0;k<1024;k++){left[k]=0;right[k]=.25f;}
    for(int j=0;j<20;j++)meter_measure(&m,left,right,1024);
    MeterReader reader={0};double l,r;
    meter_levels(&reader,&m.history,.016,&l,&r);
    assert(l==0&&r==0);
    meter_measure(&m,left,right,1024);
    meter_levels(&reader,&m.history,.016,&l,&r);
    assert(l==0&&fabs(r-.25)<.00001);
    meter_levels(&reader,&m.history,.12,&l,&r);
    assert(l==0&&r==0);
}

/* The same 200 ms of music arrives either as one block or many tiny callbacks.
 * The UI must see each attack on the correct side at the same playback time. */
static void check_bursts(void){
    enum { RATE=44100, FRAMES=RATE/5 };
    float left[FRAMES]={0},right[FRAMES]={0};
    for(int k=0;k<RATE/50;k++){left[k]=.4f;right[k+RATE/10]=.4f;}
    OutputMeter bulk={0},split={0};MeterReader a={0},b={0};
    meter_init(&bulk.history);meter_init(&split.history);
    meter_setup(&bulk,RATE);meter_setup(&split,RATE);
    double l,r,x,y;
    meter_levels(&a,&bulk.history,.01,&l,&r);
    meter_levels(&b,&split.history,.01,&x,&y);
    for(int batch=0;batch<12;batch++){
        meter_measure(&bulk,left,right,FRAMES);
        for(int k=0;k<FRAMES;k+=137)meter_measure(&split,left+k,right+k,FRAMES-k<137?FRAMES-k:137);
        for(int i=0;i<20;i++){
            meter_levels(&a,&bulk.history,.010,&l,&r);
            meter_levels(&b,&split.history,.010,&x,&y);
            assert(l==x&&r==y);
            if(i==2)assert(l>.235&&r<.12);
            if(i==12)assert(r>.235&&l<.12);
        }
    }
    /* A delayed repaint must skip stale levels, not play an old burst on resume. */
    meter_measure(&bulk,left,right,FRAMES);
    meter_levels(&a,&bulk.history,.55,&l,&r);
    assert(l<.04&&r<.1);
    meter_reset(&bulk);
    meter_levels(&a,&bulk.history,.016,&l,&r);
    assert(l==0&&r==0);
    meter_measure(&bulk,right,left,FRAMES);
    meter_levels(&a,&bulk.history,.016,&l,&r);
    assert(r>.14&&l==0);
    puts("PASS: timed L/R attacks in 200 ms batches, irregular splits, ring wrap, stall and reset");
}

/* Check against the final samples at both output pins, including in-place processing. */
static void check_pair(void){
    UID cid,iid,point;uid(iid,0,0,0xC0000000,0x46);
    uid(point,0x70A4156F,0x6E6E4026,0x989148BF,0xAA60D8D1);
    void *p[2],*c[2],*source[2],*sink[2];
    for(int j=0;j<2;j++){
        class_id(cid,0);assert(create(&factory,cid,iid,&p[j])==OK);
        class_id(cid,1);assert(create(&factory,cid,iid,&c[j])==OK);
        assert(qi_p(p[j],point,&source[j])==OK&&qi_c(c[j],point,&sink[j])==OK);
        assert(link_connect(source[j],sink[j])==OK&&link_connect(sink[j],source[j])==OK);
        assert(meter_snapshot(meter_read(sink[j]))==0);
    }
    for(int j=0;j<2;j++){
        Processor*proc=p[j];void*audio=&proc->audio;
        Setup cfg={0,0,1024,48000};
        assert(setup(audio,&cfg)==OK&&active_p(proc,1)==OK&&processing(audio,1)==OK);
        float a[1024],b[1024],x[1024],y[1024],*input[]={a,b},*output[]={x,y};
        Bus in={.channels=2,.f32=input},out={.channels=2,.f32=j?input:output};
        Process data={.inputCount=1,.outputCount=1,.in=&in,.out=&out};
        assert(process_audio(audio,&data)==OK&&meter_snapshot(meter_read(sink[j]))==0);
        uint64_t other=meter_snapshot(meter_read(sink[1-j]));
        double l=0,r=0,d=exp(-1.0/(0.035*48000));
        for(int batch=0;batch<12;batch++){
            data.frames=batch%2?1024:257;
            for(int k=0;k<data.frames;k++){
                a[k]=j?0:(float)(.45*sin(k*.11));b[k]=j?(float)(.27*sin(k*.19)):0;
            }
            if(batch==6)proc->values[6]=norm(6,-18);
            assert(process_audio(audio,&data)==OK);
            for(int k=0;k<data.frames;k++){
                double vl=out.f32[0][k],vr=out.f32[1][k];
                l=d*l+(1-d)*vl*vl;r=d*r+(1-d)*vr*vr;
            }
            check_levels(meter_snapshot(meter_read(sink[j])),sqrt(l),sqrt(r));
            assert(meter_snapshot(meter_read(sink[1-j]))==other);
        }
        assert(j?r>l:l>r);
    }
    for(int j=0;j<2;j++){
        assert(processing(&PROC(p[j])->audio,0)==OK&&meter_snapshot(meter_read(sink[j]))==0);
        assert(active_p(p[j],0)==OK);
        assert(link_disconnect(sink[j],source[j])==OK&&link_disconnect(source[j],sink[j])==OK);
        assert(meter_read(sink[j])==NULL);
        link_release(sink[j]);link_release(source[j]);term_p(p[j]);term_c(c[j]);
        assert(release_p(p[j])==0&&release_c(c[j])==0);
    }
}
int main(void){
    assert(dlm_native_runtime_init());
    check_detector();check_bursts();check_pair();
    assert(dlm_native_runtime_shutdown());
    puts("PASS: stereo RMS, rate/block independence, suspension, post-DSP taps, two isolated VST3 instances");
    return 0;
}
