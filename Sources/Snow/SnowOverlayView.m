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
@property(nonatomic) BOOL shakenDrop;
@end
@implementation SnowParticle @end

@interface SnowOverlayView ()
@property(nonatomic,strong) CADisplayLink *displayLink;
@property(nonatomic,strong) CMMotionManager *motion;
@property(nonatomic,strong) NSMutableArray<SnowParticle *> *particles;

@property(nonatomic,strong) CAShapeLayer *snowLayer;
@property(nonatomic,strong) CALayer *accumulationLayer;
@property(nonatomic,strong) NSMapTable<UIView *, CAShapeLayer *> *snowCaps;
@property(nonatomic) CFTimeInterval nextAccumulationScan;

@property(nonatomic,strong) UIView *snowman;
@property(nonatomic,strong) NSMutableArray<UIView *> *snowmanParts;
@property(nonatomic) BOOL weatherAnimating;
@property(nonatomic) CGFloat wind;
@property(nonatomic) CGFloat targetWind;
@property(nonatomic) CGFloat gravityX;
@property(nonatomic) CGFloat gravityY;
@property(nonatomic) CGFloat gravityZ;
@property(nonatomic) CFTimeInterval nextSnowmanTime;
@property(nonatomic) BOOL snowmanVisible;
@property(nonatomic) CFTimeInterval previousFrameTimestamp;
@property(nonatomic) BOOL shakeArmed;
@property(nonatomic) CFTimeInterval lastShakeTime;
@property(nonatomic) CFTimeInterval calmSince;
@end

@implementation SnowOverlayView

+ (Class)layerClass { return [CALayer class]; }

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.userInteractionEnabled = NO;
        self.opaque = NO;
        _particles = [NSMutableArray array];
                _shakeArmed = YES;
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

        // A separate, static layer keeps the thin snow caps independent from
        // the animated flakes. Its path is rebuilt only a few times per second.
        _accumulationLayer = [CALayer layer];
        _accumulationLayer.frame = self.bounds;
        _accumulationLayer.masksToBounds = YES;
        _snowCaps = [NSMapTable weakToStrongObjectsMapTable];
        [self.layer addSublayer:_accumulationLayer];

        [self buildSnowman];
        [self createParticles:72];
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
    self.snowmanParts = [NSMutableArray array];

    UIView *(^part)(CGRect, UIColor *, CGFloat) = ^UIView *(CGRect rect, UIColor *color, CGFloat radius) {
        UIView *v = [[UIView alloc] initWithFrame:rect];
        v.backgroundColor = color;
        v.layer.cornerRadius = radius;
        [figure addSubview:v];
        [self.snowmanParts addObject:v];
        return v;
    };
    UIColor *snow = [UIColor colorWithWhite:0.97 alpha:1];
    UIView *bottom = part(CGRectMake(4, 34, 39, 39), snow, 19.5);
    bottom.layer.borderColor = [UIColor colorWithWhite:0.83 alpha:1].CGColor;
    bottom.layer.borderWidth = 0.7;
    UIView *head = part(CGRectMake(9, 10, 29, 29), snow, 14.5);
    head.layer.borderColor = [UIColor colorWithWhite:0.83 alpha:1].CGColor;
    head.layer.borderWidth = 0.7;

    UIColor *hatColor = [UIColor colorWithRed:0.16 green:0.22 blue:0.29 alpha:1];
    part(CGRectMake(8, 7, 31, 5), hatColor, 2);
    part(CGRectMake(15, 0, 17, 10), hatColor, 2);
    for (NSNumber *x in @[@18,@28]) part(CGRectMake(x.doubleValue, 19, 3, 3), UIColor.darkGrayColor, 1.5);
    part(CGRectMake(28, 24, 9, 3), [UIColor colorWithRed:1 green:0.48 blue:0.12 alpha:1], 1.5);
    UIColor *scarfColor = [UIColor colorWithRed:0.72 green:0.19 blue:0.22 alpha:1];
    part(CGRectMake(10, 34, 29, 4), scarfColor, 2);
    part(CGRectMake(32, 35, 4, 10), scarfColor, 2);
    UIView *leftArm = part(CGRectMake(0, 43, 13, 2), [UIColor colorWithRed:0.36 green:0.23 blue:0.15 alpha:1], 1);
    leftArm.transform = CGAffineTransformMakeRotation(-0.25);
    UIView *rightArm = part(CGRectMake(35, 42, 13, 2), leftArm.backgroundColor, 1);
    rightArm.transform = CGAffineTransformMakeRotation(0.25);
    for (NSInteger i = 0; i < 2; i++) part(CGRectMake(22, 40 + i * 9, 3, 3), UIColor.darkGrayColor, 1.5);

    [self addSubview:figure];
    self.snowman = figure;
}

