#import "Burn.h"
#import <math.h>
double FHBurn(double seconds) {
    double end = NSProcessInfo.processInfo.systemUptime + seconds, n = 0; volatile double sink = 0;
    double a = 1.1, b = 2.2, c = 3.3, d = 4.4;
    while (NSProcessInfo.processInfo.systemUptime < end) {
        for (int i = 0; i < 200000; i++) { a = fma(a, 1.0000001, 1e-9); b = fma(b, 0.9999999, 1e-9); c = sqrt(c * c + 1e-9); d = fma(d, 1.0000001, a * 1e-12); }
        n += 1;
    }
    sink = a + b + c + d; (void)sink; return n;
}
uint64_t FHMemPass(uint64_t *p, size_t n, uint64_t seed) {
    volatile uint64_t *q = p; uint64_t bad = 0;
    for (size_t i = 0; i < n; i++) q[i] = seed ^ (i * 0x9E3779B97F4A7C15ull);
    for (size_t i = 0; i < n; i++) if (q[i] != (seed ^ (i * 0x9E3779B97F4A7C15ull))) bad++;
    for (size_t i = 0; i < n; i++) q[i] = ~q[i];
    for (size_t i = 0; i < n; i++) if (q[i] != ~(seed ^ (i * 0x9E3779B97F4A7C15ull))) bad++;
    return bad;
}
