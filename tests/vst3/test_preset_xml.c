/* Portable unit test for the original JUCE XML preset format.
 * gcc -std=gnu11 -ffunction-sections -fdata-sections -Iinclude tests/vst3/test_preset_xml.c -Wl,--gc-sections -Ldist/linux-x86_64 -lchordlive -Wl,-rpath,"$PWD/dist/linux-x86_64" -lm -o test_preset_xml
 */
#include <assert.h>
#include "../../vst3/bridge.c"
int main(void){
    double values[N],saved[N],loaded[N];defaults(values);
    FILE *rock=fopen("presets/default.chordpreset","rb");assert(rock);
    char factory[16384];size_t factory_n=fread(factory,1,sizeof factory-1,rock);
    assert(!ferror(rock)&&feof(rock));factory[factory_n]=0;fclose(rock);
    assert(preset_read_xml(factory,loaded));
    for(int j=0;j<N;j++)assert(fabs(plain(j,values[j])-plain(j,loaded[j]))<1e-10);
    assert(loaded[40]==.5&&P[40].steps==2);
    const char *names[]={"Full rate","Fast tubes 8x","Fast tubes 16x"};
    for(int k=0;k<3;k++){
        uint16_t text[128],expected[128];double decoded=-1;
        u16(expected,names[k]);
        assert(param_to_text(NULL,id(40),k*.5,text)==OK&&!memcmp(text,expected,sizeof text));
        assert(text_to_param(NULL,id(40),text,&decoded)==OK&&decoded==k*.5);
        assert(param_plain(NULL,id(40),decoded)==k*.5);
        char mode[128];snprintf(mode,sizeof mode,"<CHORDlikeDSP><PARAM id='tubeCpuMode' value='%s'/></CHORDlikeDSP>",k==0?"0":k==1?"0.5":"1");
        assert(preset_read_xml(mode,loaded)&&loaded[40]==decoded);
    }
    for(int j=0;j<N;j++)values[j]=P[j].steps?norm(j,P[j].hi):((j*17)%101)/100.0;
    FILE *f=tmpfile();assert(f);assert(preset_write_xml(f,values));assert(!fflush(f));rewind(f);
    char xml[16384];size_t n=fread(xml,1,sizeof xml-1,f);assert(!ferror(f));xml[n]=0;fclose(f);
    assert(preset_read_xml(xml,loaded));
    for(int j=0;j<N;j++)assert(fabs(plain(j,values[j])-plain(j,loaded[j]))<1e-8);
    const char *legacy="\xef\xbb\xbf<?xml version=\"1.0\" encoding=\"UTF-8\"?>\r\n<CHORDlikeDSP>\n"
        "<PARAM id=\"output\" value=\"-7.5\"/>\n<PARAM value='403.0' id='tubeLowCrossover'/>\n"
        "<!-- comment --> <PARAM id='tubeLowBias' value='-5.2e1'></PARAM>\n"
        "<PARAM id='oversampling' value='4.0'/>\n<PARAM id='futureParameter' value='1'/>\n</CHORDlikeDSP>";
    assert(preset_read_xml(legacy,loaded));
    assert(fabs(plain(6,loaded[6])+7.5)<1e-10);
    assert(fabs(plain(20,loaded[20])-403.0)<1e-10);
    assert(fabs(plain(25,loaded[25])+52.0)<1e-10);
    assert(plain(2,loaded[2])==4.0&&loaded[SPATIAL_ENABLED]==0.0);
    memcpy(saved,loaded,sizeof saved);
    const char *bad[]={"<Other><PARAM id='output' value='2'/></Other>","<CHORDlikeDSP/>",
        "<CHORDlikeDSP><PARAM id='output' value='NaN'/></CHORDlikeDSP>",
        "<CHORDlikeDSP><PARAM id='output' value='1'/><PARAM id='output' value='2'/></CHORDlikeDSP>",
        "<CHORDlikeDSP><PARAM id='output' value='2'/>","<CHORDlikeDSP><PARAM id='output' value='2'/></CHORDlikeDSP>junk",
        "<CHORDlikeDSP><PARAM id='output' value='1e999'/></CHORDlikeDSP>",
        "<CHORDlikeDSP><PARAM id='output' value='2' broken='x></CHORDlikeDSP>",
        "<!DOCTYPE CHORDlikeDSP SYSTEM 'file:///secret'><CHORDlikeDSP></CHORDlikeDSP>",
        "<CHORDlikeDSP><PARAM id='output' value='2x'/></CHORDlikeDSP>"};
    for(size_t j=0;j<sizeof bad/sizeof bad[0];j++){
        assert(!preset_read_xml(bad[j],loaded));assert(!memcmp(saved,loaded,sizeof saved));
    }
    assert(preset_read_xml("<CHORDlikeDSP><PARAM id='output' value='999'/></CHORDlikeDSP>",loaded));
    assert(plain(6,loaded[6])==12.0);
    puts("PASS: 54 parameters, JUCE XML import, physical units, roundtrip and invalid-file rollback");
    return 0;
}
