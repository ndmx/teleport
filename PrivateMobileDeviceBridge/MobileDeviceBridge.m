#import "MobileDeviceBridge.h"

#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <unistd.h>
#import <sys/socket.h>

typedef struct am_device *AMDeviceRef;
typedef struct am_device_notification *AMDeviceNotificationRef;

typedef struct am_device_notification_callback_info {
    AMDeviceRef device;
    unsigned int message;
    void *subscription;
} AMDeviceNotificationCallbackInfo;

typedef void (*AMDeviceNotificationCallback)(AMDeviceNotificationCallbackInfo *info, void *context);

@interface DTXSocketTransport : NSObject
- (instancetype)initWithConnectedSocket:(int)socket disconnectAction:(dispatch_block_t)disconnectAction;
@end

@interface DTXConnection : NSObject
- (instancetype)initWithTransport:(id)transport;
- (void)registerCapabilities:(NSDictionary *)capabilities;
- (void)resume;
- (id)makeChannelWithIdentifier:(NSString *)identifier;
- (void)disconnect;
@end

@interface DTXMessage : NSObject
- (instancetype)initWithSelector:(SEL)selector objects:(NSArray *)objects;
@end

@interface DTXChannel : NSObject
- (void)sendMessageSync:(id)message replyHandler:(void (^)(id reply))replyHandler;
@end

typedef struct _AMDServiceConnection *AMDServiceConnectionRef;

extern int AMDeviceNotificationSubscribe(AMDeviceNotificationCallback callback, unsigned int unused1, unsigned int unused2, void *context, AMDeviceNotificationRef *notification);
extern int AMDeviceConnect(AMDeviceRef device);
extern int AMDeviceDisconnect(AMDeviceRef device);
extern int AMDeviceIsPaired(AMDeviceRef device);
extern int AMDeviceValidatePairing(AMDeviceRef device);
extern int AMDeviceStartSession(AMDeviceRef device);
extern int AMDeviceStopSession(AMDeviceRef device);
extern CFTypeRef AMDeviceCopyValue(AMDeviceRef device, CFStringRef domain, CFStringRef key);
extern CFStringRef AMDeviceCopyDeviceIdentifier(AMDeviceRef device);
extern int AMDeviceSecureStartService(AMDeviceRef device, CFStringRef serviceName, CFDictionaryRef options, int *socket);
extern const char *AMDErrorString(int errorCode);
extern void AMDServiceConnectionInvalidate(AMDServiceConnectionRef connection);

static AMDeviceRef gCurrentDevice = NULL;
static AMDeviceNotificationRef gNotification = NULL;

static void LSSetError(char **errorMessage, NSString *message) {
    if (errorMessage == NULL) {
        return;
    }
    const char *utf8 = [message UTF8String];
    *errorMessage = utf8 == NULL ? NULL : strdup(utf8);
}

static NSString *LSDescribeAMDError(int result) {
    const char *errorName = AMDErrorString(result);
    NSString *name = errorName == NULL ? @"UnknownMobileDeviceError" : [NSString stringWithUTF8String:errorName];
    return [NSString stringWithFormat:@"%@ (0x%08x, %d)", name, (uint32_t)result, result];
}

static NSString *LSTakeError(char **errorMessage) {
    if (errorMessage == NULL || *errorMessage == NULL) {
        return nil;
    }
    NSString *message = [NSString stringWithUTF8String:*errorMessage] ?: @"Unknown error";
    LSFreeCString(*errorMessage);
    *errorMessage = NULL;
    return message;
}

static char *LSCopyNSString(NSString *string) {
    if (string == nil) {
        return NULL;
    }
    const char *utf8 = [string UTF8String];
    return utf8 == NULL ? NULL : strdup(utf8);
}

static NSString *LSCopyDeviceString(AMDeviceRef device, CFStringRef key) {
    CFTypeRef value = AMDeviceCopyValue(device, NULL, key);
    if (value == NULL) {
        return nil;
    }
    id object = CFBridgingRelease(value);
    if ([object isKindOfClass:[NSString class]]) {
        return object;
    }
    return [object description];
}

