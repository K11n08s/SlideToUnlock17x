// SlideToUnlock17x
// iOS 9 style lock screen for rootless jailbreaks on iOS 15-17:
//   - "slide to unlock" label with glint (swipe right to unlock)
//   - iOS 9 style notifications and banners
//   - optional iOS 9 style music player (experimental)
//   - iOS 9 lock sound

#import <rootless.h>
#import <notify.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <AudioToolbox/AudioServices.h>
#import "Headers.h"

#pragma mark - Constants

static NSString *const kSTXPrefsDomain = @"com.stu17x.prefs";
#define kSTXNotifyPrefsChanged      "com.stu17x/prefsChanged"
#define kSTXNotifyTestNotifications "com.stu17x/testNotifications"
#define kSTXNotifyTestBanner        "com.stu17x/testBanner"
#define kSTXNotifyRespring          "com.stu17x/respring"

// Vertical position of the slider center, measured from the bottom as a
// fraction of the screen height (matches the iOS 9 layout).
static const CGFloat kSliderBottomRatio = 0.12;
static const CGFloat kSliderHeight = 120.0;

#pragma mark - Preferences

static BOOL tweakEnabled;
static BOOL lockSoundEnabled;

static BOOL sliderEnabled;
static NSString *sliderText;
static CGFloat sliderFontSize;
static NSString *sliderColorHex;
static BOOL sliderShowChevron;
static BOOL sliderAutoHide;

static BOOL notificationsEnabled;
static BOOL bannersEnabled;
static BOOL separatorsEnabled;
static CGFloat separatorAlpha;
static BOOL groupingDisabled;

static BOOL musicEnabled;
static BOOL musicHideProgressBar;
static BOOL musicHideControls;
static BOOL musicHideVolumeSlider;
static BOOL musicHideArtwork;
static BOOL musicHideSongTitle;
static BOOL musicHideArtist;

static NSDictionary *STXDefaultPreferences(void) {
    return @{
        @"enabled": @YES,
        @"lockSound": @YES,
        @"sliderEnabled": @YES,
        @"sliderText": @"slide to unlock",
        @"sliderFontSize": @"25",
        @"sliderColor": @"#FFFFFF",
        @"sliderShowChevron": @YES,
        @"sliderAutoHide": @YES,
        @"notificationsEnabled": @YES,
        @"bannersEnabled": @YES,
        @"separatorsEnabled": @YES,
        @"separatorAlpha": @0.45,
        @"groupingDisabled": @NO,
        @"musicEnabled": @NO,
        @"musicHideProgressBar": @NO,
        @"musicHideControls": @NO,
        @"musicHideVolumeSlider": @NO,
        @"musicHideArtwork": @NO,
        @"musicHideSongTitle": @NO,
        @"musicHideArtist": @NO,
    };
}

static id STXPreference(NSString *key) {
    id value = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, (__bridge CFStringRef)kSTXPrefsDomain));
    return value ?: STXDefaultPreferences()[key];
}

static BOOL STXBool(NSString *key) {
    id value = STXPreference(key);
    return [value respondsToSelector:@selector(boolValue)] ? [value boolValue] : NO;
}

static CGFloat STXFloat(NSString *key) {
    id value = STXPreference(key);
    return [value respondsToSelector:@selector(doubleValue)] ? (CGFloat)[value doubleValue] : 0.0;
}

static NSString *STXString(NSString *key) {
    id value = STXPreference(key);
    return [value isKindOfClass:[NSString class]] ? value : [value description];
}

static void STXLoadPreferences(void) {
    CFPreferencesAppSynchronize((__bridge CFStringRef)kSTXPrefsDomain);

    tweakEnabled = STXBool(@"enabled");
    lockSoundEnabled = STXBool(@"lockSound");

    sliderEnabled = STXBool(@"sliderEnabled");
    sliderText = STXString(@"sliderText");
    sliderFontSize = STXFloat(@"sliderFontSize");
    if (sliderFontSize < 8.0 || sliderFontSize > 80.0) sliderFontSize = 25.0;
    sliderColorHex = STXString(@"sliderColor");
    sliderShowChevron = STXBool(@"sliderShowChevron");
    sliderAutoHide = STXBool(@"sliderAutoHide");

    notificationsEnabled = STXBool(@"notificationsEnabled");
    bannersEnabled = STXBool(@"bannersEnabled");
    separatorsEnabled = STXBool(@"separatorsEnabled");
    separatorAlpha = STXFloat(@"separatorAlpha");
    groupingDisabled = STXBool(@"groupingDisabled");

    musicEnabled = STXBool(@"musicEnabled");
    musicHideProgressBar = STXBool(@"musicHideProgressBar");
    musicHideControls = STXBool(@"musicHideControls");
    musicHideVolumeSlider = STXBool(@"musicHideVolumeSlider");
    musicHideArtwork = STXBool(@"musicHideArtwork");
    musicHideSongTitle = STXBool(@"musicHideSongTitle");
    musicHideArtist = STXBool(@"musicHideArtist");
}

