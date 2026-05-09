#ifndef MobileDeviceBridge_h
#define MobileDeviceBridge_h

#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct LSDeviceInfo {
    char *name;
    char *productType;
    char *productVersion;
    char *udid;
    bool developerModeEnabled;
} LSDeviceInfo;

typedef void (*LSDeviceEventCallback)(int event, const LSDeviceInfo *device, void *context);

int LSStartDeviceNotifications(LSDeviceEventCallback callback, void *context, char **errorMessage);
LSDeviceInfo *LSCopyCurrentDevice(char **errorMessage);
void LSFreeDeviceInfo(LSDeviceInfo *device);

int LSSetSimulatedLocation(double latitude, double longitude, char **errorMessage);
int LSClearSimulatedLocation(char **errorMessage);

void LSFreeCString(char *string);

#ifdef __cplusplus
}
#endif

#endif