- (void)meltSnowman {
    if (![SnowSettings isSnowmanEnabled]) return;
    self.weatherAnimating = YES;
    self.snowmanVisible = YES;
    self.snowman.alpha = 1;
    for (NSUInteger i = 0; i < self.snowmanParts.count; i++) {
        UIView *piece = self.snowmanParts[i];
        CGFloat delay = i * 0.075;
        [UIView animateWithDuration:0.42 delay:delay options:UIViewAnimationOptionCurveEaseIn animations:^{
            piece.alpha = 0;
            piece.transform = CGAffineTransformMakeTranslation((i % 2 ? 9 : -9), 28 + (CGFloat)i * 1.4);
        } completion:nil];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((self.snowmanParts.count * 0.075 + 0.5) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self.snowman.alpha = 0;
        self.weatherAnimating = NO;
    });
}

- (void)rebuildSnowman {
    if (![SnowSettings isSnowmanEnabled]) return;
    self.weatherAnimating = YES;
    self.snowmanVisible = YES;
    self.snowman.alpha = 1;
    for (NSUInteger i = 0; i < self.snowmanParts.count; i++) {
        UIView *piece = self.snowmanParts[i];
        piece.alpha = 0;
        piece.transform = CGAffineTransformMakeTranslation((i % 2 ? 9 : -9), 28 + (CGFloat)i * 1.4);
        CGFloat delay = i * 0.11;
        [UIView animateWithDuration:0.38 delay:delay options:UIViewAnimationOptionCurveEaseOut animations:^{
            piece.alpha = 1;
            piece.transform = CGAffineTransformIdentity;
        } completion:nil];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((self.snowmanParts.count * 0.11 + 0.45) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self.weatherAnimating = NO;
        self.nextSnowmanTime = CACurrentMediaTime() + 8.0;
    });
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
    p.shakenDrop = NO;
}