#pragma mark - Helpers

static UIColor *STXColorFromHex(NSString *hex) {
    NSString *clean = [[hex ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]
                       stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (clean.length != 6) return [UIColor whiteColor];
    unsigned int rgb = 0;
    if (![[NSScanner scannerWithString:clean] scanHexInt:&rgb]) return [UIColor whiteColor];
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0
                           alpha:1.0];
}

// Reads an object ivar without crashing when the ivar does not exist on this iOS version.
static id STXObjectIvar(id object, const char *name) {
    if (!object) return nil;
    Ivar ivar = class_getInstanceVariable(object_getClass(object), name);
    return ivar ? object_getIvar(object, ivar) : nil;
}

static BOOL STXUIntegerIvar(id object, const char *name, NSUInteger *outValue) {
    if (!object) return NO;
    Ivar ivar = class_getInstanceVariable(object_getClass(object), name);
    if (!ivar) return NO;
    *outValue = *(NSUInteger *)((uint8_t *)(__bridge void *)object + ivar_getOffset(ivar));
    return YES;
}

// Hides the frosted platter of a notification without touching its content.
// On iOS 15-17 the platter is drawn by MTMaterialView instances.
static void STXHidePlatterMaterials(UIView *view, NSInteger depth) {
    if (depth > 4) return;
    for (UIView *subview in view.subviews) {
        NSString *className = NSStringFromClass([subview class]);
        if ([className containsString:@"MaterialView"] || [className containsString:@"ShadowView"]) {
            subview.alpha = 0.0;
        } else {
            STXHidePlatterMaterials(subview, depth + 1);
        }
    }
}

// True when the view is really visible: not hidden or transparent anywhere up the
// hierarchy and not clipped away by a container. iOS 16+ keeps notification views
// alive while it shows only "N Notifications".
static BOOL STXViewIsOnScreen(UIView *view) {
    UIWindow *window = view.window;
    if (!window) return NO;
    CGRect visible = [view convertRect:view.bounds toView:nil];
    CGFloat opacity = 1.0;
    for (UIView *current = view; current && current != window; current = current.superview) {
        if (current.hidden) return NO;
        opacity *= current.alpha;
        if (current != view && (current.clipsToBounds || current.layer.masksToBounds || current.layer.mask)) {
            visible = CGRectIntersection(visible, [current convertRect:current.bounds toView:nil]);
        }
    }
    visible = CGRectIntersection(visible, window.bounds);
    return opacity > 0.05 && !CGRectIsNull(visible) && visible.size.height > 8.0 && visible.size.width > 8.0;
}

// In the "Count" display style iOS collapses the list into a "4 Notifications" pill.
static __weak UIView *notificationCountIndicator;

static UIViewController *STXOwningController(UIView *view) {
    return [view respondsToSelector:@selector(_viewControllerForAncestor)] ? [view _viewControllerForAncestor] : nil;
}

static id STXDelegateOf(UIViewController *controller) {
    return [controller respondsToSelector:@selector(delegate)] ? [(id)controller delegate] : nil;
}

#pragma mark - Shared state

static BOOL isOnLockScreen = YES;
static BOOL musicIsActive = NO;
static BOOL notificationsVisible = NO;

// Which hook groups were actually installed at launch. Methods added with %new
// only exist when their group is installed, so every cross-module call checks these.
static BOOL sliderHooksActive = NO;
static BOOL notificationHooksActive = NO;
static BOOL musicHooksActive = NO;


static __weak CSScrollView *coverSheetScrollView;
static __weak CSMainPageView *mainPageView;
static __weak CSFixedFooterViewController *fixedFooterController;
static __weak CSTeachableMomentsContainerViewController *teachableMomentsController;
static __weak CSTodayContentView *todayContentView;
static __weak CSCoverSheetView *coverSheetView;
static __weak CSCoverSheetViewController *coverSheetController;

static __weak MRUNowPlayingTimeControlsView *lockScreenTimeControls;
static __weak MRUNowPlayingTransportControlsView *lockScreenTransportControls;
static __weak MRUNowPlayingVolumeSlider *lockScreenVolumeSlider;

static NSHashTable *visibleNotificationViews;

static void STXUpdateSlider(void) {
    if (sliderHooksActive) [mainPageView stx_updateSlideView];
}

static void STXRefreshLockScreenElements(void) {
    if (!sliderHooksActive) return;
    STXUpdateSlider();
    [fixedFooterController stx_updateVisibility];
    [teachableMomentsController stx_updateVisibility];
    [todayContentView stx_updateVisibility];
}

static void STXSetOnLockScreen(BOOL value) {
    isOnLockScreen = value;
    STXRefreshLockScreenElements();
}

