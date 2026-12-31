//
//  JinSBAppLifecycle.m
//

#import "JinSBAppLifecycle.h"
#import "../LogTextView.h"
#include <string.h>

static BOOL JinSBAppLifecycleFail(NSString **error, NSString *message)
{
    if (error) *error = message;
    log_user("[JINSB-APP] prepare refused: %s\n", message.UTF8String);
    return NO;
}

BOOL JinSBAppPrepareTarget(NSString *bundleIdentifier,
                           JinSBAppTarget **target,
                           JinSBAppInjectionLayout *layout,
                           NSString **error)
{
    if (target) *target = nil;
    if (layout) memset(layout, 0, sizeof(*layout));
    if (!bundleIdentifier.length) {
        return JinSBAppLifecycleFail(error, @"missing app bundle identifier");
    }
    if (!JinSBAppBackendReady()) {
        return JinSBAppLifecycleFail(error, @"Cyanide KRW/RemoteCall backend is not ready");
    }

    NSString *targetError = nil;
    JinSBAppTarget *app = JinSBAppFindTarget(bundleIdentifier, &targetError);
    if (!app) return JinSBAppLifecycleFail(error, targetError ?: @"target app was not found");
    if (!app.bundlePath.length || !app.containerPath.length || !app.executable.length) {
        return JinSBAppLifecycleFail(error, @"target app is missing bundle/container/executable paths");
    }
    if (target) *target = app;
    if (layout) memset(layout, 0, sizeof(*layout));
    log_user("[JINSB-APP] target prepared bundle=%s pid=%d executable=%s arm64e=%d\n",
             app.bundleIdentifier.UTF8String, app.pid, app.executable.UTF8String,
             app.arm64e ? 1 : 0);
    return YES;
}