- (void)start {
    if (self.displayLink) return;
    self.previousFrameTimestamp = 0;
    self.nextSnowmanTime = CACurrentMediaTime() + 2.0;
    self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
    if (@available(iOS 15.0, *)) self.displayLink.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
    [self.displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];

    self.motion = [CMMotionManager new];
    if (self.motion.isDeviceMotionAvailable) {
        self.motion.deviceMotionUpdateInterval = 1.0 / 30.0;
        __weak typeof(self) weakSelf = self;
        [self.motion startDeviceMotionUpdatesToQueue:NSOperationQueue.mainQueue withHandler:^(CMDeviceMotion *data, NSError *error) {
            if (!data || error) return;
            // Convert device gravity into screen coordinates so tilt works in
            // portrait, upside-down portrait and both landscape orientations.
            CGFloat gx = data.gravity.x;
            CGFloat gy = data.gravity.y;
            UIInterfaceOrientation orientation = UIInterfaceOrientationPortrait;
            if (@available(iOS 13.0, *)) {
                UIWindowScene *scene = (UIWindowScene *)UIApplication.sharedApplication.connectedScenes.anyObject;
                if ([scene isKindOfClass:UIWindowScene.class]) orientation = scene.interfaceOrientation;
            }
            switch (orientation) {
                case UIInterfaceOrientationLandscapeLeft:
                    weakSelf.gravityX = SnowClamp(gy, -1, 1);
                    weakSelf.gravityY = SnowClamp(-gx, -1, 1);
                    break;
                case UIInterfaceOrientationLandscapeRight:
                    weakSelf.gravityX = SnowClamp(-gy, -1, 1);
                    weakSelf.gravityY = SnowClamp(gx, -1, 1);
                    break;
                case UIInterfaceOrientationPortraitUpsideDown:
                    weakSelf.gravityX = SnowClamp(-gx, -1, 1);
                    weakSelf.gravityY = SnowClamp(gy, -1, 1);
                    break;
                default:
                    weakSelf.gravityX = SnowClamp(gx, -1, 1);
                    weakSelf.gravityY = SnowClamp(-gy, -1, 1);
                    break;
            }
            // The third axis adds a subtle response when tilting the phone
            // toward/away from the screen, instead of ignoring that movement.
            weakSelf.gravityZ = SnowClamp(data.gravity.z, -1, 1);
            CMAcceleration a = data.userAcceleration;
            CGFloat shake = sqrt(a.x*a.x + a.y*a.y + a.z*a.z);
            CFTimeInterval now = CACurrentMediaTime();
            if (shake < 0.28) {
                if (weakSelf.calmSince == 0) weakSelf.calmSince = now;
                if (now - weakSelf.calmSince >= 0.45) weakSelf.shakeArmed = YES;
            } else {
                weakSelf.calmSince = 0;
            }
            if (shake > 0.78 && weakSelf.shakeArmed && now - weakSelf.lastShakeTime > 1.7) {
                weakSelf.shakeArmed = NO;
                weakSelf.calmSince = 0;
                weakSelf.lastShakeTime = now;
                [weakSelf shakeSnow];
            }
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

- (void)appendSnowForView:(UIView *)view
                       count:(NSUInteger *)count
                     visited:(NSUInteger *)visited
                        seen:(NSHashTable<UIView *> *)seen {
    if (!view || *visited >= 260 || *count >= 70) return;
    (*visited)++;
    if (view.hidden || view.alpha < 0.08 || view.window == self.window ||
        !CGAffineTransformIsIdentity(view.transform)) return;

    if ([view isKindOfClass:UILabel.class] ||
        [view isKindOfClass:UITextField.class] ||
        [view isKindOfClass:UITextView.class]) return;

    CGFloat backgroundAlpha = view.layer.backgroundColor
        ? CGColorGetAlpha(view.layer.backgroundColor) : 0.0;
    BOOL isEffect = [view isKindOfClass:UIVisualEffectView.class];
    NSString *className = NSStringFromClass(view.class).lowercaseString;
    BOOL namedPanel = [className containsString:@"panel"] ||
                      [className containsString:@"sheet"] ||
                      [className containsString:@"popover"] ||
                      [className containsString:@"card"];
    BOOL isControl = [view isKindOfClass:UIControl.class] ||
                     [view isKindOfClass:UIScrollView.class] ||
                     [view isKindOfClass:UIStackView.class];
    BOOL roundedSurface = view.layer.cornerRadius >= 5.0 &&
                          view.bounds.size.width >= 120.0 &&
                          view.bounds.size.height >= 60.0;
    BOOL hasPanelSurface = !isControl &&
                           (namedPanel || ((roundedSurface || isEffect) &&
                            backgroundAlpha > 0.12));

    if (hasPanelSurface && view.bounds.size.width >= 120.0 &&
        view.bounds.size.height >= 60.0) {
        CGRect screenRect = [view convertRect:view.bounds toView:nil];
        CGRect rect = [self.window convertRect:screenRect fromWindow:nil];
        BOOL nearlyFullScreen = rect.size.width > self.bounds.size.width * 0.94 &&
                                rect.size.height > self.bounds.size.height * 0.92;
        if (!CGRectIsNull(rect) && !CGRectIsEmpty(rect) && !nearlyFullScreen &&
            rect.origin.y >= -1.0 && rect.size.width >= 110.0) {
            [seen addObject:view];
            CAShapeLayer *cap = [self.snowCaps objectForKey:view];
            if (!cap) {
                cap = [CAShapeLayer layer];
                cap.fillColor = [UIColor colorWithWhite:0.98 alpha:0.94].CGColor;
                cap.strokeColor = [UIColor colorWithWhite:1.0 alpha:0.58].CGColor;
                cap.lineWidth = 0.7;
                cap.lineJoin = kCALineJoinRound;
                cap.shadowColor = UIColor.whiteColor.CGColor;
                cap.shadowOpacity = 0.24;
                cap.shadowRadius = 2.0;
                cap.shadowOffset = CGSizeMake(0, 0.6);
                cap.shouldRasterize = YES;
                cap.rasterizationScale = UIScreen.mainScreen.scale;
                [self.accumulationLayer addSublayer:cap];
                [self.snowCaps setObject:cap forKey:view];
            }
            CGFloat width = view.bounds.size.width;
            CGFloat inset = MIN(5.0, width * 0.025);
            CGFloat left = inset, right = width - inset;
            CGFloat span = right - left;
            NSUInteger bumps = (NSUInteger)MAX(4, MIN(12, floor(span / 24.0)));
            CGFloat seed = (CGFloat)(view.hash % 997) * 0.013;
            UIBezierPath *snowPath = [UIBezierPath bezierPath];
            [snowPath moveToPoint:CGPointMake(left, 4.0)];
            [snowPath addLineToPoint:CGPointMake(left, 2.1)];
            for (NSUInteger i = 0; i < bumps; i++) {
                CGFloat t0 = (CGFloat)i / (CGFloat)bumps;
                CGFloat t1 = (CGFloat)(i + 1) / (CGFloat)bumps;
                CGFloat x0 = left + span * t0;
                CGFloat x1 = left + span * t1;
                CGFloat mid = (x0 + x1) * 0.5;
                CGFloat mound = 1.0 + 1.7 * (0.5 + 0.5 * sin(seed + i * 1.71));
                [snowPath addQuadCurveToPoint:CGPointMake(x1, 2.2)
                                controlPoint:CGPointMake(mid, -mound)];
            }
            [snowPath addLineToPoint:CGPointMake(right, 5.0)];
            [snowPath addQuadCurveToPoint:CGPointMake(left, 4.0)
                            controlPoint:CGPointMake(width * 0.5, 7.0)];
            [snowPath closePath];
            cap.path = snowPath.CGPath;
            cap.bounds = CGRectMake(0, -8, width, 16);
            (*count)++;
        }
    }

    for (UIView *child in view.subviews) {
        if (*visited >= 260 || *count >= 70) break;
        [self appendSnowForView:child count:count visited:visited seen:seen];
    }
}

- (void)syncAccumulationPositions {
    if (![SnowSettings isAccumulationEnabled] || !self.window) return;
    for (UIView *view in self.snowCaps.keyEnumerator) {
        CAShapeLayer *cap = [self.snowCaps objectForKey:view];
        if (!cap || !view.window || view.hidden || view.alpha < 0.08) {
            cap.hidden = YES;
            continue;
        }
        CGRect screenRect = [view convertRect:view.bounds toView:nil];
        CGRect rect = [self.window convertRect:screenRect fromWindow:nil];
        cap.frame = CGRectMake(rect.origin.x, rect.origin.y, rect.size.width, 16.0);
        cap.hidden = CGRectIsNull(rect) || CGRectIsEmpty(rect) ||
                     !CGRectIntersectsRect(rect, self.bounds);
    }
}

- (void)refreshAccumulation {
    if (![SnowSettings isAccumulationEnabled]) {
        for (CALayer *cap in self.accumulationLayer.sublayers) [cap removeFromSuperlayer];
        self.snowCaps = [NSMapTable weakToStrongObjectsMapTable];
        self.accumulationLayer.opacity = 0.0;
        return;
    }

    NSHashTable<UIView *> *seen = [NSHashTable weakObjectsHashTable];
    NSUInteger count = 0, visited = 0;
    NSArray<UIWindow *> *windows = nil;
    if (@available(iOS 13.0, *)) windows = self.window.windowScene.windows;
    else windows = UIApplication.sharedApplication.windows;

    for (UIWindow *window in windows) {
        if (window == self.window || window.hidden || window.alpha < 0.05 ||
            window.windowLevel > UIWindowLevelNormal) continue;
        UIView *root = window.rootViewController.view;
        if (root) [self appendSnowForView:root count:&count visited:&visited seen:seen];
        if (count >= 70 || visited >= 260) break;
    }

    for (UIView *oldView in self.snowCaps.keyEnumerator.allObjects) {
        if (![seen containsObject:oldView]) {
            [[self.snowCaps objectForKey:oldView] removeFromSuperlayer];
            [self.snowCaps removeObjectForKey:oldView];
        }
    }
    [self syncAccumulationPositions];
    self.accumulationLayer.opacity = 1.0;
}

- (void)shakeSnow {
    // Existing flakes briefly accelerate downward; each respawns at the top
    // with its normal speed, creating a visible snow "shake-off" wave.
    for (SnowParticle *flake in self.particles) {
        flake.shakenDrop = YES;
        flake.speed = 620.0 + arc4random_uniform(360);
        flake.velocityX += self.gravityX * 110.0;
    }
}

- (void)step:(CADisplayLink *)link {
    CFTimeInterval now = link.timestamp;
    CGFloat dt = self.previousFrameTimestamp > 0 ? SnowClamp(now - self.previousFrameTimestamp, 0.001, 0.04) : 1.0/60.0;
    self.previousFrameTimestamp = now;
    if (arc4random_uniform(500) == 0) self.targetWind = -24 + arc4random_uniform(4800) / 100.0;
    CGFloat windScale = [SnowSettings windStrength];
    CGFloat windTarget = (self.targetWind + self.gravityX * 78 + self.gravityZ * 22) * windScale;
    self.wind += (windTarget - self.wind) * MIN(1, dt * 1.45);

    NSUInteger desiredCount = (NSUInteger)SnowClamp(round(72.0 * [SnowSettings intensity]), 26, 180);
    UIBezierPath *path = [UIBezierPath bezierPath];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    for (SnowParticle *p in [self.particles copy]) {
        p.phase += dt * (0.7 + p.speed / 80.0);
        p.rotation += p.rotationSpeed * dt;
        CGFloat sway = sin(p.phase) * (5 + p.radius * 2);
        CGFloat desiredVx = self.wind + p.drift + self.gravityX * 66 + self.gravityZ * 18 + sway;
        p.velocityX += (desiredVx - p.velocityX) * MIN(1, dt * 3.2);
        p.position = CGPointMake(p.position.x + p.velocityX * dt,
                                 p.position.y + (p.shakenDrop ? p.speed : p.speed + self.gravityY * 46 + self.gravityZ * 16) * dt);
        if (p.position.y > height + 12 || p.position.x < -18 || p.position.x > width + 18) {
            [self resetParticle:p randomY:NO];
            continue;
        }
        CGFloat r = p.radius;
        for (NSInteger arm = 0; arm < 3; arm++) {
            CGFloat angle = p.rotation + arm * (CGFloat)M_PI / 3.0;
            CGFloat dx = cos(angle) * r, dy = sin(angle) * r;
            [path moveToPoint:CGPointMake(p.position.x - dx, p.position.y - dy)];
            [path addLineToPoint:CGPointMake(p.position.x + dx, p.position.y + dy)];
        }
        [path moveToPoint:CGPointMake(p.position.x - r * 0.28, p.position.y)];
        [path addLineToPoint:CGPointMake(p.position.x + r * 0.28, p.position.y)];
    }
    while (self.particles.count < desiredCount) [self createParticles:1];
    while (self.particles.count > desiredCount) [self.particles removeObjectAtIndex:0];

    self.snowLayer.path = path.CGPath;
    self.snowLayer.opacity = 1;

    // Move existing cached snow-cap layers with their panels every frame.
    // Their shape paths are not regenerated during a swipe.
    [self syncAccumulationPositions];
    if (now >= self.nextAccumulationScan) {
        [self refreshAccumulation];
        self.nextAccumulationScan = now + 1.25;
    }

    if (![SnowSettings isSnowmanEnabled]) {
        self.snowman.alpha = 0;
        self.snowmanVisible = NO;
    } else if (!self.weatherAnimating && !self.snowmanVisible && now >= self.nextSnowmanTime) {
        [self showSnowman];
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
