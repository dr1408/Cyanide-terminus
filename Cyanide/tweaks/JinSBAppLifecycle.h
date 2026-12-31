//
//  JinSBAppLifecycle.h
//  Fail-closed target preparation for the future JInSB app engine.
//

#import <Foundation/Foundation.h>
#import "JinSBAppBackend.h"
#import "JinSBAppTargets.h"

NS_ASSUME_NONNULL_BEGIN

// Describes the app before any target lifecycle operation. JInSB performs its
// own live injection-offset discovery after the target is suspended; this
// function does not add a pre-launch duplicate resolver.
FOUNDATION_EXPORT BOOL
JinSBAppPrepareTarget(NSString *bundleIdentifier,
                      JinSBAppTarget * _Nullable * _Nullable target,
                      JinSBAppInjectionLayout * _Nullable layout,
                      NSString * _Nullable * _Nullable error);

NS_ASSUME_NONNULL_END
