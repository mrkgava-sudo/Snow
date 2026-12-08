#import "SnowOverlayView.h"
#import "SnowSettings.h"
#import <QuartzCore/QuartzCore.h>
#import <CoreMotion/CoreMotion.h>
#import <math.h>

static CGFloat SnowClamp(CGFloat v, CGFloat lo, CGFloat hi) { return fmin(hi, fmax(lo, v)); }

@interface SnowParticle : NSObject
@property(nonatomic) CGPoint position;
@property(nonatomic) CGFloat radius;
@property(nonatomic) CGFloat speed;
@property(nonatomic) CGFloat drift;
@property(nonatomic) CGFloat velocityX;
@property(nonatomic) CGFloat phase;
@property(nonatomic) CGFloat rotation;
@property(nonatomic) CGFloat rotationSpeed;
@end
@implementation SnowParticle @end

@interface SnowOverlayView ()
@property(nonatomic,strong) CADisplayLink *displayLink;
@property(nonatomic,strong) CMMotionManager *motion;
@property(nonatomic,strong) NSMutableArray<SnowParticle *> *particles;
@property(nonatomic,strong) CAShapeLayer *snowLayer;
@property(nonatomic,strong) CAShapeLayer *accumulationLayer;
@property(nonatomic,strong) UIView *snowman;
@property(nonatomic) CGFloat wind;
@property(nonatomic) CGFloat targetWind;
@property(nonatomic) CGFloat gravityX;
@property(nonatomic) CGFloat gravityY;
@property(nonatomic) CFTimeInterval nextSnowmanTime;
@property(nonatomic) BOOL snowmanVisible;
@property(nonatomic) CFTimeInterval previousFrameTimestamp;
@property(nonatomic) CFTimeInterval nextAccumulationScan;
@property(nonatomic) CGFloat accumulationAmount;
@end

@implementation SnowOverlayView

+ (Class)layerClass { return [CALayer class]; }

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.userInteractionEnabled = NO;
        self.opaque = NO;
        _particles = [NSMutableArray array];
        _snowLayer = [CAShapeLayer layer];
        // Draw the flakes as soft, fine lines rather than invisible zero-width paths.
        _snowLayer.fillColor = UIColor.clearColor.CGColor;
        _snowLayer.strokeColor = [UIColor colorWithWhite:1.0 alpha:0.94].CGColor;
        _snowLayer.lineWidth = 1.15;
        _snowLayer.lineCap = kCALineCapRound;
        _snowLayer.lineJoin = kCALineJoinRound;
        _snowLayer.shadowColor = UIColor.whiteColor.CGColor;
        _snowLayer.shadowOpacity = 0.48;
        _snowLayer.shadowRadius = 2.6;
        _snowLayer.shadowOffset = CGSizeZero;
        [self.layer addSublayer:_snowLayer];
        _accumulationLayer = [CAShapeLayer layer];
        _accumulationLayer.fillColor = [UIColor colorWithWhite:1 alpha:0.88].CGColor;
        _accumulationLayer.shadowColor = UIColor.whiteColor.CGColor;
        _accumulationLayer.shadowOpacity = 0.34;
        _accumulationLayer.shadowRadius = 3.2;
        _accumulationLayer.shadowOffset = CGSizeZero;
        [self.layer addSublayer:_accumulationLayer];
        [self buildSnowman];
        [self createParticles:105];
    }
    return self;
}

