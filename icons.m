#import <Cocoa/Cocoa.h>

// Draw the crossed broom and wand behind the hat in a 100-unit square.
static void witch(BOOL menu) {
    NSColor *ink = menu ? NSColor.blackColor : NSColor.whiteColor;
    NSColor *gold = menu ? ink : [NSColor colorWithSRGBRed:1 green:.81 blue:.28 alpha:1];
    [ink setStroke];
    NSBezierPath *sticks = [NSBezierPath bezierPath];
    sticks.lineWidth = 7;
    sticks.lineCapStyle = NSLineCapStyleRound;
    [sticks moveToPoint:NSMakePoint(9,10)];
    [sticks lineToPoint:NSMakePoint(79,79)];
    [sticks moveToPoint:NSMakePoint(10,94)];
    [sticks lineToPoint:NSMakePoint(84,16)];
    [sticks stroke];

    NSBezierPath *p = [NSBezierPath bezierPath];
    #define M(x,y) [p moveToPoint:NSMakePoint(x,y)]
    #define L(x,y) [p lineToPoint:NSMakePoint(x,y)]
    #define C(a,b,c,d,x,y) [p curveToPoint:NSMakePoint(x,y) controlPoint1:NSMakePoint(a,b) controlPoint2:NSMakePoint(c,d)]
    M(84,0); L(89,10); L(100,12); L(92,20); L(94,32);
    L(84,26); L(73,32); L(75,20); L(67,12); L(79,10);
    [p closePath];
    M(70,81); C(68,71,79,65,86,72);
    C(92,78,92,85,100,88); L(90,95); L(83,88); L(86,97);
    C(78,100,72,91,70,81); [p closePath];
    [gold setFill]; [p fill];

    p = [NSBezierPath bezierPath];
    M(22,56); C(32,42,31,13,49,9);
    C(56,7,65,15,66,25); L(54,21);
    C(53,32,65,45,75,53);
    C(103,49,105,62,78,67);
    C(59,71,22,73,7,66);
    C(-2,62,8,57,22,56); [p closePath];
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    CGContextSaveGState(ctx);
    CGContextSetBlendMode(ctx,kCGBlendModeClear);
    p.lineWidth = 9;
    p.lineJoinStyle = NSLineJoinStyleRound;
    if (menu) [p stroke];
    CGContextRestoreGState(ctx);
    [ink setFill]; [p fill];

    p = [NSBezierPath bezierPath];
    M(27,48); C(37,51,57,51,68,46);
    L(74,53); C(60,59,36,59,22,56); [p closePath];
    CGContextSaveGState(ctx);
    if (menu) CGContextSetBlendMode(ctx,kCGBlendModeClear);
    [gold setFill]; [p fill];
    CGContextRestoreGState(ctx);
    #undef M
    #undef L
    #undef C
}

static void render(int size, BOOL menu, NSString *file) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
        pixelsWide:size pixelsHigh:size bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES
        isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    CGContextTranslateCTM(ctx,0,size);
    CGContextScaleCTM(ctx,size/100.,-size/100.);
    if (menu) {
        [NSColor.blackColor setFill];
    } else {
        NSBezierPath *tile = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(9,9,82,82) xRadius:19 yRadius:19];
        NSGradient *blue = [[NSGradient alloc] initWithStartingColor:[NSColor colorWithSRGBRed:.55 green:.32 blue:.93 alpha:1]
            endingColor:[NSColor colorWithSRGBRed:.13 green:.06 blue:.35 alpha:1]];
        [blue drawInBezierPath:tile angle:70];
        CGContextTranslateCTM(ctx,17,17);
        CGContextScaleCTM(ctx,.66,.66);
        [NSColor.whiteColor setFill];
    }
    witch(menu);
    [NSGraphicsContext restoreGraphicsState];
    if (![[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:file atomically:YES]) exit(1);
}
int main(void) {
    @autoreleasepool {
        for (int scale=1;scale<=2;scale++) {
            NSString *suffix = scale == 1 ? @"" : @"@2x";
            render(18*scale,YES,[NSString stringWithFormat:@"build/WitchKit.app/Contents/Resources/Witch%@.png",suffix]);
            for (NSNumber *n in @[@16,@32,@128,@256,@512])
                render(n.intValue*scale,NO,[NSString stringWithFormat:@"build/WitchKit.iconset/icon_%@x%@%@.png",n,n,suffix]);
        }
    }
}