static void STXRequestUnlock(void) {
    SBLockScreenManager *manager = [%c(SBLockScreenManager) sharedInstance];
    if ([manager respondsToSelector:@selector(lockScreenViewControllerRequestsUnlock)]) {
        [manager lockScreenViewControllerRequestsUnlock];
    }
}

static void STXScrollToMainPage(void) {
    CSScrollView *scrollView = coverSheetScrollView;
    if ([scrollView respondsToSelector:@selector(scrollToPageAtIndex:animated:)]) {
        [scrollView scrollToPageAtIndex:1 animated:YES];
    }
}

#pragma mark - Notification backdrop

// Shows the iOS 9 blur behind the notification list while notifications are visible.
static void STXRefreshNotificationBackdrop(void) {
    if (!notificationHooksActive) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        CSCoverSheetViewController *controller = coverSheetController;
        if (!controller.stxNotificationBackdrop) return;

        BOOL hasNotifications = NO;
        UIView *countIndicator = notificationCountIndicator;
        if (!(countIndicator && STXViewIsOnScreen(countIndicator))) {
            for (UIView *view in visibleNotificationViews) {
                if (STXViewIsOnScreen(view)) { hasNotifications = YES; break; }
            }
        }

        if (notificationsVisible != hasNotifications) {
            notificationsVisible = hasNotifications;
            STXUpdateSlider();
        }

        CGFloat targetAlpha = (hasNotifications && !musicIsActive) ? 1.0 : 0.0;
        if (controller.stxNotificationBackdrop.alpha == targetAlpha) return;
        [UIView animateWithDuration:0.2 delay:0.0 options:UIViewAnimationOptionCurveEaseInOut animations:^{
            controller.stxNotificationBackdrop.alpha = targetAlpha;
        } completion:nil];
    });
}

#pragma mark - Test notifications

static __weak BBServer *bulletinServer;

static dispatch_queue_t STXBulletinServerQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *handle = dlopen(NULL, RTLD_GLOBAL);
        if (handle) {
            dispatch_queue_t __weak *pointer = (__weak dispatch_queue_t *)dlsym(handle, "__BBServerQueue");
            if (pointer) queue = *pointer;
            dlclose(handle);
        }
    });
    return queue;
}

static void STXPublishTestBulletin(NSString *sectionID, NSString *message, BOOL asBanner) {
    BBServer *server = bulletinServer;
    dispatch_queue_t queue = STXBulletinServerQueue();
    Class bulletinClass = %c(BBBulletin);
    if (!server || !queue || !bulletinClass) return;

    BBBulletin *bulletin = [[bulletinClass alloc] init];
    NSDate *now = [NSDate date];
    bulletin.title = @"SlideToUnlock17x";
    bulletin.message = message;
    bulletin.sectionID = sectionID;
    bulletin.bulletinID = [[NSProcessInfo processInfo] globallyUniqueString];
    bulletin.recordID = [[NSProcessInfo processInfo] globallyUniqueString];
    bulletin.publisherBulletinID = [[NSProcessInfo processInfo] globallyUniqueString];
    bulletin.date = now;
    bulletin.publicationDate = now;
    bulletin.lastInterruptDate = now;
    bulletin.clearable = YES;
    bulletin.showsMessagePreview = YES;
    if ([%c(BBAction) respondsToSelector:@selector(actionWithLaunchBundleID:callblock:)]) {
        bulletin.defaultAction = [%c(BBAction) actionWithLaunchBundleID:sectionID callblock:nil];
    }

    unsigned long long destinations = asBanner ? 15 : 4;
    if (!asBanner && [server respondsToSelector:@selector(publishBulletin:destinations:alwaysToLockScreen:)]) {
        dispatch_async(queue, ^{ [server publishBulletin:bulletin destinations:destinations alwaysToLockScreen:YES]; });
    } else if ([server respondsToSelector:@selector(publishBulletin:destinations:)]) {
        dispatch_async(queue, ^{ [server publishBulletin:bulletin destinations:destinations]; });
    }
}

static void STXTestNotifications(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    SBLockScreenManager *manager = [%c(SBLockScreenManager) sharedInstance];
    if ([manager respondsToSelector:@selector(lockUIFromSource:withOptions:)]) {
        [manager lockUIFromSource:1 withOptions:nil];
    }
    STXPublishTestBulletin(@"com.apple.mobilephone", @"Missed call", NO);
    STXPublishTestBulletin(@"com.apple.MobileSMS", @"Hey there!", NO);
    STXPublishTestBulletin(@"com.apple.MobileSMS", @"This is the iOS 9 lock screen.", NO);
    STXPublishTestBulletin(@"com.apple.AppStore", @"And these are iOS 9 notifications.", NO);
}

static void STXTestBanner(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    STXPublishTestBulletin(@"com.apple.MobileSMS", @"This is an iOS 9 banner.", YES);
}

// ===================== SLIDE TO UNLOCK =====================

%group SlideToUnlock

%hook CSMainPageView

