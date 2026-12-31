//
// JInSB ordinary-app engine manager.
//
// The three generated engines are intentionally kept separate because each
// engine owns its exception port, pumps, hooks, JavaScript context, and target
// state. The manager only shares Cyanide's proved KRW and the SpringBoard
// discovery/session used to launch and coordinate the target app.
//
#import "JinSBAppEngineManager.h"
#import "../JinSBAppBackend.h"
#import "../JinSBAppTargets.h"
#import "../JinSBAppLifecycle.h"
#import "Shared/Kernel.h.h"
#import "../remote_objc.h"
#import "../../kexploit/terminus_backend.h"
#import "../../terminus/sources/krw/rc_layout.h"
#import "../../kexploit/terminus_sbx.h"
#import "../../LogTextView.h"
#import "../../TaskRop/RemoteCall.h"
#import <signal.h>
#import <unistd.h>

typedef struct {
    void (*setTarget)(NSString *, NSString *, NSString *, int);
    int (*bootstrap)(void);
    int (*channel)(void);
    int (*start)(void);
    int *ready;
    int *armed;
    BOOL (*scriptIsRunning)(NSString *);
    BOOL (*scriptStartRaw)(NSString *, NSString *);
    void (*scriptSetActive)(NSString *, BOOL);
    NSString *(*eval)(NSString *);
    NSString *(*stats)(void);
    int (*alive)(void);
    NSString *bundle;
    BOOL used;
} JinSBEngine;

#define DECLARE_ENGINE(n)     extern void ae##n##_inject_set_target(NSString *, NSString *, NSString *, int);     extern int ae##n##_inject_bootstrap(void), ae##n##_inject_app_channel(void), ae##n##_rl_start(void);     extern int ae##n##_g_rl_ready, ae##n##_g_inj_armed;     extern BOOL ae##n##_script_is_running(NSString *);     extern BOOL ae##n##_script_start_raw(NSString *, NSString *);     extern void ae##n##_script_set_active(NSString *, BOOL);     extern NSString *ae##n##_script_eval(NSString *), *ae##n##_rl_hook_stats(void);     extern int ae##n##_inj_target_alive(void);

DECLARE_ENGINE(1)
DECLARE_ENGINE(2)
DECLARE_ENGINE(3)

#define ENGINE_VALUE(n) {     ae##n##_inject_set_target, ae##n##_inject_bootstrap,     ae##n##_inject_app_channel, ae##n##_rl_start,     &ae##n##_g_rl_ready, &ae##n##_g_inj_armed,     ae##n##_script_is_running, ae##n##_script_start_raw,     ae##n##_script_set_active, ae##n##_script_eval,     ae##n##_rl_hook_stats, ae##n##_inj_target_alive, nil, NO }

static JinSBEngine gEngines[] = {
    ENGINE_VALUE(1), ENGINE_VALUE(2), ENGINE_VALUE(3)
};
static JinSBEngine *gCurrentEngine;
static BOOL gAppEngineBusy;

static void app_engine_log(const char *line)
{
    if (line) log_user("%s\n", line);
}

static JinSBEngine *engine_for_bundle(NSString *bundle)
{
    if (!bundle.length) return nil;
    for (NSUInteger i = 0; i < sizeof(gEngines) / sizeof(gEngines[0]); i++) {
        JinSBEngine *e = &gEngines[i];
        if (e->used && *e->ready && e->alive() &&
            [e->bundle isEqualToString:bundle]) return e;
    }
    return nil;
}

BOOL jinsb_app_engine_available(void)
{
    return terminus_backend_is_ready() &&
        remote_call_duo_session_active() &&
        RCDemoCurrentLayout() != NULL;
}

BOOL jinsb_app_is_running(NSString *bundleIdentifier)
{
    return engine_for_bundle(bundleIdentifier) != nil;
}

static BOOL signal_target(pid_t pid, int signalValue)
{
    if (pid <= 0) return NO;
    uint64_t result = r_dlsym_call(R_TIMEOUT, "kill",
                                   (uint64_t)pid, (uint64_t)signalValue,
                                   0, 0, 0, 0, 0, 0);
    return r_last_call_ok() && (int)result == 0;
}

static JinSBEngine *free_engine(void)
{
    for (NSUInteger i = 0; i < sizeof(gEngines) / sizeof(gEngines[0]); i++)
        if (!gEngines[i].used) return &gEngines[i];
    return nil;
}

