//
// Cyanide's JInSB ordinary-app engine manager.
//
#import <Foundation/Foundation.h>

FOUNDATION_EXPORT BOOL jinsb_app_engine_available(void);
FOUNDATION_EXPORT BOOL jinsb_app_apply_in_session(NSString *identifier,
                                                  NSString *bundleIdentifier,
                                                  NSString *script);
FOUNDATION_EXPORT BOOL jinsb_app_stop_in_session(NSString *identifier);
FOUNDATION_EXPORT BOOL jinsb_app_is_running(NSString *bundleIdentifier);
FOUNDATION_EXPORT NSString *jinsb_app_eval(NSString *code);
FOUNDATION_EXPORT NSString *jinsb_app_hook_stats(void);