static bool LSCopyDeveloperMode(AMDeviceRef device) {
    CFTypeRef value = AMDeviceCopyValue(device, NULL, CFSTR("DeveloperModeStatus"));
    if (value == NULL) {
        return false;
    }
    id object = CFBridgingRelease(value);
    if ([object respondsToSelector:@selector(boolValue)]) {
        return [object boolValue];
    }
    return false;
}

static LSDeviceInfo *LSCreateDeviceInfo(AMDeviceRef device) {
    if (device == NULL) {
        return NULL;
    }

    LSDeviceInfo *info = calloc(1, sizeof(LSDeviceInfo));
    info->name = LSCopyNSString(LSCopyDeviceString(device, CFSTR("DeviceName")));
    info->productType = LSCopyNSString(LSCopyDeviceString(device, CFSTR("ProductType")));
    info->productVersion = LSCopyNSString(LSCopyDeviceString(device, CFSTR("ProductVersion")));

    CFStringRef identifier = AMDeviceCopyDeviceIdentifier(device);
    if (identifier != NULL) {
        info->udid = LSCopyNSString(CFBridgingRelease(identifier));
    }

    info->developerModeEnabled = LSCopyDeveloperMode(device);
    return info;
}

static int LSPrepareDevice(AMDeviceRef device, char **errorMessage) {
    if (device == NULL) {
        LSSetError(errorMessage, @"No iPhone is connected over USB.");
        return -1;
    }

    int result = AMDeviceConnect(device);
    if (result != 0) {
        LSSetError(errorMessage, [NSString stringWithFormat:@"AMDeviceConnect failed: %@", LSDescribeAMDError(result)]);
        return result;
    }

    if (AMDeviceIsPaired(device) != 1) {
        AMDeviceDisconnect(device);
        LSSetError(errorMessage, @"This iPhone is not paired. Unlock it and tap Trust This Computer.");
        return -2;
    }

    result = AMDeviceValidatePairing(device);
    if (result != 0) {
        AMDeviceDisconnect(device);
        LSSetError(errorMessage, [NSString stringWithFormat:@"Pairing validation failed: %@", LSDescribeAMDError(result)]);
        return result;
    }

    result = AMDeviceStartSession(device);
    if (result != 0) {
        AMDeviceDisconnect(device);
        LSSetError(errorMessage, [NSString stringWithFormat:@"AMDeviceStartSession failed: %@", LSDescribeAMDError(result)]);
        return result;
    }

    return 0;
}

static int LSOpenServiceSocket(NSString *serviceName, int *serviceSocket, char **errorMessage) {
    int result = LSPrepareDevice(gCurrentDevice, errorMessage);
    if (result != 0) {
        return result;
    }

    int socketFD = -1;
    result = AMDeviceSecureStartService(gCurrentDevice, (__bridge CFStringRef)serviceName, NULL, &socketFD);
    AMDeviceStopSession(gCurrentDevice);
    AMDeviceDisconnect(gCurrentDevice);

    if (result != 0 || socketFD < 0) {
        NSString *error = result == 0
            ? @"MobileDevice returned no socket"
            : LSDescribeAMDError(result);
        LSSetError(errorMessage, [NSString stringWithFormat:@"Could not start %@: %@", serviceName, error]);
        return result == 0 ? -1 : result;
    }

    *serviceSocket = socketFD;
    return 0;
}

static bool LSWriteAll(int fd, const void *bytes, size_t length) {
    const uint8_t *cursor = bytes;
    size_t remaining = length;
    while (remaining > 0) {
        ssize_t written = write(fd, cursor, remaining);
        if (written <= 0) {
            return false;
        }
        cursor += written;
        remaining -= (size_t)written;
    }
    return true;
}

static bool LSWriteUInt32BE(int fd, uint32_t value) {
    uint32_t bigEndian = htonl(value);
    return LSWriteAll(fd, &bigEndian, sizeof(bigEndian));
}

static bool LSWriteStringWithLength(int fd, NSString *string) {
    NSData *data = [string dataUsingEncoding:NSUTF8StringEncoding];
    if (data == nil || !LSWriteUInt32BE(fd, (uint32_t)[data length])) {
        return false;
    }
    return LSWriteAll(fd, [data bytes], [data length]);
}

