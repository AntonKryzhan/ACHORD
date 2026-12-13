module chordlike.spatial

native {
    record SpatialPair repr(C) { mid: F64; side: F64; }
    record SpatialMoments repr(C) { mid: F64; side: F64; cross: F64; }
    record SpatialDirect repr(C) { direct: F64; shadow: F64; mid: F64; edge: F64; }
    record SpatialDynamics repr(C) {
        body: SpatialPair; edge: SpatialPair; edgeSide: F64;
        edgeFast: F64; edgeSlow: F64; phrase: F64; contrast: F64; texture: F64;
        articulation: F64; motion: F64; fieldTrim: F64;
    }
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
        power: F64; dynamics: SpatialDynamics; silence: USize; tail: USize;
        bodyPole: F64; edgePole: F64; edgeFastAlpha: F64; edgeSlowAlpha: F64; phraseAlpha: F64;
        scatter: Buffer<F64>; offsets: Array<USize,7>; stride: USize;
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
    fn spatial_dynamics() -> SpatialDynamics {
        return SpatialDynamics(SpatialPair(0.0,0.0),SpatialPair(0.0,0.0),0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,1.0);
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
        // Seven feed-forward sections. The longest path adds less than 21 ms
        // to the last 31.7 ms reflection, within the existing VST3 tail.
        let lengths: Array<F64,7>=array<Array<F64,7>>(0.000437,0.000763,0.001243,
            0.002173,0.003317,0.004817,0.007127);
        let mut offsets: Array<USize,7>=zero<Array<USize,7>>();
        for k in 0..7 { offsets[k]=cast<USize>(floor(sr*lengths[k]+0.5)); }
        let mut stride: USize=1;
        while stride<=offsets[6] { stride=stride*2; }
        let scatter: Buffer<F64>=buffer<F64>(stride*7);
        let controls: SpatialMix=SpatialMix(0.66,0.57,0.44,0.80);
        let stage: Box<SpatialStage>=box<SpatialStage>(SpatialStage(move history,move directHistory,taps,
            SpatialPair(0.0,0.0),SpatialPair(0.0,0.0),0.0,0.0,
            spatial_pole(sr,182.0),spatial_pole(sr,6800.0),spatial_pole(sr,2080.0),spatial_pole(sr,142.0),
            SpatialMoments(0.0,0.0,0.0),SpatialMoments(0.0,0.0,0.0),
            size-1,directSize-1,0,0,0.0,0.0,1.0/(0.024*sr),
            1.0-exp(-1.0/(0.020*sr)),1.0-exp(-1.0/(0.0025*sr)),1.0-exp(-1.0/(0.064*sr)),
            controls,controls,0.0,spatial_dynamics(),0,cast<USize>(ceil(0.060*sr)),
            spatial_pole(sr,2170.0),spatial_pole(sr,11500.0),
            1.0-exp(-1.0/(0.0009*sr)),1.0-exp(-1.0/(0.032*sr)),1.0-exp(-1.0/(0.420*sr)),
            move scatter,offsets,stride));
        return handle(into_raw(move stage));
    }
    fn spatial_clear_field(s: &mut SpatialStage) -> Unit {
        s.bass=SpatialPair(0.0,0.0);
        s.air=SpatialPair(0.0,0.0);
        s.shadow=0.0;
        s.correctionLow=0.0;
        s.fast=SpatialMoments(0.0,0.0,0.0);
        s.slow=SpatialMoments(0.0,0.0,0.0);
        s.cursor=0;
        s.filled=0;
        s.silence=0;
        s.power=0.0;
        s.dynamics=spatial_dynamics();
    }
    export unsafe fn live_spatial_reset(h: OpaqueHandle) -> Unit guarantees(NoAlloc,NoBlocking,NoIO) {
        let s: Ptr<SpatialStage>=handle_ptr<SpatialStage>(h);
        spatial_clear_field(&mut (*s));
        (*s).gain=0.0;
        (*s).current=(*s).target;
    }
    export unsafe fn live_spatial_destroy(h: OpaqueHandle) -> Unit {
        let owner: Box<SpatialStage>=from_raw(handle_ptr<SpatialStage>(h));
    }
    export unsafe fn live_spatial_config(h: OpaqueHandle, enabled: Bool, amount: F32,
        width: F32, depth: F32, detail: F32, center: F32) -> Unit guarantees(NoAlloc,NoBlocking,NoIO) {
        let s: Ptr<SpatialStage>=handle_ptr<SpatialStage>(h);
        (*s).target=SpatialMix(spatial_unit(width),spatial_unit(depth),spatial_unit(detail),spatial_unit(center));
        if (*s).gain==0.0 { (*s).current=(*s).target; }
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
        let mut a: SpatialDirect=SpatialDirect(0.0,0.0,0.0,0.0);
        let mut b: SpatialDirect=SpatialDirect(0.0,0.0,0.0,0.0);
        if s.filled>=tap.delay { a=s.directHistory[(cursor+size-tap.delay)&s.directMask]; }
        if s.filled>tap.delay { b=s.directHistory[(cursor+size-tap.delay-1)&s.directMask]; }
        let f: F64=tap.fraction;
        return SpatialDirect(a.direct+f*(b.direct-a.direct),a.shadow+f*(b.shadow-a.shadow),
            a.mid+f*(b.mid-a.mid),a.edge+f*(b.edge-a.edge));
    }
    // Orthogonal sum/difference sections with unequal interleaved delays.
    // Energy splits into a dense, finite reflection field without feedback,
    // pitch modulation or time-varying taps. A reset invalidates all reads.
    fn spatial_diffuse(s: &mut SpatialStage, x: F64, y: F64) -> F64 {
        let mask: USize=s.stride-1;
        let pos: USize=s.cursor&mask;
        let mut a: F64=x;
        let mut b: F64=y;
        for i in 0..7 {
            let at: USize=i*s.stride;
            let wait: USize=s.offsets[i];
            let mut delayed: F64=0.0;
            if s.filled>=wait { delayed=s.scatter[at+((pos+s.stride-wait)&mask)]; }
            s.scatter[at+pos]=(a-b)*0.7071067811865475;
            a=(a+b)*0.7071067811865475;
            b=delayed;
        }
        return 0.8*a-0.6*b;
    }
    fn spatial_room(s: &mut SpatialStage, focus: F64, attack: F64, decay: F64) -> F64 {
        let a: SpatialPair=spatial_read(s,3);
        let b: SpatialPair=spatial_read(s,4);
        let c: SpatialPair=spatial_read(s,5);
        let e: SpatialPair=spatial_read(s,6);
        let f: SpatialPair=spatial_read(s,7);
        let g: SpatialPair=spatial_read(s,8);
        let h: SpatialPair=spatial_read(s,9);
        let j: SpatialPair=spatial_read(s,10);
        let front: F64=focus*(0.39*(a.mid-b.mid)-0.29*(c.mid-e.mid))+
            0.32*(a.side+b.side)-0.23*(c.side+e.side);
        let rear: F64=spatial_diffuse(s,focus*(0.60*(f.mid-g.mid)-0.43*(h.mid-j.mid)),
            0.54*(f.side+g.side)-0.37*(h.side+j.side));
        // Shift energy towards the diffuse returns at greater distances.
        // Reduce masking on the leading edge and let the recorded decay breathe.
        let depth: F64=s.current.depth;
        return depth*(1.0-0.54*attack+0.29*decay)*
            ((0.84-0.36*depth)*front+(0.27+0.55*depth)*rear);
    }
    fn spatial_delta(s: &mut SpatialStage, mid: F64, side: F64) -> F64 {
        // Only the spatial correction is filtered. Bass and dry mono stay in place.
        s.bass.mid=s.bass.mid+s.bassPole*(mid-s.bass.mid);
        s.bass.side=s.bass.side+s.bassPole*(side-s.bass.side);
        let m: F64=mid-s.bass.mid;
        let d: F64=side-s.bass.side;
        s.air.mid=s.air.mid+s.airPole*(m-s.air.mid);
        s.air.side=s.air.side+s.airPole*(d-s.air.side);
        s.shadow=s.shadow+s.shadowPole*(d-s.shadow);
        s.history[s.cursor]=SpatialPair(s.air.mid,s.air.side);

        // Independent, stereo-linked detectors for texture, articulation and
        // phrase contrast. Steering never follows a single channel's peak.
        let mut v: SpatialDynamics=s.dynamics;
        v.body.mid=v.body.mid+s.bodyPole*(m-v.body.mid);
        v.body.side=v.body.side+s.bodyPole*(d-v.body.side);
        v.edge.mid=v.edge.mid+s.edgePole*(m-v.body.mid-v.edge.mid);
        v.edge.side=v.edge.side+s.edgePole*(d-v.body.side-v.edge.side);
        s.directHistory[s.cursor&s.directMask]=SpatialDirect(d,s.shadow,m,v.edge.mid);
        let moments: SpatialMoments=SpatialMoments(m*m,d*d,m*d);
        s.fast=spatial_moments(s.fast,moments,s.fastAlpha);
        s.slow=spatial_moments(s.slow,moments,s.slowAlpha);
        let power: F64=s.slow.mid+s.slow.side;
        let fast: F64=s.fast.mid+s.fast.side;
        let edge: F64=v.edge.mid*v.edge.mid+v.edge.side*v.edge.side;
        v.edgeFast=v.edgeFast+s.edgeFastAlpha*(edge-v.edgeFast);
        v.edgeSlow=v.edgeSlow+s.edgeSlowAlpha*(edge-v.edgeSlow);
        v.edgeSide=v.edgeSide+s.edgeSlowAlpha*(v.edge.side*v.edge.side-v.edgeSide);
        v.phrase=v.phrase+s.phraseAlpha*(moments.mid+moments.side-v.phrase);
        let eps: F64=1.0e-12;
        // The extra integration and dead band stop individual bass cycles
        // from modulating the width. Motion opens space around changing notes.
        v.articulation=v.articulation+s.fastAlpha*(fast-v.articulation);
        let swing: F64=(v.articulation-power)/(v.articulation+power+eps);
        let attack: F64=spatial_clamp(1.64*swing-0.32,0.0,1.0);
        let decay: F64=spatial_clamp(-1.52*swing-0.32,0.0,1.0);
        let phrase: F64=(power-v.phrase)/(power+v.phrase+eps);
        v.contrast=v.contrast+s.controlAlpha*(phrase-v.contrast);
        let sparkle: F64=(v.edgeFast-v.edgeSlow)/(v.edgeFast+v.edgeSlow+eps);
        let quiet: F64=spatial_clamp(-sparkle-0.09,0.0,1.0);
        let onset: F64=spatial_clamp(sparkle-0.09,0.0,1.0);
        let gate: F64=v.edgeFast/(v.edgeFast+1.0e-9)*v.edgeSlow/(v.edgeSlow+0.006*power+eps);
        let flux: F64=gate*spatial_clamp(1.7*abs(sparkle)-0.32,0.0,1.0);
        v.motion=v.motion+s.edgeSlowAlpha*(attack+decay+flux-v.motion);
        let bright: F64=v.edgeSlow/(v.edgeSlow+0.22*power+eps);
        let texture: F64=gate*(1.0-0.52*bright)*(0.88+1.38*onset+1.92*quiet+0.85*decay);
        v.texture=v.texture+s.fastAlpha*(texture-v.texture);

        // Reserve headroom for hard-panned sources and already-wide recordings.
        // Focus suppresses centre leakage without closing the room around a stereo mix.
        let pan: F64=spatial_clamp(2.0*abs(s.slow.cross)/(power+eps),0.0,1.0);
        let share: F64=spatial_clamp(s.slow.side/(power+eps),0.0,1.0);
        let lateral: F64=pan*pan;
        let diffuse: F64=spatial_clamp(3.1*share-0.60,0.0,1.0);
        let guard: F64=(1.0-0.91*lateral)*(1.0-0.38*diffuse)/(1.0+2.02*share);
        let topShare: F64=v.edgeSide/(v.edgeSlow+eps);
        let airGuard: F64=1.0/(1.0+3.1*topShare*topShare);
        let stable: F64=1.0-spatial_clamp(1.35*share+0.08*pan+0.42*v.motion+0.12*decay,0.0,0.70);
        let focus: F64=1.0-0.928*s.current.center*stable;
        let width: F64=s.current.width;
        let spread: F64=spatial_clamp(2.0*width-1.0,0.0,1.0);
        let narrow: F64=spatial_clamp(1.0-2.0*width,0.0,1.0);
        let detail: F64=s.current.detail;
        let crossEar: SpatialDirect=spatial_read_direct(s,0);
        let pinnaA: SpatialDirect=spatial_read_direct(s,1);
        let pinnaB: SpatialDirect=spatial_read_direct(s,2);
        // Subtract a delayed, shadowed far-ear feed from the difference channel.
        // At the narrow end the same feed brings the image back towards the centre.
        let expansion: F64=1.32*d+0.32*(d-crossEar.shadow)-1.29*(1.0-airGuard)*(d-v.body.side);
        let weight: F64=1.0+0.31*v.contrast+0.26*attack;
        let direct: F64=guard*spread*weight*expansion-narrow*(0.83*d-0.09*crossEar.shadow)
            -0.22*width*lateral*crossEar.shadow;
        let space: F64=(1.0-0.77*lateral)*(1.0-0.23*diffuse);
        let near: F64=width*focus*(0.28*(crossEar.mid-pinnaA.mid)+0.19*(pinnaB.mid-pinnaA.mid));
        let presence: F64=detail*(0.42+0.58*width)*(guard*(airGuard*v.texture*(1.67*v.edge.side+
            0.22*(pinnaB.direct-pinnaA.direct))+(0.86*attack+0.58*decay+0.28*v.contrast)*d)+
            space*focus*v.texture*0.80*(crossEar.edge-pinnaB.edge));
        let roomFocus: F64=focus+(1.0-focus)*spatial_clamp(0.65*v.motion,0.0,0.54);
        let room: F64=spatial_room(s,roomFocus,attack,decay);
        let change: F64=direct+presence+space*(near+(0.42+0.83*width)*room);

        s.cursor=(s.cursor+1)&s.mask;
        if s.filled<s.mask+1 { s.filled=s.filled+1; }
        s.correctionLow=s.correctionLow+s.correctionPole*(change-s.correctionLow);
        // Use running field energy to keep ordinary transients out of the safety knee.
        let field: F64=change-s.correctionLow;
        s.power=s.power+s.slowAlpha*(field*field-s.power);
        let ratio: F64=s.power/(power+eps);
        let trim: F64=1.0/sqrt(1.0+1.7*ratio*ratio/(0.85+ratio));
        v.fieldTrim=v.fieldTrim+s.controlAlpha*(trim-v.fieldTrim);
        s.dynamics=v;
        return field*v.fieldTrim;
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
            if s.gain==0.0 { spatial_clear_field(s);return; }
            s.current.width=s.current.width+s.controlAlpha*(s.target.width-s.current.width);
            s.current.depth=s.current.depth+s.controlAlpha*(s.target.depth-s.current.depth);
            s.current.detail=s.current.detail+s.controlAlpha*(s.target.detail-s.current.detail);
            s.current.center=s.current.center+s.controlAlpha*(s.target.center-s.current.center);
            let l: F64=cast<F64>(lbuf[i]);
            let r: F64=cast<F64>(rbuf[i]);
            if !is_finite(l) || !is_finite(r) { continue; }
            // Exhaust the declared tail once, then skip the delay network.
            // Keep the control ramps running while transport is silent.
            if l==0.0 && r==0.0 {
                if s.filled==0 { continue; }
                if s.silence>=s.tail { spatial_clear_field(s);continue; }
                s.silence=s.silence+1;
            } else { s.silence=0; }
            let change: F64=s.gain*spatial_delta(s,0.5*(l+r),0.5*(l-r));
            // The final guard only acts near full scale, preserving L+R even
            // when the host turns off its output limiter.
            let peak: F64=spatial_clamp(abs(l),abs(r),1.0e40);
            let limit: F64=spatial_clamp(peak,0.985,1.0e40);
            let lower: F64=spatial_clamp(-limit-l,r-limit,0.0);
            let upper: F64=spatial_clamp(limit-l,0.0,limit+r);
            let delta: F64=spatial_soft_bound(change,lower,upper);
            if delta!=0.0 { lbuf[i]=cast<F32>(l+delta);rbuf[i]=cast<F32>(r-delta); }
        }
    }
}
