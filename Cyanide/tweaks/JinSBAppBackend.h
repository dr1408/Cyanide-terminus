//
//  JinSBAppBackend.h
//  The narrow boundary between Cyanide's live KRW/layout resolver and the
//  JInSB app-engine injector.
//
//  This file deliberately contains no injection writes.  The app engine must
//  consume a layout proved for the current boot; it must never fall back to a
//  remembered iPhone/build table.
//

#import <Foundation/Foundation.h>
#include <stdbool.h>
#include <stdint.h>
#include <sys/types.h>

NS_ASSUME_NONNULL_BEGIN

typedef struct {
    uint32_t o_task_proc;
    uint32_t i_task_threads;
    uint32_t i_task_space;
    uint32_t i_space_table;
    uint32_t i_port_receiver;
    uint32_t i_proc_name;
    uint32_t i_th_options;
    uint32_t i_th_kstack;
    // May be zero during Cyanide preflight on 39-bit targets.  The imported
    // JInSB app engine fills it with its validated live inj_discover() pass
    // before touching the target thread.
    uint32_t i_th_jop;
    uint32_t i_th_excinfo;
    uint32_t i_th_tro;
    uint32_t i_th_mutex;
    uint32_t i_th_ctid;
    uint32_t i_tro_actions;
} JinSBAppInjectionLayout;

// Builds the JInSB-shaped offset record from Cyanide's effective, live
// RCDemoLayout.  The resolver validates the current boot before this returns.
// No process injection or kernel write is performed.
FOUNDATION_EXPORT BOOL JinSBAppResolveInjectionLayout(
    JinSBAppInjectionLayout *outLayout,
    NSString * _Nullable * _Nullable error);

FOUNDATION_EXPORT BOOL JinSBAppBackendReady(void);
FOUNDATION_EXPORT BOOL JinSBAppBackendRead(uint64_t address, void *buffer,
                                           size_t size);
FOUNDATION_EXPORT BOOL JinSBAppBackendWrite64(uint64_t address, uint64_t value,
                                              NSString * _Nullable reason);
FOUNDATION_EXPORT uint64_t JinSBAppBackendSelfProc(void);
FOUNDATION_EXPORT uint64_t JinSBAppBackendSelfTask(void);
FOUNDATION_EXPORT BOOL JinSBAppBackendResolveProc(pid_t pid, uint64_t *proc,
                                                  NSString * _Nullable * _Nullable error);
FOUNDATION_EXPORT BOOL JinSBAppBackendResolveTask(uint64_t proc, uint64_t *task,
                                                  NSString * _Nullable * _Nullable error);

NS_ASSUME_NONNULL_END
