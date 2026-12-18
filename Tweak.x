#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <os/log.h>
#import <dlfcn.h>
#import <substrate.h>

static const int32_t kMicrosoftVendorID       = 0x045E;
static const int32_t kXboxNanoUSBPID          = 0x0B4E;
static const int32_t kXboxNanoBLEPID          = 0x0B4F;
static const int32_t kXboxSeriesXSBLEPID      = 0x0B13;

static os_log_t XboxNeoLog(void) {
    static os_log_t log = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        log = os_log_create("com.fazebuns.xboxneo16", "hid");
    });
    return log;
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
            os_log_info(XboxNeoLog(), "Aliasing IOHIDServiceClient ProductID 0x%04X -> 0x%04X", pid, kXboxSeriesXSBLEPID);
            CFRelease(result);
            int32_t spoofed = kXboxSeriesXSBLEPID;
            return CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &spoofed);
        }
    }

    return result;
}

// MARK: - Obj-C GCHIDServiceInfo hook (GameControllerFoundation)

@interface GCHIDServiceInfo : NSObject
- (id)propertyForKey:(NSString *)key;
- (NSNumber *)numberPropertyForKey:(NSString *)key;
@end

%hook GCHIDServiceInfo

- (NSNumber *)numberPropertyForKey:(NSString *)key {
    NSNumber *val = %orig;
    if ([key isEqualToString:@"ProductID"] && val && IsXboxNanoPID(val.intValue)) {
        NSNumber *vid = %orig(@"VendorID");
        if (vid && vid.intValue == kMicrosoftVendorID) {
            os_log_info(XboxNeoLog(), "Aliasing GCHIDServiceInfo numberPropertyForKey ProductID 0x%04X -> 0x%04X", val.intValue, kXboxSeriesXSBLEPID);
            return @(kXboxSeriesXSBLEPID);
        }
    }
    return val;
}

- (id)propertyForKey:(NSString *)key {
    id val = %orig;
    if ([key isEqualToString:@"ProductID"] && [val isKindOfClass:[NSNumber class]]) {
        int32_t pid = [(NSNumber *)val intValue];
        if (IsXboxNanoPID(pid)) {
            id vid = %orig(@"VendorID");
            if ([vid isKindOfClass:[NSNumber class]] && [(NSNumber *)vid intValue] == kMicrosoftVendorID) {
                os_log_info(XboxNeoLog(), "Aliasing GCHIDServiceInfo propertyForKey ProductID 0x%04X -> 0x%04X", pid, kXboxSeriesXSBLEPID);
                return @(kXboxSeriesXSBLEPID);
            }
        }
    }
    return val;
}

%end

%ctor {
    void *sym = dlsym(RTLD_DEFAULT, "IOHIDServiceClientCopyProperty");
    if (sym) {
        MSHookFunction(sym, (void *)&hooked_IOHIDServiceClientCopyProperty, (void **)&orig_IOHIDServiceClientCopyProperty);
        os_log_info(XboxNeoLog(), "XboxNeo16 initialized (hooked IOHIDServiceClientCopyProperty)");
    } else {
        os_log_info(XboxNeoLog(), "XboxNeo16 initialized (IOHIDServiceClientCopyProperty not present in process)");
    }
}
