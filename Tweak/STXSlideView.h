#import <UIKit/UIKit.h>

// iOS 9 style "slide to unlock" label: chevron + text with a moving glint.
// Drawn entirely with public UIKit so it works on iOS 15-17, where the
// private _UIGlintyStringView no longer renders its text on the lock screen.
@interface STXSlideView : UIView

- (instancetype)initWithText:(NSString *)text fontSize:(CGFloat)fontSize;

// Applies all user settings at once. Font size is the user's base size and is
// scaled to the screen width so the label keeps the original iOS 9 proportions.
- (void)applyText:(NSString *)text fontSize:(CGFloat)fontSize color:(UIColor *)color showChevron:(BOOL)showChevron;

- (void)show;
- (void)hide;

@end
