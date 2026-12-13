#ifndef CHORDLIKE_CHOICES_H
#define CHORDLIKE_CHOICES_H
static const char *const *choice_items(int index) {
    static const char *const items0[]={"Hugo Original","Hugo 2","Custom",NULL};
    static const char *const items1[]={"4096","8192","16384","32768","49152",NULL};
    static const char *const items2[]={"2x","4x","8x","16x","32x","64x",NULL};
    static const char *const items3[]={"Neutral","Neutral HF roll-off","Warm","Warm HF roll-off",NULL};
    static const char *const items8[]={"Off","4 cells / 5th","10 cells / 11th",NULL};
    static const char *const items9[]={"Linear","Minimum","Hybrid",NULL};
    static const char *const items10[]={"Compatibility","Adaptive linear",NULL};
    static const char *const items11[]={"Legacy v0.7","Multibit / R-2R","Sigma-Delta FIR 5th","10-cell Array 11th",NULL};
    static const char *const items13[]={"Off","12AX7 / ECC83","12AU7 / ECC82","6DJ8 / ECC88","6L6","6550","KT88",NULL};
    static const char *const items14[]={"Single-Ended","Balanced Push-Pull",NULL};
    static const char *const items19[]={"Single Valve","Independent 3-band",NULL};
    static const char *const items40[]={"Full rate","Fast tubes 8x","Fast tubes 16x",NULL};
    switch(index){
        case 0: return items0;
        case 1: return items1;
        case 2: return items2;
        case 3: return items3;
        case 8: return items8;
        case 9: return items9;
        case 10: return items10;
        case 11: return items11;
        case 13: return items13;
        case 14: return items14;
        case 19: return items19;
        case 40: return items40;
        case 22: return items13;
        case 23: return items14;
        case 28: return items13;
        case 29: return items14;
        case 34: return items13;
        case 35: return items14;
        default: return NULL;
    }
}
#endif
