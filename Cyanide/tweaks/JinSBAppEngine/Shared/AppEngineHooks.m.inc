// Per-engine callbacks used by the copied JInSB source/preferences layer.
// These must stay beside the engine's namespaced Script.m.inc.

// AppEngineN.h has already renamed Script.m.inc's public functions. Import
// the declarations here so the generated wrapper calls aeN_script_* symbols
// with prototypes visible to the compiler.
#import "Script.h.h"

void tweak_script_set_active(NSString *identifier, BOOL on)
{
    script_set_active(identifier, on);
}

BOOL tweak_script_is_running(NSString *identifier)
{
    return script_is_running(identifier);
}