static int LSSetViaDirectService(double latitude, double longitude, char **errorMessage) {
    int fd = -1;
    int result = LSOpenServiceSocket(@"com.apple.dt.simulatelocation", &fd, errorMessage);
    if (result != 0) {
        return result;
    }

    NSString *lat = [NSString stringWithFormat:@"%.8f", latitude];
    NSString *lon = [NSString stringWithFormat:@"%.8f", longitude];
    bool ok = LSWriteUInt32BE(fd, 0) && LSWriteStringWithLength(fd, lat) && LSWriteStringWithLength(fd, lon);
    close(fd);

    if (!ok) {
        LSSetError(errorMessage, @"Failed to write location payload to com.apple.dt.simulatelocation.");
        return -1;
    }
    return 0;
}

static int LSClearViaDirectService(char **errorMessage) {
    int fd = -1;
    int result = LSOpenServiceSocket(@"com.apple.dt.simulatelocation", &fd, errorMessage);
    if (result != 0) {
        return result;
    }

    bool ok = LSWriteUInt32BE(fd, 1);
    close(fd);

    if (!ok) {
        LSSetError(errorMessage, @"Failed to write reset payload to com.apple.dt.simulatelocation.");
        return -1;
    }
    return 0;
}

static BOOL LSLoadDTXConnectionServices(void) {
    if (NSClassFromString(@"DTXConnection") != Nil) {
        return YES;
    }

    NSString *path = @"/Applications/Xcode.app/Contents/SharedFrameworks/DTXConnectionServices.framework/DTXConnectionServices";
    void *handle = dlopen([path fileSystemRepresentation], RTLD_NOW | RTLD_GLOBAL);
    return handle != NULL && NSClassFromString(@"DTXConnection") != Nil;
}

static NSString *LSXcodeContentsPath(void) {
    NSString *developerDir = NSProcessInfo.processInfo.environment[@"DEVELOPER_DIR"];
    if ([developerDir hasSuffix:@"/Contents/Developer"]) {
        return [developerDir stringByDeletingLastPathComponent];
    }

    return @"/Applications/Xcode.app/Contents";
}

static BOOL LSLoadDTDeviceKitBase(char **errorMessage) {
    NSString *path = [LSXcodeContentsPath() stringByAppendingPathComponent:@"SharedFrameworks/DTDeviceKitBase.framework/DTDeviceKitBase"];
    void *handle = dlopen([path fileSystemRepresentation], RTLD_NOW | RTLD_GLOBAL);
    if (handle != NULL) {
        return YES;
    }

    const char *error = dlerror();
    NSString *detail = error != NULL ? [NSString stringWithUTF8String:error] : @"Unknown dlopen error";
    LSSetError(errorMessage, [NSString stringWithFormat:@"Could not load DTDeviceKitBase.framework at %@: %@", path, detail]);
    return NO;
}

typedef int (*DTDKStartServiceFn)(AMDeviceRef device, NSString *serviceIdentifier, AMDServiceConnectionRef *service);
typedef BOOL (*DTDKSimulateLocationFn)(AMDServiceConnectionRef service, NSNumber *latitude, NSNumber *longitude, NSError **error);
typedef BOOL (*DTDKStopSimulatingLocationFn)(AMDServiceConnectionRef service, NSError **error);

static int LSOpenDTDKLocationService(AMDServiceConnectionRef *service, char **errorMessage) {
    if (!LSLoadDTDeviceKitBase(errorMessage)) {
        return -1;
    }

    DTDKStartServiceFn startService = (DTDKStartServiceFn)dlsym(RTLD_DEFAULT, "DTDKStartService");
    if (startService == NULL) {
        LSSetError(errorMessage, @"DTDKStartService is not available in DTDeviceKitBase.");
        return -1;
    }

    int result = LSPrepareDevice(gCurrentDevice, errorMessage);
    if (result != 0) {
        return result;
    }

    AMDServiceConnectionRef connection = NULL;
    result = startService(gCurrentDevice, @"com.apple.dt.simulatelocation", &connection);
    AMDeviceStopSession(gCurrentDevice);
    AMDeviceDisconnect(gCurrentDevice);

    if (result != 0 || connection == NULL) {
        NSString *error = result == 0
            ? @"DTDeviceKit returned no service connection"
            : LSDescribeAMDError(result);
        LSSetError(errorMessage, [NSString stringWithFormat:@"DTDeviceKit could not start com.apple.dt.simulatelocation: %@", error]);
        return result == 0 ? -1 : result;
    }

    *service = connection;
    return 0;
}

