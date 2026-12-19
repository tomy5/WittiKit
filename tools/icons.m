#import <Cocoa/Cocoa.h>

// Simplify the artwork for the 18 pt monochrome status item.
static void drawMenuIcon(CGContextRef ctx) {
    CGContextSetFillColorWithColor(ctx,NSColor.blackColor.CGColor);
    CGContextSetStrokeColorWithColor(ctx,NSColor.blackColor.CGColor);
    CGContextSetLineWidth(ctx,7);
    CGContextSetLineCap(ctx,kCGLineCapRound);
    CGContextMoveToPoint(ctx,24,27);
    CGContextAddLineToPoint(ctx,79,92);
    CGContextStrokePath(ctx);

    CGContextMoveToPoint(ctx,1,15);
    CGContextAddLineToPoint(ctx,9,19);
    CGContextAddLineToPoint(ctx,6,7);
    CGContextAddLineToPoint(ctx,16,12);
    CGContextAddLineToPoint(ctx,15,1);
    CGContextAddCurveToPoint(ctx,28,7,32,16,30,24);
    CGContextAddLineToPoint(ctx,20,32);
    CGContextAddQuadCurveToPoint(ctx,5,29,1,15);
    CGContextFillPath(ctx);

    CGContextSetLineJoin(ctx,kCGLineJoinRound);
    CGContextSetLineWidth(ctx,9);
    CGContextMoveToPoint(ctx,23,56);
    CGContextAddCurveToPoint(ctx,35,33,45,-16,73,23);
    CGContextAddCurveToPoint(ctx,58,13,61,32,73,53);
    CGContextAddCurveToPoint(ctx,106,43,104,70,58,76);
    CGContextAddCurveToPoint(ctx,12,83,-21,67,23,56);
    CGContextClosePath(ctx);
    CGPathRef hat = CGContextCopyPath(ctx);
    CGContextSetBlendMode(ctx,kCGBlendModeClear);
    CGContextStrokePath(ctx);
    CGContextSetBlendMode(ctx,kCGBlendModeNormal);
    CGContextAddPath(ctx,hat);
    CGPathRelease(hat);
    CGContextFillPath(ctx);

    CGContextSetBlendMode(ctx,kCGBlendModeClear);
    CGContextMoveToPoint(ctx,26,48);
    CGContextAddQuadCurveToPoint(ctx,43,51,69,44);
    CGContextAddLineToPoint(ctx,74,52);
    CGContextAddQuadCurveToPoint(ctx,44,60,22,56);
    CGContextFillPath(ctx);
    CGContextSetLineWidth(ctx,16);
    CGContextMoveToPoint(ctx,28,96);
    CGContextAddLineToPoint(ctx,96,21);
    CGContextStrokePath(ctx);
    CGContextSetBlendMode(ctx,kCGBlendModeNormal);
    CGContextMoveToPoint(ctx,24,93);
    CGContextAddLineToPoint(ctx,98,18);
    CGContextAddLineToPoint(ctx,32,99);
    CGContextAddQuadCurveToPoint(ctx,21,101,24,93);
    CGContextFillPath(ctx);
}

// The README PNG is also the source of every resolution in the app icon.
static void render(int size, NSImage *image, NSString *file) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
        pixelsWide:size pixelsHigh:size bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES
        isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    if (image) {
        NSGraphicsContext.currentContext.imageInterpolation = NSImageInterpolationHigh;
        [image drawInRect:NSMakeRect(0,0,size,size)];
    } else {
        CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
        CGContextTranslateCTM(ctx,0,size);
        CGContextScaleCTM(ctx,size/100.,-size/100.);
        drawMenuIcon(ctx);
    }
    [NSGraphicsContext restoreGraphicsState];
    if (![[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:file atomically:YES]) exit(1);
}
int main(void) {
    @autoreleasepool {
        NSImage *image = [[NSImage alloc] initWithContentsOfFile:@"docs/icon.png"];
        if (!image.valid) { NSLog(@"Cannot load docs/icon.png"); return 1; }
        for (int scale=1;scale<=2;scale++) {
            NSString *suffix = scale == 1 ? @"" : @"@2x";
            render(18*scale,nil,[NSString stringWithFormat:@"build/WittiKit.app/Contents/Resources/Witch%@.png",suffix]);
            for (NSNumber *n in @[@16,@32,@128,@256,@512])
                render(n.intValue*scale,image,[NSString stringWithFormat:@"build/WittiKit.iconset/icon_%@x%@%@.png",n,n,suffix]);
        }
    }
}