- (void)buildSnowman {
    UIView *figure = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 48, 65)];
    figure.userInteractionEnabled = NO;
    figure.alpha = 0;
    figure.layer.shadowColor = UIColor.blackColor.CGColor;
    figure.layer.shadowOpacity = 0.18;
    figure.layer.shadowRadius = 3;
    figure.layer.shadowOffset = CGSizeMake(0, 1);

    UIView *(^ball)(CGRect) = ^UIView *(CGRect rect) {
        UIView *v = [[UIView alloc] initWithFrame:rect];
        v.backgroundColor = [UIColor colorWithWhite:0.97 alpha:1];
        v.layer.cornerRadius = rect.size.width / 2;
        v.layer.borderColor = [UIColor colorWithWhite:0.83 alpha:1].CGColor;
        v.layer.borderWidth = 0.7;
        [figure addSubview:v];
        return v;
    };
    ball(CGRectMake(4, 34, 39, 39));
    ball(CGRectMake(9, 10, 29, 29));

    UIView *hat = [[UIView alloc] initWithFrame:CGRectMake(8, 7, 31, 5)];
    hat.backgroundColor = [UIColor colorWithRed:0.16 green:0.22 blue:0.29 alpha:1];
    hat.layer.cornerRadius = 2;
    [figure addSubview:hat];
    UIView *hatTop = [[UIView alloc] initWithFrame:CGRectMake(15, 0, 17, 10)];
    hatTop.backgroundColor = hat.backgroundColor;
    hatTop.layer.cornerRadius = 2;
    [figure addSubview:hatTop];

    for (NSNumber *x in @[@18,@28]) {
        UIView *eye = [[UIView alloc] initWithFrame:CGRectMake(x.doubleValue, 19, 3, 3)];
        eye.backgroundColor = [UIColor colorWithWhite:0.12 alpha:1];
        eye.layer.cornerRadius = 1.5;
        [figure addSubview:eye];
    }
    UIView *nose = [[UIView alloc] initWithFrame:CGRectMake(28, 24, 9, 3)];
    nose.backgroundColor = [UIColor colorWithRed:1 green:0.48 blue:0.12 alpha:1];
    nose.layer.cornerRadius = 1.5;
    [figure addSubview:nose];

    UIView *scarf = [[UIView alloc] initWithFrame:CGRectMake(10, 34, 29, 4)];
    scarf.backgroundColor = [UIColor colorWithRed:0.72 green:0.19 blue:0.22 alpha:1];
    scarf.layer.cornerRadius = 2;
    [figure addSubview:scarf];
    UIView *scarfTail = [[UIView alloc] initWithFrame:CGRectMake(32, 35, 4, 10)];
    scarfTail.backgroundColor = scarf.backgroundColor;
    scarfTail.layer.cornerRadius = 2;
    [figure addSubview:scarfTail];

    UIView *leftArm = [[UIView alloc] initWithFrame:CGRectMake(0, 43, 13, 2)];
    leftArm.backgroundColor = [UIColor colorWithRed:0.36 green:0.23 blue:0.15 alpha:1];
    leftArm.layer.cornerRadius = 1;
    leftArm.transform = CGAffineTransformMakeRotation(-0.25);
    [figure addSubview:leftArm];
    UIView *rightArm = [[UIView alloc] initWithFrame:CGRectMake(35, 42, 13, 2)];
    rightArm.backgroundColor = leftArm.backgroundColor;
    rightArm.layer.cornerRadius = 1;
    rightArm.transform = CGAffineTransformMakeRotation(0.25);
    [figure addSubview:rightArm];

    for (NSInteger i = 0; i < 2; i++) {
        UIView *button = [[UIView alloc] initWithFrame:CGRectMake(22, 40 + i * 9, 3, 3)];
        button.backgroundColor = [UIColor darkGrayColor];
        button.layer.cornerRadius = 1.5;
        [figure addSubview:button];
    }
    [self addSubview:figure];
    self.snowman = figure;
}

- (void)createParticles:(NSUInteger)count {
    for (NSUInteger i = 0; i < count; i++) {
        SnowParticle *p = [SnowParticle new];
        [self resetParticle:p randomY:YES];
        [self.particles addObject:p];
    }
}

- (void)resetParticle:(SnowParticle *)p randomY:(BOOL)randomY {
    CGFloat w = MAX(self.bounds.size.width, UIScreen.mainScreen.bounds.size.width);
    CGFloat h = MAX(self.bounds.size.height, UIScreen.mainScreen.bounds.size.height);
    p.position = CGPointMake((CGFloat)arc4random_uniform((uint32_t)MAX(1, (NSInteger)w)), randomY ? (CGFloat)arc4random_uniform((uint32_t)MAX(1, (NSInteger)h)) : -8);
    p.radius = 0.8 + (arc4random_uniform(100) / 100.0) * 2.2;
    p.speed = 22 + (arc4random_uniform(100) / 100.0) * 54;
    p.drift = -9 + (arc4random_uniform(100) / 100.0) * 18;
    p.velocityX = p.drift;
    p.phase = arc4random_uniform(628) / 100.0;
    p.rotation = 0;
    p.rotationSpeed = -2 + (arc4random_uniform(100) / 100.0) * 4;
}

- (void)start {
    if (self.displayLink) return;
    self.previousFrameTimestamp = 0;
    self.accumulationAmount = 0;
    self.nextSnowmanTime = CACurrentMediaTime() + 2.0;
    self.nextAccumulationScan = CACurrentMediaTime();
    self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
    if (@available(iOS 15.0, *)) self.displayLink.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
    [self.displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];

    self.motion = [CMMotionManager new];
    if (self.motion.isDeviceMotionAvailable) {
        self.motion.deviceMotionUpdateInterval = 1.0 / 30.0;
        __weak typeof(self) weakSelf = self;
        [self.motion startDeviceMotionUpdatesToQueue:NSOperationQueue.mainQueue withHandler:^(CMDeviceMotion *data, NSError *error) {
            if (!data || error) return;
            weakSelf.gravityX = SnowClamp(data.gravity.x, -1, 1);
            weakSelf.gravityY = SnowClamp(-data.gravity.y, -1, 1);
        }];
    }
}

