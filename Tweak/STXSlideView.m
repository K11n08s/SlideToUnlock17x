#import "STXSlideView.h"

// Proportions measured from iOS 9 / original screenshots on a 375 pt wide screen.
static const CGFloat kReferenceScreenWidth = 375.0;
static const CGFloat kBaseTextAlpha = 0.65;    // resting text opacity
static const CGFloat kChevronHeightRatio = 0.95; // chevron point size relative to font size
static const CGFloat kChevronGapRatio = 0.5;     // gap between chevron and text relative to font size
static const CFTimeInterval kGlintDuration = 2.6;
static NSString *const kGlintAnimationKey = @"stxGlint";

@interface STXSlideView ()
@property (nonatomic, strong) UIView *baseContent;
@property (nonatomic, strong) UILabel *baseLabel;
@property (nonatomic, strong) UIImageView *baseChevron;
@property (nonatomic, strong) UIView *glintContent;
@property (nonatomic, strong) UILabel *glintLabel;
@property (nonatomic, strong) UIImageView *glintChevron;
@property (nonatomic, strong) CAGradientLayer *glintMask;
@property (nonatomic, assign) BOOL chevronVisible;
@property (nonatomic, assign) CGFloat baseFontSize;
@end

@implementation STXSlideView

- (instancetype)initWithText:(NSString *)text fontSize:(CGFloat)fontSize {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        _chevronVisible = YES;
        _baseFontSize = fontSize > 0 ? fontSize : 25.0;

        // Resting text, drawn in the user's color.
        _baseContent = [[UIView alloc] init];
        _baseLabel = [[UILabel alloc] init];
        _baseChevron = [[UIImageView alloc] init];
        [_baseContent addSubview:_baseChevron];
        [_baseContent addSubview:_baseLabel];
        [self addSubview:_baseContent];

        // Bright copy on top, only visible inside the moving glint band.
        _glintContent = [[UIView alloc] init];
        _glintLabel = [[UILabel alloc] init];
        _glintChevron = [[UIImageView alloc] init];
        [_glintContent addSubview:_glintChevron];
        [_glintContent addSubview:_glintLabel];
        [self addSubview:_glintContent];

        _glintMask = [CAGradientLayer layer];
        _glintMask.startPoint = CGPointMake(0.0, 0.5);
        _glintMask.endPoint = CGPointMake(1.0, 0.5);
        _glintMask.colors = @[(id)[UIColor clearColor].CGColor,
                              (id)[UIColor colorWithWhite:1.0 alpha:0.9].CGColor,
                              (id)[UIColor clearColor].CGColor];
        _glintMask.locations = @[@-0.3, @-0.15, @0.0];
        _glintContent.layer.mask = _glintMask;

        [self applyText:text fontSize:_baseFontSize color:[UIColor whiteColor] showChevron:YES];
    }
    return self;
}

#pragma mark - Configuration

- (CGFloat)scaledFontSize {
    CGFloat screenWidth = MIN(UIScreen.mainScreen.bounds.size.width, UIScreen.mainScreen.bounds.size.height);
    return round(self.baseFontSize * (screenWidth / kReferenceScreenWidth) * 1.17);
}

- (UIImage *)chevronImageForFontSize:(CGFloat)size {
    UIImageSymbolConfiguration *config =
        [UIImageSymbolConfiguration configurationWithPointSize:size * kChevronHeightRatio weight:UIImageSymbolWeightLight];
    UIImage *image = [UIImage systemImageNamed:@"chevron.compact.right" withConfiguration:config];
    if (!image) image = [UIImage systemImageNamed:@"chevron.right" withConfiguration:config];
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

- (void)applyText:(NSString *)text fontSize:(CGFloat)fontSize color:(UIColor *)color showChevron:(BOOL)showChevron {
    if (fontSize > 0) self.baseFontSize = fontSize;
    NSString *finalText = text.length ? text : @"slide to unlock";
    UIColor *textColor = color ?: [UIColor whiteColor];
    CGFloat size = [self scaledFontSize];
    UIFont *font = [UIFont systemFontOfSize:size weight:UIFontWeightRegular];
    UIImage *chevron = [self chevronImageForFontSize:size];

    self.chevronVisible = showChevron;

    self.baseLabel.text = finalText;
    self.baseLabel.font = font;
    self.baseLabel.textColor = textColor;
    self.baseChevron.image = chevron;
    self.baseChevron.tintColor = textColor;
    self.baseContent.alpha = kBaseTextAlpha;

    self.glintLabel.text = finalText;
    self.glintLabel.font = font;
    self.glintLabel.textColor = [UIColor whiteColor];
    self.glintChevron.image = chevron;
    self.glintChevron.tintColor = [UIColor whiteColor];

    [self setNeedsLayout];
}

#pragma mark - Layout

- (void)layoutSubviews {
    [super layoutSubviews];

    CGFloat size = [self scaledFontSize];
    [self.baseLabel sizeToFit];
    CGSize textSize = self.baseLabel.bounds.size;
    CGSize chevronSize = self.chevronVisible ? self.baseChevron.image.size : CGSizeZero;
    CGFloat gap = self.chevronVisible ? round(size * kChevronGapRatio) : 0.0;

    CGFloat totalWidth = chevronSize.width + gap + textSize.width;
    CGFloat height = MAX(textSize.height, chevronSize.height);
    CGRect contentFrame = CGRectMake(round((self.bounds.size.width - totalWidth) / 2.0),
                                     round((self.bounds.size.height - height) / 2.0),
                                     totalWidth, height);

    CGRect chevronFrame = CGRectMake(0, round((height - chevronSize.height) / 2.0), chevronSize.width, chevronSize.height);
    CGRect labelFrame = CGRectMake(chevronSize.width + gap, round((height - textSize.height) / 2.0), textSize.width, textSize.height);

    for (UIView *content in @[self.baseContent, self.glintContent]) content.frame = contentFrame;
    self.baseChevron.frame = chevronFrame;
    self.glintChevron.frame = chevronFrame;
    self.baseLabel.frame = labelFrame;
    self.glintLabel.frame = labelFrame;
    self.baseChevron.hidden = !self.chevronVisible;
    self.glintChevron.hidden = !self.chevronVisible;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.glintMask.frame = self.glintContent.bounds;
    [CATransaction commit];
}

#pragma mark - Glint animation

- (void)startGlint {
    [self.glintMask removeAnimationForKey:kGlintAnimationKey];
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"locations"];
    animation.fromValue = @[@-0.3, @-0.15, @0.0];
    animation.toValue = @[@1.0, @1.15, @1.3];
    animation.duration = kGlintDuration;
    animation.repeatCount = HUGE_VALF;
    animation.removedOnCompletion = NO;
    [self.glintMask addAnimation:animation forKey:kGlintAnimationKey];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window && !self.hidden) [self startGlint];
}

- (void)show {
    self.hidden = NO;
    self.alpha = 1.0;
    [self setNeedsLayout];
    [self startGlint];
}

- (void)hide {
    self.hidden = YES;
    [self.glintMask removeAnimationForKey:kGlintAnimationKey];
}

@end
