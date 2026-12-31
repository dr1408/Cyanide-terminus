//
//  JinSBAppBackend.m
//

#import "JinSBAppBackend.h"
#import "../kexploit/terminus_backend.h"
#import "../terminus/sources/krw/rc_layout.h"
#import "../LogTextView.h"
#include <string.h>

static BOOL JinSBAppFail(NSString **error, NSString *message)
{
    if (error) *error = message;
    log_user("[JINSB-APP] %s\n", message.UTF8String);
    return NO;
}

static BOOL JinSBAppFieldPresent(uint32_t value)
{
    // p_name is a four-byte-aligned field on the 17.x kernels; the injector
    // only requires the offsets to point inside the proved object.  The
    // individual qword stores are checked separately below.
    return value != 0 && (value & 3u) == 0;
}

BOOL JinSBAppBackendReady(void)
{
    return terminus_backend_is_ready() && RCDemoCurrentLayout() != NULL;
}

BOOL JinSBAppResolveInjectionLayout(JinSBAppInjectionLayout *outLayout,
                                    NSString **error)
{
    if (!outLayout) return JinSBAppFail(error, @"missing output layout");
    memset(outLayout, 0, sizeof(*outLayout));

    if (!terminus_backend_is_ready()) {
        return JinSBAppFail(error, @"kernel access is not ready");
    }

    // RCDemoResolveTarget is idempotent for the current boot.  Calling it here
    // makes this adapter safe when the app engine is entered after a KRW-only
    // run but before another RemoteCall feature has resolved the live layout.
    NSString *resolveError = nil;
    if (!RCDemoResolveTarget(&resolveError)) {
        return JinSBAppFail(error, resolveError ?: @"live RemoteCall layout did not resolve");
    }

    const RCDemoLayout *rc = RCDemoCurrentLayout();
    if (!rc || !rc->self_proc || !rc->self_task) {
        return JinSBAppFail(error, @"live layout has no self proc/task anchors");
    }

    uint64_t taskProcDelta = rc->self_task - rc->self_proc;
    if (rc->self_task <= rc->self_proc || taskProcDelta > 0x2000) {
        return JinSBAppFail(error, @"self task/proc relationship is outside the proved allocation");
    }

    JinSBAppInjectionLayout candidate = {
        .o_task_proc = (uint32_t)taskProcDelta,
        .i_task_threads = rc->task_threads,
        .i_task_space = rc->task_itk_space,
        .i_space_table = rc->ipc_space_table,
        // JInSB's IPC table layout is intentionally kept explicit.  The value
        // is checked by the RemoteCall resolver while proving the task space.
        .i_port_receiver = 0x48,
        .i_proc_name = rc->proc_name[0],
        .i_th_options = rc->thread_options,
        .i_th_kstack = rc->thread_machine_kstackptr,
        .i_th_jop = rc->thread_jop_pid,
        .i_th_excinfo = rc->thread_mach_exc_os_reason,
        .i_th_tro = rc->thread_t_tro,
        .i_th_mutex = rc->thread_mutex_lck_mtx_data,
        .i_th_ctid = rc->thread_ctid,
        .i_tro_actions = rc->thread_ro_exc_actions,
    };

    const uint32_t values[] = {
        candidate.i_task_threads, candidate.i_task_space,
        candidate.i_space_table, candidate.i_port_receiver,
        candidate.i_proc_name, candidate.i_th_options,
        candidate.i_th_kstack, candidate.i_th_jop,
        candidate.i_th_excinfo, candidate.i_th_tro,
        candidate.i_th_mutex, candidate.i_th_ctid,
        candidate.i_tro_actions,
    };
    for (size_t i = 0; i < sizeof(values) / sizeof(values[0]); i++) {
        // On 39-bit targets Cyanide's generic RemoteCall layout may leave
        // thread_jop_pid unset.  That is not an app-engine failure: the
        // imported JInSB injector runs inj_discover() after the target is
        // selected and derives jop_pid from the live target thread.  Keep
        // this preflight gate strict for every other field, but defer only
        // this one field to JInSB's own validated discovery.
        if (i == 7 && values[i] == 0) continue;
        if (!JinSBAppFieldPresent(values[i])) {
            return JinSBAppFail(error, [NSString stringWithFormat:
                @"live JInSB field %zu is missing or unaligned (0x%x)", i, values[i]]);
        }
    }
    const uint32_t qwordFields[] = {
        candidate.i_th_options, candidate.i_th_kstack, candidate.i_th_jop,
        candidate.i_th_excinfo, candidate.i_th_tro, candidate.i_th_mutex,
        candidate.i_th_ctid, candidate.i_tro_actions,
    };
    for (size_t i = 0; i < sizeof(qwordFields) / sizeof(qwordFields[0]); i++) {
        // qwordFields[2] is i_th_jop.  It is intentionally allowed to remain
        // zero here because the app-engine bootstrap discovers it live before
        // any target-thread write.
        if (i == 2 && candidate.i_th_jop == 0) continue;
        if ((qwordFields[i] & 7u) != 0) {
            return JinSBAppFail(error, [NSString stringWithFormat:
                @"live qword injection field %zu is unaligned (0x%x)", i, qwordFields[i]]);
        }
    }

    *outLayout = candidate;
    log_user("[JINSB-APP] live layout ready target=%d proc=0x%llx task=0x%llx "
             "task_threads=0x%x itk_space=0x%x proc_name=0x%x "
             "t_tro=0x%x mutex=0x%x ctid=0x%x exc=0x%x jop=0x%x kstack=0x%x\n",
             (int)rc->target,
             (unsigned long long)rc->self_proc,
             (unsigned long long)rc->self_task,
             candidate.i_task_threads, candidate.i_task_space,
             candidate.i_proc_name, candidate.i_th_tro,
             candidate.i_th_mutex, candidate.i_th_ctid,
             candidate.i_th_excinfo, candidate.i_th_jop,
             candidate.i_th_kstack);
    if (candidate.i_th_jop == 0) {
        log_user("[JINSB-APP] jop_pid deferred to JInSB live discovery (app-engine only)\n");
    }
    return YES;
}

