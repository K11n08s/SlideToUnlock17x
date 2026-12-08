#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>

// Generic settings page. The specifier plist to load is taken from the
// "stxPlist" property of the specifier that opened the page (Root for the root page).
@interface STXListController : PSListController <UIColorPickerViewControllerDelegate>
@end

@interface STXRootListController : STXListController
@end