static int bootstrap_result;
static void bootstrap_app(void)
{
    bootstrap_result = gCurrentEngine ? gCurrentEngine->bootstrap() : -1;
    app_engine_log(bootstrap_result == 2
        ? "[JINSB-APP] target threads armed"
        : "[JINSB-APP] target bootstrap did not arm the target");
}

static JinSBAppTarget *load_target(NSString *bundle, JinSBAppTarget *prepared,
                                   NSString **error)
{
    JinSBAppTarget *target = prepared ?: JinSBAppFindTarget(bundle, error);
    if (!target) return nil;

    // The PID captured while describing the LSApplicationProxy can be stale
    // by the time the injector uses it.  Re-read it before deciding that no
    // launch is needed, and always carry the live process record forward.
    int livePID = JinSBAppCurrentPID(bundle);
    if (livePID > 0) {
        target.pid = livePID;
        return target;
    }
    target.pid = 0;

    NSString *launchError = nil;
    if (!JinSBAppLaunch(bundle, YES, &launchError)) {
        if (error) *error = launchError ?: @"target app could not be launched";
        return nil;
    }
    app_engine_log("[JINSB-APP] launched target suspended; waiting for its process record");
    // A suspended launch can take longer than JInSB's original ten-second
    // window on iOS 27.  Do not leave a late-created process behind and then
    // misclassify it as a fresh target on the next Cyanide run.
    for (int i = 0; i < 80; i++) {
        usleep(250000);
        int pid = JinSBAppCurrentPID(bundle);
        if (pid > 0) {
            target.pid = pid;
            // Match JInSB's original lifecycle: a newly-created app needs a
            // short warm-up before its normal worker threads are stable enough
            // for the injector's thread walk.
            app_engine_log("[JINSB-APP] target process exists; waiting for app thread warm-up");
            usleep(4000000);

            // Revalidate after warm-up.  The process may have exited and a
            // new process may have been created while it was starting.
            pid = JinSBAppCurrentPID(bundle);
            if (pid <= 0) {
                if (error) *error = @"target app process disappeared during warm-up";
                return nil;
            }
            target.pid = pid;
            return target;
        }
    }
    if (error) *error = @"target app did not obtain a PID";
    return nil;
}

