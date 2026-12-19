#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <os/log.h>
#import <dlfcn.h>
#import <notify.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>
#import <substrate.h>

static const int32_t kMicrosoftVendorID  = 0x045E;
static const int32_t kXboxNanoUSBPID     = 0x0B4E;
static const int32_t kXboxNanoBLEPID     = 0x0B4F;
static const int32_t kXboxSeriesXSBLEPID = 0x0B13;

// Xbox BLE HID ReportID 0x01 button bit positions (bytes 14..15, uint16 LE)
enum {
    kBitA  = 0,
    kBitB  = 1,
    kBitX  = 3,
    kBitY  = 4,
    kBitLB = 6,
    kBitRB = 7,
    kBitL3 = 13,
    kBitR3 = 14,
};

static const int kRemapSrcBits[8] = { kBitA, kBitB, kBitX, kBitY, kBitLB, kBitRB, kBitL3, kBitR3 };
static const char *kRemapKeyNames[8] = { "remapA", "remapB", "remapX", "remapY", "remapLB", "remapRB", "remapL3", "remapR3" };

static os_log_t g_xboxNeoLog = NULL;
static CFStringRef g_appID = NULL;
static CFStringRef g_keyVendorID = NULL;
static CFStringRef g_keyProductID = NULL;
static CFStringRef g_keyProduct = NULL;
static CFStringRef g_keyEnabled = NULL;
static CFStringRef g_keySpoofUSB = NULL;
static CFStringRef g_keyTargetPID = NULL;
static CFStringRef g_keyCustomName = NULL;
static CFStringRef g_keyRemapEnabled = NULL;
static CFStringRef g_remapKeys[8] = { NULL };

// Runtime preferences (pure C/CoreFoundation — zero ObjC literal strings for arm64e PAC safety)
static BOOL g_enabled = YES;
static BOOL g_spoofUSB = YES;
static int32_t g_targetPID = kXboxSeriesXSBLEPID;
static CFStringRef g_customName = NULL;
static BOOL g_remapEnabled = NO;
static int g_remapDstBits[8] = { kBitA, kBitB, kBitX, kBitY, kBitLB, kBitRB, kBitL3, kBitR3 };

// Tracked Xbox Nano IOHIDUserDeviceRef created by BTLEServer
static void *g_xboxNanoDevice = NULL;

static os_log_t XboxNeoLog(void) {
    if (!g_xboxNeoLog) {
        g_xboxNeoLog = os_log_create("com.fazebuns.xboxneo16", "hid");
    }
    return g_xboxNeoLog;
}

static void EnsureCFKeys(void) {
    if (!g_appID)           g_appID           = CFStringCreateWithCString(kCFAllocatorDefault, "com.fazebuns.xboxneo16", kCFStringEncodingUTF8);
    if (!g_keyVendorID)     g_keyVendorID     = CFStringCreateWithCString(kCFAllocatorDefault, "VendorID",     kCFStringEncodingUTF8);
    if (!g_keyProductID)    g_keyProductID    = CFStringCreateWithCString(kCFAllocatorDefault, "ProductID",    kCFStringEncodingUTF8);
    if (!g_keyProduct)      g_keyProduct      = CFStringCreateWithCString(kCFAllocatorDefault, "Product",      kCFStringEncodingUTF8);
    if (!g_keyEnabled)      g_keyEnabled      = CFStringCreateWithCString(kCFAllocatorDefault, "enabled",      kCFStringEncodingUTF8);
    if (!g_keySpoofUSB)     g_keySpoofUSB     = CFStringCreateWithCString(kCFAllocatorDefault, "spoofUSB",     kCFStringEncodingUTF8);
    if (!g_keyTargetPID)    g_keyTargetPID    = CFStringCreateWithCString(kCFAllocatorDefault, "targetPID",    kCFStringEncodingUTF8);
    if (!g_keyCustomName)   g_keyCustomName   = CFStringCreateWithCString(kCFAllocatorDefault, "customName",   kCFStringEncodingUTF8);
    if (!g_keyRemapEnabled) g_keyRemapEnabled = CFStringCreateWithCString(kCFAllocatorDefault, "remapEnabled", kCFStringEncodingUTF8);
    for (int i = 0; i < 8; i++) {
        if (!g_remapKeys[i]) {
            g_remapKeys[i] = CFStringCreateWithCString(kCFAllocatorDefault, kRemapKeyNames[i], kCFStringEncodingUTF8);
        }
    }
}

