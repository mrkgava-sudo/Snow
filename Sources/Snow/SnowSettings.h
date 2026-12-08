#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface SnowSettings : NSObject
+ (CGFloat)intensity;                 // 0.25 ... 2.0
+ (CGFloat)windStrength;              // 0.0 ... 2.0
+ (BOOL)isSnowmanEnabled;
+ (BOOL)isAccumulationEnabled;
+ (void)setIntensity:(CGFloat)value;
+ (void)setWindStrength:(CGFloat)value;
+ (void)setSnowmanEnabled:(BOOL)enabled;
+ (void)setAccumulationEnabled:(BOOL)enabled;
@end

NS_ASSUME_NONNULL_END
