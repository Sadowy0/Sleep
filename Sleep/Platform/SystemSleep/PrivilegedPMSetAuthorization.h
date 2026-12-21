#ifndef PrivilegedPMSetAuthorization_h
#define PrivilegedPMSetAuthorization_h

#include <Security/Authorization.h>
#include <stdbool.h>

enum {
    SleepLowPowerModeSkippedForNonBatteryPower = 0x534C5001
};

#ifdef __cplusplus
extern "C" {
#endif

OSStatus SleepExecutePMSetAsAdministrator(bool disableSleep);
OSStatus SleepExecuteLowPowerModeAsAdministrator(bool enable);
OSStatus SleepRestoreLowPowerModeWithoutAuthorization(bool enable);
bool SleepCanExecutePMSetWithoutPassword(void);
OSStatus SleepRepairPMSetAuthorization(void);

#ifdef __cplusplus
}
#endif

#endif /* PrivilegedPMSetAuthorization_h */