static CFDictionaryRef LoadPlistFromPath(const char *path) {
    FILE *fp = fopen(path, "rb");
    if (!fp) return NULL;
    if (fseek(fp, 0, SEEK_END) != 0) { fclose(fp); return NULL; }
    long len = ftell(fp);
    if (len <= 0 || len > 1024 * 1024) { fclose(fp); return NULL; }
    rewind(fp);
    uint8_t *buf = (uint8_t *)malloc((size_t)len);
    if (!buf) { fclose(fp); return NULL; }
    size_t nread = fread(buf, 1, (size_t)len, fp);
    fclose(fp);
    if (nread != (size_t)len) { free(buf); return NULL; }
    CFDataRef data = CFDataCreate(kCFAllocatorDefault, buf, (CFIndex)len);
    free(buf);
    if (!data) return NULL;
    CFPropertyListRef plist = CFPropertyListCreateWithData(kCFAllocatorDefault, data, kCFPropertyListImmutable, NULL, NULL);
    CFRelease(data);
    if (!plist || CFGetTypeID(plist) != CFDictionaryGetTypeID()) {
        if (plist) CFRelease(plist);
        return NULL;
    }
    return (CFDictionaryRef)plist;
}

static void LoadPreferences(void) {
    EnsureCFKeys();
    CFPreferencesAppSynchronize(g_appID);

    g_enabled = YES;
    g_spoofUSB = YES;
    g_targetPID = kXboxSeriesXSBLEPID;
    if (g_customName) {
        CFRelease(g_customName);
        g_customName = NULL;
    }
    g_remapEnabled = NO;
    for (int i = 0; i < 8; i++) {
        g_remapDstBits[i] = kRemapSrcBits[i];
    }

    // Prefer CFPreferences (works inside sandboxed daemons like BTLEServer via cfprefsd)
    CFTypeRef en = CFPreferencesCopyAppValue(g_keyEnabled, g_appID);
    if (en) {
        if (CFGetTypeID(en) == CFBooleanGetTypeID()) g_enabled = CFBooleanGetValue((CFBooleanRef)en) ? YES : NO;
        CFRelease(en);
    }
    CFTypeRef usb = CFPreferencesCopyAppValue(g_keySpoofUSB, g_appID);
    if (usb) {
        if (CFGetTypeID(usb) == CFBooleanGetTypeID()) g_spoofUSB = CFBooleanGetValue((CFBooleanRef)usb) ? YES : NO;
        CFRelease(usb);
    }
    CFTypeRef tpid = CFPreferencesCopyAppValue(g_keyTargetPID, g_appID);
    if (tpid) {
        int32_t v = 0;
        if (CFGetTypeID(tpid) == CFNumberGetTypeID() && CFNumberGetValue((CFNumberRef)tpid, kCFNumberSInt32Type, &v) && v > 0) {
            g_targetPID = v;
        }
        CFRelease(tpid);
    }
    CFTypeRef cname = CFPreferencesCopyAppValue(g_keyCustomName, g_appID);
    if (cname) {
        if (CFGetTypeID(cname) == CFStringGetTypeID() && CFStringGetLength((CFStringRef)cname) > 0) {
            g_customName = CFStringCreateCopy(kCFAllocatorDefault, (CFStringRef)cname);
        }
        CFRelease(cname);
    }
    CFTypeRef re = CFPreferencesCopyAppValue(g_keyRemapEnabled, g_appID);
    if (re) {
        if (CFGetTypeID(re) == CFBooleanGetTypeID()) g_remapEnabled = CFBooleanGetValue((CFBooleanRef)re) ? YES : NO;
        CFRelease(re);
    }
    for (int i = 0; i < 8; i++) {
        CFTypeRef rv = CFPreferencesCopyAppValue(g_remapKeys[i], g_appID);
        if (rv) {
            int32_t bit = -1;
            if (CFGetTypeID(rv) == CFNumberGetTypeID() && CFNumberGetValue((CFNumberRef)rv, kCFNumberSInt32Type, &bit) && bit >= 0 && bit <= 15) {
                g_remapDstBits[i] = (int)bit;
            }
            CFRelease(rv);
        }
    }

    // Fallback to direct plist read if CFPreferences had no remapEnabled set
    CFDictionaryRef prefs = LoadPlistFromPath("/var/jb/var/mobile/Library/Preferences/com.fazebuns.xboxneo16.plist");
    if (!prefs) {
        prefs = LoadPlistFromPath("/var/mobile/Library/Preferences/com.fazebuns.xboxneo16.plist");
    }
    if (prefs) {
        if (!g_customName) {
            CFTypeRef fName = CFDictionaryGetValue(prefs, g_keyCustomName);
            if (fName && CFGetTypeID(fName) == CFStringGetTypeID() && CFStringGetLength((CFStringRef)fName) > 0) {
                g_customName = CFStringCreateCopy(kCFAllocatorDefault, (CFStringRef)fName);
            }
        }
        CFTypeRef fRe = CFDictionaryGetValue(prefs, g_keyRemapEnabled);
        if (fRe && CFGetTypeID(fRe) == CFBooleanGetTypeID()) {
            g_remapEnabled = CFBooleanGetValue((CFBooleanRef)fRe) ? YES : NO;
        }
        for (int i = 0; i < 8; i++) {
            CFTypeRef fRv = CFDictionaryGetValue(prefs, g_remapKeys[i]);
            if (fRv && CFGetTypeID(fRv) == CFNumberGetTypeID()) {
                int32_t bit = -1;
                if (CFNumberGetValue((CFNumberRef)fRv, kCFNumberSInt32Type, &bit) && bit >= 0 && bit <= 15) {
                    g_remapDstBits[i] = (int)bit;
                }
            }
        }
        CFRelease(prefs);
    }
    os_log_info(XboxNeoLog(), "Prefs loaded: enabled=%d spoofUSB=%d targetPID=0x%04X remap=%d", g_enabled, g_spoofUSB, g_targetPID, g_remapEnabled);
}