%property (nonatomic, strong) STXSlideView *stxSlideView;

- (id)initWithFrame:(CGRect)frame {
    id view = %orig;
    mainPageView = view;
    return view;
}

- (void)layoutSubviews {
    %orig;
    mainPageView = self;
    if (!self.stxSlideView) {
        self.stxSlideView = [[STXSlideView alloc] initWithText:sliderText fontSize:sliderFontSize];
    }
    [self stx_updateSlideView];
}

%new
- (void)stx_updateSlideView {
    STXSlideView *slider = self.stxSlideView;
    if (!slider) return;

    if (!isOnLockScreen) {
        [slider hide];
        [slider removeFromSuperview];
        return;
    }

    if (slider.superview != self) [self addSubview:slider];
    CGFloat height = self.bounds.size.height;
    CGFloat centerY = height - height * kSliderBottomRatio;
    slider.frame = CGRectMake(0, round(centerY - kSliderHeight / 2.0), self.bounds.size.width, kSliderHeight);
    [slider applyText:sliderText fontSize:sliderFontSize color:STXColorFromHex(sliderColorHex) showChevron:sliderShowChevron];
    [self bringSubviewToFront:slider];

    // "Smart hiding": get out of the way of notifications and the music player.
    BOOL shouldHide = sliderAutoHide && (musicIsActive || notificationsVisible);
    if (shouldHide) [slider hide];
    else if (slider.hidden) [slider show];
}

%end

// Remove the stock "Swipe up to open" / "Press home to unlock" text.
%hook SBUICallToActionLabel
- (void)setText:(id)text forLanguage:(id)language animated:(BOOL)animated {
    %orig(@"", language, animated);
}
%end

// Return to the main page when "Cancel" is tapped on the passcode keypad.
%hook SBUIPasscodeLockNumberPad
- (void)_cancelButtonHit {
    %orig;
    STXScrollToMainPage();
}
%end

// Swiping right to the (emptied) today page requests an unlock.
%hook CSScrollView

- (id)initWithFrame:(CGRect)frame {
    id view = %orig;
    coverSheetScrollView = view;
    return view;
}

- (void)_bs_didEndScrolling {
    %orig;
    if (isOnLockScreen && self.currentPageIndex == 0 && [self pageRelativeScrollOffset] < 0.5) {
        STXRequestUnlock();
    }
}

%end

// Keep the today page empty while locked so the swipe feels like iOS 9.
%hook CSTodayContentView

- (id)initWithFrame:(CGRect)frame {
    id view = %orig;
    todayContentView = view;
    return view;
}

- (void)layoutSubviews {
    %orig;
    [self stx_updateVisibility];
}

%new
- (void)stx_updateVisibility {
    self.hidden = isOnLockScreen;
    self.alpha = isOnLockScreen ? 0.0 : 1.0;
}

%end

// Hide the date and time on the today page while locked.
%hook CSTodayPageViewController
- (void)aggregateAppearance:(CSAppearance *)appearance {
    %orig;
    if (isOnLockScreen && [%c(CSComponent) respondsToSelector:@selector(dateView)]) {
        CSComponent *dateView = [%c(CSComponent) dateView];
        if ([dateView respondsToSelector:@selector(hidden:)]) dateView = [dateView hidden:YES];
        if ([appearance respondsToSelector:@selector(addComponent:)]) [appearance addComponent:dateView];
    }
}
%end

// Hide the home bar and "swipe up" hints.
%hook CSTeachableMomentsContainerViewController

- (id)init {
    id controller = %orig;
    teachableMomentsController = controller;
    return controller;
}

- (void)viewDidLoad {
    %orig;
    [self stx_updateVisibility];
}

%new
- (void)stx_updateVisibility {
    self.view.alpha = 0.0;
    self.view.hidden = YES;
}

%end

// Hide the page dots.
%hook CSFixedFooterViewController

- (id)init {
    id controller = %orig;
    fixedFooterController = controller;
    return controller;
}

- (void)viewDidLoad {
    %orig;
    [self stx_updateVisibility];
}

%new
- (void)stx_updateVisibility {
    self.view.alpha = 0.0;
    self.view.hidden = YES;
}

%end

// Hide the flashlight and camera quick action buttons.
%hook CSCoverSheetView

- (void)layoutSubviews {
    %orig;
    coverSheetView = self;
    [self stx_updateVisibility];
}

%new
- (void)stx_updateVisibility {
    UIView *quickActions = STXObjectIvar(self, "_quickActionsView");
    if ([quickActions isKindOfClass:[UIView class]]) {
        quickActions.hidden = YES;
        quickActions.alpha = 0.0;
    }
}

%end

%hook CSViewController
- (BOOL)isPasscodeLockVisible {
    return YES;
}
%end

// After the passcode is entered, finish the unlock and reset the cover sheet page.
%hook SBPasscodeEntryTransientOverlayViewController
- (void)viewDidDisappear:(BOOL)animated {
    STXRequestUnlock();
    STXScrollToMainPage();
    %orig;
}
%end

