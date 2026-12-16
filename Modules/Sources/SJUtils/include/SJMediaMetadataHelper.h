#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface SJMediaMetadataHelper : NSObject

/// The file's biggest embedded image, downsampled to `maxPixelSize` on its longest side if it's larger.
+ (UIImage * _Nullable)embeddedImageForFileAtPath:(NSString * _Nonnull)path maxPixelSize:(NSInteger)maxPixelSize;
+(BOOL)isValidEmbeddedImage:(NSData *_Nullable)data;
@end
