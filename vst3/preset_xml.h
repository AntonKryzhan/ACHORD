#ifndef CHORDLIKE_PRESET_XML_H
#define CHORDLIKE_PRESET_XML_H
/* CHORDlikeDSP is the original JUCE ValueTree XML format. Values are plain
 * parameter units, not normalized automation values. Included after P[]. */
#include <ctype.h>
#define PRESET_MAX_BYTES (1024u*1024u)
static int preset_space(char c){return c==' '||c=='\t'||c=='\r'||c=='\n';}
static void preset_skip(const char **p){while(preset_space(**p))++*p;}
static int preset_take(const char **p,const char *s){size_t n=strlen(s);if(strncmp(*p,s,n))return 0;*p+=n;return 1;}
static int preset_misc(const char **p){
    for(;;){preset_skip(p);if(!preset_take(p,"<!--"))return 1;
        const char *end=strstr(*p,"-->");if(!end)return 0;*p=end+3;}
}
static int preset_name(const char **p,char *out,size_t cap){
    size_t n=0;while((**p>='a'&&**p<='z')||(**p>='A'&&**p<='Z')||(**p>='0'&&**p<='9')||**p=='_'||**p=='-'||**p==':'){
        if(n+1>=cap)return 0;
        out[n++]=*(*p)++;
    }out[n]=0;return n!=0;
}
static int preset_attribute(const char **p,char *name,size_t namesize,char *value,size_t valuesize){
    if(!preset_name(p,name,namesize))return 0;
    preset_skip(p);if(!preset_take(p,"="))return 0;preset_skip(p);
    char quote=**p;if(quote!='\''&&quote!='"')return 0;++*p;
    size_t n=0;while(**p&&**p!=quote){if(**p=='<'||n+1>=valuesize)return 0;value[n++]=*(*p)++;}
    if(**p!=quote)return 0;
    ++*p;value[n]=0;return 1;
}
/* Locale-independent decimal parsing; JUCE writes decimal/scientific ASCII. */
static int preset_number(const char *p,double *out){
    preset_skip(&p);int neg=0;if(*p=='+'||*p=='-'){neg=*p=='-';++p;}
    double n=0.0,factor=1.0;int digits=0;
    while(*p>='0'&&*p<='9'){n=n*10+(*p++-'0');++digits;}
    if(*p=='.'){++p;while(*p>='0'&&*p<='9'){factor*=0.1;n+=(*p++-'0')*factor;++digits;}}
    if(!digits)return 0;
    if(*p=='e'||*p=='E'){
        ++p;int sign=1,exponent=0;if(*p=='+'||*p=='-'){if(*p=='-')sign=-1;++p;}
        if(*p<'0'||*p>'9')return 0;
        while(*p>='0'&&*p<='9'){exponent=exponent*10+(*p++-'0');if(exponent>400)return 0;}
        if(n!=0.0)n*=pow(10.0,sign*exponent);
    }
    preset_skip(&p);if(*p||!isfinite(n))return 0;
    *out=neg?-n:n;return 1;
}
static int preset_read_xml(const char *p,double *out){
    if(!p||!out)return 0;
    if(!strncmp(p,"\xef\xbb\xbf",3))p+=3;
    preset_skip(&p);
    if(preset_take(&p,"<?xml")){const char *end=strstr(p,"?>");if(!end)return 0;p=end+2;}
    if(!preset_misc(&p)||!preset_take(&p,"<CHORDlikeDSP"))return 0;
    if(*p!='>'&&!preset_space(*p))return 0;
    /* ValueTree root may have additional properties. */
    while(preset_space(*p)){
        preset_skip(&p);if(*p=='>')break;
        char key[64],value[256];if(!preset_attribute(&p,key,sizeof key,value,sizeof value))return 0;
    }
    if(!preset_take(&p,">"))return 0;
    double tmp[N];legacy_defaults(tmp);unsigned char seen[N]={0};int count=0;
    for(;;){
        if(!preset_misc(&p))return 0;
        if(preset_take(&p,"</CHORDlikeDSP")){preset_skip(&p);if(!preset_take(&p,">"))return 0;break;}
        if(!preset_take(&p,"<PARAM")||!preset_space(*p))return 0;
        char ident[128]={0},number[128]={0};int have_id=0,have_value=0;
        for(;;){
            preset_skip(&p);if(*p=='>'||*p=='/')break;
            char key[64],value[256];if(!preset_attribute(&p,key,sizeof key,value,sizeof value))return 0;
            if(!strcmp(key,"id")){if(have_id++||strlen(value)>=sizeof ident)return 0;strcpy(ident,value);}
            if(!strcmp(key,"value")){if(have_value++||strlen(value)>=sizeof number)return 0;strcpy(number,value);}
            if(!preset_space(*p)&&*p!='>'&&*p!='/')return 0;
        }
        if(!have_id||!have_value||!ident[0])return 0;
        if(!preset_take(&p,"/>")){
            if(!preset_take(&p,">")||!preset_misc(&p)||!preset_take(&p,"</PARAM"))return 0;
            preset_skip(&p);if(!preset_take(&p,">"))return 0;
        }
        for(int j=0;j<N;j++)if(!strcmp(ident,P[j].name)){
            double value;if(seen[j]||!preset_number(number,&value))return 0;
            seen[j]=1;++count;
            if(value<P[j].lo)value=P[j].lo;
            if(value>P[j].hi)value=P[j].hi;
            tmp[j]=norm(j,value);
            if(P[j].steps)tmp[j]=(double)choice_step(j,tmp[j])/P[j].steps;
            break;
        }
    }
    if(!preset_misc(&p)||*p||!count)return 0;
    memcpy(out,tmp,sizeof tmp);return 1;
}
static int preset_write_xml(FILE *f,const double *values){
    if(!f||!values||fputs("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<CHORDlikeDSP>\n",f)<0)return 0;
    for(int j=0;j<N;j++){
        double v=plain(j,values[j]);
        /* Fixed-point decimal with nine fractional digits, independent of locale. */
        unsigned long long scaled=(unsigned long long)floor(fabs(v)*1000000000.0+0.5);
        if(fprintf(f,"  <PARAM id=\"%s\" value=\"%s%llu.%09llu\"/>\n",P[j].name,
            v<0.0&&scaled?"-":"",scaled/1000000000ULL,scaled%1000000000ULL)<0)return 0;
    }
    return fputs("</CHORDlikeDSP>\n",f)>=0&&!ferror(f);
}
#endif