static inline BOOL IsXboxNanoPID(int32_t pid) {
    if (!g_enabled) return NO;
    if (pid == kXboxNanoBLEPID) return YES;
    if (g_spoofUSB && pid == kXboxNanoUSBPID) return YES;
    return NO;
}

// MARK: - Live System-Wide HID Button Remapper (BTLEServer HandleReport)

static void ApplyButtonRemap(uint8_t *buf, CFIndex len) {
    if (!g_remapEnabled || len < 16 || buf[0] != 0x01) {
        return;
    }
    uint16_t rawBtns = (uint16_t)buf[14] | ((uint16_t)buf[15] << 8);
    // Preserve non-remapped bits (View, Menu, Xbox, Share, etc.)
    uint16_t managedMask = 0;
    for (int i = 0; i < 8; i++) {
        managedMask |= (uint16_t)(1u << kRemapSrcBits[i]);
    }
    uint16_t outBtns = rawBtns & (uint16_t)(~managedMask);
    for (int i = 0; i < 8; i++) {
        if (rawBtns & (uint16_t)(1u << kRemapSrcBits[i])) {
            outBtns |= (uint16_t)(1u << g_remapDstBits[i]);
        }
    }
    buf[14] = (uint8_t)(outBtns & 0xFF);
    buf[15] = (uint8_t)((outBtns >> 8) & 0xFF);
}

typedef int32_t (*IOHIDUserDeviceHandleReportWithTimeStamp_t)(void *device, uint64_t timestamp, const uint8_t *report, CFIndex reportLength);
static IOHIDUserDeviceHandleReportWithTimeStamp_t orig_IOHIDUserDeviceHandleReportWithTimeStamp = NULL;

