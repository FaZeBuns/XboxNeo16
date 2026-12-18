#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <os/log.h>
#import <dlfcn.h>
#import <notify.h>
#import <substrate.h>

static const int32_t kMicrosoftVendorID  = 0x045E;
static const int32_t kXboxNanoUSBPID     = 0x0B4E;
static const int32_t kXboxNanoBLEPID     = 0x0B4F;
static const int32_t kXboxSeriesXSBLEPID = 0x0B13;

static os_log_t g_xboxNeoLog = NULL;
static CFStringRef g_keyVendorID = NULL;
static CFStringRef g_keyProductID = NULL;

// Runtime preferences (loaded safely with pure C/CF)
static BOOL g_enabled = YES;
static BOOL g_spoofUSB = YES;
static int32_t g_targetPID = kXboxSeriesXSBLEPID;

static os_log_t XboxNeoLog(void) {
    if (!g_xboxNeoLog) {
        g_xboxNeoLog = os_log_create("com.fazebuns.xboxneo16", "hid");
    }
    return g_xboxNeoLog;
}

static void EnsureHIDKeys(void) {
    if (!g_keyVendorID) {
        g_keyVendorID = CFStringCreateWithCString(kCFAllocatorDefault, "VendorID", kCFStringEncodingUTF8);
    }
    if (!g_keyProductID) {
        g_keyProductID = CFStringCreateWithCString(kCFAllocatorDefault, "ProductID", kCFStringEncodingUTF8);
    }
}

static void LoadPreferences(void) {
    @autoreleasepool {
        NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:@"/var/jb/var/mobile/Library/Preferences/com.fazebuns.xboxneo16.plist"];
        if (!prefs) {
            prefs = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.fazebuns.xboxneo16.plist"];
        }
        if (prefs) {
            id en = prefs[@"enabled"];
            g_enabled = en ? [en boolValue] : YES;

            id usb = prefs[@"spoofUSB"];
            g_spoofUSB = usb ? [usb boolValue] : YES;

            id tpid = prefs[@"targetPID"];
            if (tpid && [tpid intValue] > 0) {
                g_targetPID = [tpid intValue];
            } else {
                g_targetPID = kXboxSeriesXSBLEPID;
            }
        } else {
            g_enabled = YES;
            g_spoofUSB = YES;
            g_targetPID = kXboxSeriesXSBLEPID;
        }
        os_log_info(XboxNeoLog(), "Prefs loaded: enabled=%d spoofUSB=%d targetPID=0x%04X", g_enabled, g_spoofUSB, g_targetPID);
    }
}

static inline BOOL IsXboxNanoPID(int32_t pid) {
    if (!g_enabled) {
        return NO;
    }
    if (pid == kXboxNanoBLEPID) {
        return YES;
    }
    if (g_spoofUSB && pid == kXboxNanoUSBPID) {
        return YES;
    }
    return NO;
}

// MARK: - BTLEServer / bluetoothd IOHIDUserDeviceCreate* hooks (pure CoreFoundation, arm64e PAC-safe)

static CFDictionaryRef CopyPatchedHIDPropertiesIfXboxNano(CFDictionaryRef properties) {
    if (!properties || CFGetTypeID(properties) != CFDictionaryGetTypeID()) {
        return NULL;
    }
    EnsureHIDKeys();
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
        if (!patched) {
            return NULL;
        }
        int32_t spoofed = g_targetPID;
        CFNumberRef newPid = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &spoofed);
        if (newPid) {
            CFDictionarySetValue(patched, g_keyProductID, newPid);
            CFRelease(newPid);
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
        CFRelease(patched);
    }
    return res;
}

// MARK: - _GCDevicePIDVIDMatchingFilter hook (GameController.framework, iOS 14–17+)

@interface _GCDevicePIDVIDMatchingFilter : NSObject
- (instancetype)initWithVendorID:(NSNumber *)vendorID productIDs:(NSArray<NSNumber *> *)productIDs;
@end

%hook _GCDevicePIDVIDMatchingFilter

- (instancetype)initWithVendorID:(NSNumber *)vendorID productIDs:(NSArray<NSNumber *> *)productIDs {
    if (g_enabled && vendorID && vendorID.intValue == kMicrosoftVendorID && productIDs) {
        NSMutableArray<NSNumber *> *expanded = [productIDs mutableCopy];
        if (![expanded containsObject:@(kXboxNanoBLEPID)]) {
            [expanded addObject:@(kXboxNanoBLEPID)];
        }
        if (g_spoofUSB && ![expanded containsObject:@(kXboxNanoUSBPID)]) {
            [expanded addObject:@(kXboxNanoUSBPID)];
        }
        return %orig(vendorID, expanded);
    }
    return %orig;
}

%end

// MARK: - C-level IOHIDServiceClientCopyProperty & IOHIDDeviceGetProperty hooks

typedef CFTypeRef (*IOHIDServiceClientCopyProperty_t)(void *service, CFStringRef key);
static IOHIDServiceClientCopyProperty_t orig_IOHIDServiceClientCopyProperty = NULL;

static BOOL ServiceHasMicrosoftVendorID(void *service) {
    if (!orig_IOHIDServiceClientCopyProperty || !service) {
        return NO;
    }
    EnsureHIDKeys();
    CFTypeRef vidRef = orig_IOHIDServiceClientCopyProperty(service, g_keyVendorID);
    if (!vidRef) {
        return NO;
    }
    int32_t vid = 0;
    BOOL match = NO;
    if (CFGetTypeID(vidRef) == CFNumberGetTypeID() &&
        CFNumberGetValue((CFNumberRef)vidRef, kCFNumberSInt32Type, &vid)) {
        match = (vid == kMicrosoftVendorID);
    }
    CFRelease(vidRef);
    return match;
}

