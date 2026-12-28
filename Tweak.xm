#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <os/log.h>
#include <atomic>
#include <fcntl.h>
#include <stdio.h>
#include <sys/stat.h>
#include <unistd.h>

@interface SBLockScreenManager : NSObject
+ (instancetype)sharedInstance;
@property (nonatomic, readonly, getter=isUILocked) BOOL UILocked;
@property (nonatomic, readonly, getter=isLockScreenActive) BOOL lockScreenActive;
@end

@interface SBSystemGestureManager : NSObject
- (BOOL)_isGestureWithTypeAllowed:(NSUInteger)type;
@end

@interface SBNotificationCenterController : NSObject
- (BOOL)isVisible;
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer;
- (void)_handleShowNotificationCenterGesture:(id)gestureRecognizer;
@end

@interface SBCoverSheetSystemGesturesDelegate : NSObject
@property (nonatomic, readonly) UIGestureRecognizer *presentGestureRecognizer;
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer;
@end

enum NUNCLockState {
    NUNCLockStateUnknown,
    NUNCLockStateLocked,
    NUNCLockStateUnlocked,
};

static void NUNCLog(NSString *message, BOOL reset = NO) {
    os_log(OS_LOG_DEFAULT, "[NoUnlockedNC] %{public}@", message);

    int logFD = open("/var/mobile/Library/NoUnlockedNC.log",
                     O_WRONLY | O_CREAT | O_APPEND | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC, 0600);
    if (logFD < 0) {
        return;
    }

    struct stat status;
    if (fstat(logFD, &status) == 0 && S_ISREG(status.st_mode) && status.st_nlink == 1 &&
        (reset ? ftruncate(logFD, 0) == 0 : status.st_size < 8192)) {
        dprintf(logFD, "[NoUnlockedNC] %s\n", [message UTF8String]);
    }
    close(logFD);
}

static void NUNCLogSelector(const char *className, SEL selector, BOOL classMethod = NO) {
    Class targetClass = objc_getClass(className);
    Method method = targetClass == Nil ? NULL : (classMethod ? class_getClassMethod(targetClass, selector)
                                                            : class_getInstanceMethod(targetClass, selector));
    NUNCLog([NSString stringWithFormat:@"%c[%s %s] selector=%s", classMethod ? '+' : '-',
                                        className, sel_getName(selector),
                                        targetClass == Nil ? "class-missing" : (method ? "present" : "missing")]);
}

static void NUNCLogDecision(std::atomic<unsigned> &seen, const char *entry, NUNCLockState lockState,
                            BOOL blocked, NSUInteger gestureType = NSNotFound) {
    unsigned mask = 1u << (2 * lockState + (blocked ? 1 : 0));
    if ((seen.fetch_or(mask, std::memory_order_relaxed) & mask) != 0) {
        return;
    }

    const char *state = lockState == NUNCLockStateUnknown ? "unknown" :
                        (lockState == NUNCLockStateLocked ? "locked" : "unlocked");
    NSString *detail = gestureType == NSNotFound ? @"" :
                        [NSString stringWithFormat:@" gestureType=%lu", (unsigned long)gestureType];
    NUNCLog([NSString stringWithFormat:@"%s lock=%s decision=%s%@", entry, state,
                                        blocked ? "block" : "original", detail]);
}

static NUNCLockState NUNCGetLockState(void) {
    Class managerClass = objc_getClass("SBLockScreenManager");
    if (managerClass == Nil || ![managerClass respondsToSelector:@selector(sharedInstance)]) {
        return NUNCLockStateUnknown;
    }

    id manager = [managerClass sharedInstance];
    if (manager == nil) {
        return NUNCLockStateUnknown;
    }

    if ([manager respondsToSelector:@selector(isUILocked)]) {
        return [manager isUILocked] ? NUNCLockStateLocked : NUNCLockStateUnlocked;
    }

    if ([manager respondsToSelector:@selector(isLockScreenActive)]) {
        return [manager isLockScreenActive] ? NUNCLockStateLocked : NUNCLockStateUnlocked;
    }

    return NUNCLockStateUnknown;
}

static BOOL NUNCIsCoverSheetGesture(UIGestureRecognizer *gestureRecognizer) {
    NSString *description = [gestureRecognizer description];
    return [description rangeOfString:@"CoverSheetGrabberTongue"].location != NSNotFound;
}

