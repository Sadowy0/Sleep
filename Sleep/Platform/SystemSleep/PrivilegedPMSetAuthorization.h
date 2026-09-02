#ifndef PrivilegedPMSetAuthorization_h
#define PrivilegedPMSetAuthorization_h

#include <Security/Authorization.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

OSStatus SleepExecutePMSetAsAdministrator(bool disableSleep);
bool SleepCanExecutePMSetWithoutPassword(void);
OSStatus SleepRepairPMSetAuthorization(void);

#ifdef __cplusplus
}
#endif

#endif /* PrivilegedPMSetAuthorization_h */