static int32_t hooked_IOHIDUserDeviceHandleReportWithTimeStamp(void *device, uint64_t timestamp, const uint8_t *report, CFIndex reportLength) {
    if (g_remapEnabled && device && device == g_xboxNanoDevice && report && reportLength >= 16 && reportLength <= 64 && report[0] == 0x01) {
        uint8_t copy[64];
        memcpy(copy, report, (size_t)reportLength);
        ApplyButtonRemap(copy, reportLength);
        return orig_IOHIDUserDeviceHandleReportWithTimeStamp(device, timestamp, copy, reportLength);
    }
    return orig_IOHIDUserDeviceHandleReportWithTimeStamp(device, timestamp, report, reportLength);
}

typedef int32_t (*IOHIDUserDeviceHandleReport_t)(void *device, const uint8_t *report, CFIndex reportLength);
static IOHIDUserDeviceHandleReport_t orig_IOHIDUserDeviceHandleReport = NULL;

static int32_t hooked_IOHIDUserDeviceHandleReport(void *device, const uint8_t *report, CFIndex reportLength) {
    if (g_remapEnabled && device && device == g_xboxNanoDevice && report && reportLength >= 16 && reportLength <= 64 && report[0] == 0x01) {
        uint8_t copy[64];
        memcpy(copy, report, (size_t)reportLength);
        ApplyButtonRemap(copy, reportLength);
        return orig_IOHIDUserDeviceHandleReport(device, copy, reportLength);
    }
    return orig_IOHIDUserDeviceHandleReport(device, report, reportLength);
}

// MARK: - BTLEServer / bluetoothd IOHIDUserDeviceCreate* hooks (pure CoreFoundation, arm64e PAC-safe)

static CFDictionaryRef CopyPatchedHIDPropertiesIfXboxNano(CFDictionaryRef properties) {
    if (!properties || CFGetTypeID(properties) != CFDictionaryGetTypeID()) {
        return NULL;
    }
    EnsureCFKeys();
    CFTypeRef vidRef = CFDictionaryGetValue(properties, g_keyVendorID);
    CFTypeRef pidRef = CFDictionaryGetValue(properties, g_keyProductID);
    if (!vidRef || !pidRef ||
        CFGetTypeID(vidRef) != CFNumberGetTypeID() ||
        CFGetTypeID(pidRef) != CFNumberGetTypeID()) {
        return NULL;
    }
    int32_t vid = 0, pid = 0;
    if (CFNumberGetValue((CFNumberRef)vidRef, kCFNumberSInt32Type, &vid) &&
        CFNumberGetValue((CFNumberRef)pidRef, kCFNumberSInt32Type, &pid) &&
        vid == kMicrosoftVendorID && IsXboxNanoPID(pid)) {
        CFMutableDictionaryRef patched = CFDictionaryCreateMutableCopy(kCFAllocatorDefault, 0, properties);
        if (!patched) return NULL;
        int32_t spoofed = g_targetPID;
        CFNumberRef newPid = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &spoofed);
        if (newPid) {
            CFDictionarySetValue(patched, g_keyProductID, newPid);
            CFRelease(newPid);
        }
        if (g_customName && CFStringGetLength(g_customName) > 0) {
            CFDictionarySetValue(patched, g_keyProduct, g_customName);
        }
        os_log_info(XboxNeoLog(), "IOHIDUserDeviceCreate: patched VID 0x045E PID 0x%04X -> 0x%04X", pid, spoofed);
        return patched;
    }
    return NULL;
}

typedef void *(*IOHIDUserDeviceCreateWithOptions_t)(CFAllocatorRef allocator, CFDictionaryRef properties, uint32_t options);
static IOHIDUserDeviceCreateWithOptions_t orig_IOHIDUserDeviceCreateWithOptions = NULL;

