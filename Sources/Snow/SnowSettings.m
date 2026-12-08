#import "SnowSettings.h"
#import <math.h>

static NSString * const kSnowIntensity = @"Snow.Intensity";
static NSString * const kSnowWindStrength = @"Snow.WindStrength";
static NSString * const kSnowmanEnabled = @"Snow.SnowmanEnabled";
static NSString * const kSnowAccumulationEnabled = @"Snow.AccumulationEnabled";

@implementation SnowSettings

+ (void)initialize {
    if (self != SnowSettings.class) return;
    [[NSUserDefaults standardUserDefaults] registerDefaults:@{
        kSnowIntensity: @1.0,
        kSnowWindStrength: @1.0,
        kSnowmanEnabled: @YES,
        kSnowAccumulationEnabled: @YES
    }];
}

+ (CGFloat)intensity {
    return fmin(2.0, fmax(0.25, [[NSUserDefaults standardUserDefaults] doubleForKey:kSnowIntensity]));
}
+ (CGFloat)windStrength {
    return fmin(2.0, fmax(0.0, [[NSUserDefaults standardUserDefaults] doubleForKey:kSnowWindStrength]));
}
+ (BOOL)isSnowmanEnabled { return [[NSUserDefaults standardUserDefaults] boolForKey:kSnowmanEnabled]; }
+ (BOOL)isAccumulationEnabled { return [[NSUserDefaults standardUserDefaults] boolForKey:kSnowAccumulationEnabled]; }
+ (void)setIntensity:(CGFloat)value {
    [[NSUserDefaults standardUserDefaults] setDouble:fmin(2.0, fmax(0.25, value)) forKey:kSnowIntensity];
}
+ (void)setWindStrength:(CGFloat)value {
    [[NSUserDefaults standardUserDefaults] setDouble:fmin(2.0, fmax(0.0, value)) forKey:kSnowWindStrength];
}
+ (void)setSnowmanEnabled:(BOOL)enabled {
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:kSnowmanEnabled];
}
+ (void)setAccumulationEnabled:(BOOL)enabled {
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:kSnowAccumulationEnabled];
}
@end