BOOL JinSBAppBackendRead(uint64_t address, void *buffer, size_t size)
{
    return address && buffer && size &&
        terminus_backend_read(address, buffer, size) == 0;
}

BOOL JinSBAppBackendWrite64(uint64_t address, uint64_t value, NSString *reason)
{
    if (!address || (address & 7)) {
        log_user("[JINSB-APP] refused unaligned write address=0x%llx\n",
                 (unsigned long long)address);
        return NO;
    }
    int result = terminus_backend_kwrite64_exact(address, value);
    if (result != 0) {
        log_user("[JINSB-APP] write failed address=0x%llx value=0x%llx reason=%s rc=%d\n",
                 (unsigned long long)address, (unsigned long long)value,
                 reason.UTF8String ?: "unspecified", result);
        return NO;
    }
    return YES;
}

uint64_t JinSBAppBackendSelfProc(void)
{
    const RCDemoLayout *layout = RCDemoCurrentLayout();
    return layout ? layout->self_proc : 0;
}

uint64_t JinSBAppBackendSelfTask(void)
{
    const RCDemoLayout *layout = RCDemoCurrentLayout();
    return layout ? layout->self_task : 0;
}

BOOL JinSBAppBackendResolveProc(pid_t pid, uint64_t *proc, NSString **error)
{
    if (!proc) return JinSBAppFail(error, @"missing proc output");
    if (!RCDemoResolveProcByPID(pid, proc, error)) return NO;
    return *proc != 0 || JinSBAppFail(error, @"PID resolver returned a null proc");
}

BOOL JinSBAppBackendResolveTask(uint64_t proc, uint64_t *task, NSString **error)
{
    if (!task) return JinSBAppFail(error, @"missing task output");
    if (!RCDemoResolveTaskForProc(proc, task, error)) return NO;
    return *task != 0 || JinSBAppFail(error, @"task resolver returned a null task");
}