%hook CSCoverSheetViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    STXSetOnLockScreen(!self.authenticated);
}
%end

%hook SBLockScreenManager
- (BOOL)_finishUIUnlockFromSource:(int)source withOptions:(id)options {
    BOOL result = %orig;
    STXSetOnLockScreen(NO);
    return result;
}
%end

// The today page is used as the unlock target, so it must always be allowed.
%hook SBMainDisplayPolicyAggregator
- (BOOL)_allowsCapabilityLockScreenTodayViewWithExplanation:(id *)explanation {
    return YES;
}
- (BOOL)_allowsCapabilityTodayViewWithExplanation:(id *)explanation {
    return YES;
}
%end

%end

// ===================== NOTIFICATIONS =====================

%group Notifications

%hook NCNotificationShortLookView

%property (nonatomic, strong) UIView *stxSeparator;

- (void)layoutSubviews {
    %orig;

    id delegate = STXDelegateOf(STXOwningController(self));
    Class bannerClass = NSClassFromString(@"SBNotificationBannerDestination");
    BOOL isBanner = bannerClass && [delegate isKindOfClass:bannerClass];
    if (isBanner) {
        UIView *platter = [self respondsToSelector:@selector(backgroundView)] ? self.backgroundView : nil;
        // iOS 9 banners have square corners.
        if (bannersEnabled && platter) {
            platter.layer.cornerRadius = 0.0;
            platter.layer.cornerCurve = kCACornerCurveCircular;
        }
        [self.stxSeparator removeFromSuperview];
        [visibleNotificationViews removeObject:self];
        return;
    }

    // iOS 9 notifications: no platter, no shadow, thin separator line underneath.
    STXHidePlatterMaterials(self, 0);
    self.layer.shadowOpacity = 0.0;

    // Cards peeking out behind the top card of a stack are drawn narrower.
    // iOS 9 had no stacks, so they get no separator.
    CGFloat widthInWindow = [self convertRect:self.bounds toView:nil].size.width;
    CGFloat windowWidth = self.window ? self.window.bounds.size.width : UIScreen.mainScreen.bounds.size.width;
    BOOL isStackedBehind = widthInWindow < windowWidth * 0.88;

    if (separatorsEnabled && !isStackedBehind) {
        if (!self.stxSeparator) {
            self.stxSeparator = [[UIView alloc] init];
            self.stxSeparator.userInteractionEnabled = NO;
        }
        self.stxSeparator.backgroundColor = [UIColor colorWithWhite:1.0 alpha:separatorAlpha];
        CGFloat lineHeight = 1.0 / UIScreen.mainScreen.scale;
        self.stxSeparator.frame = CGRectMake(0, self.bounds.size.height - lineHeight, self.bounds.size.width, lineHeight);
        if (self.stxSeparator.superview != self) [self addSubview:self.stxSeparator];
        [self bringSubviewToFront:self.stxSeparator];
    } else {
        [self.stxSeparator removeFromSuperview];
    }

    if (![visibleNotificationViews containsObject:self]) {
        [visibleNotificationViews addObject:self];
        STXRefreshNotificationBackdrop();
    }
}

- (void)didMoveToWindow {
    %orig;
    STXRefreshNotificationBackdrop();
}

- (void)setAlpha:(CGFloat)alpha {
    %orig;
    STXRefreshNotificationBackdrop();
}

%end

%hook NCNotificationListCountIndicatorView
- (void)didMoveToWindow {
    %orig;
    notificationCountIndicator = self;
    STXRefreshNotificationBackdrop();
}
- (void)setAlpha:(CGFloat)alpha {
    %orig;
    STXRefreshNotificationBackdrop();
}
%end

// Blur behind the notification list, like iOS 9.
%hook CSCoverSheetViewController

%property (nonatomic, strong) UIView *stxNotificationBackdrop;
%property (nonatomic, strong) UIVisualEffectView *stxNotificationBlur;

- (void)viewDidLoad {
    %orig;
    coverSheetController = self;
    if (!self.stxNotificationBackdrop) {
        self.stxNotificationBackdrop = [[UIView alloc] init];
        self.stxNotificationBackdrop.backgroundColor = [UIColor clearColor];
        self.stxNotificationBackdrop.userInteractionEnabled = NO;
        self.stxNotificationBackdrop.alpha = 0.0;
        self.stxNotificationBlur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
        [self.stxNotificationBackdrop addSubview:self.stxNotificationBlur];
    }
    [self stx_layoutNotificationBackdrop];
}

- (void)viewDidLayoutSubviews {
    %orig;
    [self stx_layoutNotificationBackdrop];
}

