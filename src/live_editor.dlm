module chordlike.live_editor
native {
    record Needle repr(C) { position: F64; velocity: F64; }
    record Editor repr(C) { window: Window; width: USize; height: USize; status: U32; scene: Buffer<U64>; base_end: USize; cached_page: U32; cached_status: U32; left: Needle; right: Needle; }
    // Pop at clip depth zero is a no-op in the stock DLM rasterizer. The
    // pinned native cache adapter uses it as a display-list group boundary.
    fn scene_mark(scene: &mut Buffer<U64>) -> Unit { push(scene,U64(6)); }
    fn add_rect(scene: &mut Buffer<U64>, x: USize, y: USize, w: USize, h: USize, r: USize, color: U64) -> Unit {
        push(scene,U64(3));push(scene,cast<U64>(x)*U64(16));push(scene,cast<U64>(y)*U64(16));
        push(scene,cast<U64>(w)*U64(16));push(scene,cast<U64>(h)*U64(16));push(scene,cast<U64>(r)*U64(16));
        push(scene,U64(0));push(scene,color);
    }
    fn add_ellipse(scene: &mut Buffer<U64>, x: USize, y: USize, rx: USize, ry: USize, color: U64) -> Unit {
        push(scene,U64(8));push(scene,cast<U64>(x)*U64(16));push(scene,cast<U64>(y)*U64(16));
        push(scene,cast<U64>(rx)*U64(16));push(scene,cast<U64>(ry)*U64(16));
        push(scene,U64(0));push(scene,color);
    }
    fn add_line(scene: &mut Buffer<U64>, x0: USize, y0: USize, x1: USize, y1: USize, width: USize, color: U64) -> Unit {
        push(scene,U64(2));push(scene,cast<U64>(width)*U64(16));push(scene,U64(0));push(scene,color);push(scene,U64(2));
        push(scene,U64(0));push(scene,cast<U64>(x0)*U64(16));push(scene,cast<U64>(y0)*U64(16));
        push(scene,U64(1));push(scene,cast<U64>(x1)*U64(16));push(scene,cast<U64>(y1)*U64(16));
    }
    fn arc_point(scene: &mut Buffer<U64>, op: U64, x: F64, y: F64, r: F64, a: F64) -> Unit {
        push(scene,op);
        push(scene,cast<U64>(floor((x+r*sin(a))*16.0+0.5)));
        push(scene,cast<U64>(floor((y-r*cos(a))*16.0+0.5)));
    }
    // A single closed annular sector with round caps per layer keeps the
    // rasterizer from sorting overlapping stroke capsules on every scanline.
    fn add_arc(scene: &mut Buffer<U64>, cx: USize, cy: USize, r: USize, value: F64, width: USize, color: U64) -> Unit {
        if value<0.0005 { return; }
        let x: F64=cast<F64>(cx);let y: F64=cast<F64>(cy);
        let radius: F64=cast<F64>(r);let half: F64=cast<F64>(width)*0.5;
        let start: F64=-2.356194490192345;let sweep: F64=4.71238898038469*value;
        let end: F64=start+sweep;
        let segments: USize=cast<USize>(ceil(value*60.0));
        let step: F64=sweep/cast<F64>(segments);
        let caps: USize=10;let capStep: F64=3.141592653589793/cast<F64>(caps);
        push(scene,U64(1));push(scene,U64(0));push(scene,U64(0));push(scene,color);
        push(scene,cast<U64>(2*segments+2*caps+1));
        arc_point(scene,U64(0),x,y,radius+half,start);
        for j in 1..(segments+1) { arc_point(scene,U64(1),x,y,radius+half,start+step*cast<F64>(j)); }
        let ex: F64=x+radius*sin(end);let ey: F64=y-radius*cos(end);
        for j in 1..(caps+1) { arc_point(scene,U64(1),ex,ey,half,end+capStep*cast<F64>(j)); }
        for j in 1..(segments+1) { arc_point(scene,U64(1),x,y,radius-half,end-step*cast<F64>(j)); }
        let sx: F64=x+radius*sin(start);let sy: F64=y-radius*cos(start);
        for j in 1..caps { arc_point(scene,U64(1),sx,sy,half,start+capStep*cast<F64>(j+caps)); }
        push(scene,U64(4));
    }
    // Hugo-inspired LED hues. The parameter index is stable across pages and presets.
    // Keep the low byte clear for the opacity of each optical layer.
    fn rgb(r: U64, g: U64, b: U64) -> U64 { return r*16777216+g*65536+b*256; }
    fn led_hue(index: USize) -> U64 {
        if index==2 { return rgb(255,47,63); }
        if index==3 { return rgb(255,161,9); }
        if index==4 { return rgb(255,24,64); }
        if index==5 { return rgb(255,149,0); }
        if index==6 { return rgb(0,255,140); }
        if index==7 { return rgb(146,52,255); }
        if index==8 { return rgb(35,255,119); }
        if index==9 { return rgb(126,91,255); }
        if index==10 { return rgb(47,150,255); }
        if index==11 { return rgb(0,211,255); }
        if index==12 { return rgb(0,193,255); }
        if index==13 { return rgb(255,95,21); }
        if index==14 { return rgb(242,42,255); }
        if index==15 { return rgb(255,74,6); }
        if index==16 { return rgb(255,213,0); }
        if index==17 { return rgb(33,114,255); }
        if index==18 { return rgb(255,14,160); }
        if index==19 { return rgb(249,49,157); }
        if index==20 { return rgb(255,126,0); }
        if index==21 { return rgb(0,199,255); }
        if index==22 { return rgb(255,39,65); }
        if index==23 { return rgb(255,186,31); }
        // Low, mid and high occupy warm, green and violet regions of the spectrum.
        if index==24 { return rgb(255,22,32); }
        if index==25 { return rgb(255,94,0); }
        if index==26 { return rgb(255,174,0); }
        if index==27 { return rgb(255,234,12); }
        if index==28 { return rgb(123,255,22); }
        if index==29 { return rgb(0,255,209); }
        if index==30 { return rgb(152,255,0); }
        if index==31 { return rgb(22,255,65); }
        if index==32 { return rgb(0,255,168); }
        if index==33 { return rgb(0,238,255); }
        if index==34 { return rgb(38,121,255); }
        if index==35 { return rgb(213,52,255); }
        if index==36 { return rgb(33,131,255); }
        if index==37 { return rgb(95,65,255); }
        if index==38 { return rgb(181,36,255); }
        if index==39 { return rgb(255,18,187); }
        if index==40 { return rgb(33,234,255); }
        if index==41 { return rgb(39,255,143); }
        if index==42 { return rgb(255,180,22); }
        if index==43 { return rgb(255,32,89); }
        if index==44 { return rgb(255,52,21); }
        if index==45 { return rgb(111,255,15); }
        if index==46 { return rgb(0,170,255); }
        if index==47 { return rgb(251,10,242); }
        if index==48 { return rgb(0,255,213); }
        if index==49 { return rgb(255,40,107); }
        if index==50 { return rgb(255,185,0); }
        if index==51 { return rgb(25,255,95); }
        if index==52 { return rgb(13,157,255); }
        if index==53 { return rgb(193,42,255); }
        return rgb(223,230,255);
    }
    fn unit_level(value: F64) -> F64 {
        if !is_finite(value) || value<=0.0 { return 0.0; }
        if value>=1.0 { return 1.0; }
        return value;
    }
    record Light repr(C) { hue: U64; face: U64; core: U64; power: F64; }
    fn led_face(hue: U64, gain: F64) -> U64 {
        let r: U64=cast<U64>(floor(cast<F64>(hue/16777216)*gain+0.5));
        let g: U64=cast<U64>(floor(cast<F64>((hue/65536)%256)*gain+0.5));
        let b: U64=cast<U64>(floor(cast<F64>((hue/256)%256)*gain+0.5));
        return rgb(r,g,b)+255;
    }
    fn illuminate(hue: U64, level: F64) -> Light {
        let core: U64=U64(4294967040)+cast<U64>(floor(14.0+106.0*level));
        return Light(hue,led_face(hue,0.52+0.48*level),core,0.12+0.88*level);
    }
    fn led(index: USize, level: F64) -> Light { return illuminate(led_hue(index),level); }
    fn harmonic_hue(band: USize, harmonic: USize) -> U64 {
        let k: U64=cast<U64>(harmonic-1);
        if band==0 { return rgb(255,24+26*k,14); }
        if band==1 {
            if k<4 { return rgb(156-37*k,255,22+16*k); }
            return rgb(8,255,86+41*(k-4));
        }
        if k<4 { return rgb(24+21*k,136-22*k,255); }
        return rgb(108+36*(k-4),48-4*(k-4),255-16*(k-4));
    }
    fn spill(light: &Light, opacity: F64) -> U64 {
        return light.hue+cast<U64>(floor(light.power*opacity+0.5));
    }
    fn glow_arc(scene: &mut Buffer<U64>, x: USize, y: USize, radius: USize, value: F64, light: &Light) -> Unit {
        add_arc(scene,x,y,radius,value,25,spill(light,9.0));
        add_arc(scene,x,y,radius,value,21,spill(light,14.0));
        add_arc(scene,x,y,radius,value,17,spill(light,23.0));
        add_arc(scene,x,y,radius,value,13,spill(light,38.0));
        add_arc(scene,x,y,radius,value,9,spill(light,60.0));
        add_arc(scene,x,y,radius,value,7,spill(light,76.0));
        add_arc(scene,x,y,radius,value,5,light.face);
        add_arc(scene,x,y,radius,value,2,light.core);
    }
    fn glow_dot(scene: &mut Buffer<U64>, x: USize, y: USize, radius: USize, color: U64) -> Unit {
        push(scene,U64(8));push(scene,cast<U64>(x)*16);push(scene,cast<U64>(y)*16);
        push(scene,cast<U64>(radius)*16);push(scene,cast<U64>(radius)*16);
        push(scene,U64(2));push(scene,cast<U64>(x)*16);push(scene,cast<U64>(y)*16);
        push(scene,cast<U64>(radius)*16);push(scene,color);push(scene,color-color%256);
    }
    fn glow_strip(scene: &mut Buffer<U64>, x: USize, y: USize, w: USize, h: USize, light: &Light) -> Unit {
        add_rect(scene,x-9,y-9,w+18,h+18,10,spill(light,10.0));
        add_rect(scene,x-7,y-7,w+14,h+14,8,spill(light,16.0));
        add_rect(scene,x-5,y-5,w+10,h+10,6,spill(light,27.0));
        add_rect(scene,x-3,y-3,w+6,h+6,4,spill(light,45.0));
        add_rect(scene,x-1,y-1,w+2,h+2,2,spill(light,77.0));
        add_rect(scene,x,y,w,h,1,light.face);
        add_rect(scene,x,y+h/4,w,h/2,1,light.core);
    }
    // Scene-native linear/radial paint. No bitmap assets, fonts or platform resources.
    fn metal_gradient(scene: &mut Buffer<U64>, x: USize, y: USize, w: USize, h: USize, r: USize, top: U64, bottom: U64) -> Unit {
        push(scene,U64(3));push(scene,cast<U64>(x)*16);push(scene,cast<U64>(y)*16);
        push(scene,cast<U64>(w)*16);push(scene,cast<U64>(h)*16);push(scene,cast<U64>(r)*16);
        push(scene,U64(1));push(scene,cast<U64>(x)*16);push(scene,cast<U64>(y)*16);push(scene,top);
        push(scene,cast<U64>(x)*16);push(scene,cast<U64>(y+h)*16);push(scene,bottom);
    }
    fn metal_disc(scene: &mut Buffer<U64>, x: USize, y: USize, radius: USize, top: U64, bottom: U64) -> Unit {
        push(scene,U64(8));push(scene,cast<U64>(x)*16);push(scene,cast<U64>(y)*16);
        push(scene,cast<U64>(radius)*16);push(scene,cast<U64>(radius)*16);
        push(scene,U64(1));push(scene,cast<U64>(x-radius)*16);push(scene,cast<U64>(y-radius)*16);push(scene,top);
        push(scene,cast<U64>(x+radius)*16);push(scene,cast<U64>(y+radius)*16);push(scene,bottom);
    }
    fn spun_cap(scene: &mut Buffer<U64>, x: USize, y: USize, r: USize) -> Unit {
        // Angular reflection from the fine radial machining on a metal cap.
        metal_disc(scene,x,y,r,U64(3924816895),U64(2442962175));
        for k in 0..48 {
            let a: F64=6.283185307179586*cast<F64>(k)/48.0;
            let b: F64=6.283185307179586*cast<F64>(k+1)/48.0;
            let m: F64=(a+b)*0.5;
            let light: F64=0.5+0.5*cos(2.0*m+0.9);
            let v: U64=cast<U64>(floor(145.0+79.0*light*light+0.5));
            let color: U64=v*16777216+(v+5)*65536+(v+8)*256+255;
            let ax: U64=cast<U64>(floor((cast<F64>(x)+cast<F64>(r)*sin(a))*16.0+0.5));
            let ay: U64=cast<U64>(floor((cast<F64>(y)-cast<F64>(r)*cos(a))*16.0+0.5));
            let bx: U64=cast<U64>(floor((cast<F64>(x)+cast<F64>(r)*sin(b))*16.0+0.5));
            let by: U64=cast<U64>(floor((cast<F64>(y)-cast<F64>(r)*cos(b))*16.0+0.5));
            push(scene,U64(1));push(scene,U64(0));push(scene,U64(0));push(scene,color);push(scene,U64(4));
            push(scene,U64(0));push(scene,cast<U64>(x)*16);push(scene,cast<U64>(y)*16);
            push(scene,U64(1));push(scene,ax);push(scene,ay);
            push(scene,U64(1));push(scene,bx);push(scene,by);push(scene,U64(4));
        }
        add_ellipse(scene,x,y,1,1,U64(2830351359));
    }
    fn glass_lamp(scene: &mut Buffer<U64>, x: USize, y: USize, r: USize, enabled: Bool, light: &Light) -> Unit {
        if enabled { glow_dot(scene,x,y,r+9,spill(light,168.0)); }
        add_ellipse(scene,x,y,r,r,U64(539569919));
        metal_disc(scene,x,y,r-1,U64(2796599039),U64(944000511));
        let mut hi: U64=U64(1971621119);let mut lo: U64=U64(640892159);
        if enabled { hi=light.face;lo=led_face(light.hue,0.30+0.39*light.power); }
        push(scene,U64(8));push(scene,cast<U64>(x)*16);push(scene,cast<U64>(y)*16);
        push(scene,cast<U64>(r-2)*16);push(scene,cast<U64>(r-2)*16);
        push(scene,U64(2));push(scene,cast<U64>(x-1)*16);push(scene,cast<U64>(y-2)*16);push(scene,cast<U64>(r)*16);push(scene,hi);push(scene,lo);
        if enabled { glow_dot(scene,x-2,y-3,r-3,U64(4294967240)); }
    }
    fn screw(scene: &mut Buffer<U64>, x: USize, y: USize) -> Unit {
        add_ellipse(scene,x,y,5,5,U64(1769241343));
        metal_disc(scene,x,y,4,U64(4042519807),U64(2392432639));
        add_line(scene,x-2,y+2,x+2,y-2,1,U64(1179868159));
    }
    fn metal_plate(scene: &mut Buffer<U64>, x: USize, y: USize, w: USize, h: USize, r: USize) -> Unit {
        add_rect(scene,x,y,w,h,r,U64(151917567));
        metal_gradient(scene,x+1,y+1,w-2,h-2,r-1,U64(4093048831),U64(1971489535));
        // Low-opacity satin grain follows the underlying aluminum gradient.
        metal_gradient(scene,x+3,y+3,w-6,h-6,r-3,U64(3604799487),U64(2863905279));
        for k in 0..((h-14)/5) {
            let yy: USize=y+7+k*5;
            let mut grain: U64=U64(4294967058);
            if k%3==0 { grain=U64(539569932); }
            add_rect(scene,x+9,yy,w-18,1,0,grain);
        }
        add_line(scene,x+10,y+3,x+w-10,y+3,1,U64(4093048831));
        add_line(scene,x+10,y+h-3,x+w-10,y+h-3,1,U64(1971489535));
    }
    fn recessed_display(scene: &mut Buffer<U64>, x: USize, y: USize, w: USize, h: USize, r: USize) -> Unit {
        add_rect(scene,x,y,w,h,r,U64(1769373439));
        add_rect(scene,x+1,y+1,w-2,h-2,r-1,U64(303702271));
        metal_gradient(scene,x+3,y+3,w-6,h-6,r-2,U64(590560767),U64(286925567));
        add_line(scene,x+5,y+h-2,x+w-5,y+h-2,1,U64(3975279615));
    }
    fn metal_button(scene: &mut Buffer<U64>, x: USize, y: USize, w: USize, h: USize, r: USize, selected: Bool, index: USize) -> Unit {
        add_rect(scene,x,y,w,h,r,U64(556413439));
        if selected {
            metal_gradient(scene,x+2,y+2,w-4,h-4,r-1,U64(1163552511),U64(438907903));
            let light: Light=led(index,1.0);
            glow_strip(scene,x+9,y+h-5,w-18,2,&light);
        } else {
            metal_gradient(scene,x+2,y+2,w-4,h-4,r-1,U64(3857378815),U64(2527045119));
            add_line(scene,x+6,y+3,x+w-6,y+3,1,U64(4160355071));
            add_line(scene,x+6,y+h-3,x+w-6,y+h-3,1,U64(1752662271));
        }
    }
    fn fader_base(scene: &mut Buffer<U64>, x: USize, y: USize, w: USize) -> Unit {
        add_rect(scene,x,y,w,8,2,U64(1398893311));
        add_rect(scene,x+1,y+1,w-2,6,2,U64(303768319));
    }
    fn fader_value(scene: &mut Buffer<U64>, x: USize, y: USize, w: USize, value: F64, light: &Light) -> Unit {
        let filled: USize=cast<USize>(floor(cast<F64>(w)*value+0.5));
        if filled>0 { glow_strip(scene,x,y+2,filled,4,light); }
        glow_dot(scene,x+filled,y+4,15,spill(light,144.0));
        add_rect(scene,x+filled-5,y-6,10,20,2,U64(657668863));
        metal_gradient(scene,x+filled-4,y-5,8,18,2,U64(4059363071),U64(1954646783));
        add_rect(scene,x+filled-2,y-3,4,14,1,U64(641089535));
        add_rect(scene,x+filled-1,y-2,2,12,1,light.face);
        add_rect(scene,x+filled-1,y-2,1,12,0,light.core);
    }
    fn add_text(scene: &mut Buffer<U64>, x: USize, y: USize, size: USize, color: U64, label: Utf8) -> Unit {
        let chars: Slice<U8> = utf8_bytes(label);
        push(scene,U64(7));push(scene,cast<U64>(x)*U64(16));push(scene,cast<U64>(y)*U64(16));
        push(scene,cast<U64>(size)*U64(16));push(scene,U64(20));push(scene,U64(0));push(scene,color);
        push(scene,cast<U64>(len(chars)));
        for k in 0..len(chars) { push(scene,cast<U64>(chars[k])); }
    }
    fn fit_text(scene: &mut Buffer<U64>, x: USize, y: USize, w: USize, size: USize, color: U64, label: Utf8) -> Unit {
        let chars: Slice<U8> = utf8_bytes(label);
        let n: USize=len(chars);
        let mut h: USize=size;
        if n>0 && n*h>w { h=w/n; }
        if h>0 { add_text(scene,x,y,h,color,label); }
    }
    fn center_text(scene: &mut Buffer<U64>, x: USize, y: USize, w: USize, size: USize, color: U64, label: Utf8) -> Unit {
        let chars: Slice<U8> = utf8_bytes(label);
        let n: USize=len(chars);
        let mut h: USize=size;
        if n>0 && n*h>w { h=w/n; }
        if h>0 { add_text(scene,x+(w-n*h*6/7)/2,y,h,color,label); }
    }
    fn add_percent(scene: &mut Buffer<U64>, x: USize, y: USize, value: USize, color: U64) -> Unit {
        let mut n: USize = value; if n > 100 { n = 100; }
        push(scene,U64(7));push(scene,cast<U64>(x)*U64(16));push(scene,cast<U64>(y)*U64(16));
        push(scene,U64(13)*U64(16));push(scene,U64(19));push(scene,U64(0));push(scene,color);
        let mut digits: USize=1;
        if n>=10 { digits=2; }
        if n==100 { digits=3; }
        push(scene,cast<U64>(digits+1));
        if n==100 { push(scene,U64(49)); }
        if n>=10 { push(scene,cast<U64>(48+(n/10)%10)); }
        push(scene,cast<U64>(48+n%10));push(scene,U64(37));
    }
    fn percent(value: F64) -> USize {
        if value>=1.0 { return 100; }
        if value>0.0 { return cast<USize>(floor(value*100.0+0.5)); }
        return 0;
    }
    fn title_for(index: USize) -> Utf8 {
        if index == 0 { return "DSP Profile"; }
        if index == 1 { return "Custom FIR Length"; }
        if index == 2 { return "Oversampling"; }
        if index == 3 { return "Hugo 2 Filter"; }
        if index == 4 { return "Headphone Crossfeed"; }
        if index == 5 { return "Creative DAC Character"; }
        if index == 6 { return "Output Gain"; }
        if index == 7 { return "Dry Wet"; }
        if index == 8 { return "Pulse Array Model"; }
        if index == 9 { return "Reconstruction Phase"; }
        if index == 10 { return "LIVE Linear Optimization"; }
        if index == 11 { return "DAC Architecture"; }
        if index == 12 { return "DAC Element Mismatch"; }
        if index == 13 { return "Tube Valve Type"; }
        if index == 14 { return "Tube Output Topology"; }
        if index == 15 { return "Tube Drive"; }
        if index == 16 { return "Tube Bias"; }
        if index == 17 { return "Tube Cathode Sag"; }
        if index == 18 { return "Tube Stage Mix"; }
        if index == 19 { return "Valve Routing"; }
        if index == 20 { return "Low / Mid Crossover"; }
        if index == 21 { return "Mid / High Crossover"; }
        if index == 22 { return "Low Valve"; }
        if index == 23 { return "Low Topology"; }
        if index == 24 { return "Low Drive"; }
        if index == 25 { return "Low Bias"; }
        if index == 26 { return "Low Sag"; }
        if index == 27 { return "Low Wet"; }
        if index == 28 { return "Mid Valve"; }
        if index == 29 { return "Mid Topology"; }
        if index == 30 { return "Mid Drive"; }
        if index == 31 { return "Mid Bias"; }
        if index == 32 { return "Mid Sag"; }
        if index == 33 { return "Mid Wet"; }
        if index == 34 { return "High Valve"; }
        if index == 35 { return "High Topology"; }
        if index == 36 { return "High Drive"; }
        if index == 37 { return "High Bias"; }
        if index == 38 { return "High Sag"; }
        if index == 39 { return "High Wet"; }
        if index == 40 { return "Fast Tube CPU"; }
        if index == 41 { return "Auto Level Match"; }
        if index == 42 { return "True Peak Limiter"; }
        if index == 43 { return "Peak Ceiling"; }
        if index == 44 { return "WTA Focus"; }
        if index == 45 { return "Phase Motion"; }
        if index == 46 { return "HF Tone"; }
        if index == 47 { return "Pulse Color"; }
        if index == 49 { return "Amount"; }
        if index == 50 { return "Width"; }
        if index == 51 { return "Depth"; }
        if index == 52 { return "Detail"; }
        if index == 53 { return "Center Focus"; }
        return "Parameter";
    }
    fn spatial_caption(index: USize) -> Utf8 {
        if index==49 { return "Blend binaural and room cues"; }
        if index==50 { return "Virtual speaker width / ear delay"; }
        if index==51 { return "Short directional room reflections"; }
        if index==52 { return "Pinna cues / transient protection"; }
        return "Protect vocals and the central image";
    }
    fn ui_spatial(scene: &mut Buffer<U64>, input: &ForeignBuffer<F64>, dynamic: Bool) -> Unit {
        let enabled: Bool=input[48]>=0.5;
        let text: U64=U64(607403775);
        let dim: U64=U64(1095851007);
        let mapText: U64=U64(3773954815);
        let mapDim: U64=U64(2444082431);
        let widthLight: Light=led(50,unit_level(input[50]));
        let focusLight: Light=led(53,unit_level(input[53]));
        let mut accent: U64=U64(2123801855);
        if enabled { accent=widthLight.face; }
        if !dynamic {
            metal_plate(scene,18,84,554,604,14);
            screw(scene,556,100);
            add_text(scene,40,107,30,text,"Soundstage");
            add_text(scene,41,154,12,dim,"BINAURAL / VIRTUAL ROOM MAP");
            recessed_display(scene,40,186,510,463,10);
            add_rect(scene,79,409,432,1,0,U64(961766143));
            add_rect(scene,295,231,1,355,0,U64(961766143));
        }
        if dynamic {
            let rx: USize=70+154*percent(input[50])/100;
            let ry: USize=44+114*percent(input[51])/100;
            let mut outer: U64=U64(641617407);
            let mut middle: U64=U64(759782399);
            let mut inner: U64=U64(810377471);
            if enabled { outer=U64(373184767);middle=U64(593263359);inner=U64(830447359); }
            add_ellipse(scene,295,409,rx,ry,outer);
            add_ellipse(scene,295,409,rx*3/4,ry*3/4,middle);
            add_ellipse(scene,295,409,rx/2,ry/2,inner);
            scene_mark(scene);
            // Fixed virtual loudspeaker directions; the ellipse is a control map, not source tracking.
            add_line(scene,195,309,295,409,2,accent);
            add_line(scene,395,309,295,409,2,accent);
            let reflectX: USize=rx/2+84;
            let reflectY: USize=409-ry/3;
            add_line(scene,195,309,295-reflectX,reflectY,1,mapDim);
            add_line(scene,295-reflectX,reflectY,295,409,1,mapDim);
            add_line(scene,395,309,295+reflectX,reflectY,1,mapDim);
            add_line(scene,295+reflectX,reflectY,295,409,1,mapDim);
            scene_mark(scene);
            glass_lamp(scene,195,309,9,enabled,&widthLight);
            glass_lamp(scene,395,309,9,enabled,&widthLight);
            scene_mark(scene);
            glass_lamp(scene,295,409,10,enabled,&focusLight);
            scene_mark(scene);
            add_text(scene,188,282,12,mapText,"L");
            add_text(scene,388,282,12,mapText,"R");
            add_text(scene,262,431,11,mapText,"LISTENER");
            add_text(scene,269,210,11,mapDim,"FRONT");
            add_text(scene,270,599,11,mapDim,"REAR");
            add_text(scene,65,667,10,dim,"LEFT");
            add_text(scene,478,667,10,dim,"RIGHT");
            add_text(scene,262,667,10,dim,"CENTER");
            scene_mark(scene);
        }

        if !dynamic {
            metal_plate(scene,594,84,412,60,10);
            add_text(scene,615,105,14,text,"Binaural processing");
        }
        if dynamic {
            let mut state: Utf8="OFF";
            if enabled { state="ON"; }
            metal_button(scene,921,96,66,34,8,enabled,48);
            let mut ink: U64=U64(641155327);if enabled { ink=U64(3774283775); }
            add_text(scene,938,105,12,ink,state);
            scene_mark(scene);
        }
        for index in 49..54 {
            let y: USize=155+(index-49)*106;
            let value: F64=unit_level(input[index]);
            if !dynamic {
                metal_plate(scene,594,y,412,92,10);
                add_text(scene,615,y+10,17,text,title_for(index));
                fit_text(scene,615,y+35,370,12,dim,spatial_caption(index));
                fader_base(scene,615,y+65,320);
            } else {
                let mut power: F64=value;
                if !enabled { power=power*0.35; }
                let light: Light=led(index,power);
                fader_value(scene,615,y+65,320,value,&light);
                add_percent(scene,949,y+62,percent(value),text);
                scene_mark(scene);
            }
        }
    }
    record Control repr(C) { x: USize; y: USize; w: USize; h: USize; kind: USize; }
    fn layout(page: U32, index: USize) -> Control {
        if page==U32(0) && index==2 { return Control(38,134,223,57,1); }
        if page==U32(0) && index==3 { return Control(279,134,223,57,1); }
        if page==U32(0) && index==8 { return Control(520,134,223,57,1); }
        if page==U32(0) && index==10 { return Control(761,134,223,57,1); }
        if page==U32(0) && index==4 { return Control(83,304,126,139,2); }
        if page==U32(0) && index==5 { return Control(210,304,126,139,2); }
        if page==U32(0) && index==6 { return Control(693,304,116,139,2); }
        if page==U32(0) && index==7 { return Control(811,304,116,139,2); }
        if page==U32(0) && index==11 { return Control(38,491,288,60,1); }
        if page==U32(0) && index==12 { return Control(38,566,288,110,5); }
        if page==U32(0) && index==13 { return Control(355,491,304,56,1); }
        if page==U32(0) && index==14 { return Control(680,491,304,56,1); }
        if page==U32(0) && index==15 { return Control(358,550,145,140,2); }
        if page==U32(0) && index==16 { return Control(516,550,145,140,2); }
        if page==U32(0) && index==17 { return Control(674,550,145,140,2); }
        if page==U32(0) && index==18 { return Control(832,550,145,140,2); }
        if page==U32(2) && index==19 { return Control(38,125,223,60,1); }
        if page==U32(2) && index==40 { return Control(279,125,223,60,1); }
        if page==U32(2) && index==20 { return Control(520,125,223,130,5); }
        if page==U32(2) && index==21 { return Control(761,125,223,130,5); }
        if page==U32(2) && index==22 { return Control(38,306,288,60,1); }
        if page==U32(2) && index==23 { return Control(38,374,288,60,1); }
        if page==U32(2) && index==24 { return Control(38,440,137,120,2); }
        if page==U32(2) && index==25 { return Control(189,440,137,120,2); }
        if page==U32(2) && index==26 { return Control(38,566,137,120,2); }
        if page==U32(2) && index==27 { return Control(189,566,137,120,2); }
        if page==U32(2) && index==28 { return Control(368,306,288,60,1); }
        if page==U32(2) && index==29 { return Control(368,374,288,60,1); }
        if page==U32(2) && index==30 { return Control(368,440,137,120,2); }
        if page==U32(2) && index==31 { return Control(519,440,137,120,2); }
        if page==U32(2) && index==32 { return Control(368,566,137,120,2); }
        if page==U32(2) && index==33 { return Control(519,566,137,120,2); }
        if page==U32(2) && index==34 { return Control(698,306,288,60,1); }
        if page==U32(2) && index==35 { return Control(698,374,288,60,1); }
        if page==U32(2) && index==36 { return Control(698,440,137,120,2); }
        if page==U32(2) && index==37 { return Control(849,440,137,120,2); }
        if page==U32(2) && index==38 { return Control(698,566,137,120,2); }
        if page==U32(2) && index==39 { return Control(849,566,137,120,2); }
        if page==U32(3) && index==41 { return Control(46,375,300,60,3); }
        if page==U32(3) && index==42 { return Control(362,375,300,60,3); }
        if page==U32(3) && index==43 { return Control(723,366,240,130,5); }
        if page==U32(4) && index==44 { return Control(54,157,184,184,2); }
        if page==U32(4) && index==45 { return Control(295,157,184,184,2); }
        if page==U32(4) && index==46 { return Control(536,157,184,184,2); }
        if page==U32(4) && index==47 { return Control(777,157,184,184,2); }
        if page==U32(4) && index==9 { return Control(38,451,288,60,1); }
        if page==U32(4) && index==3 { return Control(368,451,288,60,1); }
        if page==U32(4) && index==8 { return Control(698,451,288,60,1); }
        if page==U32(3) && index==54 { return Control(38,159,172,60,4); }
        if page==U32(3) && index==55 { return Control(224,159,172,60,4); }
        if page==U32(3) && index==56 { return Control(410,159,172,60,4); }
        if page==U32(3) && index==57 { return Control(596,159,172,60,4); }
        if page==U32(3) && index==58 { return Control(745,548,240,40,4); }
        if page==U32(3) && index==59 { return Control(782,159,202,60,4); }
        return Control(0,0,0,0,0);
    }
    fn choice_text(index: USize, value: F64) -> Utf8 {
        if index==0 {
            let n: USize=cast<USize>(floor(value*2.0+0.5));
            if n==0 { return "Hugo Original"; }
            if n==1 { return "Hugo 2"; }
            return "Custom";
        }
        if index==1 {
            let n: USize=cast<USize>(floor(value*4.0+0.5));
            if n==0 { return "4096"; }
            if n==1 { return "8192"; }
            if n==2 { return "16384"; }
            if n==3 { return "32768"; }
            return "49152";
        }
        if index==2 {
            let n: USize=cast<USize>(floor(value*5.0+0.5));
            if n==0 { return "2x"; }
            if n==1 { return "4x"; }
            if n==2 { return "8x"; }
            if n==3 { return "16x"; }
            if n==4 { return "32x"; }
            return "64x";
        }
        if index==3 {
            let n: USize=cast<USize>(floor(value*3.0+0.5));
            if n==0 { return "Neutral"; }
            if n==1 { return "Neutral HF roll-off"; }
            if n==2 { return "Warm"; }
            return "Warm HF roll-off";
        }
        if index==8 {
            let n: USize=cast<USize>(floor(value*2.0+0.5));
            if n==0 { return "Off"; }
            if n==1 { return "4 cells / 5th"; }
            return "10 cells / 11th";
        }
        if index==9 {
            let n: USize=cast<USize>(floor(value*2.0+0.5));
            if n==0 { return "Linear"; }
            if n==1 { return "Minimum"; }
            return "Hybrid";
        }
        if index==10 {
            let n: USize=cast<USize>(floor(value*1.0+0.5));
            if n==0 { return "Compatibility"; }
            return "Adaptive linear";
        }
        if index==11 {
            let n: USize=cast<USize>(floor(value*3.0+0.5));
            if n==0 { return "Legacy v0.7"; }
            if n==1 { return "Multibit / R-2R"; }
            if n==2 { return "Sigma-Delta FIR 5th"; }
            return "10-cell Array 11th";
        }
        if index==13 {
            let n: USize=cast<USize>(floor(value*6.0+0.5));
            if n==0 { return "Off"; }
            if n==1 { return "12AX7 / ECC83"; }
            if n==2 { return "12AU7 / ECC82"; }
            if n==3 { return "6DJ8 / ECC88"; }
            if n==4 { return "6L6"; }
            if n==5 { return "6550"; }
            return "KT88";
        }
        if index==14 {
            let n: USize=cast<USize>(floor(value*1.0+0.5));
            if n==0 { return "Single-Ended"; }
            return "Balanced Push-Pull";
        }
        if index==19 {
            let n: USize=cast<USize>(floor(value*1.0+0.5));
            if n==0 { return "Single Valve"; }
            return "Independent 3-band";
        }
        if index==40 {
            let n: USize=cast<USize>(floor(value*2.0+0.5));
            if n==0 { return "Full rate"; }
            if n==1 { return "Fast tubes 8x"; }
            return "Fast tubes 16x";
        }
        if index==22 {
            let n: USize=cast<USize>(floor(value*6.0+0.5));
            if n==0 { return "Off"; }
            if n==1 { return "12AX7 / ECC83"; }
            if n==2 { return "12AU7 / ECC82"; }
            if n==3 { return "6DJ8 / ECC88"; }
            if n==4 { return "6L6"; }
            if n==5 { return "6550"; }
            return "KT88";
        }
        if index==23 {
            let n: USize=cast<USize>(floor(value*1.0+0.5));
            if n==0 { return "Single-Ended"; }
            return "Balanced Push-Pull";
        }
        if index==28 {
            let n: USize=cast<USize>(floor(value*6.0+0.5));
            if n==0 { return "Off"; }
            if n==1 { return "12AX7 / ECC83"; }
            if n==2 { return "12AU7 / ECC82"; }
            if n==3 { return "6DJ8 / ECC88"; }
            if n==4 { return "6L6"; }
            if n==5 { return "6550"; }
            return "KT88";
        }
        if index==29 {
            let n: USize=cast<USize>(floor(value*1.0+0.5));
            if n==0 { return "Single-Ended"; }
            return "Balanced Push-Pull";
        }
        if index==34 {
            let n: USize=cast<USize>(floor(value*6.0+0.5));
            if n==0 { return "Off"; }
            if n==1 { return "12AX7 / ECC83"; }
            if n==2 { return "12AU7 / ECC82"; }
            if n==3 { return "6DJ8 / ECC88"; }
            if n==4 { return "6L6"; }
            if n==5 { return "6550"; }
            return "KT88";
        }
        if index==35 {
            let n: USize=cast<USize>(floor(value*1.0+0.5));
            if n==0 { return "Single-Ended"; }
            return "Balanced Push-Pull";
        }
        return "";
    }
    fn control_title(index: USize) -> Utf8 {
        if index==0 { return "DSP Profile"; }
        if index==1 { return "Custom FIR Length"; }
        if index==2 { return "Oversampling"; }
        if index==3 { return "Filter"; }
        if index==4 { return "Crossfeed"; }
        if index==5 { return "DAC Character"; }
        if index==6 { return "Output Gain"; }
        if index==7 { return "Dry / Wet"; }
        if index==8 { return "Pulse Study"; }
        if index==9 { return "Reconstruction Phase"; }
        if index==10 { return "LIVE Optimization"; }
        if index==11 { return "DAC Architecture"; }
        if index==12 { return "Element Mismatch"; }
        if index==13 { return "Valve Type"; }
        if index==14 { return "Output Topology"; }
        if index==15 { return "Drive"; }
        if index==16 { return "Bias"; }
        if index==17 { return "Sag"; }
        if index==18 { return "Mix"; }
        if index==19 { return "Valve Routing"; }
        if index==20 { return "Low / Mid Crossover"; }
        if index==21 { return "Mid / High Crossover"; }
        if index==40 { return "Tube CPU Mode"; }
        if index==41 { return "AUTO LEVEL"; }
        if index==42 { return "PEAK LIMITER 4x"; }
        if index==43 { return "Peak Ceiling"; }
        if index==44 { return "WTA Focus"; }
        if index==45 { return "Phase Motion"; }
        if index==46 { return "HF Tone"; }
        if index==47 { return "Pulse Color"; }
        if index==54 { return "Laptop Valve - exact"; }
        if index==55 { return "Laptop Valve - safer"; }
        if index==56 { return "Save preset..."; }
        if index==57 { return "Load preset..."; }
        if index==58 { return "Analyze valves"; }
        if index==59 { return "Reset to default"; }
        if index==22 { return "Valve Type"; }
        if index==23 { return "Output Topology"; }
        if index==24 { return "Drive"; }
        if index==25 { return "Bias"; }
        if index==26 { return "Sag"; }
        if index==27 { return "Mix"; }
        if index==28 { return "Valve Type"; }
        if index==29 { return "Output Topology"; }
        if index==30 { return "Drive"; }
        if index==31 { return "Bias"; }
        if index==32 { return "Sag"; }
        if index==33 { return "Mix"; }
        if index==34 { return "Valve Type"; }
        if index==35 { return "Output Topology"; }
        if index==36 { return "Drive"; }
        if index==37 { return "Bias"; }
        if index==38 { return "Sag"; }
        if index==39 { return "Mix"; }
        return title_for(index);
    }
    fn physical_value(index: USize, value: F64) -> F64 {
        if index==6 { return -24.0+36.0*value; }
        if index==43 { return -12.0+11.9*value; }
        if index==20 { return 40.0+1360.0*value; }
        if index==21 { return 900.0+11100.0*value; }
        if index==15 || index==24 || index==30 || index==36 { return 36.0*value; }
        if index==16 || index==25 || index==31 || index==37 { return -100.0+200.0*value; }
        return 100.0*value;
    }
    fn add_value(scene: &mut Buffer<U64>, x: USize, y: USize, index: USize, value: F64) -> Unit {
        let v: F64=physical_value(index,value);
        let hz: Bool=index==20 || index==21;
        let db: Bool=index==6 || index==15 || index==24 || index==30 || index==36 || index==43;
        let mut n: USize=cast<USize>(floor(abs(v)*10.0+0.5));
        if hz { n=cast<USize>(floor(abs(v)+0.5)); }
        let mut whole: USize=n/10;
        if hz { whole=n; }
        let mut digits: USize=1;
        let mut divisor: USize=1;
        for j in 0..5 { if whole/divisor>=10 { divisor=divisor*10;digits=digits+1; } }
        let mut length: USize=digits+3;
        if !hz { length=length+2; }
        if !hz && !db { length=length-1; }
        if v<0.0 && n>0 { length=length+1; }
        let left: USize=x-length*6;
        push(scene,U64(7));push(scene,cast<U64>(left)*U64(16));push(scene,cast<U64>(y)*U64(16));
        push(scene,U64(14)*U64(16));push(scene,U64(20));push(scene,U64(0));push(scene,U64(422262527));
        push(scene,cast<U64>(length));
        if v<0.0 && n>0 { push(scene,U64(45)); }
        for j in 0..digits { push(scene,cast<U64>(48+(whole/divisor)%10));if divisor>1 { divisor=divisor/10; } }
        if !hz { push(scene,U64(46));push(scene,cast<U64>(48+n%10)); }
        push(scene,U64(32));
        if hz { push(scene,U64(72));push(scene,U64(122)); }
        else if db { push(scene,U64(100));push(scene,U64(66)); }
        else { push(scene,U64(37)); }
    }
    // 0 VU = -14 dBFS RMS. The scale and both movements use the same
    // square-root taper, from the left stop to +6 VU at -8 dBFS RMS.
    fn vu_angle(position: F64) -> F64 { return -0.975+1.846*position; }
    fn vu_mark(db: F64) -> F64 { return vu_angle(exp((db-6.0)*0.057564627324851146)); }
    fn vu_step(n: &mut Needle, rms: F64, dt: F64) -> Bool {
        let target: F64=sqrt(unit_level(rms*2.51188643150958));
        let old: F64=n.position;
        // The same damping on both strokes keeps the velocity continuous through accents.
        let rate: F64=31.0;
        // Exact critically damped spring step, independent of the UI timer cadence.
        let error: F64=old-target;
        let travel: F64=(n.velocity+rate*error)*dt;
        let decay: F64=exp(-rate*dt);
        n.position=target+(error+travel)*decay;
        n.velocity=(n.velocity-rate*travel)*decay;
        if abs(n.position-target)<0.00005 && abs(n.velocity)<0.001 {
            n.position=target;n.velocity=0.0;
        }
        if n.position<0.0 { n.position=0.0;n.velocity=0.0; }
        if n.position>1.0 { n.position=1.0;n.velocity=0.0; }
        return old!=n.position;
    }
    export unsafe fn live_ui_meter_tick(h: OpaqueHandle, left: F64, right: F64, seconds: F64) -> Bool {
        if h==handle(null<U8>()) || !is_finite(seconds) || seconds<=0.0 { return false; }
        let e: Ptr<Editor>=handle_ptr<Editor>(h);
        let dt: F64=min_ui(seconds,0.5);
        let changedL: Bool=vu_step(&mut (*e).left,left,dt);
        let changedR: Bool=vu_step(&mut (*e).right,right,dt);
        return changedL || changedR;
    }
    // Subpixel widths in sixteenths of a design pixel keep fine ticks and needles smooth.
    fn vu_ray(scene: &mut Buffer<U64>, x: USize, y: USize, a: F64, r0: F64, r1: F64, width: U64, color: U64) -> Unit {
        push(scene,U64(2));push(scene,width);push(scene,U64(0));push(scene,color);push(scene,U64(2));
        arc_point(scene,U64(0),cast<F64>(x),cast<F64>(y),r0,a);
        arc_point(scene,U64(1),cast<F64>(x),cast<F64>(y),r1,a);
    }
    fn vu_arc(scene: &mut Buffer<U64>, x: USize, y: USize, r: F64, a: F64, b: F64, width: U64, color: U64) -> Unit {
        let n: USize=cast<USize>(ceil((b-a)*23.0));
        push(scene,U64(2));push(scene,width);push(scene,U64(0));push(scene,color);push(scene,cast<U64>(n+1));
        arc_point(scene,U64(0),cast<F64>(x),cast<F64>(y),r,a);
        for k in 1..(n+1) {
            arc_point(scene,U64(1),cast<F64>(x),cast<F64>(y),r,a+(b-a)*cast<F64>(k)/cast<F64>(n));
        }
    }
    fn vu_label(scene: &mut Buffer<U64>, x: USize, db: F64, label: Utf8, color: U64) -> Unit {
        let a: F64=vu_mark(db);
        let px: USize=cast<USize>(floor(cast<F64>(x)+69.0*sin(a)+0.5));
        let py: USize=cast<USize>(floor(381.0-69.0*cos(a)+0.5));
        center_text(scene,px-12,py-4,26,8,color,label);
    }
    fn vu_dial(scene: &mut Buffer<U64>, x: USize, channel: Utf8) -> Unit {
        // Black glass, a recessed brass lip and the two pools of light above the pivot.
        add_ellipse(scene,x,357,70,70,rgb(0,0,0)+255);
        metal_disc(scene,x,356,69,rgb(77,79,64)+255,rgb(22,25,25)+255);
        metal_disc(scene,x,356,68,rgb(6,7,5)+255,rgb(44,40,28)+255);
        add_ellipse(scene,x,356,66,66,rgb(2,3,2)+255);
        glow_dot(scene,x-16,330,48,rgb(121,173,10)+54);
        glow_dot(scene,x+30,337,36,rgb(255,132,22)+47);
        vu_arc(scene,x,356,65.0,-1.47,1.47,18,rgb(242,198,85)+62);
        vu_arc(scene,x,356,64.0,-1.25,0.42,14,rgb(217,255,86)+60);
        vu_arc(scene,x,356,63.0,-0.83,0.45,22,rgb(238,255,155)+21);
        let start: F64=vu_angle(0.0);let zero: F64=vu_mark(0.0);let end: F64=vu_angle(1.0);
        let green: U64=rgb(213,255,84);let amber: U64=rgb(255,167,47);
        let lime: U64=rgb(174,255,24);let hot: U64=rgb(255,96,12);
        vu_arc(scene,x,381,53.0,start,zero,236,lime+13);
        vu_arc(scene,x,381,53.0,start,zero,148,lime+27);
        vu_arc(scene,x,381,53.0,start,zero,86,lime+67);
        vu_arc(scene,x,381,53.0,start,zero,43,green+255);
        vu_arc(scene,x,381,53.0,zero+0.045,end,236,hot+18);
        vu_arc(scene,x,381,53.0,zero+0.045,end,142,hot+42);
        vu_arc(scene,x,381,53.0,zero+0.045,end,78,hot+84);
        vu_arc(scene,x,381,53.0,zero+0.045,end,43,amber+255);
        vu_arc(scene,x,381,48.0,start,zero,11,green+176);
        vu_arc(scene,x,381,48.0,zero+0.035,end,11,amber+203);
        for k in 0..27 {
            let db: F64=cast<F64>(k)-20.0;
            let a: F64=vu_mark(db);
            let mut ink: U64=green;let mut halo: U64=lime;
            if k>20 { ink=amber;halo=hot; }
            if k==0 || k==5 || k==10 || k==16 || k==20 || k==23 || k==26 {
                vu_ray(scene,x,381,a,53.0,61.0,76,halo+48);
                vu_ray(scene,x,381,a,53.0,61.0,24,ink+255);
            } else if k>=10 || k%2==0 {
                vu_ray(scene,x,381,a,54.0,57.5,13,ink+223);
            }
        }
        vu_ray(scene,x,381,start,53.0,58.0,19,green+238);
        vu_ray(scene,x,381,vu_mark(-30.0),53.0,57.0,13,green+219);
        vu_label(scene,x,-20.0,"-20",green+255);
        vu_label(scene,x,-10.0,"-10",green+255);
        vu_label(scene,x,-4.0,"-4",green+255);
        vu_label(scene,x,0.0,"0",rgb(255,245,162)+255);
        vu_label(scene,x,3.0,"+3",amber+255);
        vu_label(scene,x,6.0,"+6",amber+255);
        center_text(scene,x-28,297,60,8,rgb(219,244,123)+235,"LEVEL");
        center_text(scene,x-23,347,50,13,rgb(250,220,149)+232,"VU");
        add_line(scene,x-55,388,x+55,388,1,rgb(117,103,71)+90);
        center_text(scene,x-34,396,72,10,rgb(255,219,152)+219,channel);
    }
    fn vu_panel(scene: &mut Buffer<U64>) -> Unit {
        metal_gradient(scene,343,280,338,154,12,rgb(81,87,87)+255,rgb(244,248,247)+255);
        metal_gradient(scene,344,281,336,152,11,rgb(8,11,13)+255,rgb(57,61,62)+255);
        metal_gradient(scene,346,283,332,148,9,rgb(44,47,45)+255,rgb(6,7,8)+255);
        add_rect(scene,348,285,328,144,8,rgb(1,2,2)+255);
        vu_dial(scene,435,"LEFT");
        vu_dial(scene,589,"RIGHT");
    }
    fn vu_needle(scene: &mut Buffer<U64>, x: USize, position: F64) -> Unit {
        let a: F64=vu_angle(position);
        vu_ray(scene,x+1,383,a,1.0,59.0,44,rgb(0,0,0)+150);
        vu_ray(scene,x,381,a,1.0,60.0,74,rgb(255,126,37)+30);
        vu_ray(scene,x,381,a,1.0,60.0,29,rgb(255,107,28)+255);
        vu_ray(scene,x,381,a,1.0,60.0,13,rgb(255,242,196)+255);
        add_ellipse(scene,x,382,9,9,rgb(0,0,0)+240);
        metal_disc(scene,x,381,8,rgb(153,138,95)+255,rgb(30,25,15)+255);
        metal_disc(scene,x,381,7,rgb(49,52,45)+255,rgb(7,8,7)+255);
        metal_disc(scene,x,381,3,rgb(175,160,119)+255,rgb(42,40,33)+255);
        scene_mark(scene);
    }
    fn panel(scene: &mut Buffer<U64>, x: USize, y: USize, w: USize, h: USize, label: Utf8) -> Unit {
        metal_plate(scene,x,y,w,h,12);
        add_text(scene,x+18,y+12,15,U64(642011647),label);
        screw(scene,x+w-16,y+16);
    }
    fn draw_control(scene: &mut Buffer<U64>, c: &Control, index: USize, value: F64, dynamic: Bool) -> Unit {
        if c.kind==1 {
            if dynamic {
                fit_text(scene,c.x+10,c.y+31,c.w-42,14,U64(3639869439),choice_text(index,value));
                let light: Light=led(index,value);
                glass_lamp(scene,c.x+c.w-17,c.y+38,10,true,&light);
                add_line(scene,c.x+c.w-22,c.y+36,c.x+c.w-17,c.y+41,3,U64(641089535));
                add_line(scene,c.x+c.w-17,c.y+41,c.x+c.w-12,c.y+36,3,U64(641089535));
                add_line(scene,c.x+c.w-22,c.y+36,c.x+c.w-17,c.y+41,1,U64(4294967295));
                add_line(scene,c.x+c.w-17,c.y+41,c.x+c.w-12,c.y+36,1,U64(4294967295));
                return;
            }
            fit_text(scene,c.x,c.y,c.w,14,U64(927289087),control_title(index));
            recessed_display(scene,c.x,c.y+22,c.w,33,6);
            add_rect(scene,c.x+c.w-31,c.y+25,1,27,0,U64(1399420671));
        }
        if c.kind==2 {
            let cx: USize=c.x+c.w/2;
            let mut cy: USize=c.y+60;
            let mut radius: USize=32;
            if index>=44 && index<=47 { cy=c.y+91;radius=52; }
            if !dynamic {
                if index>=4 && index<=7 {
                    let mut tx: USize=cx-84;
                    if index==5 || index==6 { tx=tx+7; }
                    center_text(scene,tx,c.y,168,14,U64(927289087),control_title(index));
                } else { center_text(scene,c.x+8,c.y,c.w-16,14,U64(927289087),control_title(index)); }
                // Machined recess, dark knurled wheel and spun aluminum cap.
                add_ellipse(scene,cx,cy+2,radius+3,radius+3,U64(1651340543));
                metal_disc(scene,cx,cy,radius+2,U64(910248703),U64(4059362815));
                add_ellipse(scene,cx,cy,radius,radius,U64(286859519));
                add_arc(scene,cx,cy,radius+6,1.0,5,U64(1398893567));
                for k in 0..24 {
                    let a: F64=6.283185307179586*cast<F64>(k)/24.0;
                    let px: USize=cast<USize>(floor(cast<F64>(cx)+cast<F64>(radius-3)*sin(a)+0.5));
                    let py: USize=cast<USize>(floor(cast<F64>(cy)-cast<F64>(radius-3)*cos(a)+0.5));
                    let qx: USize=cast<USize>(floor(cast<F64>(cx)+cast<F64>(radius-7)*sin(a)+0.5));
                    let qy: USize=cast<USize>(floor(cast<F64>(cy)-cast<F64>(radius-7)*cos(a)+0.5));
                    add_line(scene,px,py,qx,qy,1,U64(1668446975));
                }
                metal_disc(scene,cx,cy,radius-9,U64(3099773183),U64(1112496127));
                spun_cap(scene,cx,cy,radius-11);
            } else {
                let light: Light=led(index,value);
                glow_arc(scene,cx,cy,radius+6,value,&light);
                let a: F64=-2.356194490192345+4.71238898038469*value;
                let x0: USize=cast<USize>(floor(cast<F64>(cx)+cast<F64>(radius/2)*sin(a)+0.5));
                let y0: USize=cast<USize>(floor(cast<F64>(cy)-cast<F64>(radius/2)*cos(a)+0.5));
                let x1: USize=cast<USize>(floor(cast<F64>(cx)+cast<F64>(radius-5)*sin(a)+0.5));
                let y1: USize=cast<USize>(floor(cast<F64>(cy)-cast<F64>(radius-5)*cos(a)+0.5));
                // The pointer is a milled dark slot with a bright edge.
                add_line(scene,x0,y0,x1,y1,9,spill(&light,36.0));
                add_line(scene,x0,y0,x1,y1,5,U64(641089535));
                add_line(scene,x0,y0,x1,y1,3,light.face);
                add_line(scene,x0,y0,x1,y1,1,light.core);
                add_value(scene,cx,cy+radius+13,index,value);
            }
        }
        if c.kind==5 {
            if !dynamic {
                fit_text(scene,c.x,c.y,c.w,14,U64(927289087),control_title(index));
                fader_base(scene,c.x+12,c.y+38,c.w-24);
                return;
            }
            let mut position: F64=value;
            if (index==20 || index==21) && value>0.0 {position=exp(log(value)*0.4);}
            let light: Light=led(index,value);
            fader_value(scene,c.x+12,c.y+38,c.w-24,position,&light);
            add_value(scene,c.x+c.w/2,c.y+70,index,value);
        }
        if c.kind==3 || c.kind==4 {
            if dynamic != (c.kind==3) { return; }
            let selected: Bool=c.kind==3 && value>=0.5;
            let mut labelColor: U64=U64(607403775);
            if selected { labelColor=U64(3874814975); }
            metal_button(scene,c.x,c.y,c.w,c.h,7,selected,index);
            if index==54 || index==55 {
                add_text(scene,c.x+12,c.y+9,15,labelColor,"Laptop Valve");
                let mut mode: Utf8="EXACT";if index==55 { mode="SAFER"; }
                add_text(scene,c.x+12,c.y+33,12,U64(308972799),mode);
            } else {
                let mut available: USize=c.w-24;if c.kind==3 { available=c.w-72; }
                let mut labelY: USize=c.y+20;
                if index==58 {labelY=c.y+12;}
                fit_text(scene,c.x+12,labelY,available,15,labelColor,control_title(index));
            }
            if c.kind==3 {
                let mut text: Utf8="OFF";
                if value>=0.5 { text="ON"; }
                let light: Light=led(index,value);
                glass_lamp(scene,c.x+c.w-63,c.y+28,7,selected,&light);
                add_text(scene,c.x+c.w-50,c.y+20,15,labelColor,text);
            }
        }
    }
    fn draw_dsp(scene: &mut Buffer<U64>, input: &ForeignBuffer<F64>, page: U32, status: U32, dynamic: Bool) -> Unit {
        if !dynamic {
            if page==U32(0) {
                panel(scene,18,84,988,175,"RECONSTRUCTION");
                add_text(scene,38,215,13,U64(927289087),"LIVE reconstruction / oversampling and DAC filter");
                panel(scene,18,270,988,173,"TONE");
                vu_panel(scene);
                panel(scene,18,454,315,246,"DAC");
                panel(scene,344,454,662,246,"VALVE");
            }
            if page==U32(2) {
                panel(scene,18,84,988,180,"3-BAND / ROUTING");
                panel(scene,18,272,318,428,"LOW");
                panel(scene,348,272,318,428,"MID");
                panel(scene,678,272,328,428,"HIGH");
            }
            if page==U32(3) {
                panel(scene,18,84,988,222,"PRESETS");
                add_text(scene,38,120,13,U64(927289087),"ACHORD settings / .chordpreset");
                let mut msg: Utf8="";
                if status==U32(1) { msg="Preset saved."; }
                if status==U32(2) { msg="Preset loaded."; }
                if status==U32(3) { msg="Preset save failed."; }
                if status==U32(4) { msg="Invalid preset or read error."; }
                if status==U32(5) { msg="Exact: +12 dB output; clipping possible."; }
                if status==U32(6) { msg="Safer: auto match and -1 dB peak ceiling."; }
                if status==U32(7) { msg="File dialog failed."; }
                if status==U32(8) { msg="Default settings restored."; }
                if status!=U32(0) { add_text(scene,38,247,16,U64(422262527),msg); }
                panel(scene,18,320,988,205,"OUTPUT");
                panel(scene,18,540,988,160,"VALVE HARMONICS (dBc) / OFFLINE");
            }
            if page==U32(4) {
                panel(scene,18,84,988,314,"COLOR");
                add_text(scene,38,124,13,U64(927289087),"Creative reconstruction and DAC voicing");
                center_text(scene,54,354,184,12,U64(927289087),"Signal definition");
                center_text(scene,295,354,184,12,U64(927289087),"Phase contour");
                center_text(scene,536,354,184,12,U64(927289087),"HF filter depth");
                center_text(scene,777,354,184,12,U64(927289087),"DAC pulse color");
                panel(scene,18,412,988,288,"MODES");
                add_text(scene,38,538,13,U64(927289087),"Filter and Pulse Study are shared with MAIN.");
                add_text(scene,38,576,13,U64(927289087),"Phase Motion follows Reconstruction Phase.");
                add_text(scene,38,604,13,U64(927289087),"HF Tone follows the selected Filter.");
            }
        }
        for i in 0..60 {
            let c: Control=layout(page,i);
            if c.kind!=0 {
                let mut value: F64=0.0;
                if i<48 { value=unit_level(input[i]); }
                draw_control(scene,&c,i,value,dynamic);
                if dynamic && c.kind!=4 { scene_mark(scene); }
            }
        }
    }
    fn harmonic_text(scene: &mut Buffer<U64>, x: USize, y: USize, value: F64) -> Unit {
        let n: USize=cast<USize>(floor(min_ui(abs(value),9999.9)*10.0+0.5));
        let whole: USize=n/10;
        let mut divisor: USize=1;let mut digits: USize=1;
        for j in 0..4 {if whole/divisor>=10 {divisor=divisor*10;digits=digits+1;}}
        let mut length: USize=digits+2;if value<0.0 && n>0 {length=length+1;}
        push(scene,U64(7));push(scene,cast<U64>(x)*U64(16));push(scene,cast<U64>(y)*U64(16));
        push(scene,U64(12)*U64(16));push(scene,U64(20));push(scene,U64(0));push(scene,U64(422262527));
        push(scene,cast<U64>(length));
        if value<0.0 && n>0 {push(scene,U64(45));}
        for j in 0..digits {push(scene,cast<U64>(48+(whole/divisor)%10));if divisor>1 {divisor=divisor/10;}}
        push(scene,U64(46));push(scene,cast<U64>(48+n%10));
    }
    fn min_ui(x: F64, upper: F64) -> F64 {if x>upper {return upper;} return x;}
    fn draw_harmonics(scene: &mut Buffer<U64>, input: &ForeignBuffer<F64>, count: USize) -> Unit {
        if count<91 {add_text(scene,38,600,14,U64(927289087),"Analyze isolated valves at 375 / 1125 / 6000 Hz.");return;}
        if input[54]<0.0 {add_text(scene,38,600,14,U64(927289087),"Analysis failed. Try again.");return;}
        if input[54]==0.0 {add_text(scene,38,600,14,U64(927289087),"Analyze isolated valves at 375 / 1125 / 6000 Hz.");return;}
        for b in 0..3 {
            let x: USize=38+322*b;let o: USize=55+12*b;
            let mut label: Utf8="LOW / 375 Hz";if b==1 {label="MID / 1125 Hz";}if b==2 {label="HIGH / 6000 Hz";}
            add_text(scene,x,591,12,U64(308972799),label);
            if input[o]>0.0 {
                for h in 1..10 {
                    let level: F64=unit_level((input[o+h]+120.0)/120.0);
                    let height: USize=cast<USize>(floor(level*40.0+0.5));
                    let bx: USize=x+(h-1)*32;
                    add_rect(scene,bx,610,23,40,1,U64(1314941951));
                    add_rect(scene,bx+1,611,21,38,1,U64(506148095));
                    if height>0 {
                        let light: Light=illuminate(harmonic_hue(b,h),level);
                        add_rect(scene,bx-3,647-height,29,height+4,3,spill(&light,40.0));
                        add_rect(scene,bx,650-height,23,height,1,light.face);
                        add_rect(scene,bx+1,650-height,21,1,0,light.core);
                    }
                    harmonic_text(scene,bx,652,cast<F64>(h+1));
                }
                add_text(scene,x,675,12,U64(927289087),"H2");harmonic_text(scene,x+28,675,input[o+1]);
                add_text(scene,x+98,675,12,U64(927289087),"H3");harmonic_text(scene,x+126,675,input[o+2]);
                add_text(scene,x+196,675,12,U64(927289087),"THD5%");harmonic_text(scene,x+246,675,input[o+10]);
            } else {add_text(scene,x,626,13,U64(927289087),"Valve off");}
        }
    }
    fn ui_base(scene: &mut Buffer<U64>, input: &ForeignBuffer<F64>, page: U32, status: U32) -> Unit {
        add_rect(scene,0,0,1024,736,0,U64(573322239));
        metal_gradient(scene,0,0,1024,68,0,U64(3773229567),U64(2628301055));
        add_rect(scene,0,0,1024,2,0,U64(4076205823));
        add_rect(scene,0,66,1024,2,0,U64(219487487));
        add_text(scene,20,17,25,U64(4109891839),"ACHORD");
        add_text(scene,20,16,25,U64(641155327),"ACHORD");

        let tab0: Bool=page==U32(0);
        let mut ink0: U64=U64(607403775);
        if tab0 { ink0=U64(3824680959); }
        metal_button(scene,402,12,100,42,7,tab0,4);
        add_text(scene,416,26,13,ink0,"MAIN");
        let tab2: Bool=page==U32(2);
        let mut ink2: U64=U64(607403775);
        if tab2 { ink2=U64(3824680959); }
        metal_button(scene,510,12,100,42,7,tab2,26);
        add_text(scene,524,26,13,ink2,"3-BAND");
        let tab4: Bool=page==U32(4);
        let mut ink4: U64=U64(607403775);
        if tab4 { ink4=U64(3824680959); }
        metal_button(scene,618,12,100,42,7,tab4,47);
        add_text(scene,632,26,13,ink4,"COLOR");
        let tab1: Bool=page==U32(1);
        let mut ink1: U64=U64(607403775);
        if tab1 { ink1=U64(3824680959); }
        metal_button(scene,726,12,172,42,7,tab1,52);
        add_text(scene,740,26,13,ink1,"SOUNDSTAGE");
        let tab3: Bool=page==U32(3);
        let mut ink3: U64=U64(607403775);
        if tab3 { ink3=U64(3824680959); }
        metal_button(scene,906,12,100,42,7,tab3,41);
        add_text(scene,920,26,13,ink3,"OUTPUT");
        if page==U32(1) { ui_spatial(scene,input,false); }
        else { draw_dsp(scene,input,page,status,false); }
        metal_gradient(scene,0,712,1024,24,0,U64(1011438335),U64(404826623));
        add_rect(scene,0,712,1024,1,0,U64(1752662271));
        add_text(scene,22,718,11,U64(3369920255),"VST3  /  173 SAMPLES LATENCY");
        scene_mark(scene);
    }
    fn ui_paint(e: &mut Editor, input: ForeignBuffer<F64>, page: U32, count: USize) -> Unit {
        if e.cached_page!=page || e.cached_status!=e.status || e.base_end==0 {
            e.base_end=0;
            resize(&mut e.scene,0);
            ui_base(&mut e.scene,&input,page,e.status);
            e.base_end=len(&e.scene);
            e.cached_page=page;e.cached_status=e.status;
        } else { resize(&mut e.scene,e.base_end); }
        if page==U32(1) { ui_spatial(&mut e.scene,&input,true); }
        else { draw_dsp(&mut e.scene,&input,page,e.status,true); }
        if page==U32(0) {
            vu_needle(&mut e.scene,435,e.left.position);
            vu_needle(&mut e.scene,589,e.right.position);
        }
        if page==U32(3) {draw_harmonics(&mut e.scene,&input,count);scene_mark(&mut e.scene);}
        window_scene(&e.window,&e.scene,e.width,e.height,e.width,1024);
    }
    export unsafe fn live_ui_create(parent: USize) -> OpaqueHandle {
        let editor: Box<Editor> = box<Editor>(Editor(window_child(parent,"ACHORD",1024,736),1024,736,U32(0),buffer<U64>(0),0,U32(5),U32(0),Needle(0.0,0.0),Needle(0.0,0.0)));
        return handle(into_raw(move editor));
    }
    // The Win32 VST3 adapter may own the child HWND while DLM owns its renderer.
    export unsafe fn live_ui_attach(surface: USize) -> OpaqueHandle {
        let editor: Box<Editor> = box<Editor>(Editor(window_attach(surface,1024,736),1024,736,U32(0),buffer<U64>(0),0,U32(5),U32(0),Needle(0.0,0.0),Needle(0.0,0.0)));
        return handle(into_raw(move editor));
    }
    export unsafe fn live_ui_handle(h: OpaqueHandle) -> USize {
        let e: Ptr<Editor> = handle_ptr<Editor>(h);
        return window_handle(&(*e).window);
    }
    export unsafe fn live_ui_resize(h: OpaqueHandle, width: USize, height: USize) -> Unit {
        let e: Ptr<Editor> = handle_ptr<Editor>(h);
        if width > 0 && height > 0 {
            (*e).width = width;(*e).height = height;
            window_resize(&(*e).window,width,height);
        }
    }
    export unsafe fn live_ui_draw(h: OpaqueHandle, values: Ptr<F64>, count: USize) -> Unit {
        live_ui_draw_page(h,values,count,U32(0));
    }
    export unsafe fn live_ui_draw_page(h: OpaqueHandle, values: Ptr<F64>, count: USize, page: U32) -> Unit {
        if page>U32(4) || count<48 || (page==U32(1) && count<54) { return; }
        let e: Ptr<Editor> = handle_ptr<Editor>(h);
        let input: ForeignBuffer<F64> = foreign(values,count);
        ui_paint(&mut (*e),move input,page,count);
    }
    export unsafe fn live_ui_preset_status(h: OpaqueHandle, status: U32) -> Unit {
        let e: Ptr<Editor> = handle_ptr<Editor>(h);
        (*e).status=status;
    }
    export fn live_ui_tab_at(x: USize, y: USize, width: USize, height: USize) -> I32 {
        if x>=width || y>=height { return -1; }
        let u: USize=x*1024/width;
        let v: USize=y*1024/width;
        if v<12 || v>=54 { return -1; }
        if u>=402 && u<502 { return 0; }
        if u>=510 && u<610 { return 2; }
        if u>=618 && u<718 { return 4; }
        if u>=726 && u<898 { return 1; }
        if u>=906 && u<1006 { return 3; }
        return -1;
    }
    export fn live_ui_page_hit(page: U32, x: USize, y: USize, width: USize, height: USize) -> I32 {
        if page>U32(4) || x>=width || y>=height { return -1; }
        let u: USize=x*1024/width;
        let v: USize=y*1024/width;
        if page!=U32(1) {
            for i in 0..60 {
                let c: Control=layout(page,i);
                if c.kind!=0 && u>=c.x && u<c.x+c.w && v>=c.y && v<c.y+c.h {
                    if c.kind==5 && (v<c.y+26 || v>=c.y+60) { return -1; }
                    return cast<I32>(i);
                }
            }
            return -1;
        }
        if u<594 || u>=1006 { return -1; }
        if v>=84 && v<144 { return 48; }
        if v<155 || v>=685 || u<605 || u>=947 { return -1; }
        let row: USize=(v-155)%106;
        if row<55 || row>=84 { return -1; }
        return cast<I32>(49+(v-155)/106);
    }
    export fn live_ui_hit(x: USize, y: USize, width: USize, height: USize) -> I32 {
        return live_ui_page_hit(U32(0),x,y,width,height);
    }
    export fn live_ui_slider_value(x: USize, width: USize, index: USize) -> F64 {
        if width==0 || index==48 || index>=54 { return 0.0; }
        let mut left: USize=615;
        let mut length: USize=320;
        if index<48 {
            let mut c: Control=layout(U32(0),index);
            if c.kind==0 { c=layout(U32(2),index); }
            if c.kind==0 { c=layout(U32(3),index); }
            if c.kind==0 { c=layout(U32(4),index); }
            if c.kind==0 { return 0.0; }
            left=c.x;length=c.w;
            if c.kind==5 { left=c.x+12;length=c.w-24; }
        }
        let u: USize=x*1024/width;
        if u<=left { return 0.0; }
        if u>=left+length { return 1.0; }
        let position: F64=cast<F64>(u-left)/cast<F64>(length);
        if index==20 || index==21 {return position*position*sqrt(position);}
        return position;
    }
    export unsafe fn live_ui_destroy(h: OpaqueHandle) -> Unit {
        let e: Box<Editor> = from_raw(handle_ptr<Editor>(h));
    }
}
