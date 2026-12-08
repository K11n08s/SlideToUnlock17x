#import "STXListController.h"
#import <rootless.h>
#import <spawn.h>

static NSString *const kSTXPrefsDomain = @"com.stu17x.prefs";
static CFStringRef const kSTXNotifyPrefsChanged = CFSTR("com.stu17x/prefsChanged");
static CFStringRef const kSTXNotifyTestNotifications = CFSTR("com.stu17x/testNotifications");
static CFStringRef const kSTXNotifyTestBanner = CFSTR("com.stu17x/testBanner");
static CFStringRef const kSTXNotifyRespring = CFSTR("com.stu17x/respring");

static void STXPostDarwinNotification(CFStringRef name) {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), name, NULL, NULL, YES);
}

static void STXWritePreference(NSString *key, id value) {
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, (__bridge CFStringRef)kSTXPrefsDomain);
    CFPreferencesAppSynchronize((__bridge CFStringRef)kSTXPrefsDomain);
    STXPostDarwinNotification(kSTXNotifyPrefsChanged);
}

static NSString *STXHexFromColor(UIColor *color) {
    CGFloat red = 1.0, green = 1.0, blue = 1.0, alpha = 1.0;
    [color getRed:&red green:&green blue:&blue alpha:&alpha];
    int r = (int)lround(MAX(0.0, MIN(1.0, red)) * 255.0);
    int g = (int)lround(MAX(0.0, MIN(1.0, green)) * 255.0);
    int b = (int)lround(MAX(0.0, MIN(1.0, blue)) * 255.0);
    return [NSString stringWithFormat:@"#%02X%02X%02X", r, g, b];
}

static UIColor *STXColorFromHex(NSString *hex) {
    NSString *clean = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
    unsigned int rgb = 0;
    if (clean.length != 6 || ![[NSScanner scannerWithString:clean] scanHexInt:&rgb]) return [UIColor whiteColor];
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0 green:((rgb >> 8) & 0xFF) / 255.0 blue:(rgb & 0xFF) / 255.0 alpha:1.0];
}

@implementation STXListController

- (NSString *)stx_plistName {
    NSString *name = [self.specifier propertyForKey:@"stxPlist"];
    return name.length ? name : @"Root";
}

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:[self stx_plistName] target:self];
    }
    return _specifiers;
}

#pragma mark - Actions

- (void)pickSliderColor:(PSSpecifier *)specifier {
    NSString *current = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("sliderColor"), (__bridge CFStringRef)kSTXPrefsDomain));
    UIColorPickerViewController *picker = [[UIColorPickerViewController alloc] init];
    picker.delegate = self;
    picker.supportsAlpha = NO;
    picker.selectedColor = STXColorFromHex(current ?: @"#FFFFFF");
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)picker {
    STXWritePreference(@"sliderColor", STXHexFromColor(picker.selectedColor));
}

- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)picker {
    STXWritePreference(@"sliderColor", STXHexFromColor(picker.selectedColor));
}

- (void)resetSliderColor:(PSSpecifier *)specifier {
    STXWritePreference(@"sliderColor", @"#FFFFFF");
}

- (void)testNotifications:(PSSpecifier *)specifier {
    STXPostDarwinNotification(kSTXNotifyTestNotifications);
}

- (void)testBanner:(PSSpecifier *)specifier {
    STXPostDarwinNotification(kSTXNotifyTestBanner);
}

@end

@implementation STXRootListController

- (void)viewDidLoad {
    [super viewDidLoad];

    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 120)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;

    UILabel *title = [[UILabel alloc] init];
    title.text = @"SlideToUnlock17x";
    title.font = [UIFont systemFontOfSize:32 weight:UIFontWeightLight];
    title.textAlignment = NSTextAlignmentCenter;
    title.textColor = [UIColor labelColor];

    UILabel *subtitle = [[UILabel alloc] init];
    subtitle.text = @"iOS 9 lock screen for iOS 15 – 17";
    subtitle.font = [UIFont systemFontOfSize:15];
    subtitle.textAlignment = NSTextAlignmentCenter;
    subtitle.textColor = [UIColor secondaryLabelColor];

    for (UILabel *label in @[title, subtitle]) {
        label.translatesAutoresizingMaskIntoConstraints = NO;
        [header addSubview:label];
        [label.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:16].active = YES;
        [label.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-16].active = YES;
    }
    [title.topAnchor constraintEqualToAnchor:header.topAnchor constant:28].active = YES;
    [subtitle.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:4].active = YES;

    self.table.tableHeaderView = header;
}

- (void)respring:(PSSpecifier *)specifier {
    // Ask the tweak inside SpringBoard to restart it, and also kill it directly in case the tweak is off.
    STXPostDarwinNotification(kSTXNotifyRespring);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        pid_t pid;
        const char *args[] = {"killall", "-9", "SpringBoard", NULL};
        posix_spawn(&pid, ROOT_PATH("/usr/bin/killall"), NULL, NULL, (char *const *)args, NULL);
    });
}

- (void)resetSettings:(PSSpecifier *)specifier {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Reset Settings"
                                                                   message:@"All SlideToUnlock17x settings will return to their defaults."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Reset" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        CFStringRef domain = (__bridge CFStringRef)kSTXPrefsDomain;
        NSArray *keys = CFBridgingRelease(CFPreferencesCopyKeyList(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
        for (NSString *key in keys) CFPreferencesSetAppValue((__bridge CFStringRef)key, NULL, domain);
        CFPreferencesAppSynchronize(domain);
        STXPostDarwinNotification(kSTXNotifyPrefsChanged);
        [self reloadSpecifiers];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
