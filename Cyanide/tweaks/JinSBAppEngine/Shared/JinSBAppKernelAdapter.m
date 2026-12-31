//
// Cyanide adapter for JInSB's app-engine Kernel.h contract.
//
#import "Kernel.h.h"
#import "../../JinSBAppBackend.h"
#import "../../../kexploit/terminus_backend.h"
#import "../../../kexploit/kutils.h"
#import "../../../LogTextView.h"
#import "../../../terminus/sources/krw/rc_layout.h"
#import <UIKit/UIKit.h>
#include <unistd.h>

void app_log(const char *line)
{
    if (line) log_user("%s\n", line);
}

int fc_kread(uint64_t address, void *out, uint32_t size)
{
    return JinSBAppBackendRead(address, out, size) ? 0 : -1;
}

int fc_kwrite64(const char *what, uint64_t address, uint64_t value, int live)
{
    (void)live;
    return JinSBAppBackendWrite64(address, value,
                                  what ? [NSString stringWithUTF8String:what] : nil)
        ? 0 : -1;
}

int fc_kernel_39bit(void)
{
    return (terminus_backend_kernel_base() >> 40) == 0xffffff;
}

uint64_t fc_strip(uint64_t pointer)
{
    return kutils_decode_kernel_ptr(pointer);
}

uint64_t fc_proc(void)
{
    return JinSBAppBackendSelfProc();
}

uint64_t fc_task(void)
{
    return JinSBAppBackendSelfTask();
}

int kernel_run(void (*hook)(void))
{
    if (!hook || !terminus_backend_is_ready()) {
        app_log("[JINSB-APP] kernel_run refused: Cyanide KRW is not ready");
        return -1;
    }
    // JInSB's inject_bootstrap() performs its own validated inj_discover()
    // after the target has a PID and is suspended. Do not run Cyanide's
    // RCDemo layout resolver as a second offset source here.
    app_log("[JINSB-APP] running JInSB bootstrap; target offsets are discovered by JInSB");
    hook();
    return 0;
}

int kernel_selftest(void)
{
    return -1;
}

NSArray<NSString *> *jinsb_cylinder_options(void)
{
    return @[];
}

