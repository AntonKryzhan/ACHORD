/* ACHORD software scene cache for the DLM native editor translation unit.
 * Uses the pinned DLM rasterizer unchanged; no OpenGL context or DSP state.
 * The DLM display list has a static prefix and independently delimited
 * dynamic groups (opcode 6 at clip depth zero). Cache is window-owned. */
#define ACHORD_GUI_GROUPS 64
#define ACHORD_GUI_PIXELS (4u * 1024u * 1024u)
typedef struct { size_t begin, end; dvy_clip box; } AchordGroup;
typedef struct {
    size_t width, height, num, den, base_end, groups;
    size_t capacity[2];
    nat_t *commands[2], *base, *frame;
    uint32_t *pixels;
    AchordGroup previous[ACHORD_GUI_GROUPS];
    int current, valid;
} AchordSceneCache;
static AchordSceneCache achord_scene_cache[DVW_MAX];
static void achord_cache_close(size_t i) {
    AchordSceneCache *c = &achord_scene_cache[i];
    free(c->commands[0]); free(c->commands[1]);
    free(c->base); free(c->frame); free(c->pixels);
    memset(c, 0, sizeof *c);
}
static int achord_skip(dvy_rd *r, size_t n) {
    if (r->bad || n > r->n-r->i) {r->bad=1;return 0;}
    r->i+=n;return 1;
}
/* Only the opcodes used by live_editor.dlm are accepted. Unknown formats
 * fall back to the stock scene path; do not guess at command boundaries. */
