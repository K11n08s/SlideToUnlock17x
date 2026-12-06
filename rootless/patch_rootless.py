#!/usr/bin/env python3
"""NineUnlock kaynagini rootless (Dopamine, /var/jb, iphoneos-arm64) icin yamalar.
 
Kullanim: NineUnlock repo kokunde  ->  python3 rootless/patch_rootless.py
Birden fazla calistirmak guvenlidir (ayni yamayi iki kez uygulamaz).
"""
import re
import sys
from pathlib import Path
 
ROOT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(".")
 
 
def edit(rel, fn):
    p = ROOT / rel
    old = p.read_text()
    new = fn(old)
    if new != old:
        p.write_text(new)
        print(f"[+] yamalandi: {rel}")
    else:
        print(f"[=] degisiklik yok: {rel}")
 
 
def add_rootless_import(src):
    if "<rootless.h>" in src:
        return src
    return "#import <rootless.h>\n" + src
 
 
def wrap_jb_paths(src):
    # @"/Library/..." ve @"/usr/..." -> ROOT_PATH_NS(@"...")  (/var/mobile dokunulmaz)
    src = re.sub(r'(?<!ROOT_PATH_NS\()@"(/(?:Library|usr)/[^"]*)"', r'ROOT_PATH_NS(@"\1")', src)
    # C stringleri: "/usr/bin/killall" -> ROOT_PATH("/usr/bin/killall")
    src = re.sub(r'(?<![@(\w])"(/usr/bin/[^"]*)"', r'ROOT_PATH("\1")', src)
    # /User symlink'i yerine gercek yol
    src = src.replace('@"/User/Library/Preferences/', '@"/var/mobile/Library/Preferences/')
    # iOS 10'da kaldirilan openURL: -> openURL:options:completionHandler:
    src = re.sub(r"openURL:(\[NSURL URLWithString:@\"[^\"]*\"\])\]",
                 r"openURL:\1 options:@{} completionHandler:nil]", src)
    return src
 
 
# --- Ana Makefile -----------------------------------------------------------
def root_makefile(s):
    s = s.replace("TARGET := iphone:clang:latest:7.0", "TARGET := iphone:clang:latest:15.0")
    # Tweak colorpicker'i hic kullanmiyor; gereksiz baglanti SpringBoard'a yuk olmasin
    s = re.sub(r"^\$\(TWEAK_NAME\)_LIBRARIES = colorpicker\n", "", s, flags=re.M)
    if "THEOS_PACKAGE_SCHEME" not in s:
        s = "THEOS_PACKAGE_SCHEME = rootless\n" + s
    return s
 
 
# --- Ayarlar paketi Makefile'i ----------------------------------------------
def pref_makefile(s):
    s = re.sub(r"^SDKVERSION = .*\n", "", s, flags=re.M)
    s = re.sub(r"^SYSROOT = .*\n", "", s, flags=re.M)
    s = s.replace("TARGET := iphone:clang:latest:7.0", "TARGET := iphone:clang:latest:15.0")
    stub = "NineUnlockPref_LDFLAGS += -L$(CURDIR)/../rootless\n"
    if stub not in s:
        s = s.replace("NineUnlockPref_LIBRARIES = colorpicker\n",
                      "NineUnlockPref_LIBRARIES = colorpicker\n" + stub)
    return s
 
 
# --- control ----------------------------------------------------------------
def control(s):
    s = re.sub(r"^Architecture: .*$", "Architecture: iphoneos-arm64", s, flags=re.M)
    s = re.sub(r"^Version: (\d[\d.]*)$", r"Version: \1+rootless", s, flags=re.M)
    # libcolorpicker yerine rootless destekli Alderis (libcolorpicker.dylib shim'ini saglar)
    s = s.replace("org.thebigboss.libcolorpicker", "ws.hbang.alderis (>= 1.2)")
    s = s.replace("firmware (>= 13.0)", "firmware (>= 15.0)")
    return s
 
 