- (void)stop {
    [self.displayLink invalidate];
    self.displayLink = nil;
    [self.motion stopDeviceMotionUpdates];
    self.motion = nil;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.snowLayer.frame = self.bounds;
    self.accumulationLayer.frame = self.bounds;
    self.snowman.frame = CGRectMake(MAX(4, self.bounds.size.width - 54), self.bounds.size.height - 66, 48, 65);
}

- (void)step:(CADisplayLink *)link {
    CFTimeInterval now = link.timestamp;
    CGFloat dt = self.previousFrameTimestamp > 0 ? SnowClamp(now - self.previousFrameTimestamp, 0.001, 0.04) : 1.0/60.0;
    self.previousFrameTimestamp = now;

    if (arc4random_uniform(500) == 0) self.targetWind = -24 + arc4random_uniform(4800) / 100.0;
    CGFloat windScale = [SnowSettings windStrength];
    // Stronger tilt response: flakes react noticeably even to small phone movements.
    CGFloat windTarget = (self.targetWind + self.gravityX * 78) * windScale;
    self.wind += (windTarget - self.wind) * MIN(1, dt * 1.45);

    NSUInteger desiredCount = (NSUInteger)SnowClamp(round(105.0 * [SnowSettings intensity]), 26, 220);
    while (self.particles.count < desiredCount) [self createParticles:1];
    while (self.particles.count > desiredCount) [self.particles removeLastObject];

    UIBezierPath *path = [UIBezierPath bezierPath];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    for (SnowParticle *p in self.particles) {
        p.phase += dt * (0.7 + p.speed / 80.0);
        p.rotation += p.rotationSpeed * dt;
        CGFloat sway = sin(p.phase) * (5 + p.radius * 2);
        // Velocity eases toward wind + device tilt, giving the flakes visible inertia.
        CGFloat desiredVx = self.wind + p.drift + self.gravityX * 48 + sway;
        p.velocityX += (desiredVx - p.velocityX) * MIN(1, dt * 3.2);
        p.position = CGPointMake(p.position.x + p.velocityX * dt,
                                 p.position.y + (p.speed + self.gravityY * 27) * dt);
        if (p.position.y > height + 8 || p.position.x < -12 || p.position.x > width + 12) {
            [self resetParticle:p randomY:NO];
            continue;
        }
        CGFloat r = p.radius;
        CGPoint center = p.position;
        for (NSInteger arm = 0; arm < 3; arm++) {
            CGFloat angle = p.rotation + arm * (CGFloat)M_PI / 3.0;
            CGFloat dx = cos(angle) * r;
            CGFloat dy = sin(angle) * r;
            [path moveToPoint:CGPointMake(center.x - dx, center.y - dy)];
            [path addLineToPoint:CGPointMake(center.x + dx, center.y + dy)];
        }
        [path moveToPoint:CGPointMake(center.x - r * 0.28, center.y)];
        [path addLineToPoint:CGPointMake(center.x + r * 0.28, center.y)];
    }
    self.snowLayer.path = path.CGPath;
    self.snowLayer.opacity = 1;

    if ([SnowSettings isAccumulationEnabled]) {
        self.accumulationAmount = MIN(1.0, self.accumulationAmount + dt * 0.025);
        if (now >= self.nextAccumulationScan) {
            [self refreshAccumulation];
            self.nextAccumulationScan = now + 1.25;
        }
    } else {
        self.accumulationLayer.path = nil;
    }

    if (![SnowSettings isSnowmanEnabled]) {
        self.snowman.alpha = 0;
        self.snowmanVisible = NO;
    } else if (!self.snowmanVisible && now >= self.nextSnowmanTime) {
        [self showSnowman];
    }
}

- (void)refreshAccumulation {
    if (!self.window || !self.window.windowScene) return;
    UIBezierPath *snowCaps = [UIBezierPath bezierPath];
    CGFloat thickness = 2.0 + self.accumulationAmount * 4.8;
    for (UIWindow *hostWindow in self.window.windowScene.windows) {
        if (hostWindow == self.window || hostWindow.hidden || !hostWindow.rootViewController.view) continue;
        [self appendSnowCapsInView:hostWindow.rootViewController.view hostWindow:hostWindow path:snowCaps thickness:thickness];
    }
    self.accumulationLayer.path = snowCaps.CGPath;
}

