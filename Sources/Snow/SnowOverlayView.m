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
@property(nonatomic) CGFloat life;
@end
@implementation SnowParticle @end

@interface SnowOverlayView () <UIGestureRecognizerDelegate>
@property(nonatomic,strong) CADisplayLink *displayLink;
@property(nonatomic,strong) CMMotionManager *motion;
@property(nonatomic,strong) NSMutableArray<SnowParticle *> *particles;
@property(nonatomic,strong) NSMutableArray<SnowParticle *> *swipeParticles;
@property(nonatomic,strong) NSMutableArray<UIPanGestureRecognizer *> *panRecognizers;
@property(nonatomic,strong) NSMutableSet<NSValue *> *sweptSurfacePointers;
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
        _swipeParticles = [NSMutableArray array];
        _panRecognizers = [NSMutableArray array];
        _sweptSurfacePointers = [NSMutableSet set];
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
    p.life = 1.0;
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
    for (SnowParticle *p in [self.swipeParticles copy]) {
        p.phase += dt * 2.8;
        p.rotation += p.rotationSpeed * dt;
        p.velocityX *= pow(0.985, dt * 60.0);
        p.position = CGPointMake(p.position.x + p.velocityX * dt,
                                 p.position.y + p.speed * dt);
        p.life -= dt * 0.72;
        CGFloat r = p.radius * MAX(0, p.life);
        if (p.life <= 0 || p.position.y > height + 10) {
            [self.swipeParticles removeObject:p];
            continue;
        }
        for (NSInteger arm = 0; arm < 3; arm++) {
            CGFloat angle = p.rotation + arm * (CGFloat)M_PI / 3.0;
            CGFloat dx = cos(angle) * r;
            CGFloat dy = sin(angle) * r;
            [path moveToPoint:CGPointMake(p.position.x - dx, p.position.y - dy)];
            [path addLineToPoint:CGPointMake(p.position.x + dx, p.position.y + dy)];
        }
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
        UIView *root = hostWindow.rootViewController.view;
        BOOL hasPan = NO;
        for (UIPanGestureRecognizer *recognizer in self.panRecognizers) {
            if (recognizer.view == root) { hasPan = YES; break; }
        }
        if (!hasPan) {
            UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleSnowPan:)];
            pan.delegate = self;
            pan.cancelsTouchesInView = NO;
            pan.delaysTouchesBegan = NO;
            pan.delaysTouchesEnded = NO;
            pan.maximumNumberOfTouches = 1;
            [root addGestureRecognizer:pan];
            [self.panRecognizers addObject:pan];
        }
        [self appendSnowCapsInView:root hostWindow:hostWindow path:snowCaps thickness:thickness];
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
    UIColor *background = view.backgroundColor;
    BOOL hasBackground = background && CGColorGetAlpha(background.CGColor) > 0.14;
    BOOL hasImage = [view isKindOfClass:UIImageView.class] && ((UIImageView *)view).image != nil;
    CGFloat w = CGRectGetWidth(view.bounds), h = CGRectGetHeight(view.bounds);
    BOOL isRoot = view == hostWindow.rootViewController.view;

    // Prefer the outer card/panel. Do not select labels, icons or small controls.
    BOOL isSurface = !isRoot && (isBar || isCell ||
        ((hasBackground || hasImage || view.layer.contents != nil) &&
         w >= 100.0 && h >= 48.0 && h <= 320.0));
    if (isSurface) {
        if ([self.sweptSurfacePointers containsObject:[NSValue valueWithNonretainedObject:view]]) return;
        CGRect local = [view convertRect:view.bounds toView:hostWindow];
        CGRect rect = CGRectIntersection([hostWindow convertRect:local toWindow:self.window], self.bounds);
        if (!CGRectIsNull(rect) && !CGRectIsEmpty(rect) && CGRectGetWidth(rect) >= 40.0) {
            CGFloat left = CGRectGetMinX(rect), right = CGRectGetMaxX(rect);
            CGFloat top = CGRectGetMinY(rect), width = right - left;
            // Keep the snow physically thin: 2–4 pt, independent of card corner radius.
            CGFloat depth = MIN(4.0, 2.0 + self.accumulationAmount * 2.0);
            CGFloat endRound = MIN(3.0, width * 0.025);
            [path moveToPoint:CGPointMake(left, top + endRound)];
            [path addQuadCurveToPoint:CGPointMake(left + endRound, top)
                         controlPoint:CGPointMake(left, top)];
            CGFloat seg = width / 4.0;
            [path addCurveToPoint:CGPointMake(left + seg, top + 0.2)
                    controlPoint1:CGPointMake(left + seg * 0.25, top - 0.6)
                    controlPoint2:CGPointMake(left + seg * 0.75, top + 0.7)];
            [path addCurveToPoint:CGPointMake(left + seg * 2.0, top)
                    controlPoint1:CGPointMake(left + seg * 1.25, top - 0.5)
                    controlPoint2:CGPointMake(left + seg * 1.75, top + 0.5)];
            [path addCurveToPoint:CGPointMake(left + seg * 3.0, top + 0.2)
                    controlPoint1:CGPointMake(left + seg * 2.25, top + 0.7)
                    controlPoint2:CGPointMake(left + seg * 2.75, top - 0.6)];
            [path addCurveToPoint:CGPointMake(right - endRound, top)
                    controlPoint1:CGPointMake(left + seg * 3.25, top + 0.6)
                    controlPoint2:CGPointMake(right - endRound * 0.4, top - 0.5)];
            [path addQuadCurveToPoint:CGPointMake(right, top + endRound)
                         controlPoint:CGPointMake(right, top)];
            [path addLineToPoint:CGPointMake(right - endRound, top + depth)];
            [path addQuadCurveToPoint:CGPointMake(left + endRound, top + depth)
                         controlPoint:CGPointMake((left + right) * 0.5, top + depth + 0.5)];
            [path addLineToPoint:CGPointMake(left, top + endRound)];
            [path closePath];
        }
        return;
    }
    for (UIView *child in view.subviews) {
        [self appendSnowCapsInView:child hostWindow:hostWindow path:path thickness:thickness];
    }
}

