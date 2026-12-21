#include "PrivilegedPMSetAuthorization.h"

#include <IOKit/ps/IOPowerSources.h>
#include <Security/AuthorizationTags.h>
#include <errno.h>
#include <pwd.h>
#include <spawn.h>
#include <signal.h>
#include <time.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

static const char PMSetPath[] = "/usr/bin/pmset";
static const char SudoPath[] = "/usr/bin/sudo";
static const char ShellPath[] = "/bin/sh";
static const char InstallSudoersScript[] =
    "set -eu\n"
    "account_name=$1\n"
    "temporary=/private/etc/sudoers.d/sleepmode-pmset.new\n"
    "final=/private/etc/sudoers.d/sleepmode-pmset\n"
    "umask 077\n"
    "cleanup() { /bin/rm -f \"$temporary\"; }\n"
    "trap cleanup EXIT HUP INT TERM\n"
    "/usr/bin/printf '%s ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -b lowpowermode 0, /usr/bin/pmset -b lowpowermode 1\\n' \"$account_name\" > \"$temporary\"\n"
    "/usr/sbin/chown root:wheel \"$temporary\"\n"
    "/bin/chmod 0440 \"$temporary\"\n"
    "/usr/sbin/visudo -c -q -f \"$temporary\"\n"
    "/bin/mv -f \"$temporary\" \"$final\"\n"
    "trap - EXIT\n";

static bool SleepIsOnBatteryPower(void) {
    CFTypeRef snapshot = IOPSCopyPowerSourcesInfo();
    if (snapshot == NULL) {
        return false;
    }

    CFStringRef sourceType = IOPSGetProvidingPowerSourceType(snapshot);
    const bool isOnBattery = sourceType != NULL && CFEqual(sourceType, kIOPMBatteryPowerKey);
    CFRelease(snapshot);
    return isOnBattery;
}

static char *const CleanEnvironment[] = {
    "PATH=/usr/bin:/bin:/usr/sbin:/sbin",
    "LANG=C",
    "LC_ALL=C",
    NULL,
};

static OSStatus SleepRunFixedSudoCommand(char *const arguments[]) {
    pid_t processIdentifier = 0;
    if (posix_spawn(
            &processIdentifier,
            SudoPath,
            NULL,
            NULL,
            arguments,
            CleanEnvironment
        ) != 0) {
        return errAuthorizationToolExecuteFailure;
    }

    int processStatus = 0;
    pid_t waitResult = 0;
    const uint64_t deadline = clock_gettime_nsec_np(CLOCK_MONOTONIC) + 5000000000ULL;
    for (;;) {
        waitResult = waitpid(processIdentifier, &processStatus, WNOHANG);
        if (waitResult > 0) break;
        if (waitResult < 0 && errno != EINTR) return errAuthorizationToolExecuteFailure;
        if (clock_gettime_nsec_np(CLOCK_MONOTONIC) >= deadline) {
            kill(processIdentifier, SIGKILL);
            while (waitpid(processIdentifier, &processStatus, 0) < 0 && errno == EINTR) {}
            return errAuthorizationToolExecuteFailure;
        }
        usleep(10000);
    }

    if (waitResult != processIdentifier || !WIFEXITED(processStatus) || WEXITSTATUS(processStatus) != 0) {
        return errAuthorizationDenied;
    }

    return errAuthorizationSuccess;
}

static OSStatus SleepRunPasswordlessPMSet(bool disableSleep) {
    char noPrompt[] = "-n";
    char allUsers[] = "-a";
    char setting[] = "disablesleep";
    char value[] = "0";
    value[0] = disableSleep ? '1' : '0';
    char *arguments[] = {
        (char *)SudoPath,
        noPrompt,
        (char *)PMSetPath,
        allUsers,
        setting,
        value,
        NULL,
    };

    return SleepRunFixedSudoCommand(arguments);
}

static OSStatus SleepRunPasswordlessBatteryLowPowerMode(bool enable) {
    if (enable && !SleepIsOnBatteryPower()) {
        return SleepLowPowerModeSkippedForNonBatteryPower;
    }

    char noPrompt[] = "-n";
    char battery[] = "-b";
    char setting[] = "lowpowermode";
    char value[] = "0";
    value[0] = enable ? '1' : '0';
    char *arguments[] = {
        (char *)SudoPath,
        noPrompt,
        (char *)PMSetPath,
        battery,
        setting,
        value,
        NULL,
    };

    return SleepRunFixedSudoCommand(arguments);
}

static OSStatus SleepCheckPasswordlessPMSetPermission(bool disableSleep) {
    char noPrompt[] = "-n";
    char listPermissions[] = "-l";
    char allUsers[] = "-a";
    char setting[] = "disablesleep";
    char value[] = "0";
    value[0] = disableSleep ? '1' : '0';
    char *arguments[] = {
        (char *)SudoPath,
        noPrompt,
        listPermissions,
        (char *)PMSetPath,
        allUsers,
        setting,
        value,
        NULL,
    };

    return SleepRunFixedSudoCommand(arguments);
}

static OSStatus SleepCheckPasswordlessBatteryLowPowerModePermission(bool enable) {
    char noPrompt[] = "-n";
    char listPermissions[] = "-l";
    char battery[] = "-b";
    char setting[] = "lowpowermode";
    char value[] = "0";
    value[0] = enable ? '1' : '0';
    char *arguments[] = {
        (char *)SudoPath,
        noPrompt,
        listPermissions,
        (char *)PMSetPath,
        battery,
        setting,
        value,
        NULL,
    };

    return SleepRunFixedSudoCommand(arguments);
}