- (void)appendSnowCapsInView:(UIView *)view hostWindow:(UIWindow *)hostWindow path:(UIBezierPath *)path thickness:(CGFloat)thickness {
    if (view.hidden || view.alpha < 0.08 || view.bounds.size.width < 18 || view.bounds.size.height < 12) return;

    BOOL isBar = [view isKindOfClass:UITabBar.class] ||
                 [view isKindOfClass:UINavigationBar.class] ||
                 [view isKindOfClass:UIToolbar.class] ||
                 [view isKindOfClass:UISearchBar.class];
    BOOL isCell = [view isKindOfClass:UITableViewCell.class] ||
                  [view isKindOfClass:UICollectionViewCell.class];
    BOOL isControl = [view isKindOfClass:UIControl.class] ||
                     [view isKindOfClass:UILabel.class] ||
                     [view isKindOfClass:UIImageView.class] ||
                     [view isKindOfClass:UITextField.class] ||
                     [view isKindOfClass:UITextView.class];
    UIColor *background = view.backgroundColor;
    BOOL hasVisibleBackground = background && CGColorGetAlpha(background.CGColor) > 0.10;
    BOOL hasSurface = isBar || isCell || isControl || hasVisibleBackground || view.layer.contents != nil;

    // Include ordinary app panels, buttons, cards, cells and image-backed objects,
    // not just the four standard UIKit bars.
    CGFloat minWidth = isBar ? self.bounds.size.width * 0.30 : 34.0;
    BOOL suitableSize = view.bounds.size.width >= minWidth &&
                        view.bounds.size.height >= 14 &&
                        view.bounds.size.height <= 220;
    if (hasSurface && suitableSize) {
        // Convert directly between the two windows in the same scene. The previous
        // screen-coordinate round trip could offset the snow caps or move them offscreen.
        CGRect inHostWindow = [view convertRect:view.bounds toView:hostWindow];
        CGRect rect = [hostWindow convertRect:inHostWindow toWindow:self.window];
        rect = CGRectIntersection(rect, self.bounds);
        if (!CGRectIsNull(rect) && !CGRectIsEmpty(rect) && CGRectGetWidth(rect) >= minWidth) {
            CGFloat left = CGRectGetMinX(rect);
            CGFloat right = CGRectGetMaxX(rect);
            CGFloat y = CGRectGetMinY(rect) + 0.5;
            CGFloat mid = (left + right) * 0.5;
            CGFloat localThickness = MIN(thickness, MAX(1.5, CGRectGetHeight(rect) * 0.12));
            [path moveToPoint:CGPointMake(left, y)];
            [path addLineToPoint:CGPointMake(left, y + localThickness)];
            [path addQuadCurveToPoint:CGPointMake(mid, y + localThickness * 0.72)
                         controlPoint:CGPointMake(left + (right-left)*0.22, y + localThickness * 0.2)];
            [path addQuadCurveToPoint:CGPointMake(right, y + localThickness)
                         controlPoint:CGPointMake(right - (right-left)*0.18, y + localThickness * 0.15)];
            [path addLineToPoint:CGPointMake(right, y)];
            [path closePath];
        }
    }
    for (UIView *child in view.subviews) {
        [self appendSnowCapsInView:child hostWindow:hostWindow path:path thickness:thickness];
    }
}

- (void)showSnowman {
    self.snowmanVisible = YES;
    self.snowman.transform = CGAffineTransformMakeTranslation(0, 58);
    [UIView animateWithDuration:0.65 delay:0 usingSpringWithDamping:0.72 initialSpringVelocity:0.35 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.snowman.alpha = 1;
        self.snowman.transform = CGAffineTransformIdentity;
    } completion:^(BOOL finished) {
        (void)finished;
        [UIView animateWithDuration:0.35 delay:1.9 options:UIViewAnimationOptionCurveEaseInOut animations:^{
            self.snowman.transform = CGAffineTransformMakeTranslation(0, 5) ;
        } completion:^(BOOL done) {
            (void)done;
            [UIView animateWithDuration:0.45 animations:^{
                self.snowman.alpha = 0;
                self.snowman.transform = CGAffineTransformMakeTranslation(0, 62);
            } completion:^(BOOL ended) {
                (void)ended;
                self.snowmanVisible = NO;
                self.nextSnowmanTime = CACurrentMediaTime() + 5.0 + arc4random_uniform(700) / 100.0;
            }];
        }];
    }];
}

- (void)dealloc { [self stop]; }
@end