BOOL jinsb_app_inject_sync(NSString *bundleIdentifier, NSString **error)
{
    if (error) *error = nil;
    if (gAppEngineBusy) {
        if (error) *error = @"another app injection is already running";
        return NO;
    }
    if (!jinsb_app_engine_available()) {
        if (error) *error = @"Cyanide KRW and the SpringBoard session are not ready";
        return NO;
    }
    if (engine_for_bundle(bundleIdentifier)) return YES;

    // Match System Info's post-KRW file-access step for ordinary-app targets.
    // JInSB's pump creates its handoff file in the target app container, so
    // KRW alone is insufficient on iOS 27. This gate is intentionally here,
    // inside the app engine, and therefore does not change SpringBoard-only
    // RepoTweaks. Cached/current-boot tokens are reused; otherwise the live
    // Terminus KRW session issues and verifies them before injection starts.
    NSString *sandboxError = nil;
    if (!terminus_sbx_escape(&sandboxError)) {
        if (error) *error = sandboxError.length
            ? [NSString stringWithFormat:@"JInSB app file access unavailable: %@", sandboxError]
            : @"JInSB app file access unavailable";
        app_engine_log([[NSString stringWithFormat:
            @"[JINSB-APP] file-access gate refused: %@",
            sandboxError ?: @"root sandbox tokens could not be consumed"] UTF8String]);
        return NO;
    }

    // Resolve the target before suspending it. JInSB performs its own live
    // injection-offset discovery after the target has a valid PID.
    JinSBAppTarget *prepared = nil;
    NSString *prepareError = nil;
    if (!JinSBAppPrepareTarget(bundleIdentifier, &prepared, NULL,
                               &prepareError)) {
        if (error) *error = prepareError ?: @"live app-engine layout did not resolve";
        return NO;
    }
    JinSBAppTarget *target = load_target(bundleIdentifier, prepared, error);
    if (!target) return NO;
    if (!target.bundlePath.length || !target.containerPath.length ||
        !target.executable.length) {
        if (error) *error = @"target app paths are incomplete";
        return NO;
    }

    // Do not SIGSTOP a PID cached before the launch/warm-up boundary.  This
    // final lookup also prevents a late launch from being confused with a
    // stale process record after a previous failed attempt.
    int verifiedPID = JinSBAppCurrentPID(bundleIdentifier);
    if (verifiedPID <= 0) {
        if (error) *error = @"target app no longer has a live PID";
        return NO;
    }
    if (verifiedPID != target.pid) {
        app_engine_log("[JINSB-APP] refreshed target PID before bootstrap");
        target.pid = verifiedPID;
    }

    JinSBEngine *engine = free_engine();
    if (!engine) {
        if (error) *error = @"all three JInSB app-engine slots are in use";
        return NO;
    }

    gAppEngineBusy = YES;
    gCurrentEngine = engine;
    engine->used = YES;
    engine->bundle = [bundleIdentifier copy];
    *engine->ready = 0;
    *engine->armed = 0;
    engine->setTarget(target.executable, bundleIdentifier,
                      target.containerPath, target.arm64e ? 1 : 0);

    BOOL stopped = signal_target(target.pid, SIGSTOP);
    if (!stopped) {
        if (error) *error = @"could not suspend the target app safely";
        engine->used = NO;
        engine->bundle = nil;
        gCurrentEngine = nil;
        gAppEngineBusy = NO;
        return NO;
    }
    usleep(300000);

    bootstrap_result = -1;
    int kernelResult = kernel_run(bootstrap_app);
    if (kernelResult != 0 || bootstrap_result != 2 || !*engine->armed) {
        if (error) *error = @"JInSB target bootstrap failed; see the chain log";
        signal_target(target.pid, SIGCONT);
        engine->used = NO;
        engine->bundle = nil;
        gCurrentEngine = nil;
        gAppEngineBusy = NO;
        return NO;
    }

    if (!signal_target(target.pid, SIGCONT)) {
        if (error) *error = @"target app could not be resumed after preparation";
        engine->used = NO;
        engine->bundle = nil;
        gCurrentEngine = nil;
        gAppEngineBusy = NO;
        return NO;
    }

    NSString *openError = nil;
    if (!JinSBAppLaunch(bundleIdentifier, NO, &openError)) {
        if (error) *error = openError ?: @"target app could not be opened after preparation";
        engine->used = NO;
        engine->bundle = nil;
        gCurrentEngine = nil;
        gAppEngineBusy = NO;
        return NO;
    }

    int channel = engine->channel();
    int started = channel == 0 ? engine->start() : -1;
    if (channel != 0 || started != 0 || !*engine->ready) {
        if (error) *error = @"JInSB app channel did not become ready";
        engine->used = NO;
        engine->bundle = nil;
        gCurrentEngine = nil;
        gAppEngineBusy = NO;
        return NO;
    }

    app_engine_log([[NSString stringWithFormat:
        @"[JINSB-APP] channel ready bundle=%@ pid=%d slice=%s",
        bundleIdentifier, target.pid, target.arm64e ? "arm64e" : "arm64"] UTF8String]);
    gAppEngineBusy = NO;
    return YES;
}

BOOL jinsb_app_apply_in_session(NSString *identifier,
                                NSString *bundleIdentifier,
                                NSString *script)
{
    if (!identifier.length || !bundleIdentifier.length || !script.length) return NO;
    NSString *error = nil;
    if (!jinsb_app_inject_sync(bundleIdentifier, &error)) {
        app_engine_log([[NSString stringWithFormat:
            @"[JINSB-APP] %@ refused: %@", identifier,
            error ?: @"target injection failed"] UTF8String]);
        return NO;
    }
    JinSBEngine *engine = engine_for_bundle(bundleIdentifier);
    if (!engine) return NO;
    BOOL ok = engine->scriptStartRaw(identifier, script);
    app_engine_log([[NSString stringWithFormat:
        @"[JINSB-APP] %@ %@ in %@", identifier, ok ? @"started" : @"failed",
        bundleIdentifier] UTF8String]);
    return ok;
}

BOOL jinsb_app_stop_in_session(NSString *identifier)
{
    if (!identifier.length) return NO;
    BOOL stopped = NO;
    for (NSUInteger i = 0; i < sizeof(gEngines) / sizeof(gEngines[0]); i++) {
        JinSBEngine *engine = &gEngines[i];
        if (!engine->used || !*engine->ready) continue;
        if (engine->scriptIsRunning(identifier)) {
            engine->scriptSetActive(identifier, NO);
            stopped = YES;
        }
    }
    return stopped;
}

NSString *jinsb_app_eval(NSString *code)
{
    if (gCurrentEngine && *gCurrentEngine->ready) return gCurrentEngine->eval(code);
    return @"no ordinary app engine is active";
}

NSString *jinsb_app_hook_stats(void)
{
    if (gCurrentEngine && *gCurrentEngine->ready) return gCurrentEngine->stats();
    return @"no ordinary app engine is active";
}