def tweak_fixes(s):
    # 1) Ilk acilista ayar dosyasi yoksa kopyalanan varsayilanlari da oku (orijinal hata: enabled=NO kaliyordu)
    marker = "copyItemAtURL:source toURL:destination error:nil];\n"
    reread = "    prefs = [[NSMutableDictionary alloc] initWithContentsOfURL:source];\n"
    if reread not in s:
        s = s.replace(marker, marker + reread)
    # 2) iOS 16+ kilit ekraninda yazi diger katmanlarin arkasinda kalmasin
    s = s.replace("[self sendSubviewToBack:self.SlideToUnlockView];",
                  "[self bringSubviewToFront:self.SlideToUnlockView];")
    return s
 
 
def defaults_plist(s):
    # 3) Varsayilan yazi rengi siyah yerine beyaz (koyu duvar kagitlarinda gorunsun)
    return s.replace("<string>#000000</string>", "<string>#FFFFFF</string>")
 
 
edit("Tweak.xm", tweak_fixes)
edit("nineunlockpref/Resources/defaults.plist", defaults_plist)
# --- iOS 16/17: _UIGlintyStringView yerine kendi parlayan yazi gorunumumuz -----
NU_INTERFACE = r'''
// [NineUnlock iOS17] _UIGlintyStringView yerine kullanilan kendi gorunumumuz
@interface NUGlintView : UIView
@property (nonatomic, strong) UIView *nuContent;
@property (nonatomic, strong) UILabel *nuLabel;
@property (nonatomic, strong) UIImageView *nuChevron;
@property (nonatomic, strong) CAGradientLayer *nuGlint;
@property (nonatomic, assign) BOOL nuChevronVisible;
- (instancetype)initWithText:(NSString *)text andFont:(UIFont *)font;
- (void)setChevronStyle:(long long)style;
- (void)show;
- (void)hide;
- (void)setText:(NSString *)text;
- (void)setNeedsTextUpdate:(BOOL)value;
- (void)updateText;
- (void)nu_applyText:(NSString *)text size:(NSInteger)size color:(UIColor *)color;
@end
'''
 
NU_IMPLEMENTATION = r'''
// [NineUnlock iOS17] NUGlintView: iOS 9 tarzi "slide to unlock" + parlama efekti
@implementation NUGlintView
- (instancetype)initWithText:(NSString *)text andFont:(UIFont *)font {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        _nuContent = [[UIView alloc] init];
        _nuContent.backgroundColor = [UIColor clearColor];
        [self addSubview:_nuContent];
 
        _nuLabel = [[UILabel alloc] init];
        _nuLabel.text = text.length ? text : @"slide to unlock";
        _nuLabel.font = font ?: [UIFont systemFontOfSize:25];
        _nuLabel.textColor = [UIColor whiteColor];
        [_nuContent addSubview:_nuLabel];
 
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:_nuLabel.font.pointSize * 0.8 weight:UIImageSymbolWeightRegular];
        _nuChevron = [[UIImageView alloc] initWithImage:[[UIImage systemImageNamed:@"chevron.right" withConfiguration:cfg] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
        _nuChevron.tintColor = [UIColor whiteColor];
        _nuChevron.contentMode = UIViewContentModeCenter;
        [_nuContent addSubview:_nuChevron];
        _nuChevronVisible = YES;
 
        _nuGlint = [CAGradientLayer layer];
        _nuGlint.startPoint = CGPointMake(0, 0.5);
        _nuGlint.endPoint = CGPointMake(1, 0.5);
        _nuGlint.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.45].CGColor,
                            (id)[UIColor colorWithWhite:1 alpha:1.0].CGColor,
                            (id)[UIColor colorWithWhite:1 alpha:0.45].CGColor];
        _nuGlint.locations = @[@0.0, @0.1, @0.2];
        _nuContent.layer.mask = _nuGlint;
    }
    return self;
}
 
- (void)layoutSubviews {
    [super layoutSubviews];
    [_nuLabel sizeToFit];
    CGSize ls = _nuLabel.bounds.size;
    CGFloat cw = _nuChevronVisible ? ceil(_nuLabel.font.pointSize * 0.8) : 0;
    CGFloat gap = _nuChevronVisible ? 10 : 0;
    CGFloat total = cw + gap + ls.width;
    CGFloat x = floor((self.bounds.size.width - total) / 2.0);
    CGFloat y = floor((self.bounds.size.height - ls.height) / 2.0);
    _nuContent.frame = CGRectMake(x, y, total, ls.height);
    _nuChevron.hidden = !_nuChevronVisible;
    _nuChevron.frame = CGRectMake(0, 0, cw, ls.height);
    _nuLabel.frame = CGRectMake(cw + gap, 0, ls.width, ls.height);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _nuGlint.frame = _nuContent.bounds;
    [CATransaction commit];
}
 
- (void)nu_startGlint {
    [_nuGlint removeAnimationForKey:@"nuGlint"];
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"locations"];
    a.fromValue = @[@-0.3, @-0.15, @0.0];
    a.toValue = @[@1.0, @1.15, @1.3];
    a.duration = 2.4;
    a.repeatCount = HUGE_VALF;
    a.removedOnCompletion = NO;
    [_nuGlint addAnimation:a forKey:@"nuGlint"];
}
 
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window && !self.hidden) [self nu_startGlint];
}
 
- (void)show { self.hidden = NO; self.alpha = 1; [self setNeedsLayout]; [self nu_startGlint]; }
- (void)hide { self.hidden = YES; [_nuGlint removeAnimationForKey:@"nuGlint"]; }
- (void)setChevronStyle:(long long)style { _nuChevronVisible = (style != 0); [self setNeedsLayout]; }
- (void)setText:(NSString *)text { if (text.length) _nuLabel.text = text; [self setNeedsLayout]; }
- (void)setNeedsTextUpdate:(BOOL)value { [self setNeedsLayout]; }
- (void)updateText { [self setNeedsLayout]; }
 
- (void)nu_applyText:(NSString *)text size:(NSInteger)size color:(UIColor *)color {
    if (text.length) _nuLabel.text = text;
    if (size > 0 && size != (NSInteger)_nuLabel.font.pointSize) {
        _nuLabel.font = [UIFont systemFontOfSize:size];
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:size * 0.8 weight:UIImageSymbolWeightRegular];
        _nuChevron.image = [[UIImage systemImageNamed:@"chevron.right" withConfiguration:cfg] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    UIColor *c = color ?: [UIColor whiteColor];
    _nuLabel.textColor = c;
    _nuChevron.tintColor = c;
    [self setNeedsLayout];
}
@end
'''
 