static void *hooked_IOHIDUserDeviceCreateWithOptions(CFAllocatorRef allocator, CFDictionaryRef properties, uint32_t options) {
    CFDictionaryRef patched = CopyPatchedHIDPropertiesIfXboxNano(properties);
    void *res = orig_IOHIDUserDeviceCreateWithOptions(allocator, patched ? patched : properties, options);
    if (patched) {
        g_xboxNanoDevice = res;
        CFRelease(patched);
    }
    return res;
}

typedef void *(*IOHIDUserDeviceCreateWithProperties_t)(CFAllocatorRef allocator, CFDictionaryRef properties, uint32_t options);
static IOHIDUserDeviceCreateWithProperties_t orig_IOHIDUserDeviceCreateWithProperties = NULL;

static void *hooked_IOHIDUserDeviceCreateWithProperties(CFAllocatorRef allocator, CFDictionaryRef properties, uint32_t options) {
    CFDictionaryRef patched = CopyPatchedHIDPropertiesIfXboxNano(properties);
    void *res = orig_IOHIDUserDeviceCreateWithProperties(allocator, patched ? patched : properties, options);
    if (patched) {
        g_xboxNanoDevice = res;
        CFRelease(patched);
    }
    return res;
}

typedef void *(*IOHIDUserDeviceCreate_t)(CFAllocatorRef allocator, CFDictionaryRef properties);
static IOHIDUserDeviceCreate_t orig_IOHIDUserDeviceCreate = NULL;

static void *hooked_IOHIDUserDeviceCreate(CFAllocatorRef allocator, CFDictionaryRef properties) {
    CFDictionaryRef patched = CopyPatchedHIDPropertiesIfXboxNano(properties);
    void *res = orig_IOHIDUserDeviceCreate(allocator, patched ? patched : properties);
    if (patched) {
        g_xboxNanoDevice = res;
        CFRelease(patched);
    }
    return res;
}

// MARK: - _GCDevicePIDVIDMatchingFilter hook (GameController.framework)

@interface _GCDevicePIDVIDMatchingFilter : NSObject
- (instancetype)initWithVendorID:(NSNumber *)vendorID productIDs:(NSArray<NSNumber *> *)productIDs;
@end

%hook _GCDevicePIDVIDMatchingFilter

- (instancetype)initWithVendorID:(NSNumber *)vendorID productIDs:(NSArray<NSNumber *> *)productIDs {
    if (g_enabled && vendorID && vendorID.intValue == kMicrosoftVendorID && productIDs) {
        NSMutableArray<NSNumber *> *expanded = [productIDs mutableCopy];
        if (![expanded containsObject:@(kXboxNanoBLEPID)]) [expanded addObject:@(kXboxNanoBLEPID)];
        if (g_spoofUSB && ![expanded containsObject:@(kXboxNanoUSBPID)]) [expanded addObject:@(kXboxNanoUSBPID)];
        return %orig(vendorID, expanded);
    }
    return %orig;
}

%end

// MARK: - C-level IOHIDServiceClientCopyProperty & IOHIDDeviceGetProperty hooks

typedef CFTypeRef (*IOHIDServiceClientCopyProperty_t)(void *service, CFStringRef key);
static IOHIDServiceClientCopyProperty_t orig_IOHIDServiceClientCopyProperty = NULL;

static BOOL ServiceHasMicrosoftVendorID(void *service) {
    if (!orig_IOHIDServiceClientCopyProperty || !service) return NO;
    EnsureCFKeys();
    CFTypeRef vidRef = orig_IOHIDServiceClientCopyProperty(service, g_keyVendorID);
    if (!vidRef) return NO;
    int32_t vid = 0;
    BOOL match = (CFGetTypeID(vidRef) == CFNumberGetTypeID() &&
                  CFNumberGetValue((CFNumberRef)vidRef, kCFNumberSInt32Type, &vid) &&
                  vid == kMicrosoftVendorID);
    CFRelease(vidRef);
    return match;
}