static BOOL NUNCIsNotificationCenterPresentGesture(SBCoverSheetSystemGesturesDelegate *delegate, UIGestureRecognizer *gestureRecognizer) {
    if ([delegate respondsToSelector:@selector(presentGestureRecognizer)]) {
        UIGestureRecognizer *presentGestureRecognizer = [delegate presentGestureRecognizer];
        if (presentGestureRecognizer != nil) {
            return presentGestureRecognizer == gestureRecognizer;
        }
    }

    return NUNCIsCoverSheetGesture(gestureRecognizer);
}

%group NUNCLegacySystemGesture

%hook SBSystemGestureManager

- (BOOL)_isGestureWithTypeAllowed:(NSUInteger)type {
    static std::atomic<unsigned> seen{0};
    NUNCLockState lockState = NUNCGetLockState();
    BOOL blocked = lockState == NUNCLockStateUnlocked && type == 1;
    NUNCLogDecision(seen, "SBSystemGestureManager._isGestureWithTypeAllowed:", lockState, blocked, type);
    if (blocked) {
        return NO;
    }

    return %orig(type);
}

%end

%end

%group NUNCNotificationCenterController

%hook SBNotificationCenterController

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    static std::atomic<unsigned> seen{0};
    NUNCLockState lockState = NUNCGetLockState();
    BOOL blocked = lockState == NUNCLockStateUnlocked && ![self isVisible];
    NUNCLogDecision(seen, "SBNotificationCenterController.gestureRecognizerShouldBegin:", lockState, blocked);
    if (blocked) {
        return NO;
    }

    return %orig(gestureRecognizer);
}

- (void)_handleShowNotificationCenterGesture:(id)gestureRecognizer {
    static std::atomic<unsigned> seen{0};
    NUNCLockState lockState = NUNCGetLockState();
    BOOL blocked = lockState == NUNCLockStateUnlocked && ![self isVisible];
    NUNCLogDecision(seen, "SBNotificationCenterController._handleShowNotificationCenterGesture:", lockState, blocked);
    if (blocked) {
        return;
    }

    %orig(gestureRecognizer);
}

%end

%end

%group NUNCCoverSheetGestures

%hook SBCoverSheetSystemGesturesDelegate

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    static std::atomic<unsigned> seen{0};
    NUNCLockState lockState = NUNCGetLockState();
    BOOL blocked = lockState == NUNCLockStateUnlocked && NUNCIsNotificationCenterPresentGesture(self, gestureRecognizer);
    NUNCLogDecision(seen, "SBCoverSheetSystemGesturesDelegate.gestureRecognizerShouldBegin:", lockState, blocked);
    if (blocked) {
        return NO;
    }

    return %orig(gestureRecognizer);
}

%end

%end

%ctor {
    @autoreleasepool {
        NSString *bundleIdentifier = [NSBundle mainBundle].bundleIdentifier;
        if (![bundleIdentifier isEqualToString:@"com.apple.springboard"]) {
            return;
        }

        NUNCLog([NSString stringWithFormat:@"loaded in SpringBoard (%@; %@)", [NSDate date],
                                            [[NSProcessInfo processInfo] operatingSystemVersionString]], YES);
        NUNCLogSelector("SBLockScreenManager", @selector(sharedInstance), YES);
        NUNCLogSelector("SBLockScreenManager", @selector(isUILocked));
        NUNCLogSelector("SBLockScreenManager", @selector(isLockScreenActive));
        NUNCLogSelector("SBSystemGestureManager", @selector(_isGestureWithTypeAllowed:));
        NUNCLogSelector("SBNotificationCenterController", @selector(isVisible));
        NUNCLogSelector("SBNotificationCenterController", @selector(gestureRecognizerShouldBegin:));
        NUNCLogSelector("SBNotificationCenterController", @selector(_handleShowNotificationCenterGesture:));
        NUNCLogSelector("SBCoverSheetSystemGesturesDelegate", @selector(gestureRecognizerShouldBegin:));
        NUNCLogSelector("SBCoverSheetSystemGesturesDelegate", @selector(presentGestureRecognizer));

        if (objc_getClass("SBSystemGestureManager") != Nil) {
            %init(NUNCLegacySystemGesture);
        }

        if (objc_getClass("SBNotificationCenterController") != Nil) {
            %init(NUNCNotificationCenterController);
        }

        if (objc_getClass("SBCoverSheetSystemGesturesDelegate") != Nil) {
            %init(NUNCCoverSheetGestures);
        }
    }
}