bool SleepCanExecutePMSetWithoutPassword(void) {
    return
        SleepCheckPasswordlessPMSetPermission(false) == errAuthorizationSuccess &&
        SleepCheckPasswordlessPMSetPermission(true) == errAuthorizationSuccess &&
        SleepCheckPasswordlessBatteryLowPowerModePermission(false) == errAuthorizationSuccess &&
        SleepCheckPasswordlessBatteryLowPowerModePermission(true) == errAuthorizationSuccess;
}

static OSStatus SleepAuthorizeTool(AuthorizationRef authorization, const char *toolPath) {
    const char prompt[] =
        "Sleep needs administrator permission once to manage system sleep and battery "
        "Low Power Mode without future password prompts.";
    AuthorizationItem right = {
        .name = kAuthorizationRightExecute,
        .valueLength = strlen(toolPath),
        .value = (void *)toolPath,
        .flags = 0,
    };
    AuthorizationRights rights = {
        .count = 1,
        .items = &right,
    };
    AuthorizationItem environmentItem = {
        .name = kAuthorizationEnvironmentPrompt,
        .valueLength = sizeof(prompt) - 1,
        .value = (void *)prompt,
        .flags = 0,
    };
    AuthorizationEnvironment environment = {
        .count = 1,
        .items = &environmentItem,
    };

    return AuthorizationCopyRights(
        authorization,
        &rights,
        &environment,
        kAuthorizationFlagInteractionAllowed | kAuthorizationFlagExtendRights,
        NULL
    );
}

static bool SleepCopyCurrentAccountName(char *accountName, size_t accountNameSize) {
    const struct passwd *account = getpwuid(geteuid());
    if (account == NULL || account->pw_name == NULL || accountNameSize < 2) {
        return false;
    }

    const size_t nameLength = strnlen(account->pw_name, accountNameSize);
    if (nameLength == 0 || nameLength >= accountNameSize) {
        return false;
    }

    for (size_t index = 0; index < nameLength; index += 1) {
        const unsigned char character = (unsigned char)account->pw_name[index];
        const bool allowed =
            (character >= 'a' && character <= 'z') ||
            (character >= 'A' && character <= 'Z') ||
            (character >= '0' && character <= '9') ||
            character == '_' ||
            character == '-' ||
            character == '.';
        if (!allowed) {
            return false;
        }
    }

    memcpy(accountName, account->pw_name, nameLength);
    accountName[nameLength] = '\0';
    return true;
}

static OSStatus SleepInstallPasswordlessRule(void) {
    char accountName[256];
    if (!SleepCopyCurrentAccountName(accountName, sizeof(accountName))) {
        return errAuthorizationDenied;
    }

    AuthorizationRef authorization = NULL;
    OSStatus status = AuthorizationCreate(
        NULL,
        NULL,
        kAuthorizationFlagDefaults,
        &authorization
    );
    if (status != errAuthorizationSuccess) {
        return status;
    }

    status = SleepAuthorizeTool(authorization, ShellPath);
    if (status == errAuthorizationSuccess) {
        char command[] = "-c";
        char scriptName[] = "Sleep";
        char *arguments[] = {
            command,
            (char *)InstallSudoersScript,
            scriptName,
            accountName,
            NULL,
        };
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        status = AuthorizationExecuteWithPrivileges(
            authorization,
            ShellPath,
            kAuthorizationFlagDefaults,
            arguments,
            NULL
        );
#pragma clang diagnostic pop
    }

    AuthorizationFree(authorization, kAuthorizationFlagDefaults);
    return status;
}

OSStatus SleepRepairPMSetAuthorization(void) {
    if (SleepCanExecutePMSetWithoutPassword()) {
        return errAuthorizationSuccess;
    }

    return SleepInstallPasswordlessRule();
}

OSStatus SleepExecutePMSetAsAdministrator(bool disableSleep) {
    OSStatus status = SleepRunPasswordlessPMSet(disableSleep);
    if (status != errAuthorizationDenied) {
        return status;
    }

    status = SleepRepairPMSetAuthorization();
    if (status != errAuthorizationSuccess) {
        return status;
    }

    for (int attempt = 0; attempt < 40; attempt += 1) {
        status = SleepRunPasswordlessPMSet(disableSleep);
        if (status != errAuthorizationDenied) {
            return status;
        }
        usleep(50 * 1000);
    }

    return status;
}

OSStatus SleepExecuteLowPowerModeAsAdministrator(bool enable) {
    if (enable && !SleepIsOnBatteryPower()) {
        return SleepLowPowerModeSkippedForNonBatteryPower;
    }

    OSStatus status = SleepCheckPasswordlessBatteryLowPowerModePermission(enable);
    if (status == errAuthorizationToolExecuteFailure) return status;
    if (status != errAuthorizationSuccess) {
        status = SleepRepairPMSetAuthorization();
        if (status != errAuthorizationSuccess) {
            return status;
        }

        for (int attempt = 0; attempt < 40; attempt += 1) {
            status = SleepCheckPasswordlessBatteryLowPowerModePermission(enable);
            if (status != errAuthorizationDenied) {
                break;
            }
            usleep(50 * 1000);
        }
        if (status != errAuthorizationSuccess) {
            return status;
        }
    }

    status = SleepRunPasswordlessBatteryLowPowerMode(enable);
    return status == errAuthorizationDenied
        ? errAuthorizationToolExecuteFailure
        : status;
}

OSStatus SleepRestoreLowPowerModeWithoutAuthorization(bool enable) {
    return SleepRunPasswordlessBatteryLowPowerMode(enable);
}