static CFTypeRef hooked_IOHIDServiceClientCopyProperty(void *service, CFStringRef key) {
    CFTypeRef result = orig_IOHIDServiceClientCopyProperty(service, key);
    if (!result || !key) return result;
    EnsureCFKeys();
    if (CFEqual(key, g_keyProductID) && CFGetTypeID(result) == CFNumberGetTypeID()) {
        int32_t pid = 0;
        if (CFNumberGetValue((CFNumberRef)result, kCFNumberSInt32Type, &pid) &&
            IsXboxNanoPID(pid) && ServiceHasMicrosoftVendorID(service)) {
            CFRelease(result);
            int32_t spoofed = g_targetPID;
            return CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &spoofed);
        }
    } else if (g_enabled && g_customName && CFStringGetLength(g_customName) > 0 &&
               CFEqual(key, g_keyProduct) && ServiceHasMicrosoftVendorID(service)) {
        CFRelease(result);
        return CFStringCreateCopy(kCFAllocatorDefault, g_customName);
    }
    return result;
}

typedef CFTypeRef (*IOHIDDeviceGetProperty_t)(void *device, CFStringRef key);
static IOHIDDeviceGetProperty_t orig_IOHIDDeviceGetProperty = NULL;

static BOOL DeviceHasMicrosoftVendorID(void *device) {
    if (!orig_IOHIDDeviceGetProperty || !device) return NO;
    EnsureCFKeys();
    CFTypeRef vidRef = orig_IOHIDDeviceGetProperty(device, g_keyVendorID);
    if (!vidRef || CFGetTypeID(vidRef) != CFNumberGetTypeID()) return NO;
    int32_t vid = 0;
    return CFNumberGetValue((CFNumberRef)vidRef, kCFNumberSInt32Type, &vid) && (vid == kMicrosoftVendorID);
}

static CFTypeRef hooked_IOHIDDeviceGetProperty(void *device, CFStringRef key) {
    CFTypeRef result = orig_IOHIDDeviceGetProperty(device, key);
    if (!result || !key) return result;
    EnsureCFKeys();
    if (CFEqual(key, g_keyProductID) && CFGetTypeID(result) == CFNumberGetTypeID()) {
        int32_t pid = 0;
        if (CFNumberGetValue((CFNumberRef)result, kCFNumberSInt32Type, &pid) &&
            IsXboxNanoPID(pid) && DeviceHasMicrosoftVendorID(device)) {
            static CFNumberRef sSpoofedPID = NULL;
            static int32_t sLastTargetPID = 0;
            if (!sSpoofedPID || sLastTargetPID != g_targetPID) {
                sLastTargetPID = g_targetPID;
                sSpoofedPID = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &sLastTargetPID);
            }
            return sSpoofedPID;
        }
    } else if (g_enabled && g_customName && CFStringGetLength(g_customName) > 0 &&
               CFEqual(key, g_keyProduct) && DeviceHasMicrosoftVendorID(device)) {
        return g_customName;
    }
    return result;
}

// MARK: - Obj-C GCHIDDevice & GCHIDDeviceSnapshot hooks

@interface GCHIDDevice : NSObject
- (NSNumber *)vendorID;
- (NSNumber *)productID;
- (id)valueForHIDDeviceKey:(NSString *)key;
@end

@interface GCHIDDeviceSnapshot : NSObject
- (NSNumber *)vendorID;
- (NSNumber *)productID;
- (id)valueForHIDDeviceKey:(NSString *)key;
@end

%hook GCHIDDevice

- (NSNumber *)productID {
    NSNumber *pid = %orig;
    if (pid && IsXboxNanoPID(pid.intValue)) {
        NSNumber *vid = [self vendorID];
        if (vid && vid.intValue == kMicrosoftVendorID) return @(g_targetPID);
    }
    return pid;
}

