#include "TubeStage.h"
#include "TubeHarmonics.h"
#include <array>
#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
using namespace chordlike;
int main() {
    constexpr int n=4096, warmup=8192;
    constexpr double pi=3.1415926535897932384626433832795;
    constexpr int bins[3]={8,24,128};
    TubeStage tube; tube.prepare(192000.0);
    int type, topology; float drive,bias,sag,wet;
    std::cout << std::setprecision(17);
    while(std::cin >> type >> topology >> drive >> bias >> sag >> wet) {
        Settings s; s.tubeRouting=0; s.tubeType=type; s.tubeTopology=topology;
        s.tubeDriveDb=drive; s.tubeBias=bias; s.tubeSag=sag; s.tubeWet=wet;
        auto original=measureTubeHarmonics(s);
        for(int b=0;b<3;++b) {
            tube.configure(type,topology,drive,bias,sag,wet);tube.reset();
            std::array<double,n> y{};const double w=2*pi*bins[b]/n;
            for(int i=0;i<warmup+n;++i){double x=tube.process(.2*std::sin(w*i),0);if(i>=warmup)y[i-warmup]=x;}
            double mag[11]{};
            for(int h=1;h<=10;++h){double re=0,im=0;for(int i=0;i<n;++i){re+=y[i]*std::cos(w*h*i);im+=y[i]*std::sin(w*h*i);}mag[h]=std::hypot(re,im);}
            double fundamental=std::max(1e-12,mag[1]), power=0;
            std::cout << "1 ";
            for(int h=2;h<=10;++h){double db=std::max(-120.,20*std::log10(std::max(1e-12,mag[h])/fundamental));std::cout << (h==2?original[b].secondDb:h==3?original[b].thirdDb:db) << ' ';power+=mag[h]*mag[h];}
            std::cout << original[b].thdPercent << ' ' << 100*std::sqrt(power)/fundamental << ' ';
        }
        std::cout << '\n';
    }
}