static int LSSetViaDTDeviceKit(double latitude, double longitude, char **errorMessage) {
    AMDServiceConnectionRef service = NULL;
    int result = LSOpenDTDKLocationService(&service, errorMessage);
    if (result != 0) {
        return result;
    }

    DTDKSimulateLocationFn simulate = (DTDKSimulateLocationFn)dlsym(RTLD_DEFAULT, "DTDKSimulateLocation");
    if (simulate == NULL) {
        AMDServiceConnectionInvalidate(service);
        LSSetError(errorMessage, @"DTDKSimulateLocation is not available in DTDeviceKitBase.");
        return -1;
    }

    NSError *error = nil;
    BOOL ok = simulate(service, @(latitude), @(longitude), &error);
    AMDServiceConnectionInvalidate(service);

    if (!ok) {
        LSSetError(errorMessage, [NSString stringWithFormat:@"DTDKSimulateLocation failed: %@", error.localizedDescription ?: @"Unknown error"]);
        return -1;
    }

    return 0;
}

static int LSClearViaDTDeviceKit(char **errorMessage) {
    AMDServiceConnectionRef service = NULL;
    int result = LSOpenDTDKLocationService(&service, errorMessage);
    if (result != 0) {
        return result;
    }

    DTDKStopSimulatingLocationFn stop = (DTDKStopSimulatingLocationFn)dlsym(RTLD_DEFAULT, "DTDKStopSimulatingLocation");
    if (stop == NULL) {
        AMDServiceConnectionInvalidate(service);
        LSSetError(errorMessage, @"DTDKStopSimulatingLocation is not available in DTDeviceKitBase.");
        return -1;
    }

    NSError *error = nil;
    BOOL ok = stop(service, &error);
    AMDServiceConnectionInvalidate(service);

    if (!ok) {
        LSSetError(errorMessage, [NSString stringWithFormat:@"DTDKStopSimulatingLocation failed: %@", error.localizedDescription ?: @"Unknown error"]);
        return -1;
    }

    return 0;
}

static int LSInvokeDVTLocation(BOOL clear, double latitude, double longitude, char **errorMessage) {
    if (!LSLoadDTXConnectionServices()) {
        LSSetError(errorMessage, @"Xcode's DTXConnectionServices.framework is not available.");
        return -1;
    }

    int fd = -1;
    int result = LSOpenServiceSocket(@"com.apple.instruments.remoteserver.DVTSecureSocketProxy", &fd, errorMessage);
    if (result != 0) {
        return result;
    }

    @try {
        Class transportClass = NSClassFromString(@"DTXSocketTransport");
        Class connectionClass = NSClassFromString(@"DTXConnection");
        Class messageClass = NSClassFromString(@"DTXMessage");

        DTXSocketTransport *transport = [(DTXSocketTransport *)[transportClass alloc] initWithConnectedSocket:fd disconnectAction:^{
            close(fd);
        }];
        DTXConnection *connection = [(DTXConnection *)[connectionClass alloc] initWithTransport:transport];
        [connection registerCapabilities:@{
            @"com.apple.instruments.client.processcontrol.capability.terminationCallback": @1
        }];
        [connection resume];

        DTXChannel *channel = [connection makeChannelWithIdentifier:@"com.apple.instruments.server.services.LocationSimulation"];
        SEL selector = clear ? NSSelectorFromString(@"stopLocationSimulation") : NSSelectorFromString(@"simulateLocationWithLatitude:longitude:");
        NSArray *objects = clear ? @[] : @[@(latitude), @(longitude)];
        DTXMessage *message = [(DTXMessage *)[messageClass alloc] initWithSelector:selector objects:objects];

        __block NSError *replyError = nil;
        [channel sendMessageSync:message replyHandler:^(id reply) {
            if ([reply respondsToSelector:@selector(error)]) {
                replyError = [reply error];
            }
        }];
        [connection disconnect];

        if (replyError != nil) {
            LSSetError(errorMessage, [replyError localizedDescription]);
            return -1;
        }
        return 0;
    } @catch (NSException *exception) {
        close(fd);
        LSSetError(errorMessage, [NSString stringWithFormat:@"DVT failed: %@", exception.reason ?: exception.name]);
        return -1;
    }
}