COLOR_LINE = "self.SlideToUnlockView.layer.sublayers[0].sublayers[2].backgroundColor = [primaryColor colorWithAlphaComponent:0.65].CGColor;"
 
 
def header_ios17(s):
    if "NUGlintView" in s:
        return s
    s = s.replace("@property (nonatomic, retain) _UIGlintyStringView *SlideToUnlockView;",
                  "@property (nonatomic, retain) NUGlintView *SlideToUnlockView;")
    # arayuzu importlardan hemen sonra ekle
    s = s.replace("#import <AudioToolbox/AudioServices.h>\n",
                  "#import <AudioToolbox/AudioServices.h>\n" + NU_INTERFACE, 1)
    return s
 
 
def tweak_ios17(s):
    if "@implementation NUGlintView" in s:
        return s
    s = s.replace("%property (nonatomic, retain) _UIGlintyStringView *SlideToUnlockView;",
                  "%property (nonatomic, retain) NUGlintView *SlideToUnlockView;")
    s = s.replace("[[_UIGlintyStringView alloc] initWithText:", "[[NUGlintView alloc] initWithText:")
    s = s.replace(COLOR_LINE,
                  "[self.SlideToUnlockView nu_applyText:customTextLabel size:customTextSize "
                  "color:(primaryColor ?: [UIColor whiteColor])];")
    s = s.replace('#import "NineUnlock.h"\n', '#import "NineUnlock.h"\n' + NU_IMPLEMENTATION, 1)
    return s
 
 
edit("Makefile", root_makefile)
edit("NineUnlock.h", header_ios17)
edit("nineunlockpref/Makefile", pref_makefile)
edit("control", control)
edit("Tweak.xm", lambda s: tweak_ios17(wrap_jb_paths(add_rootless_import(s))))
edit("nineunlockpref/NineUnlockRootListController.m", lambda s: wrap_jb_paths(add_rootless_import(s)))
print("Tamam. Simdi: make clean package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless")
 