- (id)valueForHIDDeviceKey:(NSString *)key {
    id val = %orig;
    EnsureCFKeys();
    if (key && CFEqual((__bridge CFStringRef)key, g_keyProductID) && [val isKindOfClass:[NSNumber class]]) {
        if (IsXboxNanoPID([(NSNumber *)val intValue])) {
            NSNumber *vid = [self vendorID];
            if (vid && vid.intValue == kMicrosoftVendorID) return @(g_targetPID);
        }
    } else if (g_enabled && g_customName && CFStringGetLength(g_customName) > 0 &&
               key && CFEqual((__bridge CFStringRef)key, g_keyProduct)) {
        NSNumber *vid = [self vendorID];
        if (vid && vid.intValue == kMicrosoftVendorID) return [(__bridge NSString *)g_customName copy];
    }
    return val;
}

%end

%hook GCHIDDeviceSnapshot

- (NSNumber *)productID {
    NSNumber *pid = %orig;
    if (pid && IsXboxNanoPID(pid.intValue)) {
        NSNumber *vid = [self vendorID];
        if (vid && vid.intValue == kMicrosoftVendorID) return @(g_targetPID);
    }
    return pid;
}

- (id)valueForHIDDeviceKey:(NSString *)key {
    id val = %orig;
    EnsureCFKeys();
    if (key && CFEqual((__bridge CFStringRef)key, g_keyProductID) && [val isKindOfClass:[NSNumber class]]) {
        if (IsXboxNanoPID([(NSNumber *)val intValue])) {
            NSNumber *vid = [self vendorID];
            if (vid && vid.intValue == kMicrosoftVendorID) return @(g_targetPID);
        }
    } else if (g_enabled && g_customName && CFStringGetLength(g_customName) > 0 &&
               key && CFEqual((__bridge CFStringRef)key, g_keyProduct)) {
        NSNumber *vid = [self vendorID];
        if (vid && vid.intValue == kMicrosoftVendorID) return [(__bridge NSString *)g_customName copy];
    }
    return val;
}

%end

%ctor {
    LoadPreferences();

    int token = 0;
    notify_register_dispatch("com.fazebuns.xboxneo16/ReloadPrefs", &token, dispatch_get_main_queue(), ^(int t) {
        LoadPreferences();
    });

    void *symUDOpts = dlsym(RTLD_DEFAULT, "IOHIDUserDeviceCreateWithOptions");
    if (symUDOpts) MSHookFunction(symUDOpts, (void *)&hooked_IOHIDUserDeviceCreateWithOptions, (void **)&orig_IOHIDUserDeviceCreateWithOptions);

    void *symUDProps = dlsym(RTLD_DEFAULT, "IOHIDUserDeviceCreateWithProperties");
    if (symUDProps) MSHookFunction(symUDProps, (void *)&hooked_IOHIDUserDeviceCreateWithProperties, (void **)&orig_IOHIDUserDeviceCreateWithProperties);

    void *symUD = dlsym(RTLD_DEFAULT, "IOHIDUserDeviceCreate");
    if (symUD) MSHookFunction(symUD, (void *)&hooked_IOHIDUserDeviceCreate, (void **)&orig_IOHIDUserDeviceCreate);

    void *symHRTS = dlsym(RTLD_DEFAULT, "IOHIDUserDeviceHandleReportWithTimeStamp");
    if (symHRTS) MSHookFunction(symHRTS, (void *)&hooked_IOHIDUserDeviceHandleReportWithTimeStamp, (void **)&orig_IOHIDUserDeviceHandleReportWithTimeStamp);

    void *symHR = dlsym(RTLD_DEFAULT, "IOHIDUserDeviceHandleReport");
    if (symHR) MSHookFunction(symHR, (void *)&hooked_IOHIDUserDeviceHandleReport, (void **)&orig_IOHIDUserDeviceHandleReport);

    void *symSvc = dlsym(RTLD_DEFAULT, "IOHIDServiceClientCopyProperty");
    if (symSvc) MSHookFunction(symSvc, (void *)&hooked_IOHIDServiceClientCopyProperty, (void **)&orig_IOHIDServiceClientCopyProperty);

    void *symDev = dlsym(RTLD_DEFAULT, "IOHIDDeviceGetProperty");
    if (symDev) MSHookFunction(symDev, (void *)&hooked_IOHIDDeviceGetProperty, (void **)&orig_IOHIDDeviceGetProperty);
}
