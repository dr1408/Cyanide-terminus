//
//  JinSBAppTargets.h
//  SpringBoard-side discovery used by the future ordinary-app engine.
//

#import <Foundation/Foundation.h>
#include <sys/types.h>

NS_ASSUME_NONNULL_BEGIN

@interface JinSBAppTarget : NSObject
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, copy) NSString *displayName;
@property (nonatomic, copy) NSString *executable;
@property (nonatomic, copy) NSString *bundlePath;
@property (nonatomic, copy) NSString *containerPath;
@property (nonatomic) pid_t pid;
@property (nonatomic) BOOL userApp;
@property (nonatomic) BOOL arm64e;
@end

// Requires an already-open SpringBoard RemoteCall session. This is discovery
// only: it does not launch, suspend, signal, or modify an application.
FOUNDATION_EXPORT NSArray<JinSBAppTarget *> * _Nullable
JinSBAppListTargets(NSString * _Nullable * _Nullable error);

FOUNDATION_EXPORT JinSBAppTarget * _Nullable
JinSBAppFindTarget(NSString *bundleIdentifier,
                   NSString * _Nullable * _Nullable error);

// Lifecycle primitives used only by the app engine. They run through the
// already-open SpringBoard session; they do not use a second RemoteCall path.
FOUNDATION_EXPORT int JinSBAppCurrentPID(NSString *bundleIdentifier);
FOUNDATION_EXPORT BOOL JinSBAppLaunch(NSString *bundleIdentifier, BOOL suspended,
                                      NSString * _Nullable * _Nullable error);

NS_ASSUME_NONNULL_END
