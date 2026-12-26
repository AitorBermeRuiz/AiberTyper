// Temporary: a virtual Retina display, made the main one, for as long as this runs.
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
@interface CGVirtualDisplayDescriptor : NSObject
@property(retain) dispatch_queue_t queue;
@property(retain) NSString *name;
@property unsigned int maxPixelsWide, maxPixelsHigh, productID, vendorID, serialNum;
@property CGSize sizeInMillimeters;
@end
@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(unsigned int)w height:(unsigned int)h refreshRate:(double)r;
@end
@interface CGVirtualDisplaySettings : NSObject
@property unsigned int hiDPI;
@property(retain) NSArray *modes;
@end
@interface CGVirtualDisplay : NSObject
@property(readonly) unsigned int displayID;
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)d;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)s;
@end
int main(void) {
  setvbuf(stdout, NULL, _IONBF, 0);
  CGVirtualDisplayDescriptor *d = [NSClassFromString(@"CGVirtualDisplayDescriptor") new];
  d.queue = dispatch_queue_create("lab", NULL); d.name = @"Lab"; d.maxPixelsWide = 2560; d.maxPixelsHigh = 1600;
  d.productID = 0x1234; d.vendorID = 0x3456; d.serialNum = 1; d.sizeInMillimeters = CGSizeMake(290, 180);
  CGVirtualDisplay *v = [[NSClassFromString(@"CGVirtualDisplay") alloc] initWithDescriptor:d];
  CGVirtualDisplaySettings *s = [NSClassFromString(@"CGVirtualDisplaySettings") new];
  s.hiDPI = 1;
  s.modes = @[[[NSClassFromString(@"CGVirtualDisplayMode") alloc] initWithWidth:1280 height:800 refreshRate:60]];
  BOOL ok = [v applySettings:s];
  printf("LAB virtual %p id %u applied %d\n", v, v.displayID, ok);
  sleep(3);
  CGDirectDisplayID old = CGMainDisplayID();
  CGDisplayConfigRef c;
  CGBeginDisplayConfiguration(&c);
  CGConfigureDisplayOrigin(c, v.displayID, 0, 0);
  CGConfigureDisplayOrigin(c, old, 1280, 0);
  CGError e = CGCompleteDisplayConfiguration(c, kCGConfigureForSession);
  sleep(2);
  CGWarpMouseCursorPosition(CGPointMake(600, 400));
  CGDisplayModeRef m = CGDisplayCopyDisplayMode(v.displayID);
  printf("LAB main %u (was %u) error %d mode %zux%zu pixels %zu\n", CGMainDisplayID(), old, e, CGDisplayModeGetWidth(m), CGDisplayModeGetHeight(m), CGDisplayModeGetPixelWidth(m));
  [[NSRunLoop mainRunLoop] run]; while (1) sleep(60);
}
