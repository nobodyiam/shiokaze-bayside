// Offline single-scattering integral for the moving bank above the bay.
// c++ -O3 -std=c++17 -pthread clouds.cpp -o /tmp/clouds
// /tmp/clouds > /tmp/clouds.ppm
// ffmpeg -i /tmp/clouds.ppm -update 1 ../../assets/harbor/squall.png
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <thread>
#include <vector>

namespace {
constexpr int width = 6144, height = 640;
constexpr float pi = 3.14159265359f, radius = 3850;
float lattice[64][64][64];
struct V {
    float x, y, z;
    V operator+(V b) const { return {x+b.x,y+b.y,z+b.z}; }
    V operator*(float f) const { return {x*f,y*f,z*f}; }
};
constexpr V light = {-0.39f,0.167f,-0.905f};

float sat(float t) { return std::clamp(t,0.f,1.f); }
float sq(float x) { return x*x; }
float mix(float a, float b, float f) { return a+(b-a)*f; }
float ease(float f) { return f*f*(3-2*f); }

float noise(V p) {
    int x = int(std::floor(p.x)), y = int(std::floor(p.y)), z = int(std::floor(p.z));
    float u = ease(p.x-x), v = ease(p.y-y), w = ease(p.z-z);
    auto row = [=](int j,int k) {
        const auto *r = lattice[k&63][j&63];
        return mix(r[x&63],r[(x+1)&63],u);
    };
    return mix(mix(row(y,z),row(y+1,z),v),mix(row(y,z+1),row(y+1,z+1),v),w);
}

float billows(V p, int octaves) {
    float result = 0, amp = 1;
    for (int i=0; i<octaves; i++) {
        result += amp*noise(p);
        p = V{0.8f*p.z-0.6f*p.y,0.8f*p.y+0.6f*p.z,p.x}*2.02f;
        amp *= 0.58f;
    }
    return result;
}

// One oblique line of squalls, broken by a clear slot towards the moon.
// Circular harmonics keep the cylinder continuous behind the viewer.
float density(V p, int octaves) {
    float r = std::sqrt(sq(p.x)+sq(p.z));
    float az = std::atan2(p.x,-p.z);
    float mass = 0.58f+0.44f*std::cos(6*az-0.86f)+0.13f*std::cos(11*az+1.5f);
    // Orographic lift on the east side. A lower, spreading shelf to
    // the west and a taller anvil over the onshore precipitation.
    float lift = sat(1.f-sq((az-0.57f)*3.15f));
    float base = 426+140*noise({p.x/660,1.32f,p.z/750}) + 382*lift;
    float perturb = noise({p.x/1220,2.41f,p.z/1220});
    float anvil = sat(1.f-sq((az-0.03f)*3.4f));
    float top = 410+(968+532*perturb)*mass+650*anvil;
    float shell = std::max((base-p.y)/205,(p.y-top)/530);
    float filled = 0.34f-sq((r-radius)/740)-std::max(-0.20f,shell);
    filled -= sq(sat(1.1f-mass))*0.68f;
    if (filled<-1.20f) return 0;
    float bubbles = billows({(p.x+0.33f*p.y)/435,p.y/298,p.z/375},octaves);
    return std::max(0.f,filled+0.80f*bubbles)*sat((p.y-195)/140);
}

float scatter(V p) {
    // Optical depth increases most quickly at a sun-facing edge.
    float depth = 0, step = 33, distance = 0;
    for (int i=0; i<6; i++) {
        depth += step*density(p+light*(distance+0.5f*step), i<2 ? 4 : 3);
        distance += step;
        step *= 1.87f;
    }
    float sky = density(p+V{0,115,0},4) + 0.68f*density(p+V{0,315,0},3);
    return 0.58f*std::exp(-0.014f*depth) + 0.25f*std::exp(-0.0028f*depth)
         + 0.17f*std::exp(-2.4f*sky);
}

float rain(V p) {
    // Wind shear at the cloud base bends the streaks towards the water.
    float h = p.y;
    p = p+V{0.23f,0,0.18f}*(h+0.00038f*h*h);
    float az = std::atan2(p.x,-p.z);
    float band = std::cos(6*az-0.86f);
    float waviness = 0.071f*noise(p*(1.f/220));
    V shaft = {p.x/184+waviness,h/880,p.z/184-waviness};
    float streaks = billows(shaft,6);
    return sat(0.13f+0.64f*band+0.41f*streaks)*sat((750-h)/350)
         * (0.63f+0.37f*sat(h/340));
}

void integrate(int x, int y, uint8_t *pixel) {
    float az = ((x+0.5f)/width-0.5f)*2*pi;
    V view = {std::sin(az),(2750-2850*(y+0.5f)/height)/radius,-std::cos(az)};
    float transmit = 1, energy = 0;
    if (view.y>0.039f) {
        // Subpixel phase breaks visible integration layers at shallow angles.
        float z = radius-1050 + 6*lattice[0][y&63][x&63];
        for (; z<radius+1050 && transmit>0.004f; z+=14) {
            V p = view*z;
            float rho = density(p,7);
            if (rho<=0) continue;
            float absorbed = transmit*(1.f-std::exp(-0.39f*rho));
            energy += absorbed*scatter(p);
            transmit -= absorbed;
        }
    }
    // Store linear coverage, premultiplied illumination and rain thickness.
    float dither = 0.49f*lattice[1][y&63][x&63];
    auto encode = [=](float c) { return uint8_t(std::round(255*sat(c)+dither)); };
    pixel[0] = encode(1-transmit);
    pixel[1] = encode(energy);
    pixel[2] = encode(rain(view*radius));
}
} // namespace

int main() {
    uint32_t s = 3107;
    for (auto &slice:lattice) for (auto &row:slice) for (float &v:row) {
        s ^= s<<13;
        s ^= s>>17;
        s ^= s<<5;
        v = float(s>>8)/8388608.f-1.f;
    }
    std::vector<uint8_t> data(width*height*3);
    std::atomic<int> next{0};
    std::vector<std::thread> pool;
    for (unsigned i=0; i<std::clamp(std::thread::hardware_concurrency(),1u,8u); i++) {
        pool.emplace_back([&] {
            for (int y=next++; y<height; y=next++)
                for (int x=0; x<width; x++)
                    integrate(x,y,&data[3*(width*y+x)]);
        });
    }
    for (auto &thread:pool) thread.join();
    std::printf("P6\n%d %d\n255\n",width,height);
    return std::fwrite(data.data(),1,data.size(),stdout)==data.size() ? 0 : 1;
}
