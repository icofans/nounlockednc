#import <UIKit/UIKit.h>
#import <objc/runtime.h>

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

static BOOL NUNCIsUnlocked(void) {
    Class managerClass = objc_getClass("SBLockScreenManager");
    if (managerClass == Nil || ![managerClass respondsToSelector:@selector(sharedInstance)]) {
        return NO;
    }

    id manager = [managerClass sharedInstance];
    if (manager == nil) {
        return NO;
    }

    if ([manager respondsToSelector:@selector(isUILocked)]) {
        return ![manager isUILocked];
    }

    if ([manager respondsToSelector:@selector(isLockScreenActive)]) {
        return ![manager isLockScreenActive];
    }

    return NO;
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
    if (NUNCIsUnlocked() && type == 1) {
        return NO;
    }

    return %orig(type);
}

%end

%end

%group NUNCNotificationCenterController

%hook SBNotificationCenterController

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (NUNCIsUnlocked() && ![self isVisible]) {
        return NO;
    }

    return %orig(gestureRecognizer);
}

- (void)_handleShowNotificationCenterGesture:(id)gestureRecognizer {
    if (NUNCIsUnlocked() && ![self isVisible]) {
        return;
    }

    %orig(gestureRecognizer);
}

%end

%end

%group NUNCCoverSheetGestures

%hook SBCoverSheetSystemGesturesDelegate

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (NUNCIsUnlocked() && NUNCIsNotificationCenterPresentGesture(self, gestureRecognizer)) {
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