%new
- (void)stx_layoutNotificationBackdrop {
    self.stxNotificationBackdrop.frame = self.view.bounds;
    self.stxNotificationBlur.frame = self.stxNotificationBackdrop.bounds;
    BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    self.stxNotificationBlur.effect = [UIBlurEffect effectWithStyle:dark ? UIBlurEffectStyleDark : UIBlurEffectStyleLight];
    if (self.stxNotificationBackdrop.superview != self.view) [self.view insertSubview:self.stxNotificationBackdrop atIndex:0];
}

%end

// Transparent background behind notification action buttons.
%hook NCNotificationListCellActionButton
- (void)_configureBackgroundViewIfNecessary {
    %orig;
    if ([self respondsToSelector:@selector(backgroundView)]) self.backgroundView.alpha = 0.0;
}
%end

%end

// Optional: show every notification separately instead of in stacks.
%group NoGrouping

%hook NCToggleControlPair
- (void)layoutSubviews {
    %orig;
    self.hidden = YES;
}
%end

%hook NCToggleControl
- (void)layoutSubviews {
    %orig;
    self.hidden = YES;
}
%end

%hook NCNotificationListCoalescingHeaderCell
- (void)layoutSubviews {
    %orig;
    self.hidden = YES;
}
%end

%hook NCNotificationListCoalescingControlsCell
- (void)layoutSubviews {
    %orig;
    self.hidden = YES;
}
%end

%hook NCNotificationGroupList
- (BOOL)isGrouped {
    return NO;
}
- (void)setGrouped:(BOOL)grouped {
    %orig(NO);
}
%end

%hook NCNotificationListView
- (double)_headerViewHeight {
    return 0.0;
}
- (double)_footerViewHeight {
    return 0.0;
}
%end

%end

// Captures the bulletin server so the settings page can send test notifications.
%group TestNotifications

%hook BBServer
- (id)initWithQueue:(id)queue {
    id server = %orig;
    bulletinServer = server;
    return server;
}
- (id)initWithQueue:(id)queue dataProviderManager:(id)a2 syncService:(id)a3 dismissalSyncCache:(id)a4 observerListener:(id)a5 utilitiesListener:(id)a6 conduitListener:(id)a7 systemStateListener:(id)a8 settingsListener:(id)a9 {
    id server = %orig;
    bulletinServer = server;
    return server;
}
%end

%end

// ===================== MUSIC PLAYER (experimental) =====================

static BOOL STXIsLockScreenMediaView(UIView *view) {
    id delegate = STXDelegateOf(STXOwningController(view));
    Class controlCenterClass = NSClassFromString(@"MRUControlCenterViewController");
    return delegate && !(controlCenterClass && [delegate isKindOfClass:controlCenterClass]);
}

static void STXSetMusicControlsAlpha(CGFloat alpha) {
    mainPageView.stxSongTitleLabel.alpha = alpha;
    mainPageView.stxArtistLabel.alpha = alpha;
    lockScreenTimeControls.alpha = alpha;
    lockScreenTransportControls.alpha = alpha;
    lockScreenVolumeSlider.alpha = alpha;
}

static void STXApplyMusicState(void) {
    if (!musicHooksActive) return;
    CSMainPageView *page = mainPageView;
    BOOL active = musicIsActive;
    page.stxPlayerBackdrop.hidden = !active;
    page.stxSongTitleLabel.hidden = !active || musicHideSongTitle;
    page.stxArtistLabel.hidden = !active || musicHideArtist;
    page.stxArtworkView.hidden = !active || musicHideArtwork;
    lockScreenTimeControls.hidden = !active || musicHideProgressBar;
    lockScreenTransportControls.hidden = !active || musicHideControls;
    lockScreenVolumeSlider.hidden = !active || musicHideVolumeSlider;
    STXUpdateSlider();
    STXRefreshNotificationBackdrop();
}

static void STXRefreshNowPlaying(void) {
    MRMediaRemoteGetNowPlayingInfo(dispatch_get_main_queue(), ^(CFDictionaryRef information) {
        NSDictionary *info = (__bridge NSDictionary *)information;
        CSMainPageView *page = mainPageView;
        if (info.count) {
            id title = info[(__bridge NSString *)kMRMediaRemoteNowPlayingInfoTitle];
            id artist = info[(__bridge NSString *)kMRMediaRemoteNowPlayingInfoArtist];
            NSData *artwork = info[(__bridge NSString *)kMRMediaRemoteNowPlayingInfoArtworkData];
            page.stxSongTitleLabel.text = [title description] ?: @"";
            page.stxArtistLabel.text = [artist description] ?: @"";
            if ([artwork isKindOfClass:[NSData class]]) {
                UIImage *image = [UIImage imageWithData:artwork];
                [UIView transitionWithView:page.stxArtworkView duration:0.2 options:UIViewAnimationOptionTransitionCrossDissolve animations:^{
                    page.stxArtworkView.image = image;
                } completion:nil];
            }
            musicIsActive = YES;
        } else {
            musicIsActive = NO;
        }
        [page stx_layoutMusicControls];
        STXApplyMusicState();
    });
}

