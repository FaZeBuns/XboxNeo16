#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <os/log.h>
#import <dlfcn.h>
#import <substrate.h>

static const int32_t kMicrosoftVendorID  = 0x045E;
static const int32_t kXboxNanoUSBPID     = 0x0B4E;
static const int32_t kXboxNanoBLEPID     = 0x0B4F;
static const int32_t kXboxSeriesXSBLEPID = 0x0B13;

static os_log_t g_xboxNeoLog = NULL;

static os_log_t XboxNeoLog(void) {
    if (!g_xboxNeoLog) {
        g_xboxNeoLog = os_log_create("com.fazebuns.xboxneo16", "hid");
    }
    return g_xboxNeoLog;
}

static inline BOOL IsXboxNanoPID(int32_t pid) {
    return (pid == kXboxNanoBLEPID || pid == kXboxNanoUSBPID);
}

// MARK: - C-level IOHIDServiceClientCopyProperty hook

typedef CFTypeRef (*IOHIDServiceClientCopyProperty_t)(void *service, CFStringRef key);
static IOHIDServiceClientCopyProperty_t orig_IOHIDServiceClientCopyProperty = NULL;

static BOOL ServiceHasMicrosoftVendorID(void *service) {
    if (!orig_IOHIDServiceClientCopyProperty || !service) {
        return NO;
    }
    CFTypeRef vidRef = orig_IOHIDServiceClientCopyProperty(service, CFSTR("VendorID"));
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

    if (CFEqual(key, CFSTR("ProductID")) && CFGetTypeID(result) == CFNumberGetTypeID()) {
        int32_t pid = 0;
        if (CFNumberGetValue((CFNumberRef)result, kCFNumberSInt32Type, &pid) &&
            IsXboxNanoPID(pid) &&
            ServiceHasMicrosoftVendorID(service)) {
            os_log_info(XboxNeoLog(), "IOHIDServiceClientCopyProperty: aliasing PID 0x%04X -> 0x%04X", pid, kXboxSeriesXSBLEPID);
            CFRelease(result);
            int32_t spoofed = kXboxSeriesXSBLEPID;
            return CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &spoofed);
        }
    }

    return result;
}

// MARK: - C-level IOHIDDeviceGetProperty hook

typedef CFTypeRef (*IOHIDDeviceGetProperty_t)(void *device, CFStringRef key);
static IOHIDDeviceGetProperty_t orig_IOHIDDeviceGetProperty = NULL;

static BOOL DeviceHasMicrosoftVendorID(void *device) {
    if (!orig_IOHIDDeviceGetProperty || !device) {
        return NO;
    }
    CFTypeRef vidRef = orig_IOHIDDeviceGetProperty(device, CFSTR("VendorID"));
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

    if (CFEqual(key, CFSTR("ProductID")) && CFGetTypeID(result) == CFNumberGetTypeID()) {
        int32_t pid = 0;
        if (CFNumberGetValue((CFNumberRef)result, kCFNumberSInt32Type, &pid) &&
            IsXboxNanoPID(pid) &&
            DeviceHasMicrosoftVendorID(device)) {
            os_log_info(XboxNeoLog(), "IOHIDDeviceGetProperty: aliasing PID 0x%04X -> 0x%04X", pid, kXboxSeriesXSBLEPID);
            static CFNumberRef sSpoofedPID = NULL;
            if (!sSpoofedPID) {
                int32_t spoofed = kXboxSeriesXSBLEPID;
                sSpoofedPID = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &spoofed);
            }
            return sSpoofedPID;
        }
    }

    return result;
}

// MARK: - Obj-C GCHIDDevice & GCHIDDeviceSnapshot hooks (iOS 16.5 GameControllerFoundation)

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
            os_log_info(XboxNeoLog(), "GCHIDDevice -productID: aliasing 0x%04X -> 0x%04X", pid.intValue, kXboxSeriesXSBLEPID);
            return @(kXboxSeriesXSBLEPID);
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
                os_log_info(XboxNeoLog(), "GCHIDDevice -valueForHIDDeviceKey: aliasing 0x%04X -> 0x%04X", pid, kXboxSeriesXSBLEPID);
                return @(kXboxSeriesXSBLEPID);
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
            os_log_info(XboxNeoLog(), "GCHIDDeviceSnapshot -productID: aliasing 0x%04X -> 0x%04X", pid.intValue, kXboxSeriesXSBLEPID);
            return @(kXboxSeriesXSBLEPID);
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
                os_log_info(XboxNeoLog(), "GCHIDDeviceSnapshot -valueForHIDDeviceKey: aliasing 0x%04X -> 0x%04X", pid, kXboxSeriesXSBLEPID);
                return @(kXboxSeriesXSBLEPID);
            }
        }
    }
    return val;
}

%end

%ctor {
    void *symSvc = dlsym(RTLD_DEFAULT, "IOHIDServiceClientCopyProperty");
    if (symSvc) {
        MSHookFunction(symSvc, (void *)&hooked_IOHIDServiceClientCopyProperty, (void **)&orig_IOHIDServiceClientCopyProperty);
        os_log_info(XboxNeoLog(), "XboxNeo16: hooked IOHIDServiceClientCopyProperty");
    }

    void *symDev = dlsym(RTLD_DEFAULT, "IOHIDDeviceGetProperty");
    if (symDev) {
        MSHookFunction(symDev, (void *)&hooked_IOHIDDeviceGetProperty, (void **)&orig_IOHIDDeviceGetProperty);
        os_log_info(XboxNeoLog(), "XboxNeo16: hooked IOHIDDeviceGetProperty");
    }
}
