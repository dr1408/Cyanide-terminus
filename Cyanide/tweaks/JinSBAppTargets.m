//
//  JinSBAppTargets.m
//

#import "JinSBAppTargets.h"
#import "remote_objc.h"
#import "../LogTextView.h"
#include <mach-o/fat.h>
#include <mach-o/loader.h>
#include <libkern/OSByteOrder.h>
#include <fcntl.h>
#include <unistd.h>

@implementation JinSBAppTarget
@end

static NSArray<JinSBAppTarget *> *JinSBAppFail(NSString **error, NSString *message)
{
    if (error) *error = message;
    log_user("[JINSB-APP] %s\n", message.UTF8String);
    return nil;
}

static NSString *JinSBAppRemoteString(uint64_t object)
{
    if (!object) return nil;
    char bytes[1024] = {0};
    return r_read_nsstring(object, bytes, sizeof(bytes))
        ? [NSString stringWithUTF8String:bytes] : nil;
}

static NSString *JinSBAppPath(uint64_t proxy, const char *selector)
{
    uint64_t url = r_msg2_main_retained(proxy, selector);
    if (!url) return nil;
    uint64_t path = r_msg2_main(url, "path", 0, 0, 0, 0);
    NSString *value = JinSBAppRemoteString(path);
    r_release(url);
    if (value.length && ![value hasPrefix:@"/private"]) {
        value = [@"/private" stringByAppendingString:value];
    }
    return value;
}

static BOOL JinSBAppFileIsArm64e(NSString *path)
{
    if (!path.length) return NO;
    int fd = open(path.fileSystemRepresentation, O_RDONLY);
    if (fd < 0) return NO;
    uint8_t bytes[4096] = {0};
    ssize_t count = read(fd, bytes, sizeof(bytes));
    close(fd);
    if (count < (ssize_t)sizeof(struct mach_header_64)) return NO;

    const struct mach_header_64 *header = (const struct mach_header_64 *)bytes;
    if (header->magic == MH_MAGIC_64) {
        return (header->cpusubtype & ~CPU_SUBTYPE_MASK) == CPU_SUBTYPE_ARM64E;
    }
    if (count < (ssize_t)sizeof(struct fat_header)) return NO;
    const struct fat_header *fat = (const struct fat_header *)bytes;
    if (OSSwapBigToHostInt32(fat->magic) != FAT_MAGIC) return NO;
    uint32_t n = OSSwapBigToHostInt32(fat->nfat_arch);
    if (n > 8 || sizeof(struct fat_header) + n * sizeof(struct fat_arch) > (size_t)count) return NO;
    const struct fat_arch *arches = (const struct fat_arch *)(fat + 1);
    for (uint32_t i = 0; i < n; i++) {
        cpu_type_t type = (cpu_type_t)OSSwapBigToHostInt32(arches[i].cputype);
        cpu_subtype_t subtype = (cpu_subtype_t)OSSwapBigToHostInt32(arches[i].cpusubtype);
        if (type == CPU_TYPE_ARM64 &&
            (subtype & ~CPU_SUBTYPE_MASK) == CPU_SUBTYPE_ARM64E) return YES;
    }
    return NO;
}

static int JinSBAppPID(NSString *bundle)
{
    if (!bundle.length) return 0;
    uint64_t controller = r_msg2_main_retained(r_class("SBApplicationController"), "sharedInstance");
    if (!controller) return 0;
    uint64_t identifier = r_nsstr_retained(bundle.UTF8String);
    uint64_t app = r_msg2_main(controller, "applicationWithBundleIdentifier:", identifier, 0, 0, 0);
    // r_nsstr_retained returns an Objective-C NSString, not a malloc buffer.
    // Calling r_free here would invoke free() on the NSString and can take
    // SpringBoard down during ordinary-app discovery.
    if (identifier) r_release(identifier);
    uint64_t state = app ? r_msg2_main(app, "processState", 0, 0, 0, 0) : 0;
    uint64_t pid = state ? r_msg2_main(state, "pid", 0, 0, 0, 0) : 0;
    r_release(controller);
    return (int)pid;
}

int JinSBAppCurrentPID(NSString *bundleIdentifier)
{
    return JinSBAppPID(bundleIdentifier);
}

BOOL JinSBAppLaunch(NSString *bundleIdentifier, BOOL suspended, NSString **error)
{
    if (!bundleIdentifier.length) {
        if (error) *error = @"missing app bundle identifier";
        return NO;
    }
    uint64_t application = r_class("UIApplication");
    uint64_t shared = application ? r_msg2_main_retained(application, "sharedApplication") : 0;
    uint64_t identifier = r_nsstr_retained(bundleIdentifier.UTF8String);
    BOOL ok = NO;
    if (shared && identifier) {
        (void)r_msg2_main(shared, "launchApplicationWithIdentifier:suspended:",
                          identifier, suspended ? 1 : 0, 0, 0);
        ok = r_last_main_ok();
    }
    if (identifier) r_release(identifier);
    if (shared) r_release(shared);
    if (!ok && error) *error = @"SpringBoard did not accept the app launch request";
    return ok;
}