%group MusicPlayer

%hook CSMainPageView

%property (nonatomic, strong) MarqueeLabel *stxSongTitleLabel;
%property (nonatomic, strong) MarqueeLabel *stxArtistLabel;
%property (nonatomic, strong) UIImageView *stxArtworkView;
%property (nonatomic, strong) UIView *stxPlayerBackdrop;
%property (nonatomic, strong) UIVisualEffectView *stxPlayerBlur;

- (void)layoutSubviews {
    %orig;
    mainPageView = self;

    if (!self.stxPlayerBackdrop) {
        self.stxPlayerBackdrop = [[UIView alloc] init];
        self.stxPlayerBackdrop.backgroundColor = [UIColor clearColor];
        self.stxPlayerBackdrop.userInteractionEnabled = NO;
        self.stxPlayerBackdrop.hidden = YES;
        self.stxPlayerBlur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
        [self.stxPlayerBackdrop addSubview:self.stxPlayerBlur];

        self.stxArtworkView = [[UIImageView alloc] init];
        self.stxArtworkView.clipsToBounds = YES;
        self.stxArtworkView.contentMode = UIViewContentModeScaleAspectFill;
        self.stxArtworkView.layer.cornerRadius = 5.0;
        [self.stxPlayerBackdrop addSubview:self.stxArtworkView];

        for (NSInteger i = 0; i < 2; i++) {
            MarqueeLabel *label = [[MarqueeLabel alloc] init];
            label.textAlignment = NSTextAlignmentCenter;
            label.marqueeType = MLLeftRight;
            label.rate = 60.0;
            label.fadeLength = 10.0;
            label.hidden = YES;
            label.font = i == 0 ? [UIFont systemFontOfSize:22.0 weight:UIFontWeightMedium]
                                : [UIFont systemFontOfSize:21.0 weight:UIFontWeightRegular];
            [self.stxPlayerBackdrop addSubview:label];
            if (i == 0) self.stxSongTitleLabel = label;
            else self.stxArtistLabel = label;
        }
    }

    if (self.stxPlayerBackdrop.superview != self) [self insertSubview:self.stxPlayerBackdrop atIndex:0];
    [self stx_updateMusicPlayer];
}

%new
- (void)stx_updateMusicPlayer {
    CGFloat width = self.bounds.size.width;
    CGFloat labelWidth = width - 70.0;
    CGFloat artworkSize = width - 50.0;

    self.stxPlayerBackdrop.frame = self.bounds;
    self.stxPlayerBlur.frame = self.stxPlayerBackdrop.bounds;
    self.stxSongTitleLabel.frame = CGRectMake((width - labelWidth) / 2.0, 70.0, labelWidth, 30.0);
    self.stxArtistLabel.frame = CGRectMake((width - labelWidth) / 2.0, 100.0, labelWidth, 30.0);
    self.stxArtworkView.frame = CGRectMake((width - artworkSize) / 2.0, 250.0, artworkSize, artworkSize);

    BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    self.stxPlayerBlur.effect = [UIBlurEffect effectWithStyle:dark ? UIBlurEffectStyleDark : UIBlurEffectStyleLight];
    self.stxSongTitleLabel.textColor = dark ? [UIColor whiteColor] : [UIColor blackColor];
    self.stxArtistLabel.textColor = dark ? [UIColor lightGrayColor] : [UIColor colorWithWhite:0.0 alpha:0.6];

    [self stx_layoutMusicControls];
}

%new
- (void)stx_layoutMusicControls {
    CGFloat width = self.bounds.size.width;
    UIView *time = lockScreenTimeControls;
    UIView *transport = lockScreenTransportControls;
    UIView *volume = lockScreenVolumeSlider;
    if (time) time.center = CGPointMake(width / 2.0, 23.0 + time.bounds.size.height / 2.0);
    if (transport) transport.center = CGPointMake(width / 2.0, 138.0 + transport.bounds.size.height / 2.0);
    if (volume) volume.center = CGPointMake(width / 2.0, 193.0 + volume.bounds.size.height / 2.0);
}

%end

%hook MRUNowPlayingTimeControlsView
- (void)layoutSubviews {
    %orig;
    if (STXIsLockScreenMediaView(self)) lockScreenTimeControls = self;
}
%end

%hook MRUNowPlayingTransportControlsView
- (void)layoutSubviews {
    %orig;
    if (STXIsLockScreenMediaView(self)) lockScreenTransportControls = self;
}
%end

%hook MRUNowPlayingVolumeSlider
- (void)layoutSubviews {
    %orig;
    if (STXIsLockScreenMediaView(self)) lockScreenVolumeSlider = self;
}
%end

// Hide "No Older Notifications" while the player is showing.
%hook NCNotificationListSectionRevealHintView
- (void)didMoveToWindow {
    %orig;
    self.hidden = musicIsActive;
}
%end

