#import <UIKit/UIKit.h>
#import "STXSlideView.h"
#import "Vendor/MarqueeLabel.h"

// Private SpringBoard / CoverSheet / UserNotificationsUIKit declarations.
// Only the members this tweak touches are declared. Every call to a method
// that may not exist on iOS 15-17 is guarded with respondsToSelector:.

@interface UIView (STXPrivate)
- (UIViewController *)_viewControllerForAncestor;
@end

@interface SpringBoard : UIApplication
- (void)_relaunchSpringBoardNow;
@end

#pragma mark - Cover sheet

@interface CSComponent : NSObject
+ (instancetype)dateView;
- (instancetype)hidden:(BOOL)hidden;
@end

@interface CSAppearance : NSObject
- (void)addComponent:(CSComponent *)component;
@end

@interface CSTodayPageViewController : UIViewController
@end

@interface CSTodayContentView : UIView
- (void)stx_updateVisibility;
@end

@interface CSScrollView : UIScrollView
@property (assign, nonatomic) NSUInteger currentPageIndex;
- (BOOL)scrollToPageAtIndex:(unsigned long long)index animated:(BOOL)animated;
- (double)pageRelativeScrollOffset;
@end

@interface CSTeachableMomentsContainerViewController : UIViewController
- (void)stx_updateVisibility;
@end

@interface CSFixedFooterViewController : UIViewController
- (void)stx_updateVisibility;
@end

@interface CSCoverSheetView : UIView
- (void)stx_updateVisibility;
@end

@interface CSViewController : UIViewController
@end

@interface CSCoverSheetViewController : UIViewController
@property (assign, getter=isAuthenticated, nonatomic) BOOL authenticated;
@property (nonatomic, strong) UIView *stxNotificationBackdrop;
@property (nonatomic, strong) UIVisualEffectView *stxNotificationBlur;
- (void)stx_layoutNotificationBackdrop;
@end

@interface CSMainPageView : UIView
@property (nonatomic, strong) STXSlideView *stxSlideView;
@property (nonatomic, strong) MarqueeLabel *stxSongTitleLabel;
@property (nonatomic, strong) MarqueeLabel *stxArtistLabel;
@property (nonatomic, strong) UIImageView *stxArtworkView;
@property (nonatomic, strong) UIView *stxPlayerBackdrop;
@property (nonatomic, strong) UIVisualEffectView *stxPlayerBlur;
- (void)stx_updateSlideView;
- (void)stx_updateMusicPlayer;
- (void)stx_layoutMusicControls;
@end

@interface SBUIPasscodeLockNumberPad : UIView
@end

@interface SBLockScreenManager : NSObject
+ (instancetype)sharedInstance;
- (void)lockScreenViewControllerRequestsUnlock;
- (void)lockUIFromSource:(int)source withOptions:(id)options;
@end

@interface SBLockStateAggregator : NSObject
+ (instancetype)sharedInstance;
@end

#pragma mark - Notifications

@interface BBAction : NSObject
+ (instancetype)actionWithLaunchBundleID:(NSString *)bundleID callblock:(id)block;
@end

@interface BBBulletin : NSObject
@property (nonatomic, copy) NSString *sectionID;
@property (nonatomic, copy) NSString *recordID;
@property (nonatomic, copy) NSString *publisherBulletinID;
@property (nonatomic, copy) NSString *bulletinID;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *message;
@property (nonatomic, strong) NSDate *date;
@property (nonatomic, strong) NSDate *publicationDate;
@property (nonatomic, strong) NSDate *lastInterruptDate;
@property (nonatomic, copy) BBAction *defaultAction;
@property (assign, nonatomic) BOOL clearable;
@property (assign, nonatomic) BOOL showsMessagePreview;
@end

@interface BBServer : NSObject
- (void)publishBulletin:(BBBulletin *)bulletin destinations:(unsigned long long)destinations;
- (void)publishBulletin:(BBBulletin *)bulletin destinations:(unsigned long long)destinations alwaysToLockScreen:(BOOL)alwaysToLockScreen;
@end

@interface NCNotificationShortLookViewController : UIViewController
@property (nonatomic, weak) id delegate;
@end

@interface NCNotificationShortLookView : UIView
@property (nonatomic, readonly) UIView *backgroundView;
@property (nonatomic, strong) UIView *stxSeparator;
@end

@interface NCNotificationListView : UIScrollView
@property (assign, getter=isGrouped, nonatomic) BOOL grouped;
@property (nonatomic, strong) NSMutableDictionary *visibleViews;
@end

@interface NCNotificationListCellActionButton : UIControl
@property (nonatomic, strong) UIView *backgroundView;
@end

@interface NCNotificationListSectionRevealHintView : UIView
@end

@interface NCNotificationListCountIndicatorView : UIView
@end

@interface NCToggleControlPair : UIView
@end

@interface NCToggleControl : UIView
@end

@interface NCNotificationListCoalescingHeaderCell : UIView
@end

@interface NCNotificationListCoalescingControlsCell : UIView
@end

@interface CSAdjunctItemView : UIView
@end

@interface CSAdjunctListView : UIView
@end

#pragma mark - Media

@interface SBMediaController : NSObject
+ (instancetype)sharedInstance;
- (BOOL)hasTrack;
- (void)setNowPlayingInfo:(id)info;
@end

@interface MRUNowPlayingViewController : UIViewController
@property (nonatomic, weak) id delegate;
@end

@interface MRUNowPlayingTimeControlsView : UIView
@end

@interface MRUNowPlayingTransportControlsView : UIView
@end

@interface MRUNowPlayingVolumeSlider : UIView
@end

@interface SBUIProudLockIconView : UIView
@end

@interface SBUIFaceIDCameraGlyphView : UIView
@end

extern "C" {
    void MRMediaRemoteGetNowPlayingInfo(dispatch_queue_t queue, void (^completion)(CFDictionaryRef information));
    extern CFStringRef kMRMediaRemoteNowPlayingInfoTitle;
    extern CFStringRef kMRMediaRemoteNowPlayingInfoArtist;
    extern CFStringRef kMRMediaRemoteNowPlayingInfoArtworkData;
}