static int achord_split(const nat_t *scene,size_t n,size_t *base_end,
                        AchordGroup groups[ACHORD_GUI_GROUPS],size_t *count) {
    dvy_rd r={scene,n,0,0};size_t start=0;int base=1;*count=0;
    while(r.i<r.n&&!r.bad) {
        nat_t op=dvy_next(&r);
        if(op==6) {
            if(base){*base_end=r.i-1;base=0;}
            else {
                if(*count==ACHORD_GUI_GROUPS)return 0;
                groups[*count]=(AchordGroup){start,r.i-1,{0,0,0,0}}; ++*count;
            }
            start=r.i;continue;
        }
        if(op>8)return 0;
        size_t fields;
        switch((unsigned)op){case 1:case 2:fields=1;break;case 3:fields=5;break;case 7:case 8:fields=4;break;default:return 0;}
        if(!achord_skip(&r,fields))return 0;
        nat_t paint=dvy_next(&r);
        if(paint>2||!achord_skip(&r,paint==0?1:paint==1?6:5))return 0;
        if(op==7){nat_t chars=dvy_next(&r);if(chars>r.n-r.i||!achord_skip(&r,(size_t)chars))return 0;}
        if(op==1||op==2){
            nat_t verbs=dvy_next(&r);if(verbs>r.n-r.i)return 0;
            for(nat_t j=0;j<verbs&&!r.bad;++j){
                nat_t v=dvy_next(&r);if(v>4||!achord_skip(&r,v<2?2:v==2?4:v==3?6:0))return 0;
            }
        }
    }
    return !r.bad&&!base&&start==n;
}
static int achord_same(const nat_t *a,size_t an,const nat_t *b,size_t bn){
    return an==bn&&(!an||!memcmp(a,b,an*sizeof *a));
}
static int achord_empty(dvy_clip r){return r.x0>=r.x1||r.y0>=r.y1;}
static dvy_clip achord_union(dvy_clip a,dvy_clip b){
    if(achord_empty(a))return b;
    if(achord_empty(b))return a;
    return(dvy_clip){a.x0<b.x0?a.x0:b.x0,a.y0<b.y0?a.y0:b.y0,a.x1>b.x1?a.x1:b.x1,a.y1>b.y1?a.y1:b.y1};
}
static int achord_intersects(dvy_clip a,dvy_clip b){return a.x0<b.x1&&b.x0<a.x1&&a.y0<b.y1&&b.y0<a.y1;}
static dvy_clip achord_intersection(dvy_clip a,dvy_clip b){
    return(dvy_clip){a.x0>b.x0?a.x0:b.x0,a.y0>b.y0?a.y0:b.y0,a.x1<b.x1?a.x1:b.x1,a.y1<b.y1?a.y1:b.y1};
}
static void achord_dirty_add(dvy_clip *rects,size_t *count,dvy_clip rect){
    if(achord_empty(rect))return;
    for(size_t i=0;i<*count;){
        if(achord_intersects(rects[i],rect)){
            rect=achord_union(rects[i],rect);rects[i]=rects[--*count];i=0;
        }else ++i;
    }
    rects[(*count)++]=rect;
}
static int64_t achord_limit(int64_t v,size_t max){return v<0?0:v>(int64_t)max?(int64_t)max:v;}
static int achord_bounds(const nat_t *scene,AchordGroup *g,const dvy_scale *scale,size_t w,size_t h){
    dvy_ctx ctx={0};ctx.stack[0]=(dvy_clip){0,0,(int64_t)w,(int64_t)h};
    if(!dvy_walk(scene+g->begin,g->end-g->begin,scale,1,&ctx))return 0;
    if(ctx.has){
        /* Match the DLM subpixel grid, with conservative AA edge padding. */
        g->box=(dvy_clip){achord_limit(dvy_floor256(ctx.b[0])-2,w),achord_limit(dvy_floor256(ctx.b[1])-2,h),
            achord_limit(dvy_floor256(ctx.b[2]+255)+2,w),achord_limit(dvy_floor256(ctx.b[3]+255)+2,h)};
    }
    return 1;
}
static int achord_draw(nat_t *img,size_t w,const nat_t *scene,size_t n,const dvy_scale *scale,dvy_clip rect){
    dvy_ctx ctx={0};ctx.img=img;ctx.w=w;ctx.stack[0]=rect;
    return dvy_walk(scene,n,scale,0,&ctx);
}
static int achord_cache_render(AchordSceneCache *c,const uint64_t *scene,size_t n,size_t w,size_t h,size_t num,size_t den){
    if(!scene||!n||!w||!h||w>16384||h>16384||w>ACHORD_GUI_PIXELS/h||!num||!den||num>65536||den>65536||n>(1u<<20))return 0;
    size_t px=w*h,bytes=(px+2)*sizeof(nat_t);int rebuild=!c->valid||c->width!=w||c->height!=h||c->num!=num||c->den!=den;
    if(!c->base||c->width!=w||c->height!=h){
        nat_t *base=malloc(bytes),*frame=malloc(bytes);uint32_t *pixels=malloc(px*sizeof *pixels);
        if(!base||!frame||!pixels){free(base);free(frame);free(pixels);return 0;}
        free(c->base);free(c->frame);free(c->pixels);c->base=base;c->frame=frame;c->pixels=pixels;
        c->width=w;c->height=h;c->valid=0;rebuild=1;
    }
    int next=1-c->current;const nat_t *old=c->commands[c->current];
    if(c->capacity[next]<n){
        nat_t *p=realloc(c->commands[next],n*sizeof *p);if(!p)return 0;
        c->commands[next]=p;c->capacity[next]=n;
    }
    nat_t *now=c->commands[next];for(size_t i=0;i<n;++i)now[i]=scene[i];
    AchordGroup groups[ACHORD_GUI_GROUPS];size_t base_end=0,count=0;
    if(!achord_split(now,n,&base_end,groups,&count))return 0;
    if(!rebuild&&(!achord_same(old,c->base_end,now,base_end)||c->groups!=count))rebuild=1;
    dvy_scale scale={(int_t)num,(int_t)den};dvy_clip full={0,0,(int64_t)w,(int64_t)h},rects[2*ACHORD_GUI_GROUPS];size_t dirty_count=0;
    /* Invalidate before invoking DLM rasterization (which can unwind on OOM). */
    c->valid=0;
    for(size_t i=0;i<count;++i){
        AchordGroup *g=&groups[i];const AchordGroup *prev=&c->previous[i];
        if(!rebuild&&achord_same(old+prev->begin,prev->end-prev->begin,now+g->begin,g->end-g->begin))g->box=prev->box;
        else{
            if(!achord_bounds(now,g,&scale,w,h))return 0;
            if(!rebuild){achord_dirty_add(rects,&dirty_count,g->box);achord_dirty_add(rects,&dirty_count,prev->box);}
        }
    }
    if(rebuild){
        memset(c->base,0,bytes);c->base[0]=w;c->base[1]=h;
        if(!achord_draw(c->base,w,now,base_end,&scale,full))return 0;
        c->frame[0]=w;c->frame[1]=h;rects[0]=full;dirty_count=1;
    }
    for(size_t region=0;region<dirty_count;++region){
        dvy_clip dirty=rects[region];size_t span=(size_t)(dirty.x1-dirty.x0);
        for(int64_t y=dirty.y0;y<dirty.y1;++y){size_t at=2+(size_t)y*w+(size_t)dirty.x0;memcpy(c->frame+at,c->base+at,span*sizeof *c->frame);}
        for(size_t i=0;i<count;++i){
            AchordGroup *g=&groups[i];
            if(achord_intersects(g->box,dirty)&&!achord_draw(c->frame,w,now+g->begin,g->end-g->begin,&scale,achord_intersection(g->box,dirty)))return 0;
        }
        for(int64_t y=dirty.y0;y<dirty.y1;++y)for(int64_t x=dirty.x0;x<dirty.x1;++x){
            size_t at=(size_t)y*w+(size_t)x;uint32_t rgba=(uint32_t)c->frame[at+2];
            c->pixels[at]=(rgba&255u)==255u?rgba>>8:dvw_over_white(rgba);
#ifndef _WIN32
            c->pixels[at]|=0xff000000u;
#endif
        }
    }
    memcpy(c->previous,groups,count*sizeof *groups);c->groups=count;c->base_end=base_end;
    c->num=num;c->den=den;c->current=next;c->valid=1;return 1;
}
static uint8_t achord_window_scene_cached(dn_window *w,const uint64_t *scene,size_t count,size_t width,size_t height,size_t num,size_t den){
    dn_window_live(w);dn_ui_guard guard;dn_ui_begin(&guard);
    size_t slot=w->id-1;AchordSceneCache *cache=&achord_scene_cache[slot];
    if(dvw_wins[slot].gpu||!achord_cache_render(cache,scene,count,width,height,num,den)){
        achord_cache_close(slot);dn_ui_end(&guard);return dn_window_scene(w,scene,count,width,height,num,den);
    }
    /* Presentation uses the existing checked native pixel API. The GUI
     * thread owns the cache; never access it after the host paint callback. */
    uint8_t result=dn_window_pixels(w,cache->pixels,width*height,width,height);
    dn_ui_end(&guard);return result;
}