// Hide the Face ID padlock while the player is showing.
%hook SBUIProudLockIconView
- (void)layoutSubviews {
    %orig;
    self.alpha = musicIsActive ? 0.0 : 1.0;
}
%end

%hook SBUIFaceIDCameraGlyphView
- (void)layoutSubviews {
    %orig;
    self.alpha = musicIsActive ? 0.0 : 1.0;
}
%end

// Fade the player labels while the notification list is scrolled.
%hook NCNotificationListView
- (void)_scrollViewWillBeginDragging {
    %orig;
    if (musicIsActive && visibleNotificationViews.count > 0) {
        [UIView animateWithDuration:0.2 animations:^{ STXSetMusicControlsAlpha(0.0); }];
    }
}
- (void)_scrollViewDidEndDraggingWithDeceleration:(BOOL)decelerate {
    %orig;
    if (musicIsActive && self.contentOffset.y <= 0.0) {
        [UIView animateWithDuration:0.2 animations:^{ STXSetMusicControlsAlpha(1.0); }];
    }
}
%end

%hook SBMediaController
- (void)setNowPlayingInfo:(id)info {
    %orig;
    STXRefreshNowPlaying();
}
%end

%end

// ===================== LOCK SOUND =====================

%group LockSound

%hook SBSleepWakeHardwareButtonInteraction
- (void)_playLockSound {
    if (!lockSoundEnabled) {
        %orig;
        return;
    }
    NSUInteger lockState = 0;
    id aggregator = [%c(SBLockStateAggregator) respondsToSelector:@selector(sharedInstance)] ? [%c(SBLockStateAggregator) sharedInstance] : nil;
    if (STXUIntegerIvar(aggregator, "_lockState", &lockState) && lockState != 0) return;

    static SystemSoundID sound = 0;
    if (sound == 0) {
        NSURL *url = [NSURL fileURLWithPath:ROOT_PATH_NS(@"/Library/Application Support/SlideToUnlock17x/lock.caf")];
        AudioServicesCreateSystemSoundID((__bridge CFURLRef)url, &sound);
    }
    AudioServicesPlaySystemSound(sound);
}
%end

%end

// ===================== SETUP =====================

static void STXPreferencesChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    STXLoadPreferences();
    dispatch_async(dispatch_get_main_queue(), ^{
        STXUpdateSlider();
        STXApplyMusicState();
        for (UIView *view in visibleNotificationViews) [view setNeedsLayout];
    });
}

static void STXDisplayStatusChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    STXSetOnLockScreen(YES);
    if (musicHooksActive) {
        SBMediaController *media = [%c(SBMediaController) sharedInstance];
        musicIsActive = [media respondsToSelector:@selector(hasTrack)] && [media hasTrack];
        STXApplyMusicState();
    }
}

static void STXRespring(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        SpringBoard *springBoard = (SpringBoard *)[UIApplication sharedApplication];
        if ([springBoard respondsToSelector:@selector(_relaunchSpringBoardNow)]) {
            [springBoard _relaunchSpringBoardNow];
            return;
        }
        Class serviceClass = NSClassFromString(@"FBSystemService");
        id service = [serviceClass respondsToSelector:@selector(sharedInstance)]
            ? ((id (*)(id, SEL))objc_msgSend)(serviceClass, @selector(sharedInstance)) : nil;
        SEL relaunch = NSSelectorFromString(@"exitAndRelaunch:");
        if ([service respondsToSelector:relaunch]) {
            ((void (*)(id, SEL, BOOL))objc_msgSend)(service, relaunch, YES);
        } else {
            exit(0);
        }
    });
}

%ctor {
    STXLoadPreferences();
    visibleNotificationViews = [NSHashTable weakObjectsHashTable];

    CFNotificationCenterRef darwin = CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterAddObserver(darwin, NULL, STXRespring, CFSTR(kSTXNotifyRespring), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(darwin, NULL, STXPreferencesChanged, CFSTR(kSTXNotifyPrefsChanged), NULL, CFNotificationSuspensionBehaviorCoalesce);

    if (!tweakEnabled) return;

    if (sliderEnabled) {
        %init(SlideToUnlock);
        sliderHooksActive = YES;
    }
    if (notificationsEnabled) {
        %init(Notifications);
        notificationHooksActive = YES;
        %init(TestNotifications);
        if (groupingDisabled) %init(NoGrouping);
        CFNotificationCenterAddObserver(darwin, NULL, STXTestNotifications, CFSTR(kSTXNotifyTestNotifications), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(darwin, NULL, STXTestBanner, CFSTR(kSTXNotifyTestBanner), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    }
    if (musicEnabled) {
        %init(MusicPlayer);
        musicHooksActive = YES;
    }
    %init(LockSound);

    CFNotificationCenterAddObserver(darwin, NULL, STXDisplayStatusChanged, CFSTR("com.apple.iokit.hid.displayStatus"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
}
