#import "Native.h"
#import <IOKit/IOKitLib.h>
#import <IOKit/IOCFPlugIn.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <math.h>

// ---- حساسات أبل
typedef struct __IOHIDEvent *EvRef;
typedef struct __IOHIDServiceClient *SvcRef;
typedef struct __IOHIDEventSystemClient *CliRef;
extern CliRef IOHIDEventSystemClientCreate(CFAllocatorRef);
extern int IOHIDEventSystemClientSetMatching(CliRef, CFDictionaryRef);
extern CFArrayRef IOHIDEventSystemClientCopyServices(CliRef);
extern EvRef IOHIDServiceClientCopyEvent(SvcRef, int64_t, int32_t, int64_t);
extern CFTypeRef IOHIDServiceClientCopyProperty(SvcRef, CFStringRef);
extern double IOHIDEventGetFloatValue(EvRef, int32_t);

NSArray<NSDictionary *> *FHHidTemps(void) {
    static CliRef cli; static CFArrayRef svcs; static NSLock *lock; static dispatch_once_t once;
    dispatch_once(&once, ^{
        lock = [NSLock new]; cli = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
        if (cli) IOHIDEventSystemClientSetMatching(cli, (__bridge CFDictionaryRef)@{@"PrimaryUsagePage": @0xff00, @"PrimaryUsage": @5});
    });
    NSMutableArray *out = [NSMutableArray array];
    [lock lock];
    if (cli && !svcs) svcs = IOHIDEventSystemClientCopyServices(cli);
    for (CFIndex i = 0; svcs && i < CFArrayGetCount(svcs); i++) {
        SvcRef s = (SvcRef)CFArrayGetValueAtIndex(svcs, i);
        EvRef e = IOHIDServiceClientCopyEvent(s, 15, 0, 0); if (!e) continue;
        id name = CFBridgingRelease(IOHIDServiceClientCopyProperty(s, CFSTR("Product")));
        double v = IOHIDEventGetFloatValue(e, 15 << 16); CFRelease(e);
        if ([name isKindOfClass:NSString.class] && isfinite(v)) [out addObject:@{@"n": name, @"v": @(v)}];
    }
    if (out.count == 0 && svcs) { CFRelease(svcs); svcs = NULL; }
    [lock unlock];
    return out;
}

// ---- متحكم النظام (قراءة فقط)
typedef struct {
    uint32_t key;
    struct { uint8_t major, minor, build, reserved; uint16_t release; } vers;
    struct { uint16_t version, length; uint32_t cpu, gpu, mem; } limit;
    struct { uint32_t size, type; uint8_t attr; } info;
    uint8_t result, status, data8; uint32_t data32; uint8_t bytes[32];
} SmcData;
_Static_assert(sizeof(SmcData) == 80, "smc struct");
static io_connect_t gSmc;
static NSLock *smcLock(void) { static NSLock *l; static dispatch_once_t o; dispatch_once(&o, ^{ l = [NSLock new];
    io_service_t s = IOServiceGetMatchingService(0, IOServiceMatching("AppleSMC"));
    if (s) { IOServiceOpen(s, mach_task_self(), 0, &gSmc); IOObjectRelease(s); } }); return l; }
static BOOL smcCall(SmcData *in, SmcData *out) {
    size_t n = sizeof(SmcData); memset(out, 0, n);
    return gSmc && IOConnectCallStructMethod(gSmc, 2, in, sizeof *in, out, &n) == KERN_SUCCESS && out->result == 0;
}
static uint32_t fcc(const char *c) { return (uint32_t)(uint8_t)c[0] << 24 | (uint32_t)(uint8_t)c[1] << 16 | (uint32_t)(uint8_t)c[2] << 8 | (uint8_t)c[3]; }
static BOOL smcRead(uint32_t key, double *v) {
    SmcData i = {0}, o; i.key = key; i.data8 = 9; if (!smcCall(&i, &o)) return NO;
    uint32_t size = o.info.size, type = o.info.type; if (size == 0 || size > 32) return NO;
    memset(&i, 0, sizeof i); i.key = key; i.info.size = size; i.data8 = 5; if (!smcCall(&i, &o)) return NO;
    uint8_t *b = o.bytes;
    if (type == fcc("flt ") && size == 4) { float f; memcpy(&f, b, 4); *v = f; }
    else if (type == fcc("ui8 ")) *v = b[0];
    else if (type == fcc("ui16")) *v = b[0] << 8 | b[1];
    else if (type == fcc("ui32")) *v = (double)((uint32_t)b[0] << 24 | b[1] << 16 | b[2] << 8 | b[3]);
    else if (type == fcc("fpe2")) *v = (b[0] << 8 | b[1]) / 4.0;
    else if ((type >> 16) == (fcc("sp78") >> 16) && size == 2) {
        char f = (char)(type & 0xff); int bits = f <= '9' ? f - '0' : f - 'a' + 10; // خانات الكسر
        *v = (int16_t)(b[0] << 8 | b[1]) / pow(2, bits);
    } else return NO;
    return isfinite(*v);
}
NSNumber *FHSmc(NSString *key) {
    if (key.length != 4) return nil;
    NSLock *l = smcLock(); [l lock]; double v = 0; BOOL ok = smcRead(fcc(key.UTF8String), &v); [l unlock];
    return ok ? @(v) : nil;
}
NSArray<NSString *> *FHSmcTempKeys(void) {
    NSMutableArray *a = [NSMutableArray array]; NSLock *l = smcLock(); [l lock];
    double n = 0; if (smcRead(fcc("#KEY"), &n) && n < 20000) for (uint32_t k = 0; k < (uint32_t)n; k++) {
        SmcData i = {0}, o; i.data8 = 8; i.data32 = k; if (!smcCall(&i, &o) || (o.key >> 24) != 'T') continue;
        uint32_t key = o.key; double v = 0; if (!smcRead(key, &v) || v < 5 || v > 130) continue;
        char c[5] = {(char)(key >> 24), (char)(key >> 16), (char)(key >> 8), (char)key, 0};
        NSString *s = [NSString stringWithUTF8String:c]; if (s) [a addObject:s];
    }
    [l unlock]; return a;
}