NSArray<JinSBAppTarget *> *JinSBAppListTargets(NSString **error)
{
    if (!remote_call_duo_session_active() && remote_call_current_pid() <= 0) {
        return JinSBAppFail(error, @"SpringBoard target session is not open");
    }

    uint64_t workspaceClass = r_class("LSApplicationWorkspace");
    uint64_t proxyClass = r_class("LSApplicationProxy");
    if (!workspaceClass || !proxyClass) {
        return JinSBAppFail(error, @"SpringBoard application workspace classes are unavailable");
    }
    uint64_t workspace = r_msg2_main_retained(workspaceClass, "defaultWorkspace");
    uint64_t applications = workspace
        ? r_msg2_main_retained(workspace, "allInstalledApplications") : 0;
    if (workspace) r_release(workspace);
    if (!applications) return JinSBAppFail(error, @"SpringBoard returned no installed applications");

    uint64_t proxies[256] = {0};
    int count = r_array_items_of_class(applications, proxyClass, proxies, 256);
    if (count < 0) return JinSBAppFail(error, @"could not enumerate installed applications");

    NSMutableArray<JinSBAppTarget *> *targets = [NSMutableArray arrayWithCapacity:(NSUInteger)count];
    NSString *selfBundle = NSBundle.mainBundle.bundleIdentifier;
    for (int i = 0; i < count; i++) {
        uint64_t proxy = proxies[i];
        NSString *type = JinSBAppRemoteString(r_msg2_main(proxy, "applicationType", 0, 0, 0, 0));
        if (![type isEqualToString:@"User"]) continue;

        NSString *bundle = JinSBAppRemoteString(r_msg2_main(proxy, "applicationIdentifier", 0, 0, 0, 0));
        NSString *name = JinSBAppRemoteString(r_msg2_main(proxy, "localizedName", 0, 0, 0, 0));
        NSString *executable = JinSBAppRemoteString(r_msg2_main(proxy, "bundleExecutable", 0, 0, 0, 0));
        if (!bundle.length || !executable.length || [bundle isEqualToString:selfBundle]) continue;

        JinSBAppTarget *target = [JinSBAppTarget new];
        target.bundleIdentifier = bundle;
        target.displayName = name.length ? name : bundle;
        target.executable = executable;
        target.userApp = YES;
        [targets addObject:target];
    }
    // Keep the retained array alive while its proxy elements are read.  The
    // original JInSB path only describes lightweight list rows here; paths,
    // PID, and architecture are resolved after the user selects one app.
    r_release(applications);
    [targets sortUsingComparator:^NSComparisonResult(JinSBAppTarget *a, JinSBAppTarget *b) {
        return [a.displayName localizedCaseInsensitiveCompare:b.displayName];
    }];
    log_user("[JINSB-APP] discovered %lu user app target(s)\n", (unsigned long)targets.count);
    return targets;
}

JinSBAppTarget *JinSBAppFindTarget(NSString *bundleIdentifier, NSString **error)
{
    if (!bundleIdentifier.length) {
        if (error) *error = @"missing app bundle identifier";
        return nil;
    }
    uint64_t proxyClass = r_class("LSApplicationProxy");
    if (!proxyClass) {
        if (error) *error = @"SpringBoard LSApplicationProxy is unavailable";
        return nil;
    }

    // Match JInSB's AppInject.m: resolve only the selected app instead of
    // walking every installed proxy and reading paths/PIDs for all of them.
    uint64_t identifier = r_nsstr_retained(bundleIdentifier.UTF8String);
    if (!identifier) {
        if (error) *error = @"could not allocate the target bundle identifier";
        return nil;
    }
    uint64_t proxy = r_msg2_main(proxyClass, "applicationProxyForIdentifier:",
                                 identifier, 0, 0, 0);
    if (identifier) r_release(identifier);
    if (!r_last_main_ok() || !r_is_objc_ptr(proxy)) {
        if (error) *error = [NSString stringWithFormat:
            @"app %@ was not found", bundleIdentifier];
        return nil;
    }

    // The class method returns an autoreleased proxy. Retain it before the
    // remaining RemoteCall round trips, then release it after describing it.
    uint64_t retained = r_msg2(proxy, "retain", 0, 0, 0, 0);
    if (!r_last_call_ok() || !r_is_objc_ptr(retained)) {
        if (error) *error = @"target app proxy could not be retained";
        return nil;
    }
    proxy = retained;

    NSString *type = JinSBAppRemoteString(r_msg2_main(proxy, "applicationType", 0, 0, 0, 0));
    NSString *bundle = JinSBAppRemoteString(r_msg2_main(proxy, "applicationIdentifier", 0, 0, 0, 0));
    NSString *name = JinSBAppRemoteString(r_msg2_main(proxy, "localizedName", 0, 0, 0, 0));
    NSString *executable = JinSBAppRemoteString(r_msg2_main(proxy, "bundleExecutable", 0, 0, 0, 0));
    if (![type isEqualToString:@"User"] || ![bundle isEqualToString:bundleIdentifier] ||
        !executable.length) {
        r_release(proxy);
        if (error) *error = [NSString stringWithFormat:
            @"app %@ is not a usable ordinary-app target", bundleIdentifier];
        return nil;
    }

    JinSBAppTarget *target = [JinSBAppTarget new];
    target.bundleIdentifier = bundle;
    target.displayName = name.length ? name : bundle;
    target.executable = executable;
    target.bundlePath = JinSBAppPath(proxy, "bundleURL") ?: @"";
    target.containerPath = JinSBAppPath(proxy, "dataContainerURL") ?: @"";
    target.pid = JinSBAppPID(bundle);
    target.userApp = YES;
    target.arm64e = JinSBAppFileIsArm64e(
        [target.bundlePath stringByAppendingPathComponent:executable]);
    r_release(proxy);

    if (!target.bundlePath.length || !target.containerPath.length) {
        if (error) *error = [NSString stringWithFormat:
            @"app %@ has no usable bundle or data container path", bundleIdentifier];
        return nil;
    }
    log_user("[JINSB-APP] selected target %s pid=%d executable=%s arm64e=%d\n",
             target.bundleIdentifier.UTF8String ?: "(null)", target.pid,
             target.executable.UTF8String ?: "(null)", target.arm64e ? 1 : 0);
    return target;
}
