module chordlike.live_core
import chordlike.spatial

native {
    record Stereo repr(C) { left: F64; right: F64; }
    record Fir repr(C) { taps: Buffer<F64>; history: Buffer<F64>; index: USize; size: USize; capacity: USize; }
    record FrontFrame repr(C) { inputL: F64; inputR: F64; left: F64; right: F64; mix: F64; gain: F64; character: F64; pulse: F64; }
    record Biquad repr(C) {
        b0: F64; b1: F64; b2: F64; a1: F64; a2: F64; z1: F64; z2: F64;
    }
    record Allpass repr(C) { input: F64; output: F64; }
    record Creative repr(C) {
        amounts: Array<F64,3>;
        focusState: Array<F64,2>; warmState: Array<F64,2>; hfState: Array<F64,2>;
        allpass: Array<Allpass,4>;
        smoothing: F64; focusPole: F64; warmPole: F64; hfPole: F64;
        ap0: F64; ap1: F64;
    }
    record Pulse repr(C) {
        ntf: Array<F64,12>; errors: Array<F64,11>;
        prefixes: Array<F64,110>; gains: Array<F64,100>;
        order: USize; elements: USize; position: USize;
        rng: U32; seed: U32; totalGain: F64;
    }
    record Dac repr(C) {
        ntf: Array<F64,12>; errors: Array<F64,11>;
        prefixes: Array<F64,110>; gains: Array<F64,100>;
        order: USize; mode: USize; rotation: USize;
        rng: U32; seed: U32;
    }
    record OutputStage repr(C) {
        signal: Array<F64,256>;
        peakHistory: Array<F64,128>;
        kernels: Array<F64,68>;
        index: USize;
        limiterPreviouslyEnabled: Bool;
        inputPower: F64; processedPower: F64;
        autoGain: F64; limiterGain: F64;
        powerAlpha: F64; matchAlpha: F64; releaseAlpha: F64;
        estimatedPeak: F64; reductionDb: F64; autoGainDb: F64;
    }
    record TubeDef repr(C) {
        mu: F64; ex: F64; kg1: F64; kp: F64; kvb: F64;
        plate: F64; grid: F64; load: F64; screen: F64; swing: F64;
        pentode: Bool;
    }
    record ValveChannel repr(C) {
        oldType: USize; newType: USize;
        oldTopology: USize; newTopology: USize;
        transition: F64; drive: F64; bias: F64; sag: F64; wet: F64; envelope: F64;
    }
    record Tube repr(C) {
        curves: Buffer<F64>;
        channels: Array<ValveChannel,2>;
        desiredType: USize; desiredTopology: USize;
        desiredDrive: F64; desiredBias: F64; desiredSag: F64; desiredWet: F64;
        smoothing: F64; envelopeAttack: F64; envelopeRelease: F64; transitionStep: F64;
    }
    record BandChannel repr(C) {
        filters: Array<Biquad,8>;
        currentLower: F64; currentUpper: F64;
        coefficientCounter: I32;
    }
    record ThreeBand repr(C) {
        stages: Array<Tube,3>;
        channels: Array<BandChannel,2>;
        rate: F64; targetLower: F64; targetUpper: F64;
        frequencySmoothing: F64;
        anyActive: Bool;
        releaseFrames: Array<USize,2>;
        types: Array<USize,3>;
        wets: Array<F64,3>;
    }
    record Folded repr(C) {
        coefficients: Array<F64,2304>;
        lengths: Array<USize,6>;
        history: Array<F64,1536>;
        index: USize;
    }
    record Engine repr(C) {
        up: Buffer<Fir>; down: Buffer<Fir>;
        dryL: Array<F64,157>; dryR: Array<F64,157>;
        alignedL: Array<F64,63>; alignedR: Array<F64,63>;
        delayL: Array<F64,64>; delayR: Array<F64,64>;
        dryIndex: USize; alignIndex: USize; crossIndex: USize;
        crossLowL: F64; crossLowR: F64; crossAlpha: F64; crossSamples: USize;
        crossCurrent: F64; mixCurrent: F64; gainCurrent: F64; controlAlpha: F64;
        warmLowL: F64; warmLowR: F64; warmAlpha: F64;
        warmMix: F64; hfMix: F64; hfAvailable: Bool;
        hfL: Biquad; hfR: Biquad;
        creative: Creative;
        pulses: Array<Pulse,2>; dacs: Array<Dac,2>;
        pulseMode: USize; dacMode: USize; mismatch: F64;
        characterCurrent: F64; pulseColorCurrent: F64;
        depth: USize; sampleRate: F64;
        output: OutputStage;
        tube: Tube; tubeActive: Bool;
        threeBand: ThreeBand;
        tubeRouting: USize; tubeRouteBlend: Array<F64,2>; tubeRouteStep: F64;
        pendingDepth: USize; pendingPulse: USize; pendingDac: USize;
        transitionCounter: USize; transitioning: Bool;
        folded: Folded;
        fastEnabled: Bool; foldedHistoryActive: Bool;
        foldedPriming: USize; legacyPriming: USize;
        legacyRunning: Bool; fastWeight: F64;
        foldedDepth: USize; previousFoldedDepth: USize; foldedFade: USize;
        tubeCpuMode: USize; pendingTubeMode: USize; tubeFade: USize;
    }

    fn min_f(x: F64, lo: F64, hi: F64) -> F64 guarantees(NoAlloc, NoBlocking, NoIO, NoUnwind, BoundedWork, ThreadSafe) {
        if x < lo { return lo; }
        if x > hi { return hi; }
        return x;
    }
    fn pi() -> F64 guarantees(NoAlloc, NoBlocking, NoIO, NoUnwind, BoundedWork, ThreadSafe) {
        return 3.1415926535897932384626433832795;
    }
    fn tube_definition(index: USize) -> TubeDef {
        if index==0 {return TubeDef(100.0,1.40,1060.0,600.0,300.0,180.0,-1.5,100000.0,0.0,1.3,false);}
        if index==1 {return TubeDef(21.5,1.30,1180.0,84.0,300.0,160.0,-8.0,22000.0,0.0,7.0,false);}
        if index==2 {return TubeDef(28.0,1.30,330.0,320.0,300.0,90.0,-2.0,15000.0,0.0,1.7,false);}
        if index==3 {return TubeDef(8.7,1.35,1460.0,48.0,12.0,300.0,-20.0,2500.0,250.0,16.0,true);}
        if index==4 {return TubeDef(7.9,1.35,890.0,60.0,24.0,360.0,-37.0,2500.0,350.0,30.0,true);}
        return TubeDef(8.8,1.35,730.0,32.0,16.0,350.0,-40.0,2300.0,400.0,34.0,true);
    }
    fn tube_softplus(x: F64) -> F64 {
        if x>40.0 {return x;}
        if x< -40.0 {return exp(x);}
        return log(1.0+exp(x));
    }
    fn tube_atan(x: F64) -> F64 {
        let ax: F64=abs(x);
        let mut z: F64=ax;
        let invert: Bool=ax>1.0;
        if invert {z=1.0/ax;}
        let a: F64=z/(1.0+sqrt(1.0+z*z));
        let square: F64=a*a;
        let mut power: F64=a;
        let mut sum: F64=0.0;
        for i in 0..26 {
            let v: F64=power/cast<F64>(2*i+1);
            if i%2==0 {sum=sum+v;}
            else {sum=sum-v;}
            power=power*square;
        }
        let mut result: F64=2.0*sum;
        if invert {result=0.5*pi()-result;}
        if x<0.0 {result= -result;}
        return result;
    }
    fn tube_plate_current(t: &TubeDef, vp0: F64, vg: F64) -> F64 {
        let vp: F64=min_f(vp0,0.0,1.0e9);
        if t.pentode {
            let e1: F64=t.screen/t.kp*tube_softplus(t.kp*(1.0/t.mu+vg/t.screen));
            return 2.0*exp(t.ex*log(min_f(e1,1.0e-200,1.0e200)))/t.kg1*tube_atan(vp/t.kvb);
        }
        let e1: F64=vp/t.kp*tube_softplus(t.kp*(1.0/t.mu+vg/sqrt(t.kvb+vp*vp)));
        if e1<=0.0 {return 0.0;}
        return 2.0*exp(t.ex*log(e1))/t.kg1;
    }
    fn tube_plate_voltage(t: &TubeDef, supply: F64, vg: F64) -> F64 {
        let mut lo: F64=0.0;
        let mut hi: F64=supply;
        for i in 0..36 {
            let mid: F64=(lo+hi)*0.5;
            if mid+t.load*tube_plate_current(t,mid,vg)>supply {hi=mid;}
            else {lo=mid;}
        }
        return (lo+hi)*0.5;
    }
    fn valve_blank() -> ValveChannel {return ValveChannel(0,0,0,0,1.0,1.0,0.0,0.0,0.0,0.0);}
    fn tube_set_rate(t: &mut Tube, sr: F64) -> Unit {
        let rate: F64=min_f(sr,16000.0,6144000.0);
        t.smoothing=1.0-exp(-1.0/(0.015*rate));
        t.envelopeAttack=1.0-exp(-1.0/(0.004*rate));
        t.envelopeRelease=1.0-exp(-1.0/(0.080*rate));
        t.transitionStep=1.0/(0.015*rate);
    }
    fn tube_prepare_curves() -> Buffer<F64> {
        let mut curves: Buffer<F64>=buffer<F64>(36882);
        for tube in 0..6 {
            let t: TubeDef=tube_definition(tube);
            for b in 0..3 {
                let mut gridScale: F64=0.55;
                if b==1 {gridScale=1.0;}
                if b==2 {gridScale=1.45;}
                let gridBias: F64=t.grid*gridScale;
                let supply: F64=t.plate+t.load*tube_plate_current(&t,t.plate,gridBias);
                let base: F64=tube_plate_voltage(&t,supply,gridBias);
                let probe: F64=0.0005*t.swing;
                let slope: F64=(tube_plate_voltage(&t,supply,gridBias-probe)-tube_plate_voltage(&t,supply,gridBias+probe))/(2.0*probe);
                let norm: F64=min_f(slope*t.swing,1.0e-6,1.0e300);
                for i in 0..2049 {
                    let normalized: F64=cast<F64>(i)*(5.0/2048.0)-2.5;
                    let plate: F64=tube_plate_voltage(&t,supply,gridBias+normalized*t.swing);
                    curves[(tube*2049+i)*3+b]=cast<F64>(cast<F32>((base-plate)/norm));
                }
            }
        }
        return move curves;
    }
    fn tube_copy_curves(curves: &Buffer<F64>) -> Buffer<F64> {
        let mut copy: Buffer<F64>=buffer<F64>(len(curves));
        for i in 0..len(curves) {copy[i]=curves[i];}
        return move copy;
    }
    fn tube_create(sr: F64, curves: Buffer<F64>) -> Tube {
        let mut stage: Tube=Tube(move curves,array<Array<ValveChannel,2>>(valve_blank(),valve_blank()),
            0,0,1.0,0.0,0.0,1.0,0.001,0.001,0.0001,0.01);
        tube_set_rate(&mut stage,sr);
        return move stage;
    }
    fn tube_reset(t: &mut Tube) -> Unit {
        for c in 0..2 {
            t.channels[c]=ValveChannel(t.desiredType,t.desiredType,t.desiredTopology,t.desiredTopology,1.0,
                t.desiredDrive,t.desiredBias,t.desiredSag,0.0,0.0);
            if t.desiredType>0 {t.channels[c].wet=t.desiredWet;}
        }
    }
    fn tube_config(t: &mut Tube, typ: USize, topology: USize, driveDb: F64, bias: F64, sag: F64, wet: F64) -> Unit {
        t.desiredType=typ;
        if t.desiredType>6 {t.desiredType=6;}
        t.desiredTopology=topology;
        if t.desiredTopology>1 {t.desiredTopology=1;}
        t.desiredDrive=exp(log(10.0)*min_f(driveDb,0.0,36.0)/20.0);
        t.desiredBias=min_f(bias,-1.0,1.0);
        t.desiredSag=min_f(sag,0.0,1.0);
        t.desiredWet=min_f(wet,0.0,1.0);
        for i in 0..2 {
            if t.channels[i].newType!=t.desiredType || t.channels[i].newTopology!=t.desiredTopology {
                t.channels[i].oldType=t.channels[i].newType;
                t.channels[i].oldTopology=t.channels[i].newTopology;
                t.channels[i].newType=t.desiredType;
                t.channels[i].newTopology=t.desiredTopology;
                t.channels[i].transition=0.0;
            }
        }
    }
    // The integral part is already exactly representable. Adding 2^52 puts
    // a small nonnegative integer in the mantissa without a second FP cast.
    fn dsp_small_index(integral: F64) -> USize {
        // All callers pass clamped indices in [0,2047].
        return cast<USize>(bits(integral+4503599627370496.0) & U64(0x7ff));
    }
    record TubeParams repr(C) { desiredDrive: F64; desiredBias: F64; desiredSag: F64; desiredWet: F64; smoothing: F64; envelopeAttack: F64; envelopeRelease: F64; transitionStep: F64; }
    fn tube_parameters(t: &Tube) -> TubeParams {
        return TubeParams(t.desiredDrive,t.desiredBias,t.desiredSag,t.desiredWet,t.smoothing,t.envelopeAttack,t.envelopeRelease,t.transitionStep);
    }
    // pos is in [0,2048]. Use the last interval at its upper endpoint.
    fn tube_lookup(curves: &Buffer<F64>, base: USize, pos: F64, biasFraction: F64) -> F64 {
        let mut integral: F64=trunc(pos);
        if integral>2047.0 {integral=2047.0;}
        let index: USize=dsp_small_index(integral);
        let fractional: F64=pos-integral;
        let values: Slice<F64>=slice(curves,base+index*3,5);
        let u: F64=values[0]*(1.0-fractional)+values[3]*fractional;
        let v: F64=values[1]*(1.0-fractional)+values[4]*fractional;
        return u+(v-u)*biasFraction;
    }
    fn tube_evaluate(curves: &Buffer<F64>, typ: USize, topology: USize, x: F64, bias: F64) -> F64 {
        if typ==0 {return x;}
        // Both halves of a push-pull stage share the bias and gain. Compute
        // their two positions independently to preserve rounding at LUT knots.
        let offset: F64=min_f(x,-2.5,2.5)*(2048.0/5.0);
        let mut base: USize=(typ-1)*6147;
        let mut fraction: F64=bias+1.0;
        if fraction>=1.0 {base=base+1;fraction=fraction-1.0;}
        let positive: F64=tube_lookup(curves,base,1024.0+offset,fraction);
        if topology==0 {return positive;}
        return 0.5*(positive-tube_lookup(curves,base,1024.0-offset,fraction));
    }
    // A knob returned to zero can otherwise leave a denormal IIR tail running
    // millions of times a second. Only clear internal state far below F32 range.
    fn flush_tail(x: F64) -> F64 {
        if abs(x)<1.0e-100 {return 0.0;}
        return x;
    }
    fn tube_flush_tails(t: &mut Tube) -> Unit {
        for ch in 0..2 {
            t.channels[ch].bias=flush_tail(t.channels[ch].bias);
            t.channels[ch].sag=flush_tail(t.channels[ch].sag);
            t.channels[ch].wet=flush_tail(t.channels[ch].wet);
            t.channels[ch].envelope=flush_tail(t.channels[ch].envelope);
        }
    }
    fn tube_process_state(curves: &Buffer<F64>, state: &mut ValveChannel, params: &TubeParams, x: F64) -> F64 {
        if !is_finite(x) {return 0.0;}
        if state.newType==0 && state.oldType==0 && state.wet<1.0e-10 {return x;}
        state.drive=state.drive+params.smoothing*(params.desiredDrive-state.drive);
        state.bias=state.bias+params.smoothing*(params.desiredBias-state.bias);
        state.sag=state.sag+params.smoothing*(params.desiredSag-state.sag);
        let mut targetWet: F64=0.0;
        if state.newType>0 {targetWet=params.desiredWet;}
        state.wet=state.wet+params.smoothing*(targetWet-state.wet);
        let level: F64=min_f(abs(x*state.drive),0.0,4.0);
        let mut alpha: F64=params.envelopeRelease;
        if level>state.envelope {alpha=params.envelopeAttack;}
        state.envelope=state.envelope+alpha*(level-state.envelope);
        let adjBias: F64=min_f(state.bias-0.27*state.sag*state.envelope,-1.0,1.0);
        let driven: F64=min_f(x*state.drive,-8.0,8.0);
        let newValue: F64=tube_evaluate(curves,state.newType,state.newTopology,driven,adjBias);
        let mut processed: F64=newValue;
        if state.transition<1.0 {
            let oldValue: F64=tube_evaluate(curves,state.oldType,state.oldTopology,driven,adjBias);
            processed=oldValue+state.transition*(newValue-oldValue);
            state.transition=min_f(state.transition+params.transitionStep,0.0,1.0);
            if state.transition==1.0 {
                state.oldType=state.newType;
                state.oldTopology=state.newTopology;
            }
        }
        let compensated: F64=processed/state.drive;
        let result: F64=x+state.wet*(compensated-x);
        if !is_finite(result) {return 0.0;}
        return min_f(result,-32.0,32.0);
    }

    fn tube_process(t: &mut Tube, x: F64, ch: USize) -> F64 {
        let params: TubeParams=tube_parameters(t);
        return tube_process_state(&t.curves,&mut t.channels[ch],&params,x);
    }
    // One state and immutable parameter snapshot per channel per band block.
    fn band_tube_chunk(t: &mut Tube, input: &Array<F64,1024>, left: &mut Array<F64,512>, right: &mut Array<F64,512>, count: USize) -> Unit {
        let params: TubeParams=tube_parameters(t);
        let mut stateL: ValveChannel=t.channels[0];
        let mut stateR: ValveChannel=t.channels[1];
        if stateL.newType==0 && stateL.oldType==0 && stateL.wet<1.0e-10 &&
           stateR.newType==0 && stateR.oldType==0 && stateR.wet<1.0e-10 {return;}
        for i in 0..count {
            let x: F64=input[2*i];
            left[i]=left[i]+(tube_process_state(&t.curves,&mut stateL,&params,x)-x);
        }
        for i in 0..count {
            let x: F64=input[2*i+1];
            right[i]=right[i]+(tube_process_state(&t.curves,&mut stateR,&params,x)-x);
        }
        t.channels[0]=stateL;t.channels[1]=stateR;
    }

    fn band_blank_filter() -> Biquad {return Biquad(1.0,0.0,0.0,0.0,0.0,0.0,0.0);}
    fn band_blank_channel() -> BandChannel {
        return BandChannel(array<Array<Biquad,8>>(band_blank_filter(),band_blank_filter(),
            band_blank_filter(),band_blank_filter(),band_blank_filter(),band_blank_filter(),
            band_blank_filter(),band_blank_filter()),250.0,3000.0,I32(0));
    }
    // Each LR4 crossover uses the same angle and denominator in all four
    // sections. Changing the coefficients must preserve every delay state.
    fn band_coefficients(filters: &mut Array<Biquad,8>, first: USize, freq: F64, rate: F64) -> Unit {
        let angle: F64=2.0*pi()*min_f(freq,10.0,0.45*rate)/rate;
        let c: F64=cos(angle);
        let alpha: F64=sin(angle)/sqrt(2.0);
        let inv: F64=1.0/(1.0+alpha);
        let a1: F64= -2.0*c*inv;
        let a2: F64=(1.0-alpha)*inv;
        for i in 0..4 {
            let k: USize=first+i;
            if i>=2 {
                filters[k].b0=(1.0+c)*0.5*inv;
                filters[k].b1= -(1.0+c)*inv;
            } else {
                filters[k].b0=(1.0-c)*0.5*inv;
                filters[k].b1=(1.0-c)*inv;
            }
            filters[k].b2=filters[k].b0;
            filters[k].a1=a1;
            filters[k].a2=a2;
        }
    }
    fn band_update_coeff(t: &mut ThreeBand, ch: USize) -> Unit {
        let low: F64=t.channels[ch].currentLower;
        let high: F64=t.channels[ch].currentUpper;
        band_coefficients(&mut t.channels[ch].filters,0,low,t.rate);
        band_coefficients(&mut t.channels[ch].filters,4,high,t.rate);
    }
    fn band_reset(t: &mut ThreeBand) -> Unit {
        for i in 0..3 {tube_reset(&mut t.stages[i]);}
        for ch in 0..2 {
            t.releaseFrames[ch]=0;
            t.channels[ch].currentLower=t.targetLower;
            t.channels[ch].currentUpper=t.targetUpper;
            t.channels[ch].coefficientCounter=I32(0);
            for i in 0..8 {
                t.channels[ch].filters[i].z1=0.0;
                t.channels[ch].filters[i].z2=0.0;
            }
            band_update_coeff(t,ch);
        }
    }
    fn band_create(sr: F64, curves: &Buffer<F64>) -> ThreeBand {
        let mut out: ThreeBand=ThreeBand(array<Array<Tube,3>>(
            tube_create(sr,tube_copy_curves(curves)),tube_create(sr,tube_copy_curves(curves)),
            tube_create(sr,tube_copy_curves(curves))),
            array<Array<BandChannel,2>>(band_blank_channel(),band_blank_channel()),
            88200.0,250.0,3000.0,1.0,false,zero<Array<USize,2>>(),zero<Array<USize,3>>(),zero<Array<F64,3>>());
        band_set_rate(&mut out,sr);
        band_reset(&mut out);
        return move out;
    }
    fn band_set_rate(t: &mut ThreeBand, sr: F64) -> Unit {
        let rate: F64=min_f(sr,16000.0,6144000.0);
        if rate==t.rate {return;}
        t.rate=rate;
        t.frequencySmoothing=1.0-exp(-64.0/(0.025*rate));
        for i in 0..3 {tube_set_rate(&mut t.stages[i],rate);}
        for ch in 0..2 {
            t.channels[ch].coefficientCounter=I32(0);
            band_update_coeff(t,ch);
        }
    }
    fn band_frequency(t: &mut ThreeBand, lowHz: F64, highHz: F64) -> Unit {
        let mut ceiling: F64=t.rate*0.45;
        if ceiling>12000.0 {ceiling=12000.0;}
        t.targetLower=min_f(lowHz,40.0,min_f(1400.0,0.0,ceiling*0.5));
        t.targetUpper=min_f(highHz,t.targetLower*1.5,ceiling);
    }
    fn band_update_enabled(t: &mut ThreeBand) -> Unit {
        let wasActive: Bool=t.anyActive;
        t.anyActive=false;
        for b in 0..3 {
            if t.types[b]>0 && t.wets[b]>0.0 {t.anyActive=true;}
        }
        if wasActive && !t.anyActive {
            for ch in 0..2 {t.releaseFrames[ch]=cast<USize>(trunc(0.10*t.rate));}
        }
    }
    fn band_config(t: &mut ThreeBand, band: USize, typ: USize, topology: USize,
        driveDb: F64, bias: F64, sag: F64, wet: F64) -> Unit {
        tube_config(&mut t.stages[band],typ,topology,driveDb,bias,sag,wet);
        t.types[band]=typ;
        t.wets[band]=min_f(wet,0.0,1.0);
        band_update_enabled(t);
    }
    fn band_smooth(t: &mut ThreeBand, channel: USize) -> Unit {
        if t.channels[channel].currentLower!=t.targetLower || t.channels[channel].currentUpper!=t.targetUpper {
            t.channels[channel].currentLower=t.channels[channel].currentLower+
                t.frequencySmoothing*(t.targetLower-t.channels[channel].currentLower);
            t.channels[channel].currentUpper=t.channels[channel].currentUpper+
                t.frequencySmoothing*(t.targetUpper-t.channels[channel].currentUpper);
            if abs(t.channels[channel].currentLower-t.targetLower)<1.0e-7 {t.channels[channel].currentLower=t.targetLower;}
            if abs(t.channels[channel].currentUpper-t.targetUpper)<1.0e-7 {t.channels[channel].currentUpper=t.targetUpper;}
            band_update_coeff(t,channel);
        }
    }
    fn band_process(t: &mut ThreeBand, x: F64, channel: USize) -> F64 {
        if !is_finite(x) {return 0.0;}
        t.channels[channel].coefficientCounter=t.channels[channel].coefficientCounter-I32(1);
        if t.channels[channel].coefficientCounter<I32(0) {
            t.channels[channel].coefficientCounter=I32(63);
            band_smooth(t,channel);
        }
        let mut low: F64=x;
        let mut rest: F64=x;
        for i in 0..2 {low=biquad_process(&mut t.channels[channel].filters[i],low);}
        for i in 2..4 {rest=biquad_process(&mut t.channels[channel].filters[i],rest);}
        let mut mid: F64=rest;
        let mut high: F64=rest;
        for i in 4..6 {mid=biquad_process(&mut t.channels[channel].filters[i],mid);}
        for i in 6..8 {high=biquad_process(&mut t.channels[channel].filters[i],high);}
        if !t.anyActive && t.releaseFrames[channel]==0 {return x;}
        if !t.anyActive {t.releaseFrames[channel]=t.releaseFrames[channel]-1;}
        let lowWet: F64=tube_process(&mut t.stages[0],low,channel);
        let midWet: F64=tube_process(&mut t.stages[1],mid,channel);
        let highWet: F64=tube_process(&mut t.stages[2],high,channel);
        let y: F64=x+(lowWet-low)+(midWet-mid)+(highWet-high);
        if !is_finite(y) {return 0.0;}
        return min_f(y,-32.0,32.0);
    }
    fn apply_tube(e: &mut Engine, signal: F64, channel: USize) -> F64 {
        let weight: F64=e.tubeRouteBlend[channel];
        let target: F64=cast<F64>(e.tubeRouting);
        if weight<target {e.tubeRouteBlend[channel]=min_f(weight+e.tubeRouteStep,0.0,target);}
        else if weight>target {e.tubeRouteBlend[channel]=min_f(weight-e.tubeRouteStep,target,1.0);}
        if e.tubeRouteBlend[channel]<=0.0 {return tube_process(&mut e.tube,signal,channel);}
        if e.tubeRouteBlend[channel]>=1.0 {return band_process(&mut e.threeBand,signal,channel);}
        let one: F64=tube_process(&mut e.tube,signal,channel);
        let three: F64=band_process(&mut e.threeBand,signal,channel);
        return one+e.tubeRouteBlend[channel]*(three-one);
    }

    fn output_prepare(rate: F64) -> OutputStage {
        let sr: F64 = min_f(rate,8000.0,384000.0);
        let mut o: OutputStage = OutputStage(zero<Array<F64,256>>(),zero<Array<F64,128>>(),
            zero<Array<F64,68>>(),0,false,0.0,0.0,1.0,1.0,
            1.0-exp(-1.0/(0.50*sr)),1.0-exp(-1.0/(0.25*sr)),1.0-exp(-1.0/(0.12*sr)),
            0.0,0.0,0.0);
        for phase in 0..4 {
            let mut sum: F64=0.0;
            for tap in 0..17 {
                let j: F64 = cast<F64>(tap)-8.0;
                let x: F64=j-cast<F64>(phase)*0.25;
                let w: F64=0.42+0.5*cos(pi()*j/8.0)+0.08*cos(2.0*pi()*j/8.0);
                let mut sinc: F64=1.0;
                if abs(x)>=1.0e-12 {sinc=sin(pi()*x)/(pi()*x);}
                let c: F64=sinc*w;
                o.kernels[phase*17+tap]=c;
                sum=sum+c;
            }
            for tap in 0..17 {o.kernels[phase*17+tap]=o.kernels[phase*17+tap]/sum;}
        }
        return o;
    }
    fn output_reset(o: &mut OutputStage) -> Unit {
        for i in 0..256 {o.signal[i]=0.0;}
        for i in 0..128 {o.peakHistory[i]=0.0;}
        o.index=0;
        o.limiterPreviouslyEnabled=false;
        o.inputPower=0.0;o.processedPower=0.0;
        o.autoGain=1.0;o.limiterGain=1.0;
        o.estimatedPeak=0.0;o.reductionDb=0.0;o.autoGainDb=0.0;
    }
    fn output_estimate(o: &OutputStage, center: USize) -> F64 {
        let mut peak: F64=0.0;
        for phase in 0..4 {
            for channel in 0..2 {
                let mut sample: F64=0.0;
                for tap in 0..17 {
                    let position: USize=(center+tap+120)%128;
                    sample=sample+o.signal[channel*128+position]*o.kernels[phase*17+tap];
                }
                if abs(sample)>peak {peak=abs(sample);}
            }
        }
        return peak;
    }
    unsafe fn output_process(o: &mut OutputStage, left: Ptr<F32>, right: Ptr<F32>, frames: USize,
                             inputMeanSquare: F64, autoMatch: Bool, limiter: Bool, ceilingDb: F64) -> Unit
                             guarantees(NoAlloc,NoBlocking,NoIO) {
        if frames==0 {return;}
        let mut lb: ForeignBuffer<F32>=foreign(left,frames);
        let mut rb: ForeignBuffer<F32>=foreign(right,frames);
        let power: F64=min_f(inputMeanSquare,0.0,1024.0);
        let ceiling: F64=exp(log(10.0)*min_f(ceilingDb,-12.0,-0.1)/20.0);
        let wasLimiter: Bool=o.limiterPreviouslyEnabled;
        o.limiterPreviouslyEnabled=limiter;
        let mut blockPeak: F64=0.0;
        let mut blockReduction: F64=0.0;
        for i in 0..frames {
            let mut l: F64=cast<F64>(lb[i]);
            let mut r: F64=cast<F64>(rb[i]);
            if !is_finite(l) {l=0.0;}
            if !is_finite(r) {r=0.0;}
            o.inputPower=o.inputPower+o.powerAlpha*(power-o.inputPower);
            o.processedPower=o.processedPower+o.powerAlpha*(0.5*(l*l+r*r)-o.processedPower);
            let mut target: F64=1.0;
            if autoMatch && o.inputPower>1.0e-8 && o.processedPower>1.0e-8 {
                target=min_f(sqrt(o.inputPower/o.processedPower),0.125,2.0);
            }
            o.autoGain=o.autoGain+o.matchAlpha*(target-o.autoGain);
            o.autoGainDb=20.0*log(min_f(o.autoGain,1.0e-8,1.0e12))/log(10.0);
            let ring: USize=o.index%128;
            o.signal[ring]=l*o.autoGain;
            o.signal[128+ring]=r*o.autoGain;
            if limiter && o.index>=8 {
                let center: USize=o.index-8;
                if !wasLimiter && i==0 && o.index>=16 {
                    for k in o.index-16..center {o.peakHistory[k%128]=output_estimate(o,k);}
                }
                o.peakHistory[center%128]=output_estimate(o,center);
            }
            if o.index<16 {
                lb[i]=F32(0.0);rb[i]=F32(0.0);
                o.index=o.index+1;
                continue;
            }
            let outIndex: USize=o.index-16;
            let mut futurePeak: F64=0.0;
            if limiter {
                for k in outIndex..o.index-7 {
                    if o.peakHistory[k%128]>futurePeak {futurePeak=o.peakHistory[k%128];}
                }
            }
            if futurePeak>blockPeak {blockPeak=futurePeak;}
            let mut requested: F64=1.0;
            if limiter && futurePeak>0.0 {requested=min_f(ceiling/(futurePeak*1.005),0.0,1.0);}
            if requested<o.limiterGain {o.limiterGain=requested;}
            else {o.limiterGain=o.limiterGain+o.releaseAlpha*(requested-o.limiterGain);}
            let mut outL: F64=o.signal[outIndex%128]*o.limiterGain;
            let mut outR: F64=o.signal[128+outIndex%128]*o.limiterGain;
            if limiter {
                outL=min_f(outL,-ceiling,ceiling);
                outR=min_f(outR,-ceiling,ceiling);
            }
            lb[i]=cast<F32>(outL);
            rb[i]=cast<F32>(outR);
            let reduction: F64=20.0*log(min_f(o.limiterGain,1.0e-8,1.0e12))/log(10.0);
            if reduction<blockReduction {blockReduction=reduction;}
            o.index=o.index+1;
        }
        o.estimatedPeak=blockPeak;
        o.reductionDb=blockReduction;
    }

    fn fir_create(n: USize, upsampler: Bool) -> Fir {
        let mut taps: Buffer<F64> = buffer<F64>(n);
        // Preserve the complete first convolution window even after pushing
        // a full 8-frame chunk at 64x into the mirrored ring.
        let capacity: USize=n+512;
        let history: Buffer<F64> = buffer<F64>(2 * capacity);
        let middle: F64 = (cast<F64>(n) - 1.0) * 0.5;
        let mut total: F64 = 0.0;
        for i in 0..n {
            let x: F64 = 2.0 * 0.245 * (cast<F64>(i) - middle);
            let mut si: F64 = 1.0;
            if abs(x) >= 1.0e-12 { si = sin(pi() * x) / (pi() * x); }
            let a: F64 = 2.0 * pi() * cast<F64>(i) / cast<F64>(n - 1);
            let window: F64 = 0.35875 - 0.48829 * cos(a) + 0.14128 * cos(2.0 * a) - 0.01168 * cos(3.0 * a);
            let v: F64 = (2.0 * 0.245) * si * window;
            taps[i] = v;
            total = total + v;
        }
        let mut factor: F64 = 1.0 / total;
        if upsampler { factor = 2.0 / total; }
        for i in 0..n { taps[i] = taps[i] * factor; }
        if upsampler {
            let ec: USize = (n + 1) / 2;
            let oc: USize = n / 2;
            // The former pair-sum FIR used only one half of each phase.
            // Mirror that exact half into a forward-window bank; the shorter
            // odd phase starts one sample later and has a leading zero.
            let mut bank: Buffer<F64>=buffer<F64>(2*ec);
            for i in 0..ec {
                let mut k: USize=i;
                if k>=ec/2 {k=ec-1-k;}
                bank[i]=taps[2*k];
            }
            for i in 0..oc {
                let mut k: USize=i;
                if k>=oc/2 {k=oc-1-k;}
                bank[ec+1+i]=taps[2*k+1];
            }
            return Fir(move bank,move history,0,n,capacity);
        }
        let mut bank: Buffer<F64>=buffer<F64>(n);
        for i in 0..n {
            let mut k: USize=i;
            if k>=n/2 {k=n-1-k;}
            bank[i]=taps[k];
        }
        return Fir(move bank,move history,0,n,capacity);
    }

    fn fir_reset(f: &mut Fir) -> Unit {
        for i in 0..len(&f.history) { f.history[i] = 0.0; }
        f.index = 0;
    }
    fn fir_push(f: &mut Fir, x: F64) -> Unit {
        let i: USize = f.index;
        f.history[i] = x;
        f.history[i + f.capacity] = x;
        f.index = i + 1;
        if f.index == f.capacity { f.index = 0; }
    }
    fn fir_upsample(f: &mut Fir, x: F64) -> Stereo {
        fir_push(f, x);
        let end: USize = f.index + f.capacity;
        let ec: USize = (f.size + 1) / 2;
        let history: Slice<F64>=slice(&f.history,end-ec,ec);
        let mut out: Array<F64,2>=zero<Array<F64,2>>();
        let next: USize=dsp_polyphase_block_f64(&history,&f.taps,&mut out,0,2,ec,0,1,2,false);
        return Stereo(out[0],out[1]);
    }
    fn fir_downsample(f: &mut Fir, a: F64, b: F64) -> F64 {
        fir_push(f, a);
        fir_push(f, b);
        let history: Slice<F64>=slice(&f.history,f.index+f.capacity-f.size,f.size);
        let mut out: Array<F64,1>=zero<Array<F64,1>>();
        let next: USize=dsp_polyphase_block_f64(&history,&f.taps,&mut out,0,1,f.size,0,2,1,false);
        return out[0];
    }
    fn fir_upsample_block(f: &mut Fir, input: &Array<F64,64>, output: &mut Array<F64,64>, count: USize) -> Unit {
        let ec: USize=(f.size+1)/2;
        for i in 0..count {fir_push(f,input[i]);}
        let start: USize=f.index+f.capacity-count-ec+1;
        let history: Slice<F64>=slice(&f.history,start,count+ec-1);
        let next: USize=dsp_polyphase_block_f64(&history,&f.taps,output,0,2,ec,0,1,count*2,false);
    }
    fn fir_downsample_block(f: &mut Fir, audio: &mut Array<F64,64>, count: USize) -> Unit {
        for i in 0..count {fir_push(f,audio[i]);}
        let start: USize=f.index+f.capacity-count-f.size+2;
        let history: Slice<F64>=slice(&f.history,start,count+f.size-2);
        let next: USize=dsp_polyphase_block_f64(&history,&f.taps,audio,0,1,f.size,0,2,count/2,false);
    }
    // Only above 8x, the wanted audio occupies at most 1/32 of the higher
    // clock. 47-tap equiripple half-band (0.15/0.35 cycles per high sample),
    // odd phase = delayed input, even phase normalized for unity DC.
    // Center in the 127-tap window at 63, retaining 40 samples of padding
    // on either side. Both paths use the same history on mode changes.
    fn halfband_even(h: &Slice<F64>, i: USize, step: USize) -> F64 {
        let x: Slice<F64>=slice(h,i,23*step+1);
        let v0: F64=6.29105705310602281e-01*(x[11*step]+x[12*step]);
        let v1: F64=-1.90638122806464833e-01*(x[10*step]+x[13*step]);
        let v2: F64=9.43651191784278254e-02*(x[9*step]+x[14*step]);
        let v3: F64=-5.02774788903696465e-02*(x[8*step]+x[15*step]);
        let v4: F64=2.62148531430158351e-02*(x[7*step]+x[16*step]);
        let v5: F64=-1.28061386637611206e-02*(x[6*step]+x[17*step]);
        let v6: F64=5.68601146447593898e-03*(x[5*step]+x[18*step]);
        let v7: F64=-2.22785317838125304e-03*(x[4*step]+x[19*step]);
        let v8: F64=7.42340272784789410e-04*(x[3*step]+x[20*step]);
        let v9: F64=-1.98883461814282548e-04*(x[2*step]+x[21*step]);
        let v10: F64=3.86235673932970659e-05*(x[step]+x[22*step]);
        let v11: F64=-4.17593590879301462e-06*(x[0]+x[23*step]);
        return (v0+v1+v2)+(v3+v4+v5)+(v6+v7+v8)+(v9+v10+v11);
    }
    fn fir_upsample_chunk(f: &mut Fir, audio: &mut Array<F64,512>, count: USize, halfband: Bool) -> Unit {
        let ec: USize=(f.size+1)/2;
        for i in 0..count {fir_push(f,audio[i]);}
        let start: USize=f.index+f.capacity-count-ec+1;
        let history: Slice<F64>=slice(&f.history,start,count+ec-1);
        if halfband {
            for i in 0..count {
                audio[2*i]=halfband_even(&history,i+20,1);
                audio[2*i+1]=history[i+32];
            }
            return;
        }
        let next: USize=dsp_polyphase_block_f64(&history,&f.taps,audio,0,2,ec,0,1,count*2,false);
    }
    fn fir_downsample_chunk(f: &mut Fir, audio: &mut Array<F64,512>, count: USize, halfband: Bool) -> Unit {
        for i in 0..count {fir_push(f,audio[i]);}
        let start: USize=f.index+f.capacity-count-f.size+2;
        let history: Slice<F64>=slice(&f.history,start,count+f.size-2);
        if halfband {
            for i in 0..count/2 {
                audio[i]=0.5*(halfband_even(&history,2*i+40,2)+history[2*i+63]);
            }
            return;
        }
        let next: USize=dsp_polyphase_block_f64(&history,&f.taps,audio,0,1,f.size,0,2,count/2,false);
    }
    fn folded_compensation(depth: USize) -> USize {
        if depth==0 {return 62;}
        if depth==1 {return 31;}
        if depth==2 {return 16;}
        if depth==3 {return 8;}
        if depth==4 {return 4;}
        return 2;
    }
    fn folded_reset(f: &mut Folded) -> Unit {
        for i in 0..1536 {f.history[i]=0.0;}
        f.index=0;
    }
    fn folded_prepare() -> Folded {
        let mut f: Folded=Folded(zero<Array<F64,2304>>(),zero<Array<USize,6>>(),
            zero<Array<F64,1536>>(),0);
        for depth in 0..6 {
            let mut ups: Buffer<Fir>=buffer<Fir>(0);
            let mut downs: Buffer<Fir>=buffer<Fir>(0);
            push(&mut ups,fir_create(191,true));
            push(&mut downs,fir_create(191,false));
            for st in 0..5 {
                push(&mut ups,fir_create(127,true));
                push(&mut downs,fir_create(127,false));
            }
            let mut impulse: Array<F64,384>=zero<Array<F64,384>>();
            for n in 0..384 {
                let mut high: Array<F64,64>=zero<Array<F64,64>>();
                let mut value: F64=0.0;
                if n==0 {value=1.0;}
                let first: Stereo=fir_upsample(&mut ups[0],value);
                high[0]=first.left;high[1]=first.right;
                let mut count: USize=2;
                for stage in 0..depth {
                    let mut next: Array<F64,64>=zero<Array<F64,64>>();
                    for i in 0..count {
                        let a: Stereo=fir_upsample(&mut ups[stage+1],high[i]);
                        next[2*i]=a.left;
                        next[2*i+1]=a.right;
                    }
                    for i in 0..count*2 {high[i]=next[i];}
                    count=count*2;
                }
                let mut stage: USize=depth;
                while stage>0 {
                    stage=stage-1;
                    for i in 0..count/2 {
                        high[i]=fir_downsample(&mut downs[stage+1],high[2*i],high[2*i+1]);
                    }
                    count=count/2;
                }
                let output: F64=fir_downsample(&mut downs[0],high[0],high[1]);
                let index: USize=n+folded_compensation(depth);
                if index<384 {impulse[index]=output;}
            }
            let mut used: USize=384;
            while used>1 && abs(impulse[used-1])<1.0e-17 {used=used-1;}
            f.lengths[depth]=used;
            for k in 0..used {f.coefficients[depth*384+k]=impulse[used-1-k];}
        }
        return f;
    }
    fn folded_push(f: &mut Folded, l: F64, r: F64) -> Unit {
        f.history[f.index]=l;
        f.history[f.index+384]=l;
        f.history[f.index+768]=r;
        f.history[f.index+1152]=r;
        f.index=f.index+1;
        if f.index==384 {f.index=0;}
    }
    fn folded_eval(f: &Folded, depth: USize) -> Stereo {
        let n: USize=f.lengths[depth];
        let start: USize=f.index+384-n;
        let tapOffset: USize=depth*384;
        let l: F64=dsp_dot_f64(&f.coefficients,tapOffset,&f.history,start,n);
        let r: F64=dsp_dot_f64(&f.coefficients,tapOffset,&f.history,start+768,n);
        return Stereo(l,r);
    }

    fn if_model(dac: USize,pulse: USize) -> USize {
        if dac==0 {return pulse;}
        if dac==3 {return 2;}
        return 0;
    }
    fn tube_depth(e: &Engine) -> USize {
        if e.tubeCpuMode==2 && e.depth>2 {return 2;}
        if e.tubeCpuMode==1 && e.depth>3 {return 3;}
        return e.depth;
    }
    fn tube_fading(e: &Engine) -> Bool {
        return e.tubeFade<128 || e.pendingTubeMode!=e.tubeCpuMode;
    }
    fn tube_weight(e: &Engine, frame: USize) -> F64 {
        let mut n: USize=e.tubeFade+frame+1;
        if e.pendingTubeMode!=e.tubeCpuMode {n=e.tubeFade-frame-1;}
        let x: F64=cast<F64>(n)/128.0;
        return x*x*(3.0-2.0*x);
    }
    fn tube_advance(e: &mut Engine, frames: USize) -> Unit {
        if e.pendingTubeMode==e.tubeCpuMode {
            e.tubeFade=e.tubeFade+frames;
            return;
        }
        e.tubeFade=e.tubeFade-frames;
        if e.tubeFade>0 {return;}
        e.tubeCpuMode=e.pendingTubeMode;
        sync_tube_rate(e);
        // Keep the valve envelopes, but start the new LR4 clock without
        // transposed delay states left over from a different sample rate.
        for ch in 0..2 {
            for i in 0..8 {
                e.threeBand.channels[ch].filters[i].z1=0.0;
                e.threeBand.channels[ch].filters[i].z2=0.0;
            }
        }
    }
    fn channel_sample(e: &mut Engine, x: F64, ch: USize) -> F64 {
        // Fast 8x uses the block kernel even for single-frame host calls.
        let fastTubes: Bool=e.tubeCpuMode==1 && e.depth>=4;
        let mut high: Array<F64,64> = zero<Array<F64,64>>();
        let first: Stereo = fir_upsample(&mut e.up[ch], x);
        high[0] = first.left;
        high[1] = first.right;
        let mut count: USize = 2;
        for stage in 0..e.depth {
            let base: USize = 2 + stage * 2 + ch;
            let mut next: Array<F64,64> = zero<Array<F64,64>>();
            fir_upsample_block(&mut e.up[base],&high,&mut next,count);
            for i in 0..count * 2 { high[i] = next[i]; }
            count = count * 2;
            if fastTubes && count==16 && e.tubeActive {
                for i in 0..count {high[i]=apply_tube(e,high[i],ch);}
            }
        }
        let model: USize=if_model(e.dacMode,e.pulseMode);
        let character: F64=e.characterCurrent;
        let pulseColor: F64=e.pulseColorCurrent;
        for i in 0..count {
            let mut tubeInput: F64=high[i];
            if e.tubeActive && !fastTubes {tubeInput=apply_tube(e,tubeInput,ch);}
            let colored: F64=pulse_color(color_sample(tubeInput,character),pulseColor,model);
            if e.dacMode==0 {high[i]=pulse_process(&mut e.pulses[ch],colored);}
            else {high[i]=dac_process(&mut e.dacs[ch],colored,e.mismatch);}
        }
        let mut stage: USize = e.depth;
        while stage > 0 {
            stage = stage - 1;
            let base: USize = 2 + stage * 2 + ch;
            fir_downsample_block(&mut e.down[base],&mut high,count);
            count = count / 2;
        }
        return fir_downsample(&mut e.down[ch], high[0], high[1]);
    }

    // An eight-frame chunk advances the same independent channel states in
    // chronological order. Control values remain per original-rate frame.
    fn upsample_stages(e: &mut Engine, high: &mut Array<F64,512>, samples: USize, ch: USize, first: USize, end: USize) -> USize {
        let mut count: USize=samples;
        for stage in first..end {
            fir_upsample_chunk(&mut e.up[stage*2+ch],high,count,stage>=3 && e.tubeCpuMode==2 && e.tubeRouting==1);
            count=count*2;
        }
        return count;
    }
    fn channel_upsample_chunk(e: &mut Engine, front: &Array<FrontFrame,8>, high: &mut Array<F64,512>, frames: USize, ch: USize, stages: USize) -> USize {
        for i in 0..frames {
            high[i]=front[i].left;
            if ch==1 {high[i]=front[i].right;}
        }
        return upsample_stages(e,high,frames,ch,0,stages);
    }
    fn channel_nonlinear_chunk(e: &mut Engine, front: &Array<FrontFrame,8>, high: &mut Array<F64,512>, count: USize, frames: USize, ch: USize, applyTubes: Bool) -> Unit {
        let factor: USize=count/frames;
        let model: USize=if_model(e.dacMode,e.pulseMode);
        for f in 0..frames {
            let character: F64=front[f].character;
            let pulseColor: F64=front[f].pulse;
            let base: USize=f*factor;
            for i in base..base+factor {
                let mut tubeInput: F64=high[i];
                if applyTubes {tubeInput=apply_tube(e,tubeInput,ch);}
                let colored: F64=pulse_color(color_sample(tubeInput,character),pulseColor,model);
                if e.dacMode==0 {high[i]=pulse_process(&mut e.pulses[ch],colored);}
                else {high[i]=dac_process(&mut e.dacs[ch],colored,e.mismatch);}
            }
        }
    }
    fn channel_downsample_chunk(e: &mut Engine, high: &mut Array<F64,512>, output: &mut Array<F64,8>, samples: USize, frames: USize, ch: USize) -> Unit {
        let mut count: USize=samples;
        let mut stage: USize=e.depth+1;
        while stage>0 {
            stage=stage-1;
            let base: USize=stage*2+ch;
            fir_downsample_chunk(&mut e.down[base],high,count,stage>=3 && e.tubeCpuMode==2 && e.tubeRouting==1);
            count=count/2;
        }
        for i in 0..frames {output[i]=high[i];}
    }

    fn channel_chunk(e: &mut Engine, front: &Array<FrontFrame,8>, output: &mut Array<F64,8>, frames: USize, ch: USize) -> Unit {
        let mut high: Array<F64,512>=zero<Array<F64,512>>();
        let end: USize=e.depth+1;
        let mut stages: USize=end;
        if e.tubeActive {stages=tube_depth(e)+1;}
        let mut count: USize=channel_upsample_chunk(e,front,&mut high,frames,ch,stages);
        let fading: Bool=tube_fading(e) && e.tubeActive;
        if fading {
            let factor: USize=count/frames;
            for j in 0..frames {
                let w: F64=tube_weight(e,j);
                for i in j*factor..(j+1)*factor {
                    let dry: F64=high[i];
                    high[i]=dry+w*(apply_tube(e,dry,ch)-dry);
                }
            }
        } else if stages<end {
            for i in 0..count {high[i]=apply_tube(e,high[i],ch);}
        }
        if stages<end {count=upsample_stages(e,&mut high,count,ch,stages,end);}
        let applyTubes: Bool=e.tubeActive && stages==end && !fading;
        channel_nonlinear_chunk(e,front,&mut high,count,frames,ch,applyTubes);
        channel_downsample_chunk(e,&mut high,output,count,frames,ch);
    }

    // A stereo bank can follow moving crossovers while both filter clocks agree.
    fn can_batch_bands(e: &Engine) -> Bool {
        if !e.tubeActive || e.tubeRouting!=1 {return false;}
        if !e.threeBand.anyActive || e.depth<3 {return false;}
        let a: &BandChannel=&e.threeBand.channels[0];
        let b: &BandChannel=&e.threeBand.channels[1];
        return a.currentLower==b.currentLower && a.currentUpper==b.currentUpper &&
            a.coefficientCounter==b.coefficientCounter;
    }
    // Pack the two cascaded sections once per inner block. The bank primitive
    // uses SSE2 for two F64 channels, retaining z1/z2 in vector registers.
    fn band_pair_cascade(t: &mut ThreeBand, audio: &mut Array<F64,1024>, start: USize, frames: USize, first: USize) -> Unit {
        let mut state: Array<F64,8>=zero<Array<F64,8>>();
        let mut coeff: Array<F64,10>=zero<Array<F64,10>>();
        for i in 0..2 {
            let f: USize=first+i;
            let b: &Biquad=&t.channels[0].filters[f];
            coeff[i*5]=b.b0;coeff[i*5+1]=b.b1;coeff[i*5+2]=b.b2;coeff[i*5+3]=b.a1;coeff[i*5+4]=b.a2;
            for ch in 0..2 {
                state[i*4+ch]=t.channels[ch].filters[f].z1;
                state[i*4+ch+2]=t.channels[ch].filters[f].z2;
            }
        }
        let mut block: MutSlice<F64>=mut_slice(audio,start*2,frames*2);
        dsp_biquad_bank_f64(&mut block,&mut state,&coeff,frames,2,2,false);
        for i in 0..2 {
            let f: USize=first+i;
            for ch in 0..2 {
                // Squaring a decaying crossover tail in the next stage can underflow long before the filter itself.
                if abs(state[i*4+ch])<1.0e-140 && abs(state[i*4+ch+2])<1.0e-140 {
                    state[i*4+ch]=0.0;state[i*4+ch+2]=0.0;
                }
                t.channels[ch].filters[f].z1=state[i*4+ch];
                t.channels[ch].filters[f].z2=state[i*4+ch+2];
            }
        }
    }
    fn band_fade_in(e: &mut Engine, dry: &Array<F64,1024>, wet: &mut Array<F64,512>, count: USize, ch: USize) -> Unit {
        let mut weight: F64=e.tubeRouteBlend[ch];
        for i in 0..count {
            weight=min_f(weight+e.tubeRouteStep,0.0,1.0);
            if weight==1.0 {break;}
            let one: F64=tube_process(&mut e.tube,dry[2*i+ch],ch);
            wet[i]=one+weight*(wet[i]-one);
        }
        e.tubeRouteBlend[ch]=weight;
    }
    fn channel_pair_chunk(e: &mut Engine, front: &Array<FrontFrame,8>, wetL: &mut Array<F64,8>, wetR: &mut Array<F64,8>, frames: USize) -> Unit {
        let mut left: Array<F64,512>=zero<Array<F64,512>>();
        let mut right: Array<F64,512>=zero<Array<F64,512>>();
        // Complete the remaining FIR stages after the valve bank, before the DAC.
        let end: USize=e.depth+1;
        let stages: USize=tube_depth(e)+1;
        let mut count: USize=channel_upsample_chunk(e,front,&mut left,frames,0,stages);
        let mut other: USize=channel_upsample_chunk(e,front,&mut right,frames,1,stages);
        let mut valid: Bool=count==other;
        for i in 0..count {
            if !is_finite(left[i]) || !is_finite(right[i]) {valid=false;}
        }
        if valid {
            let mut low: Array<F64,1024>=zero<Array<F64,1024>>();
            let mut mid: Array<F64,1024>=zero<Array<F64,1024>>();
            let mut high: Array<F64,1024>=zero<Array<F64,1024>>();
            for i in 0..count {
                low[2*i]=left[i];low[2*i+1]=right[i];
                mid[2*i]=left[i];mid[2*i+1]=right[i];
            }
            // Update coefficients before exactly the same samples as band_process,
            // even when a host splits an automation gesture between two blocks.
            let mut start: USize=0;
            let mut until: USize=cast<USize>(e.threeBand.channels[0].coefficientCounter);
            while start<count {
                let mut span: USize=count-start;
                if e.threeBand.channels[0].currentLower!=e.threeBand.targetLower ||
                   e.threeBand.channels[0].currentUpper!=e.threeBand.targetUpper {
                    if until==0 {
                        band_smooth(&mut e.threeBand,0);
                        band_smooth(&mut e.threeBand,1);
                        until=64;
                    }
                    if span>until {span=until;}
                }
                band_pair_cascade(&mut e.threeBand,&mut low,start,span,0);
                band_pair_cascade(&mut e.threeBand,&mut mid,start,span,2);
                for i in start*2..(start+span)*2 {high[i]=mid[i];}
                band_pair_cascade(&mut e.threeBand,&mut mid,start,span,4);
                band_pair_cascade(&mut e.threeBand,&mut high,start,span,6);
                until=(until+64-span%64)%64;
                start=start+span;
            }
            for ch in 0..2 {e.threeBand.channels[ch].coefficientCounter=cast<I32>(until);}
            // Retain the unprocessed signal only during a routing or rate fade.
            let fading: Bool=e.tubeRouteBlend[0]<1.0 || e.tubeRouteBlend[1]<1.0;
            let rateFade: Bool=tube_fading(e);
            let mut dry: Array<F64,1024>=zero<Array<F64,1024>>();
            if fading || rateFade {
                for i in 0..count {dry[2*i]=left[i];dry[2*i+1]=right[i];}
            }
            band_tube_chunk(&mut e.threeBand.stages[0],&low,&mut left,&mut right,count);
            band_tube_chunk(&mut e.threeBand.stages[1],&mid,&mut left,&mut right,count);
            band_tube_chunk(&mut e.threeBand.stages[2],&high,&mut left,&mut right,count);
            for i in 0..count {
                let yl: F64=left[i];
                let yr: F64=right[i];
                left[i]=0.0;right[i]=0.0;
                if is_finite(yl) {left[i]=min_f(yl,-32.0,32.0);}
                if is_finite(yr) {right[i]=min_f(yr,-32.0,32.0);}
            }
            if fading {
                band_fade_in(e,&dry,&mut left,count,0);
                band_fade_in(e,&dry,&mut right,count,1);
            }
            if rateFade {
                let factor: USize=count/frames;
                for j in 0..frames {
                    let w: F64=tube_weight(e,j);
                    for i in j*factor..(j+1)*factor {
                        left[i]=dry[2*i]+w*(left[i]-dry[2*i]);
                        right[i]=dry[2*i+1]+w*(right[i]-dry[2*i+1]);
                    }
                }
            }
        } else {
            for i in 0..count {left[i]=apply_tube(e,left[i],0);}
            for i in 0..other {right[i]=apply_tube(e,right[i],1);}
        }
        if stages<end {
            count=upsample_stages(e,&mut left,count,0,stages,end);
            other=upsample_stages(e,&mut right,other,1,stages,end);
        }
        if e.dacMode==3 && count==other {
            let amount: F64=e.mismatch;
            dac_pair_chunk(&mut e.dacs,front,&mut left,&mut right,count,frames,amount);
        } else {
            channel_nonlinear_chunk(e,front,&mut left,count,frames,0,false);
            channel_nonlinear_chunk(e,front,&mut right,other,frames,1,false);
        }
        channel_downsample_chunk(e,&mut left,wetL,count,frames,0);
        channel_downsample_chunk(e,&mut right,wetR,other,frames,1);
    }

    fn biquad_create(sr: F64) -> Biquad {
        if sr < 88000.0 { return Biquad(1.0,0.0,0.0,0.0,0.0,0.0,0.0); }
        let w: F64 = 2.0 * pi() * 40000.0 / sr;
        let cs: F64 = cos(w);
        let alpha: F64 = sin(w) / sqrt(2.0);
        let a0: F64 = 1.0 + alpha;
        return Biquad(((1.0 - cs) * 0.5) / a0, (1.0-cs)/a0,
                       ((1.0-cs)*0.5)/a0,(-2.0*cs)/a0,(1.0-alpha)/a0,0.0,0.0);
    }
    fn biquad_process(b: &mut Biquad, x: F64) -> F64 {
        let y: F64 = b.b0 * x + b.z1;
        b.z1 = b.b1 * x - b.a1 * y + b.z2;
        b.z2 = b.b2 * x - b.a2 * y;
        if abs(b.z1)<1.0e-140 && abs(b.z2)<1.0e-140 {
            b.z1=0.0;b.z2=0.0;
        }
        return y;
    }
    fn allpass_create() -> Allpass { return Allpass(0.0,0.0); }
    fn ap_coeff(hz: F64, rate: F64) -> F64 {
        let angle: F64 = pi() * min_f(hz,0.0,rate*0.35) / rate;
        let tangent: F64 = sin(angle) / cos(angle);
        return (tangent - 1.0) / (tangent + 1.0);
    }
    fn creative_create(sr: F64) -> Creative {
        let rate: F64 = min_f(sr,8000.0,384000.0);
        return Creative(zero<Array<F64,3>>(),zero<Array<F64,2>>(),zero<Array<F64,2>>(),zero<Array<F64,2>>(),
            array<Array<Allpass,4>>(allpass_create(),allpass_create(),allpass_create(),allpass_create()),
            1.0-exp(-1.0/(0.020*rate)), 1.0-exp(-2.0*pi()*1750.0/rate),
            1.0-exp(-2.0*pi()*3200.0/rate), 1.0-exp(-2.0*pi()*7200.0/rate),
            ap_coeff(900.0,rate),ap_coeff(3200.0,rate));
    }
    fn allpass_process(s: &mut Allpass,x: F64,a: F64) -> F64 {
        let y: F64 = a*x + s.input-a*s.output;
        s.input=x;
        s.output=y;
        return y;
    }
    fn creative_channel(c: &mut Creative,x: F64,ch: USize,phaseMode: U32,filterMode: U32) -> F64 {
        c.focusState[ch] = c.focusState[ch]+c.focusPole*(x-c.focusState[ch]);
        c.warmState[ch] = c.warmState[ch]+c.warmPole*(x-c.warmState[ch]);
        c.hfState[ch] = c.hfState[ch]+c.hfPole*(x-c.hfState[ch]);
        let mut y: F64 = x+(0.95*c.amounts[0])*(x-c.focusState[ch]);
        let ap1: F64 = allpass_process(&mut c.allpass[ch],y,c.ap0);
        let ap2: F64 = allpass_process(&mut c.allpass[2+ch],ap1,c.ap1);
        if phaseMode == U32(1) { y = y+(0.43*c.amounts[1])*(ap2-y); }
        else if phaseMode == U32(2) { y = y+(0.30*c.amounts[1])*(ap1-y); }
        if filterMode != U32(0) {
            let mut low: F64 = c.hfState[ch];
            if filterMode >= U32(2) {low = c.warmState[ch];}
            let mut depth: F64 = 0.72;
            if filterMode == U32(2) {depth=0.78;}
            if filterMode == U32(3) {depth=0.90;}
            y = y+(depth*c.amounts[2])*(low-x);
        }
        return y;
    }
    fn round_away(x: F64) -> F64 {
        if x >= 0.0 {return floor(x+0.5);}
        return ceil(x-0.5);
    }
    fn next_rand(state: &mut U32) -> F64 {
        let mut r: U32 = *state;
        r = r ^ (r << 13);
        r = r ^ (r >> 17);
        r = r ^ (r << 5);
        *state = r;
        return cast<F64>(r) * (1.0/4294967296.0);
    }
    fn pulse_create(mode: USize,channel: USize) -> Pulse {
        let mut p: Pulse = Pulse(zero<Array<F64,12>>(),zero<Array<F64,11>>(),zero<Array<F64,110>>(),zero<Array<F64,100>>(),
            0,0,0,U32(0),U32(0),0.0);
        if mode == 1 {p.order=5;p.elements=4;}
        if mode == 2 {p.order=11;p.elements=10;}
        p.ntf[0]=1.0;
        for i in 0..p.order {
            let mut k: USize = i+1;
            while k > 0 {
                p.ntf[k] = p.ntf[k]-0.30*p.ntf[k-1];
                k = k-1;
            }
        }
        p.seed = wrapping_add(U32(0x9E3779B9),wrapping_mul(cast<U32>(channel),U32(0x85EBCA6B)));
        p.rng = p.seed;
        if p.elements != 0 {
            for origin in 0..p.elements {
                p.prefixes[origin*11]=0.0;
                for i in 0..p.elements {
                    let cell: USize = (origin+i)%p.elements;
                    let centered: F64 = (2.0*cast<F64>(cell)-cast<F64>(p.elements)+1.0)/cast<F64>(p.elements);
                    let gain: F64 = 1.0+0.000001*centered;
                    p.gains[origin*10+i]=gain;
                    p.prefixes[origin*11+i+1]=p.prefixes[origin*11+i]+gain;
                }
            }
            p.totalGain=p.prefixes[p.elements];
        }
        return p;
    }
    fn pulse_reset(p: &mut Pulse) -> Unit {
        for i in 0..11 {p.errors[i]=0.0;}
        p.position=0;p.rng=p.seed;
    }
    fn noise_feedback(ntf: &Array<F64,12>, errors: &Array<F64,11>, order: USize) -> F64 {
        let mut value: F64=0.0;
        if order==5 || order==11 {
            value=value-ntf[1]*errors[0];
            value=value-ntf[2]*errors[1];
            value=value-ntf[3]*errors[2];
            value=value-ntf[4]*errors[3];
            value=value-ntf[5]*errors[4];
            if order==11 {
                value=value-ntf[6]*errors[5];
                value=value-ntf[7]*errors[6];
                value=value-ntf[8]*errors[7];
                value=value-ntf[9]*errors[8];
                value=value-ntf[10]*errors[9];
                value=value-ntf[11]*errors[10];
            }
        } else {
            for k in 1..order+1 {value=value-ntf[k]*errors[k-1];}
        }
        return value;
    }
    fn noise_shift(errors: &mut Array<F64,11>, order: USize, err: F64) -> Unit {
        if order==5 || order==11 {
            if order==11 {
                errors[10]=errors[9];
                errors[9]=errors[8];
                errors[8]=errors[7];
                errors[7]=errors[6];
                errors[6]=errors[5];
                errors[5]=errors[4];
            }
            errors[4]=errors[3];
            errors[3]=errors[2];
            errors[2]=errors[1];
            errors[1]=errors[0];
        } else {
            let mut k: USize=order;
            while k>1 {k=k-1;errors[k]=errors[k-1];}
        }
        if order>0 {errors[0]=err;}
    }
    fn pulse_process(p: &mut Pulse, signal: F64) -> F64 {
        if p.order == 0 || !is_finite(signal) {return signal;}
        if abs(signal)>7.5 {pulse_reset(p);return signal;}
        let feedback: F64=noise_feedback(&p.ntf,&p.errors,p.order);
        let input: F64 = signal+feedback;
        let step: F64 = 1.0/1048576.0;
        let tpdf: F64 = (next_rand(&mut p.rng)-next_rand(&mut p.rng))*step;
        let q: F64 = round_away((input+tpdf)/step)*step;
        let err: F64 = q-input;
        let order: USize=p.order;
        noise_shift(&mut p.errors,order,err);
        if q <= -1.0 || q >= 1.0 {return q;}
        let duty: F64 = (q+1.0)*(0.5*cast<F64>(p.elements));
        let integral: F64 = trunc(duty);
        let full: USize = dsp_small_index(integral);
        let fraction: F64 = duty-integral;
        let base: USize = p.position;
        let sum: F64 = p.prefixes[base*11+full]+fraction*p.gains[base*10+full];
        p.position=(p.position+1)%p.elements;
        return 2.0*sum/p.totalGain-1.0;
    }
    fn dac_create(mode: USize,channel: USize) -> Dac {
        let mut d: Dac = Dac(zero<Array<F64,12>>(),zero<Array<F64,11>>(),zero<Array<F64,110>>(),zero<Array<F64,100>>(),
            0,mode,0,U32(0),U32(0));
        if mode == 2 {d.order=5;}
        if mode == 3 {d.order=11;}
        d.seed = U32(0xA341316C) ^ wrapping_mul(U32(0x9E3779B9),wrapping_add(cast<U32>(channel),U32(1)));
        d.rng=d.seed;
        d.ntf[0]=1.0;
        let mut a: F64=0.30;
        if mode == 2 {a=0.48;}
        for i in 0..d.order {
            let mut k: USize=i+1;
            while k>0 {d.ntf[k]=d.ntf[k]-a*d.ntf[k-1];k=k-1;}
        }
        for origin in 0..10 {
            d.prefixes[origin*11]=0.0;
            for i in 0..10 {
                let cell: USize=(origin+i)%10;
                let centered: F64=(2.0*cast<F64>(cell)+1.0-10.0)/10.0;
                d.gains[origin*10+i]=centered;
                d.prefixes[origin*11+i+1]=d.prefixes[origin*11+i]+centered;
            }
        }
        return d;
    }
    fn dac_reset(d: &mut Dac) -> Unit {
        for i in 0..11 {d.errors[i]=0.0;}
        d.rotation=0;d.rng=d.seed;
    }
    fn dac_shaped(d: &mut Dac,signal: F64,quantum: F64) -> F64 {
        let correction: F64=noise_feedback(&d.ntf,&d.errors,d.order);
        let order: USize=d.order;
        return dac_quantize(d,signal+correction,quantum,order);
    }
    fn dac_quantize(d: &mut Dac, input: F64, quantum: F64, order: USize) -> F64 {
        let dither: F64=(next_rand(&mut d.rng)-next_rand(&mut d.rng))*quantum;
        let q: F64=round_away((input+dither)/quantum)*quantum-dither;
        let err: F64=q-input;
        noise_shift(&mut d.errors,order,err);
        return q;
    }
    fn dac_process(d: &mut Dac,signal: F64,amount: F64) -> F64 {
        if !is_finite(signal) {dac_reset(d);return 0.0;}
        if d.mode==0 {return signal;}
        if abs(signal)>4.0 {dac_reset(d);return signal;}
        if d.mode==1 {
            let quantum: F64=1.0/262144.0;
            let dither: F64=(next_rand(&mut d.rng)-next_rand(&mut d.rng))*quantum;
            let q: F64=round_away((signal+dither)/quantum)*quantum-dither;
            return q+amount*2.0e-5*q*(q*q-0.25);
        }
        let q: F64=dac_shaped(d,signal,1.0/1048576.0);
        if d.mode==2 {return q;}
        return dac_array(d,q,amount);
    }
    fn dac_array(d: &mut Dac, q: F64, amount: F64) -> F64 {
        if q<=-1.0 || q>=1.0 {return q;}
        let duty: F64=(q+1.0)*5.0;
        let mut integral: F64=trunc(duty);
        if integral>9.0 {integral=9.0;}
        let full: USize=dsp_small_index(integral);
        let fraction: F64=duty-integral;
        let origin: USize=d.rotation;
        let gainError: F64=d.prefixes[origin*11+full]+fraction*d.gains[origin*10+full];
        d.rotation=(d.rotation+1)%10;
        return q+amount*2.0e-5*(2.0/10.0)*gainError;
    }
    // Interleave the two independent 11th-order feedback chains, keeping
    // both error histories, random streams and element rotations separate.
    fn dac_pair_chunk(d: &mut Array<Dac,2>, front: &Array<FrontFrame,8>, left: &mut Array<F64,512>, right: &mut Array<F64,512>, count: USize, frames: USize, amount: F64) -> Unit {
        let factor: USize=count/frames;
        let quantum: F64=1.0/1048576.0;
        for f in 0..frames {
            let character: F64=front[f].character;
            let pulseColor: F64=front[f].pulse;
            let base: USize=f*factor;
            for i in base..base+factor {
                let l: F64=pulse_color(color_sample(left[i],character),pulseColor,2);
                let r: F64=pulse_color(color_sample(right[i],character),pulseColor,2);
                if is_finite(l) && is_finite(r) && abs(l)<=4.0 && abs(r)<=4.0 {
                    let mut a: F64=0.0;
                    let mut b: F64=0.0;
                    for k in 0..11 {
                        a=a-d[0].ntf[k+1]*d[0].errors[k];
                        b=b-d[1].ntf[k+1]*d[1].errors[k];
                    }
                    let ql: F64=dac_quantize(&mut d[0],l+a,quantum,11);
                    let qr: F64=dac_quantize(&mut d[1],r+b,quantum,11);
                    left[i]=dac_array(&mut d[0],ql,amount);
                    right[i]=dac_array(&mut d[1],qr,amount);
                } else {
                    left[i]=dac_process(&mut d[0],l,amount);
                    right[i]=dac_process(&mut d[1],r,amount);
                }
            }
        }
    }
    fn color_sample(x: F64,amount: F64) -> F64 {
        let drive: F64=0.6*amount;
        if drive<=1.0e-8 || abs(x)<1.0e-90 {return x;}
        let z: F64=drive*x;
        if abs(z)>2.0 {
            if z>20.0 {return 1.0/drive;}
            if z< -20.0 {return -1.0/drive;}
            return (exp(2.0*z)-1.0)/(exp(2.0*z)+1.0)/drive;
        }
        let z2: F64=z*z;
        let num: F64=135135.0+z2*(17325.0+z2*(378.0+z2));
        let den: F64=135135.0+z2*(62370.0+z2*(3150.0+28.0*z2));
        return z*num/(den*drive);
    }
    fn pulse_color(x: F64,strength: F64,model: USize) -> F64 {
        if model==0 || strength<=0.0 || abs(x)<1.0e-90 {return x;}
        let s: F64=min_f(strength,0.0,1.0);
        let bounded: F64=min_f(x,-2.0,2.0);
        let sq: F64=bounded*bounded;
        let mut extra: F64=0.08*sq-0.30*sq*bounded;
        if model==1 {extra=0.21*sq-0.15*sq*bounded;}
        return x+s*extra;
    }
    fn create_engine(sr: F64, depth: USize, pulseMode: USize, dacMode: USize, mismatch: F64) -> Engine {
        let rate: F64 = min_f(sr, 8000.0, 384000.0);
        let mut ups: Buffer<Fir> = buffer<Fir>(0);
        let mut downs: Buffer<Fir> = buffer<Fir>(0);
        for c in 0..2 { push(&mut ups, fir_create(191,true));push(&mut downs,fir_create(191,false)); }
        for s in 0..5 {
            for c in 0..2 { push(&mut ups, fir_create(127,true));push(&mut downs,fir_create(127,false)); }
        }
        let mut samples: USize = cast<USize>(floor(rate * 0.00015 + 0.5));
        if samples < 1 { samples = 1; }
        if samples > 63 { samples = 63; }
        let smooth: F64 = 1.0-exp(-1.0 / (0.020 * rate));
        let cross: F64 = 1.0-exp(-2.0*pi()*700.0 / rate);
        let warm: F64 = 1.0-exp(-2.0*pi()*7500.0 / rate);
        let tubeRate: F64=rate*cast<F64>(2 << depth);
        let curves: Buffer<F64>=tube_prepare_curves();
        let bands: ThreeBand=band_create(tubeRate,&curves);
        return Engine(move ups,move downs,
            zero<Array<F64,157>>(),zero<Array<F64,157>>(),
            zero<Array<F64,63>>(),zero<Array<F64,63>>(),
            zero<Array<F64,64>>(),zero<Array<F64,64>>(),
            0,0,0,0.0,0.0,cross,samples,
            0.0,1.0,1.0,smooth,
            0.0,0.0,warm,0.0,0.0,rate>=88000.0,
            biquad_create(rate),biquad_create(rate),creative_create(rate),
            array<Array<Pulse,2>>(pulse_create(pulseMode,0),pulse_create(pulseMode,1)),
            array<Array<Dac,2>>(dac_create(dacMode,0),dac_create(dacMode,1)),
            pulseMode,dacMode,mismatch,0.0,0.0,depth,rate,output_prepare(rate),
            tube_create(tubeRate,move curves),false,
            move bands,0,zero<Array<F64,2>>(),1.0/(0.025*rate*cast<F64>(2 << depth)),
            depth,pulseMode,dacMode,0,false,
            folded_prepare(),false,false,0,0,true,0.0,depth,depth,128,0,0,128);
    }
    export fn live_latency_final() -> U32 {return U32(173);}
    export fn live_latency() -> U32 guarantees(NoAlloc,NoBlocking,NoIO,NoUnwind,BoundedWork,ThreadSafe) {return U32(157);}
    export fn live_create(rate: F64, depth: U32) -> OpaqueHandle {
        if !is_finite(rate) || rate <= 0.0 || depth > U32(5) { return handle(null<U8>()); }
        return live_create_ex(rate,depth,U32(0),U32(0),F32(0.25));
    }
    export fn live_create_ex(rate: F64, depth: U32, pulseMode: U32, dacMode: U32, mismatch: F32) -> OpaqueHandle {
        if !is_finite(rate) || rate<=0.0 || depth>U32(5) || pulseMode>U32(2) || dacMode>U32(3) || !is_finite(cast<F64>(mismatch)) {return handle(null<U8>());}
        let owner: Box<Engine> = box<Engine>(create_engine(rate,cast<USize>(depth),cast<USize>(pulseMode),cast<USize>(dacMode),min_f(cast<F64>(mismatch),0.0,1.0)));
        return handle(into_raw(move owner));
    }
    export unsafe fn live_destroy(h: OpaqueHandle) -> Unit {
        let owner: Box<Engine> = from_raw(handle_ptr<Engine>(h));
    }
    export unsafe fn live_reset(h: OpaqueHandle) -> Unit {
        let e: Ptr<Engine> = handle_ptr<Engine>(h);
        for i in 0..len(&(*e).up) { fir_reset(&mut (*e).up[i]); fir_reset(&mut (*e).down[i]); }
        for i in 0..157 { (*e).dryL[i] = 0.0; (*e).dryR[i] = 0.0; }
        for i in 0..63 { (*e).alignedL[i] = 0.0; (*e).alignedR[i] = 0.0; }
        for i in 0..64 { (*e).delayL[i] = 0.0; (*e).delayR[i] = 0.0; }
        (*e).dryIndex = 0;
        (*e).alignIndex = 0;
        (*e).crossIndex = 0;
        (*e).crossLowL = 0.0;
        (*e).crossLowR = 0.0;
        (*e).warmLowL = 0.0;
        (*e).warmLowR = 0.0;
        (*e).warmMix = 0.0;
        (*e).hfMix = 0.0;
        (*e).hfL.z1 = 0.0; (*e).hfL.z2 = 0.0;
        (*e).hfR.z1 = 0.0; (*e).hfR.z2 = 0.0;
        for i in 0..3 { (*e).creative.amounts[i] = 0.0; }
        for i in 0..2 {
            (*e).creative.focusState[i]=0.0;
            (*e).creative.warmState[i]=0.0;
            (*e).creative.hfState[i]=0.0;
        }
        for i in 0..4 {
            (*e).creative.allpass[i].input=0.0;
            (*e).creative.allpass[i].output=0.0;
        }
        pulse_reset(&mut (*e).pulses[0]);pulse_reset(&mut (*e).pulses[1]);
        dac_reset(&mut (*e).dacs[0]);dac_reset(&mut (*e).dacs[1]);
        output_reset(&mut (*e).output);
        (*e).tubeCpuMode=(*e).pendingTubeMode;
        (*e).tubeFade=128;
        sync_tube_rate(&mut *e);
        tube_reset(&mut (*e).tube);
        band_reset(&mut (*e).threeBand);
        (*e).tubeRouteBlend[0]=cast<F64>((*e).tubeRouting);
        (*e).tubeRouteBlend[1]=cast<F64>((*e).tubeRouting);
        (*e).pendingDepth=(*e).depth;
        (*e).pendingPulse=(*e).pulseMode;
        (*e).pendingDac=(*e).dacMode;
        (*e).transitionCounter=0;(*e).transitioning=false;
        folded_reset(&mut (*e).folded);
        (*e).foldedHistoryActive=false;
        (*e).foldedPriming=0;
        (*e).legacyRunning=true;
        (*e).legacyPriming=0;
        (*e).fastWeight=0.0;
    }
    export unsafe fn live_process(h: OpaqueHandle, left: Ptr<F32>, right: Ptr<F32>, frames: USize,
                                   crossfeed: F32, mix: F32, gainDb: F32, filterMode: U32) -> U32 {
        return live_process_ex(h,left,right,frames,crossfeed,mix,gainDb,filterMode,0,0.0,0.0,0.0);
    }
    export unsafe fn live_process_ex(h: OpaqueHandle, left: Ptr<F32>, right: Ptr<F32>, frames: USize,
                                   crossfeed: F32, mix: F32, gainDb: F32, filterMode: U32,
                                   phaseMode: U32, focus: F32, phase: F32, tone: F32) -> U32 {
        return live_process_full(h,left,right,frames,crossfeed,mix,gainDb,filterMode,phaseMode,focus,phase,tone,0.0,0.0);
    }
    fn sync_tube_rate(e: &mut Engine) -> Unit {
        let depth: USize=tube_depth(e);
        let rate: F64=e.sampleRate*cast<F64>(2 << depth);
        tube_set_rate(&mut e.tube,rate);
        if e.threeBand.rate!=min_f(rate,16000.0,6144000.0) {
            let newRate: F64=min_f(rate,16000.0,6144000.0);
            for ch in 0..2 {
                e.threeBand.releaseFrames[ch]=cast<USize>(floor(cast<F64>(e.threeBand.releaseFrames[ch])*newRate/e.threeBand.rate+0.5));
            }
        }
        band_set_rate(&mut e.threeBand,rate);
        e.tubeRouteStep=1.0/(0.025*rate);
    }
    export unsafe fn live_tube_cpu_mode(h: OpaqueHandle, mode: U32) -> U32 {
        if mode>U32(2) {return U32(0);}
        let e: Ptr<Engine>=handle_ptr<Engine>(h);
        let requested: USize=cast<USize>(mode);
        (*e).pendingTubeMode=requested;
        // A running 8x change moves the nonlinear stage across FIR histories.
        // Prepare the new clock at zero valve contribution. Initial setup and
        // the two legacy modes keep their immediate configuration semantics.
        if (*e).tubeFade==0 {
            (*e).tubeCpuMode=requested;
            sync_tube_rate(&mut *e);
        } else if (*e).depth<=2 || !(*e).tubeActive || (*e).legacyPriming==0 ||
           (requested!=2 && (*e).tubeCpuMode!=2 && (*e).tubeFade==128) {
            (*e).tubeCpuMode=requested;
            (*e).tubeFade=128;
            sync_tube_rate(&mut *e);
        }
        return U32(1);
    }
    export unsafe fn live_fast_mode(h: OpaqueHandle, enabled: Bool) -> U32 {
        let e: Ptr<Engine>=handle_ptr<Engine>(h);
        (*e).fastEnabled=enabled;
        return U32(1);
    }
    export unsafe fn live_request_mode(h: OpaqueHandle, depth: U32, pulseMode: U32, dacMode: U32, mismatch: F32) -> U32 {
        if depth>U32(5) || pulseMode>U32(2) || dacMode>U32(3) || !is_finite(cast<F64>(mismatch)) {return U32(0);}
        let e: Ptr<Engine>=handle_ptr<Engine>(h);
        (*e).mismatch=min_f(cast<F64>(mismatch),0.0,1.0);
        (*e).pendingDepth=cast<USize>(depth);
        (*e).pendingPulse=cast<USize>(pulseMode);
        (*e).pendingDac=cast<USize>(dacMode);
        if !(*e).transitioning && ((*e).pendingDepth!=(*e).depth ||
            (*e).pendingPulse!=(*e).pulseMode || (*e).pendingDac!=(*e).dacMode) {
            (*e).transitionCounter=0;
            (*e).transitioning=true;
        }
        return U32(1);
    }
    export unsafe fn live_process_full(h: OpaqueHandle, left: Ptr<F32>, right: Ptr<F32>, frames: USize,
                                   crossfeed: F32, mix: F32, gainDb: F32, filterMode: U32,
                                   phaseMode: U32, focus: F32, phase: F32, tone: F32,
                                   character: F32, pulseIntensity: F32) -> U32 guarantees(NoAlloc, NoBlocking, NoIO) {
        let e: Ptr<Engine> = handle_ptr<Engine>(h);
        let mut lbuf: ForeignBuffer<F32> = foreign(left, frames);
        let mut rbuf: ForeignBuffer<F32> = foreign(right, frames);
        let xTarget: F64 = min_f(cast<F64>(crossfeed),0.0,1.0);
        let mTarget: F64 = min_f(cast<F64>(mix),0.0,1.0);
        let gainTarget: F64 = exp(log(10.0)*min_f(cast<F64>(gainDb),-24.0,12.0)/20.0);
        let characterTarget: F64 = min_f(cast<F64>(character),0.0,1.0);
        let pulseTarget: F64 = min_f(cast<F64>(pulseIntensity),0.0,1.0);
        let focusTarget: F64 = min_f(cast<F64>(focus),0.0,1.0);
        let phaseTarget: F64 = min_f(cast<F64>(phase),0.0,1.0);
        let toneTarget: F64 = min_f(cast<F64>(tone),0.0,1.0);
        let mut m: U32 = filterMode;
        if m > U32(3) {m = U32(3);}
        let mut warmTarget: F64 = 0.0;
        if m >= U32(2) { warmTarget = 1.0; }
        let mut hfTarget: F64 = 0.0;
        if m == U32(1) || m == U32(3) { hfTarget = 1.0; }
        (*e).tubeActive=tube_active(&*e);
        let wantFast: Bool=(*e).fastEnabled && (*e).pulseMode==0 && (*e).dacMode==0 &&
            character==F32(0.0) && !(*e).tubeActive && !(*e).transitioning;
        if wantFast && !(*e).foldedHistoryActive {
            folded_reset(&mut (*e).folded);
            (*e).foldedHistoryActive=true;
            (*e).foldedPriming=0;
            (*e).foldedDepth=(*e).depth;
            (*e).previousFoldedDepth=(*e).depth;
            (*e).foldedFade=128;
        }
        if !wantFast && !(*e).legacyRunning {
            for j in 0..len(&(*e).up) {fir_reset(&mut (*e).up[j]);fir_reset(&mut (*e).down[j]);}
            for alignReset in 0..63 {(*e).alignedL[alignReset]=0.0;(*e).alignedR[alignReset]=0.0;}
            (*e).alignIndex=0;
            (*e).legacyRunning=true;
            (*e).legacyPriming=0;
        }
        let mut offset: USize=0;
        while offset<frames {
            let mut batch: USize=1;
            if !wantFast && !(*e).foldedHistoryActive && (*e).legacyRunning && (*e).depth>=3 {
                batch=frames-offset;
                if batch>8 {batch=8;}
                if (*e).transitioning {
                    let remaining: USize=128-(*e).transitionCounter%128;
                    if batch>remaining {batch=remaining;}
                }
            }
            let rateFade: Bool=tube_fading(&*e);
            if rateFade {
                let mut span: USize=128-(*e).tubeFade;
                if (*e).pendingTubeMode!=(*e).tubeCpuMode {span=(*e).tubeFade;}
                if batch>span {batch=span;}
            }
            if (*e).tubeActive {
                tube_flush_tails(&mut (*e).tube);
                for band in 0..3 {tube_flush_tails(&mut (*e).threeBand.stages[band]);}
            }
            (*e).crossCurrent=flush_tail((*e).crossCurrent);
            (*e).pulseColorCurrent=flush_tail((*e).pulseColorCurrent);
            (*e).characterCurrent=flush_tail((*e).characterCurrent);
            let mut front: Array<FrontFrame,8>=zero<Array<FrontFrame,8>>();
            for j in 0..batch {
                let i: USize=offset+j;
                let mut l: F64 = cast<F64>(lbuf[i]);
                let mut r: F64 = cast<F64>(rbuf[i]);
                if !is_finite(l) { l=0.0; }
                if !is_finite(r) { r=0.0; }
                let inputL: F64 = l;
                let inputR: F64 = r;
                (*e).crossCurrent = (*e).crossCurrent + (xTarget - (*e).crossCurrent) * (*e).controlAlpha;
                (*e).mixCurrent = (*e).mixCurrent + (mTarget - (*e).mixCurrent) * (*e).controlAlpha;
                (*e).gainCurrent = (*e).gainCurrent + (gainTarget - (*e).gainCurrent) * (*e).controlAlpha;
                (*e).characterCurrent=(*e).characterCurrent+(characterTarget-(*e).characterCurrent)*(*e).controlAlpha;
                (*e).pulseColorCurrent=(*e).pulseColorCurrent+(pulseTarget-(*e).pulseColorCurrent)*(*e).controlAlpha;
                (*e).crossLowL = (*e).crossLowL + (*e).crossAlpha * (l - (*e).crossLowL);
                (*e).crossLowR = (*e).crossLowR + (*e).crossAlpha * (r - (*e).crossLowR);
                // Keep the crossfeed tail out of subnormal arithmetic in the oversampled path.
                if abs((*e).crossLowL)<1.0e-150 { (*e).crossLowL=0.0; }
                if abs((*e).crossLowR)<1.0e-150 { (*e).crossLowR=0.0; }
                let read: USize = ((*e).crossIndex + 64 - (*e).crossSamples) % 64;
                let a: F64 = (*e).delayL[read];
                let b: F64 = (*e).delayR[read];
                (*e).delayL[(*e).crossIndex] = (*e).crossLowL;
                (*e).delayR[(*e).crossIndex] = (*e).crossLowR;
                (*e).crossIndex = ((*e).crossIndex + 1) % 64;
                let feed: F64 = 0.28 * (*e).crossCurrent;
                let norm: F64 = 1.0 / (1.0 + feed);
                l = (l + feed*b) * norm;
                r = (r + feed*a) * norm;
                front[j]=FrontFrame(inputL,inputR,l,r,(*e).mixCurrent,(*e).gainCurrent,(*e).characterCurrent,(*e).pulseColorCurrent);
            }
            let mut wetL: Array<F64,8>=zero<Array<F64,8>>();
            let mut wetR: Array<F64,8>=zero<Array<F64,8>>();
            let chunked: Bool=batch>1 || rateFade || ((*e).tubeCpuMode==2 && (*e).tubeActive && (*e).depth>=3);
            if chunked {
                if can_batch_bands(&*e) {
                    channel_pair_chunk(&mut *e,&front,&mut wetL,&mut wetR,batch);
                } else {
                    channel_chunk(&mut *e,&front,&mut wetL,batch,0);
                    channel_chunk(&mut *e,&front,&mut wetR,batch,1);
                }
            }
            for j in 0..batch {
                let i: USize=offset+j;
                let inputL: F64=front[j].inputL;
                let inputR: F64=front[j].inputR;
                let l: F64=front[j].left;
                let r: F64=front[j].right;
                let mut fastL: F64=0.0;
                let mut fastR: F64=0.0;
                if (*e).foldedHistoryActive {
                    folded_push(&mut (*e).folded,l,r);
                    if (*e).foldedPriming<384 {(*e).foldedPriming=(*e).foldedPriming+1;}
                    if (*e).foldedPriming>=384 {
                        let fast: Stereo=folded_eval(&(*e).folded,(*e).foldedDepth);
                        fastL=fast.left;
                        fastR=fast.right;
                    }
                }
                let mut wl: F64=0.0;
                let mut wr: F64=0.0;
                if (*e).legacyRunning {
                    if chunked {wl=wetL[j];wr=wetR[j];}
                    else {
                        wl=channel_sample(&mut *e,l,0);
                        wr=channel_sample(&mut *e,r,1);
                    }
                }

                if (*e).legacyRunning {
                    let compensation: USize=folded_compensation((*e).depth);
                    let ar: USize=((*e).alignIndex+63-compensation)%63;
                    let alignedL: F64=(*e).alignedL[ar];
                    let alignedR: F64=(*e).alignedR[ar];
                    (*e).alignedL[(*e).alignIndex]=wl;
                    (*e).alignedR[(*e).alignIndex]=wr;
                    (*e).alignIndex=((*e).alignIndex+1)%63;
                    wl=alignedL;wr=alignedR;
                    if (*e).legacyPriming<384 {(*e).legacyPriming=(*e).legacyPriming+1;}
                }
                let fastReady: Bool=(*e).foldedHistoryActive && (*e).foldedPriming>=384;
                if wantFast && fastReady {
                    (*e).fastWeight=min_f((*e).fastWeight+1.0/128.0,0.0,1.0);
                } else if !wantFast && (*e).legacyPriming>=384 {
                    (*e).fastWeight=min_f((*e).fastWeight-1.0/128.0,0.0,1.0);
                }
                if (*e).fastWeight>0.0 {
                    wl=(1.0-(*e).fastWeight)*wl+(*e).fastWeight*fastL;
                    wr=(1.0-(*e).fastWeight)*wr+(*e).fastWeight*fastR;
                }
                if wantFast && (*e).fastWeight>=1.0 {
                    (*e).legacyRunning=false;
                    (*e).legacyPriming=0;
                }
                if !wantFast && (*e).fastWeight==0.0 && (*e).foldedHistoryActive {
                    (*e).foldedHistoryActive=false;
                    (*e).foldedPriming=0;
                }
                (*e).warmMix = (*e).warmMix + (warmTarget-(*e).warmMix)*(*e).controlAlpha;
                (*e).hfMix = (*e).hfMix + (hfTarget-(*e).hfMix)*(*e).controlAlpha;
                (*e).warmLowL = (*e).warmLowL + (*e).warmAlpha*(wl-(*e).warmLowL);
                (*e).warmLowR = (*e).warmLowR + (*e).warmAlpha*(wr-(*e).warmLowR);
                let warmL: F64 = wl + ((*e).warmLowL-wl)*(0.18*(*e).warmMix);
                let warmR: F64 = wr + ((*e).warmLowR-wr)*(0.18*(*e).warmMix);
                let mut outputL: F64 = warmL;
                let mut outputR: F64 = warmR;
                if (*e).hfAvailable {
                    let filteredL: F64 = biquad_process(&mut (*e).hfL,warmL);
                    let filteredR: F64 = biquad_process(&mut (*e).hfR,warmR);
                    outputL = warmL + (filteredL-warmL)*(*e).hfMix;
                    outputR = warmR + (filteredR-warmR)*(*e).hfMix;
                }
                (*e).creative.amounts[0]=(*e).creative.amounts[0]+(focusTarget-(*e).creative.amounts[0])*(*e).creative.smoothing;
                (*e).creative.amounts[1]=(*e).creative.amounts[1]+(phaseTarget-(*e).creative.amounts[1])*(*e).creative.smoothing;
                (*e).creative.amounts[2]=(*e).creative.amounts[2]+(toneTarget-(*e).creative.amounts[2])*(*e).creative.smoothing;
                outputL=creative_channel(&mut (*e).creative,outputL,0,phaseMode,m);
                outputR=creative_channel(&mut (*e).creative,outputR,1,phaseMode,m);
                let mut transitionGain: F64=1.0;
                if (*e).transitioning {
                    let counter: USize=(*e).transitionCounter;
                    if counter<128 {transitionGain=1.0-cast<F64>(counter)/128.0;}
                    else {transitionGain=cast<F64>(counter-128)/128.0;}
                    (*e).transitionCounter=counter+1;
                    if (*e).transitionCounter==128 {
                        if (*e).depth!=(*e).pendingDepth {
                            for resetIndex in 2..12 {fir_reset(&mut (*e).up[resetIndex]);fir_reset(&mut (*e).down[resetIndex]);}
                            (*e).depth=(*e).pendingDepth;
                            (*e).foldedDepth=(*e).depth;
                            (*e).previousFoldedDepth=(*e).depth;
                            sync_tube_rate(&mut *e);
                            for alignReset in 0..63 {(*e).alignedL[alignReset]=0.0;(*e).alignedR[alignReset]=0.0;}
                            (*e).alignIndex=0;
                        }
                        if (*e).pulseMode!=(*e).pendingPulse {
                            (*e).pulses[0]=pulse_create((*e).pendingPulse,0);
                            (*e).pulses[1]=pulse_create((*e).pendingPulse,1);
                            (*e).pulseMode=(*e).pendingPulse;
                        }
                        if (*e).dacMode!=(*e).pendingDac {
                            (*e).dacs[0]=dac_create((*e).pendingDac,0);
                            (*e).dacs[1]=dac_create((*e).pendingDac,1);
                            (*e).dacMode=(*e).pendingDac;
                        }
                    }
                    if (*e).transitionCounter>=256 {
                        (*e).transitioning=(*e).pendingDepth!=(*e).depth ||
                            (*e).pendingPulse!=(*e).pulseMode || (*e).pendingDac!=(*e).dacMode;
                        (*e).transitionCounter=0;
                    }
                }
                let dryL: F64 = (*e).dryL[(*e).dryIndex];
                let dryR: F64 = (*e).dryR[(*e).dryIndex];
                (*e).dryL[(*e).dryIndex] = inputL;
                (*e).dryR[(*e).dryIndex] = inputR;
                (*e).dryIndex = ((*e).dryIndex + 1) % 157;
                lbuf[i] = cast<F32>((dryL*(1.0-front[j].mix)+outputL*front[j].mix*transitionGain)*front[j].gain);
                rbuf[i] = cast<F32>((dryR*(1.0-front[j].mix)+outputR*front[j].mix*transitionGain)*front[j].gain);
            }
            if rateFade {tube_advance(&mut *e,batch);}
            offset=offset+batch;
        }
        return U32(1);
    }
    export unsafe fn live_process_final(h: OpaqueHandle, left: Ptr<F32>, right: Ptr<F32>, frames: USize,
        crossfeed: F32, mix: F32, gainDb: F32, filterMode: U32,
        phaseMode: U32, focus: F32, phase: F32, tone: F32,
        character: F32, pulseIntensity: F32,
        autoMatch: Bool, limiter: Bool, ceilingDb: F32) -> U32 guarantees(NoAlloc,NoBlocking,NoIO) {
        return process_final(h,null<SpatialStage>(),left,right,frames,crossfeed,mix,gainDb,filterMode,
            phaseMode,focus,phase,tone,character,pulseIntensity,autoMatch,limiter,ceilingDb);
    }
    export unsafe fn live_process_final_spatial(h: OpaqueHandle, stage: OpaqueHandle,
        left: Ptr<F32>, right: Ptr<F32>, frames: USize,
        crossfeed: F32, mix: F32, gainDb: F32, filterMode: U32,
        phaseMode: U32, focus: F32, phase: F32, tone: F32,
        character: F32, pulseIntensity: F32,
        autoMatch: Bool, limiter: Bool, ceilingDb: F32) -> U32 guarantees(NoAlloc,NoBlocking,NoIO) {
        return process_final(h,handle_ptr<SpatialStage>(stage),left,right,frames,crossfeed,mix,gainDb,filterMode,
            phaseMode,focus,phase,tone,character,pulseIntensity,autoMatch,limiter,ceilingDb);
    }
    unsafe fn process_final(h: OpaqueHandle, stage: Ptr<SpatialStage>, left: Ptr<F32>, right: Ptr<F32>, frames: USize,
        crossfeed: F32, mix: F32, gainDb: F32, filterMode: U32,
        phaseMode: U32, focus: F32, phase: F32, tone: F32,
        character: F32, pulseIntensity: F32,
        autoMatch: Bool, limiter: Bool, ceilingDb: F32) -> U32 guarantees(NoAlloc,NoBlocking,NoIO) {
        let mut lb: ForeignBuffer<F32>=foreign(left,frames);
        let mut rb: ForeignBuffer<F32>=foreign(right,frames);
        let mut inputSquare: F64=0.0;
        for i in 0..frames {
            let l: F64=cast<F64>(lb[i]);
            let r: F64=cast<F64>(rb[i]);
            inputSquare=inputSquare+0.5*(l*l+r*r);
        }
        if frames>0 {inputSquare=inputSquare/cast<F64>(frames);}
        let result: U32=live_process_full(h,left,right,frames,crossfeed,mix,gainDb,filterMode,
            phaseMode,focus,phase,tone,character,pulseIntensity);
        if result!=U32(1) {return result;}
        if stage!=null<SpatialStage>() { spatial_process(&mut *stage,left,right,frames); }
        let e: Ptr<Engine>=handle_ptr<Engine>(h);
        output_process(&mut (*e).output,left,right,frames,inputSquare,autoMatch,limiter,cast<F64>(ceilingDb));
        return U32(1);
    }

    // Offline calibration only. Three rows of [type, topology, drive dB, bias, sag, wet].
    // Results per row: active, H2..H10 (dBc), THD H2..H5 (%), THD H2..H10 (%).
    export unsafe fn live_tube_analyze(settings: Ptr<F64>, result: Ptr<F64>) -> U32 {
        if settings==null<F64>() || result==null<F64>() {return U32(0);}
        let input: ForeignBuffer<F64>=foreign(settings,18);
        let mut output: ForeignBuffer<F64>=foreign(result,36);
        for i in 0..18 {if !is_finite(input[i]) {return U32(0);}}
        for b in 0..3 {
            let k: USize=b*6;
            if input[k]<0.0 || input[k]>6.0 || input[k]!=floor(input[k]) ||
                input[k+1]<0.0 || input[k+1]>1.0 || input[k+1]!=floor(input[k+1]) {return U32(0);}
        }
        let mut stage: Tube=tube_create(192000.0,tube_prepare_curves());
        let mut samples: Array<F64,4096>=zero<Array<F64,4096>>();
        for b in 0..3 {
            let k: USize=b*6;
            let o: USize=b*12;
            output[o]=0.0;
            for h in 1..10 {output[o+h]=-120.0;}
            output[o+10]=0.0;output[o+11]=0.0;
            if input[k]>0.0 && input[k+5]>0.0 {
                tube_config(&mut stage,cast<USize>(input[k]),cast<USize>(input[k+1]),input[k+2],input[k+3],input[k+4],input[k+5]);
                tube_reset(&mut stage);
                let mut bin: F64=8.0;
                if b==1 {bin=24.0;} if b==2 {bin=128.0;}
                let omega: F64=2.0*pi()*bin/4096.0;
                for i in 0..12288 {
                    let y: F64=tube_process(&mut stage,0.20*sin(omega*cast<F64>(i)),0);
                    if i>=8192 {samples[i-8192]=y;}
                }
                let mut mag: Array<F64,11>=zero<Array<F64,11>>();
                for h in 1..11 {
                    let mut re: F64=0.0;let mut im: F64=0.0;
                    for i in 0..4096 {
                        let angle: F64=omega*cast<F64>(h)*cast<F64>(i);
                        re=re+samples[i]*cos(angle);im=im+samples[i]*sin(angle);
                    }
                    mag[h]=sqrt(re*re+im*im);
                }
                let fundamental: F64=min_f(mag[1],1.0e-12,1.0e30);
                let mut thd: F64=0.0;let mut thd5: F64=0.0;
                for h in 2..11 {
                    let ratio: F64=min_f(mag[h],1.0e-12,1.0e30)/fundamental;
                    output[o+h-1]=min_f(20.0*log(ratio)/log(10.0),-120.0,600.0);
                    let power: F64=mag[h]*mag[h];
                    thd=thd+power;if h<=5 {thd5=thd5+power;}
                }
                output[o]=1.0;output[o+10]=100.0*sqrt(thd5)/fundamental;
                output[o+11]=100.0*sqrt(thd)/fundamental;
            }
        }
        return U32(1);
    }

    fn tube_active(e: &Engine) -> Bool {
        return e.tubeRouting==1 || e.tubeRouteBlend[0]>0.0 || e.tubeRouteBlend[1]>0.0 ||
            e.tube.desiredType!=0 || e.tube.channels[0].oldType!=0 || e.tube.channels[1].oldType!=0 ||
            e.tube.channels[0].wet>=1.0e-10 || e.tube.channels[1].wet>=1.0e-10;
    }

    export unsafe fn live_tube_config(h: OpaqueHandle, typ: U32, topology: U32,
        driveDb: F32, bias: F32, sag: F32, wet: F32) -> U32 {
        let e: Ptr<Engine>=handle_ptr<Engine>(h);
        tube_config(&mut (*e).tube,cast<USize>(typ),cast<USize>(topology),
            cast<F64>(driveDb),cast<F64>(bias),cast<F64>(sag),cast<F64>(wet));
        (*e).tubeActive=tube_active(&*e);
        return U32(1);
    }

    export unsafe fn live_band_config(h: OpaqueHandle, band: U32, typ: U32, topology: U32,
        driveDb: F32, bias: F32, sag: F32, wet: F32) -> U32 {
        if band>U32(2) {return U32(0);}
        let e: Ptr<Engine>=handle_ptr<Engine>(h);
        band_config(&mut (*e).threeBand,cast<USize>(band),cast<USize>(typ),cast<USize>(topology),
            cast<F64>(driveDb),cast<F64>(bias),cast<F64>(sag),cast<F64>(wet));
        return U32(1);
    }
    export unsafe fn live_band_frequency(h: OpaqueHandle, lower: F32, upper: F32) -> U32 {
        let e: Ptr<Engine>=handle_ptr<Engine>(h);
        if !is_finite(cast<F64>(lower)) || !is_finite(cast<F64>(upper)) {return U32(0);}
        let ceiling: F64=min_f((*e).sampleRate*0.45,0.0,12000.0);
        let low: F64=min_f(cast<F64>(lower),40.0,min_f(1400.0,0.0,ceiling*0.5));
        let high: F64=min_f(cast<F64>(upper),low*1.5,ceiling);
        band_frequency(&mut (*e).threeBand,low,high);
        return U32(1);
    }
    export unsafe fn live_tube_routing(h: OpaqueHandle, routing: U32) -> U32 {
        if routing>U32(1) {return U32(0);}
        let e: Ptr<Engine>=handle_ptr<Engine>(h);
        (*e).tubeRouting=cast<USize>(routing);
        (*e).tubeActive=tube_active(&*e);
        return U32(1);
    }

}