// ---- صحة القرص
typedef struct { IUNKNOWN_C_GUTS; UInt16 version, revision; IOReturn (*SMARTReadData)(void *, void *); void *more[24]; } NvmeItf;
static double u128(const uint8_t *p) { double v = 0; for (int i = 15; i >= 0; i--) v = v * 256 + p[i]; return v; }
NSDictionary *FHNvme(void) {
    CFUUIDRef type = CFUUIDGetConstantUUIDWithBytes(NULL, 0xAA,0x0F,0xA6,0xF9,0xC2,0xD6,0x45,0x7F,0xB1,0x0B,0x59,0xA1,0x32,0x53,0x29,0x2F);
    CFUUIDRef itf = CFUUIDGetConstantUUIDWithBytes(NULL, 0xcc,0xd1,0xdb,0x19,0xfd,0x9a,0x4d,0xaf,0xbf,0x95,0x12,0x45,0x4b,0x23,0x0a,0xb6);
    io_iterator_t it = 0; NSDictionary *res = nil;
    NSDictionary *m = @{@"IOPropertyMatch": @{@"NVMe SMART Capable": @YES}};
    if (IOServiceGetMatchingServices(0, (__bridge_retained CFDictionaryRef)m, &it) != KERN_SUCCESS) return nil;
    for (io_service_t s; (s = IOIteratorNext(it)); IOObjectRelease(s)) {
        if (res) continue;
        IOCFPlugInInterface **plug = NULL; SInt32 score = 0; NvmeItf **n = NULL;
        if (IOCreatePlugInInterfaceForService(s, type, kIOCFPlugInInterfaceID, &plug, &score) != KERN_SUCCESS || !plug) continue;
        (*plug)->QueryInterface(plug, CFUUIDGetUUIDBytes(itf), (LPVOID *)&n);
        uint8_t *d = calloc(1, 4096);
        if (n && (*n)->SMARTReadData(n, d) == kIOReturnSuccess)
            res = @{@"warn": @(d[0]), @"temp": @((d[1] | d[2] << 8) - 273), @"spare": @(d[3]), @"spareMin": @(d[4]), @"used": @(d[5]),
                    @"readTB": @(u128(d + 32) * 512000 / 1e12), @"writtenTB": @(u128(d + 48) * 512000 / 1e12), @"cycles": @(u128(d + 112)),
                    @"hours": @(u128(d + 128)), @"unsafe": @(u128(d + 144)), @"errors": @(u128(d + 160))};
        free(d); if (n) (*n)->Release(n); IODestroyPlugInInterface(plug);
    }
    IOObjectRelease(it); return res;
}

NSDictionary *FHTrueTone(void) {
    if (!dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY)) return nil;
    Class c = NSClassFromString(@"CBTrueToneClient"); if (!c) return nil;
    id o = [c new]; SEL s = NSSelectorFromString(@"supported"), a = NSSelectorFromString(@"available");
    if (![o respondsToSelector:s]) return nil;
    BOOL sup = ((BOOL (*)(id, SEL))objc_msgSend)(o, s);
    BOOL av = [o respondsToSelector:a] ? ((BOOL (*)(id, SEL))objc_msgSend)(o, a) : sup;
    return @{@"supported": @(sup), @"available": @(av)};
}

// ---- الضغط والذاكرة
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