- (void)handleSnowPan:(UIPanGestureRecognizer *)pan {
    if (pan.state != UIGestureRecognizerStateBegan) return;
    CGPoint point = [pan locationInView:self];
    CGPoint velocity = [pan velocityInView:self];

    // Temporarily remove the snow cap from the surface being swiped, so the
    // powder burst looks like the snow was brushed off that actual object.
    for (UIWindow *hostWindow in self.window.windowScene.windows) {
        if (hostWindow == self.window || hostWindow.hidden || !hostWindow.rootViewController.view) continue;
        CGPoint inHost = [self convertPoint:point toView:hostWindow];
        UIView *hit = [hostWindow hitTest:inHost withEvent:nil];
        for (UIView *candidate = hit; candidate && candidate != hostWindow.rootViewController.view; candidate = candidate.superview) {
            UIColor *bg = candidate.backgroundColor;
            BOOL visible = bg && CGColorGetAlpha(bg.CGColor) > 0.14;
            if (candidate.bounds.size.width >= 100.0 && candidate.bounds.size.height >= 48.0 && visible) {
                NSValue *key = [NSValue valueWithNonretainedObject:candidate];
                [self.sweptSurfacePointers addObject:key];
                [self refreshAccumulation];
                __weak typeof(self) weakSelf = self;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [weakSelf.sweptSurfacePointers removeObject:key];
                    [weakSelf refreshAccumulation];
                });
                break;
            }
        }
    }

    // Push nearby flakes away from the finger and create a short-lived powder burst.
    for (SnowParticle *p in self.particles) {
        CGFloat dx = p.position.x - point.x, dy = p.position.y - point.y;
        CGFloat distance = hypot(dx, dy);
        if (distance < 105.0) {
            CGFloat strength = (1.0 - distance / 105.0);
            p.velocityX += (velocity.x * 0.10 + (dx >= 0 ? 1 : -1) * 95.0) * strength;
            p.speed = MIN(150.0, p.speed + fabs(velocity.y) * 0.035 * strength + 28.0 * strength);
        }
    }
    for (NSInteger i = 0; i < 16; i++) {
        SnowParticle *p = [SnowParticle new];
        p.position = CGPointMake(point.x + ((CGFloat)arc4random_uniform(61) - 30.0),
                                 point.y + ((CGFloat)arc4random_uniform(31) - 15.0));
        p.radius = 1.0 + arc4random_uniform(16) / 10.0;
        p.speed = 18.0 + arc4random_uniform(48);
        p.velocityX = velocity.x * 0.10 + ((CGFloat)arc4random_uniform(200) - 100.0);
        p.phase = arc4random_uniform(628) / 100.0;
        p.rotation = 0;
        p.rotationSpeed = -3.0 + arc4random_uniform(600) / 100.0;
        p.life = 1.0;
        [self.swipeParticles addObject:p];
    }
    while (self.swipeParticles.count > 90) [self.swipeParticles removeObjectAtIndex:0];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    return YES;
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