static void LSDeviceNotificationCallbackImpl(AMDeviceNotificationCallbackInfo *info, void *context) {
    if (info == NULL) {
        return;
    }

    LSDeviceEventCallback callback = (LSDeviceEventCallback)context;
    if (info->message == 1) {
        gCurrentDevice = info->device;
    } else if (info->message == 2 && gCurrentDevice == info->device) {
        gCurrentDevice = NULL;
    }

    if (callback != NULL) {
        LSDeviceInfo *deviceInfo = info->message == 1 ? LSCreateDeviceInfo(info->device) : NULL;
        callback((int)info->message, deviceInfo, NULL);
        LSFreeDeviceInfo(deviceInfo);
    }
}

int LSStartDeviceNotifications(LSDeviceEventCallback callback, void *context, char **errorMessage) {
    (void)context;
    int result = AMDeviceNotificationSubscribe(LSDeviceNotificationCallbackImpl, 0, 0, (void *)callback, &gNotification);
    if (result != 0) {
        LSSetError(errorMessage, [NSString stringWithFormat:@"AMDeviceNotificationSubscribe failed: %d", result]);
    }
    return result;
}

LSDeviceInfo *LSCopyCurrentDevice(char **errorMessage) {
    if (gCurrentDevice == NULL) {
        LSSetError(errorMessage, @"No iPhone is connected over USB.");
        return NULL;
    }
    return LSCreateDeviceInfo(gCurrentDevice);
}

int LSSetSimulatedLocation(double latitude, double longitude, char **errorMessage) {
    int result = LSInvokeDVTLocation(NO, latitude, longitude, errorMessage);
    if (result == 0) {
        return 0;
    }

    NSString *dvtError = LSTakeError(errorMessage) ?: @"DVT location simulation failed.";
    result = LSSetViaDTDeviceKit(latitude, longitude, errorMessage);
    if (result == 0) {
        return 0;
    }

    NSString *dtDeviceKitError = LSTakeError(errorMessage) ?: @"DTDeviceKit location simulation failed.";
    result = LSSetViaDirectService(latitude, longitude, errorMessage);
    if (result == 0) {
        return 0;
    }

    NSString *fallbackError = LSTakeError(errorMessage) ?: @"Legacy simulatelocation service failed.";
    LSSetError(
        errorMessage,
        [NSString stringWithFormat:@"DVT path failed: %@\n\nDTDeviceKit path failed: %@\n\nLegacy fallback failed: %@", dvtError, dtDeviceKitError, fallbackError]
    );
    return result;
}

int LSClearSimulatedLocation(char **errorMessage) {
    int result = LSInvokeDVTLocation(YES, 0, 0, errorMessage);
    if (result == 0) {
        return 0;
    }

    NSString *dvtError = LSTakeError(errorMessage) ?: @"DVT location reset failed.";
    result = LSClearViaDTDeviceKit(errorMessage);
    if (result == 0) {
        return 0;
    }

    NSString *dtDeviceKitError = LSTakeError(errorMessage) ?: @"DTDeviceKit location reset failed.";
    result = LSClearViaDirectService(errorMessage);
    if (result == 0) {
        return 0;
    }

    NSString *fallbackError = LSTakeError(errorMessage) ?: @"Legacy simulatelocation reset failed.";
    LSSetError(
        errorMessage,
        [NSString stringWithFormat:@"DVT path failed: %@\n\nDTDeviceKit path failed: %@\n\nLegacy fallback failed: %@", dvtError, dtDeviceKitError, fallbackError]
    );
    return result;
}

void LSFreeDeviceInfo(LSDeviceInfo *device) {
    if (device == NULL) {
        return;
    }
    free(device->name);
    free(device->productType);
    free(device->productVersion);
    free(device->udid);
    free(device);
}

void LSFreeCString(char *string) {
    free(string);
}