static CFTypeRef hooked_IOHIDServiceClientCopyProperty(void *service, CFStringRef key) {
    CFTypeRef result = orig_IOHIDServiceClientCopyProperty(service, key);
    if (!result || !key) {
        return result;
    }

    EnsureHIDKeys();
    if (CFEqual(key, g_keyProductID) && CFGetTypeID(result) == CFNumberGetTypeID()) {
        int32_t pid = 0;
        if (CFNumberGetValue((CFNumberRef)result, kCFNumberSInt32Type, &pid) &&
            IsXboxNanoPID(pid) &&
            ServiceHasMicrosoftVendorID(service)) {
            CFRelease(result);
            int32_t spoofed = g_targetPID;
            return CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &spoofed);
        }
    }

    return result;
}

typedef CFTypeRef (*IOHIDDeviceGetProperty_t)(void *device, CFStringRef key);
static IOHIDDeviceGetProperty_t orig_IOHIDDeviceGetProperty = NULL;

static BOOL DeviceHasMicrosoftVendorID(void *device) {
    if (!orig_IOHIDDeviceGetProperty || !device) {
        return NO;
    }
    EnsureHIDKeys();
    CFTypeRef vidRef = orig_IOHIDDeviceGetProperty(device, g_keyVendorID);
    if (!vidRef || CFGetTypeID(vidRef) != CFNumberGetTypeID()) {
        return NO;
    }
    int32_t vid = 0;
    return CFNumberGetValue((CFNumberRef)vidRef, kCFNumberSInt32Type, &vid) && (vid == kMicrosoftVendorID);
}

static CFTypeRef hooked_IOHIDDeviceGetProperty(void *device, CFStringRef key) {
    CFTypeRef result = orig_IOHIDDeviceGetProperty(device, key);
    if (!result || !key) {
        return result;
    }

    EnsureHIDKeys();
    if (CFEqual(key, g_keyProductID) && CFGetTypeID(result) == CFNumberGetTypeID()) {
        int32_t pid = 0;
        if (CFNumberGetValue((CFNumberRef)result, kCFNumberSInt32Type, &pid) &&
            IsXboxNanoPID(pid) &&
            DeviceHasMicrosoftVendorID(device)) {
            static CFNumberRef sSpoofedPID = NULL;
            static int32_t sLastTargetPID = 0;
            if (!sSpoofedPID || sLastTargetPID != g_targetPID) {
                sLastTargetPID = g_targetPID;
                sSpoofedPID = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &sLastTargetPID);
            }
            return sSpoofedPID;
        }
    }

    return result;
}

// MARK: - Obj-C GCHIDDevice & GCHIDDeviceSnapshot hooks (iOS 15–17+)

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
        if (vid && vid.intValue == kMicrosoftVendorID) {
            return @(g_targetPID);
        }
    }
    return pid;
}

- (id)valueForHIDDeviceKey:(NSString *)key {
    id val = %orig;
    if ([key isEqualToString:@"ProductID"] && [val isKindOfClass:[NSNumber class]]) {
        int32_t pid = [(NSNumber *)val intValue];
        if (IsXboxNanoPID(pid)) {
            NSNumber *vid = [self vendorID];
            if (vid && vid.intValue == kMicrosoftVendorID) {
                return @(g_targetPID);
            }
        }
    }
    return val;
}

%end

%hook GCHIDDeviceSnapshot

- (NSNumber *)productID {
    NSNumber *pid = %orig;
    if (pid && IsXboxNanoPID(pid.intValue)) {
        NSNumber *vid = [self vendorID];
        if (vid && vid.intValue == kMicrosoftVendorID) {
            return @(g_targetPID);
        }
    }
    return pid;
}

- (id)valueForHIDDeviceKey:(NSString *)key {
    id val = %orig;
    if ([key isEqualToString:@"ProductID"] && [val isKindOfClass:[NSNumber class]]) {
        int32_t pid = [(NSNumber *)val intValue];
        if (IsXboxNanoPID(pid)) {
            NSNumber *vid = [self vendorID];
            if (vid && vid.intValue == kMicrosoftVendorID) {
                return @(g_targetPID);
            }
        }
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
    if (symUDOpts) {
        MSHookFunction(symUDOpts, (void *)&hooked_IOHIDUserDeviceCreateWithOptions, (void **)&orig_IOHIDUserDeviceCreateWithOptions);
    }

    void *symUDProps = dlsym(RTLD_DEFAULT, "IOHIDUserDeviceCreateWithProperties");
    if (symUDProps) {
        MSHookFunction(symUDProps, (void *)&hooked_IOHIDUserDeviceCreateWithProperties, (void **)&orig_IOHIDUserDeviceCreateWithProperties);
    }

    void *symUD = dlsym(RTLD_DEFAULT, "IOHIDUserDeviceCreate");
    if (symUD) {
        MSHookFunction(symUD, (void *)&hooked_IOHIDUserDeviceCreate, (void **)&orig_IOHIDUserDeviceCreate);
    }

    void *symSvc = dlsym(RTLD_DEFAULT, "IOHIDServiceClientCopyProperty");
    if (symSvc) {
        MSHookFunction(symSvc, (void *)&hooked_IOHIDServiceClientCopyProperty, (void **)&orig_IOHIDServiceClientCopyProperty);
    }

    void *symDev = dlsym(RTLD_DEFAULT, "IOHIDDeviceGetProperty");
    if (symDev) {
        MSHookFunction(symDev, (void *)&hooked_IOHIDDeviceGetProperty, (void **)&orig_IOHIDDeviceGetProperty);
    }
}
