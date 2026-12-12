module chordlike.spatial

native {
    record SpatialPair repr(C) { mid: F64; side: F64; }
    record SpatialMoments repr(C) { mid: F64; side: F64; cross: F64; }
    record SpatialDirect repr(C) { direct: F64; shadow: F64; }
    record SpatialTap repr(C) { delay: USize; fraction: F64; }
    record SpatialMix repr(C) { width: F64; depth: F64; detail: F64; center: F64; }
    record SpatialStage repr(C) {
        history: Buffer<SpatialPair>; directHistory: Buffer<SpatialDirect>; taps: Array<SpatialTap,11>;
        bass: SpatialPair; air: SpatialPair; shadow: F64; correctionLow: F64;
        bassPole: F64; airPole: F64; shadowPole: F64; correctionPole: F64;
        fast: SpatialMoments; slow: SpatialMoments;
        mask: USize; directMask: USize; cursor: USize; filled: USize;
        gain: F64; targetGain: F64; gainStep: F64; controlAlpha: F64;
        fastAlpha: F64; slowAlpha: F64; target: SpatialMix; current: SpatialMix;
        power: F64;
    }

    fn spatial_clamp(x: F64, low: F64, high: F64) -> F64 {
        if x < low { return low; }
        if x > high { return high; }
        return x;
    }
    fn spatial_unit(x: F32) -> F64 {
        let value: F64=cast<F64>(x);
        if !is_finite(value) { return 0.0; }
        return spatial_clamp(value,0.0,1.0);
    }
    fn spatial_pole(rate: F64, frequency: F64) -> F64 {
        return 1.0-exp(-6.283185307179586*spatial_clamp(frequency,0.0,0.40*rate)/rate);
    }
    fn spatial_tap(rate: F64, seconds: F64) -> SpatialTap {
        let samples: F64=rate*seconds;
        let integer: F64=floor(samples);
        return SpatialTap(cast<USize>(integer),samples-integer);
    }
    export fn live_spatial_create(rate: F64) -> OpaqueHandle {
        if !is_finite(rate) || rate<8000.0 { return handle(null<U8>()); }
        let sr: F64=spatial_clamp(rate,8000.0,384000.0);
        // Mirrored virtual speakers at 45 degrees: Woodworth ITD, two pinna taps,
        // and four progressively later pairs of band-limited room reflections.
        let itd: F64=(0.0875/343.0)*(0.7853981633974483+0.7071067811865475);
        let taps: Array<SpatialTap,11>=array<Array<SpatialTap,11>>(
            spatial_tap(sr,itd),spatial_tap(sr,0.000061),spatial_tap(sr,0.000117),
            spatial_tap(sr,0.0032),spatial_tap(sr,0.0047),
            spatial_tap(sr,0.0073),spatial_tap(sr,0.0101),
            spatial_tap(sr,0.0129),spatial_tap(sr,0.0167),
            spatial_tap(sr,0.0231),spatial_tap(sr,0.0317));
        let mut size: USize=1;
        while size<=taps[10].delay+1 { size=size*2; }
        let mut directSize: USize=1;
        while directSize<=taps[0].delay+1 { directSize=directSize*2; }
        let history: Buffer<SpatialPair>=buffer<SpatialPair>(size);
        let directHistory: Buffer<SpatialDirect>=buffer<SpatialDirect>(directSize);
        let controls: SpatialMix=SpatialMix(0.66,0.57,0.44,0.80);
        let stage: Box<SpatialStage>=box<SpatialStage>(SpatialStage(move history,move directHistory,taps,
            SpatialPair(0.0,0.0),SpatialPair(0.0,0.0),0.0,0.0,
            spatial_pole(sr,155.0),spatial_pole(sr,6200.0),spatial_pole(sr,2200.0),spatial_pole(sr,110.0),
            SpatialMoments(0.0,0.0,0.0),SpatialMoments(0.0,0.0,0.0),
            size-1,directSize-1,0,0,0.0,0.0,1.0/(0.024*sr),
            1.0-exp(-1.0/(0.020*sr)),1.0-exp(-1.0/(0.004*sr)),1.0-exp(-1.0/(0.085*sr)),
            controls,controls,0.0));
        return handle(into_raw(move stage));
    }
    fn spatial_reset(s: &mut SpatialStage) -> Unit {
        s.bass=SpatialPair(0.0,0.0);
        s.air=SpatialPair(0.0,0.0);
        s.shadow=0.0;
        s.correctionLow=0.0;
        s.fast=SpatialMoments(0.0,0.0,0.0);
        s.slow=SpatialMoments(0.0,0.0,0.0);
        s.cursor=0;
        s.filled=0;
        s.gain=0.0;
        s.current=s.target;
        s.power=0.0;
    }
    export unsafe fn live_spatial_reset(h: OpaqueHandle) -> Unit guarantees(NoAlloc,NoBlocking,NoIO) {
        let s: Ptr<SpatialStage>=handle_ptr<SpatialStage>(h);
        spatial_reset(&mut (*s));
    }
    export unsafe fn live_spatial_destroy(h: OpaqueHandle) -> Unit {
        let owner: Box<SpatialStage>=from_raw(handle_ptr<SpatialStage>(h));
    }
    export unsafe fn live_spatial_config(h: OpaqueHandle, enabled: Bool, amount: F32,
        width: F32, depth: F32, detail: F32, center: F32) -> Unit guarantees(NoAlloc,NoBlocking,NoIO) {
        let s: Ptr<SpatialStage>=handle_ptr<SpatialStage>(h);
        (*s).target=SpatialMix(spatial_unit(width),spatial_unit(depth),spatial_unit(detail),spatial_unit(center));
        (*s).targetGain=0.0;
        if enabled { (*s).targetGain=spatial_unit(amount); }
    }

    fn spatial_moments(old: SpatialMoments, sample: SpatialMoments, alpha: F64) -> SpatialMoments {
        return SpatialMoments(old.mid+alpha*(sample.mid-old.mid),old.side+alpha*(sample.side-old.side),
            old.cross+alpha*(sample.cross-old.cross));
    }
    fn spatial_read(s: &SpatialStage, index: USize) -> SpatialPair {
        let tap: SpatialTap=s.taps[index];
        let size: USize=s.mask+1;
        let mut a: SpatialPair=SpatialPair(0.0,0.0);
        let mut b: SpatialPair=SpatialPair(0.0,0.0);
        if s.filled>=tap.delay { a=s.history[(s.cursor+size-tap.delay)&s.mask]; }
        if s.filled>tap.delay { b=s.history[(s.cursor+size-tap.delay-1)&s.mask]; }
        let f: F64=tap.fraction;
        return SpatialPair(a.mid+f*(b.mid-a.mid),a.side+f*(b.side-a.side));
    }
    fn spatial_read_direct(s: &SpatialStage, index: USize) -> SpatialDirect {
        let tap: SpatialTap=s.taps[index];
        let size: USize=s.directMask+1;
        let cursor: USize=s.cursor&s.directMask;
        let mut a: SpatialDirect=SpatialDirect(0.0,0.0);
        let mut b: SpatialDirect=SpatialDirect(0.0,0.0);
        if s.filled>=tap.delay { a=s.directHistory[(cursor+size-tap.delay)&s.directMask]; }
        if s.filled>tap.delay { b=s.directHistory[(cursor+size-tap.delay-1)&s.directMask]; }
        let f: F64=tap.fraction;
        return SpatialDirect(a.direct+f*(b.direct-a.direct),a.shadow+f*(b.shadow-a.shadow));
    }
    fn spatial_delta(s: &mut SpatialStage, mid: F64, side: F64) -> F64 {
        // The direct signal is not filtered. Only the added spatial field is band-limited.
        s.bass.mid=s.bass.mid+s.bassPole*(mid-s.bass.mid);
        s.bass.side=s.bass.side+s.bassPole*(side-s.bass.side);
        let m: F64=mid-s.bass.mid;
        let d: F64=side-s.bass.side;
        s.air.mid=s.air.mid+s.airPole*(m-s.air.mid);
        s.air.side=s.air.side+s.airPole*(d-s.air.side);
        s.shadow=s.shadow+s.shadowPole*(d-s.shadow);
        s.history[s.cursor]=SpatialPair(s.air.mid,s.air.side);
        s.directHistory[s.cursor&s.directMask]=SpatialDirect(d,s.shadow);

        let moments: SpatialMoments=SpatialMoments(m*m,d*d,m*d);
        s.fast=spatial_moments(s.fast,moments,s.fastAlpha);
        s.slow=spatial_moments(s.slow,moments,s.slowAlpha);
        let power: F64=s.slow.mid+s.slow.side;
        let fast: F64=s.fast.mid+s.fast.side;
        let eps: F64=1.0e-12;
        let pan: F64=spatial_clamp(2.0*abs(s.slow.cross)/(power+eps),0.0,1.0);
        let sideShare: F64=spatial_clamp(s.slow.side/(power+eps),0.0,1.0);
        let attack: F64=spatial_clamp((fast-power)/(fast+power+eps),0.0,1.0);
        let centerLock: F64=1.0-0.88*s.current.center*(1.0-pan)*(1.0-sideShare);

        // Differential part of a mirrored binaural speaker matrix: delayed far-ear
        // diffraction (ITD + head shadow), plus sparse zero-DC pinna spectral cues.
        let crossEar: SpatialDirect=spatial_read_direct(s,0);
        let pinnaA: SpatialDirect=spatial_read_direct(s,1);
        let pinnaB: SpatialDirect=spatial_read_direct(s,2);
        let direct: F64=s.current.width*(0.78+0.22*(1.0-pan))*(0.36*d+0.23*(d-crossEar.shadow));
        let presence: F64=s.current.detail*(0.64+0.36*attack)*
            (0.13*(d-pinnaA.direct)-0.055*(d-pinnaB.direct));

        // Synthetic BRIR-lite, no feedback or time modulation. Each asymmetric
        // mid reflection pair has zero DC; side reflections carry existing stereo cues.
        let mut room: F64=0.0;
        if s.current.depth>1.0e-8 {
            let a: SpatialPair=spatial_read(s,3);
            let b: SpatialPair=spatial_read(s,4);
            let c: SpatialPair=spatial_read(s,5);
            let e: SpatialPair=spatial_read(s,6);
            let f: SpatialPair=spatial_read(s,7);
            let g: SpatialPair=spatial_read(s,8);
            let h: SpatialPair=spatial_read(s,9);
            let j: SpatialPair=spatial_read(s,10);
            let midRoom: F64=0.18*(a.mid-b.mid)-0.16*(c.mid-e.mid)+
                s.current.depth*(0.13*(f.mid-g.mid)-0.095*(h.mid-j.mid));
            let sideRoom: F64=0.115*(a.side+b.side)-0.10*(c.side+e.side)+
                s.current.depth*(0.075*(f.side+g.side)-0.055*(h.side+j.side));
            room=s.current.depth*(1.0-(0.48+0.30*s.current.detail)*attack)*
                (centerLock*(0.55+0.45*sideShare)*midRoom+sideRoom);
        }
        let change: F64=direct+presence+room;

        s.cursor=(s.cursor+1)&s.mask;
        if s.filled<s.mask+1 { s.filled=s.filled+1; }
        s.correctionLow=s.correctionLow+s.correctionPole*(change-s.correctionLow);
        return change-s.correctionLow;
    }
    fn spatial_soft_bound(change: F64, lower: F64, upper: F64) -> F64 {
        let mut limit: F64=upper;
        let mut sign: F64=1.0;
        if change<0.0 { limit=-lower;sign=-1.0; }
        if limit<=0.0 { return 0.0; }
        let magnitude: F64=abs(change);
        let knee: F64=limit*0.72;
        if magnitude<=knee { return change; }
        let excess: F64=magnitude-knee;
        let range: F64=limit-knee;
        return sign*(knee+range*excess/(range+excess));
    }
    unsafe fn spatial_process(s: &mut SpatialStage, left: Ptr<F32>, right: Ptr<F32>, frames: USize) -> Unit
        guarantees(NoAlloc,NoBlocking,NoIO) {
        if s.gain==0.0 && s.targetGain==0.0 { return; }
        let mut lbuf: ForeignBuffer<F32>=foreign(left,frames);
        let mut rbuf: ForeignBuffer<F32>=foreign(right,frames);
        for i in 0..frames {
            s.gain=s.gain+spatial_clamp(s.targetGain-s.gain,-s.gainStep,s.gainStep);
            if s.gain==0.0 { spatial_reset(s);return; }
            s.current.width=s.current.width+s.controlAlpha*(s.target.width-s.current.width);
            s.current.depth=s.current.depth+s.controlAlpha*(s.target.depth-s.current.depth);
            s.current.detail=s.current.detail+s.controlAlpha*(s.target.detail-s.current.detail);
            s.current.center=s.current.center+s.controlAlpha*(s.target.center-s.current.center);
            let l: F64=cast<F64>(lbuf[i]);
            let r: F64=cast<F64>(rbuf[i]);
            if !is_finite(l) || !is_finite(r) { continue; }
            let change: F64=s.gain*spatial_delta(s,0.5*(l+r),0.5*(l-r));
            let instantaneous: F64=0.5*(l*l+r*r);
            if instantaneous>s.power { s.power=instantaneous; }
            else { s.power=s.power+s.slowAlpha*(instantaneous-s.power); }
            let peak: F64=spatial_clamp(abs(l),abs(r),1.0e40);
            let ceiling: F64=spatial_clamp(peak,0.985,1.0e40);
            let budget: F64=0.60*sqrt(s.power)+0.12*peak;
            // Preserve the dry mono sum and prevent a spatial peak above the original
            // peak envelope. A continuous soft knee avoids abrupt correction clipping.
            let minDelta: F64=spatial_clamp(r-ceiling,-budget,0.0);
            let maxDelta: F64=spatial_clamp(ceiling-l,0.0,budget);
            let lower: F64=spatial_clamp(-ceiling-l,minDelta,0.0);
            let upper: F64=spatial_clamp(ceiling+r,0.0,maxDelta);
            let delta: F64=spatial_soft_bound(change,lower,upper);
            if delta!=0.0 { lbuf[i]=cast<F32>(l+delta);rbuf[i]=cast<F32>(r-delta); }
        }
    }
}
