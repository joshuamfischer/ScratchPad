#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

/// Generates a standalone physical 3x5 index card macOS app icon on a transparent canvas
/// (no surrounding blue box), with subtle stacked depth, coral-red header rule, powder-blue
/// ruled lines, dog-eared top-right corner, and archival tag pills.
static NSData *renderIconPNGData(NSInteger px) {
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx = CGBitmapContextCreate(NULL, (size_t)px, (size_t)px, 8, 0, cs, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGFloat scale = (CGFloat)px / 1024.0;
    CGContextScaleCTM(ctx, scale, scale);

    // Subtle tilted back card peeking out underneath for tactile depth
    CGContextSaveGState(ctx);
    CGColorRef backShadow = CGColorCreateGenericRGB(0, 0, 0, 0.22);
    CGContextSetShadowWithColor(ctx, CGSizeMake(0, -14 * scale), 26 * scale, backShadow);
    CGColorRelease(backShadow);
    CGContextTranslateCTM(ctx, 512, 504);
    CGContextRotateCTM(ctx, -0.068);
    CGRect backRect = CGRectMake(-418, -264, 836, 528);
    CGPathRef backPath = CGPathCreateWithRoundedRect(backRect, 48, 48, NULL);
    CGContextSetRGBFillColor(ctx, 0.935, 0.908, 0.842, 1.0);
    CGContextAddPath(ctx, backPath);
    CGContextFillPath(ctx);
    CGContextSetRGBStrokeColor(ctx, 0.75, 0.70, 0.61, 0.55);
    CGContextSetLineWidth(ctx, 5);
    CGContextAddPath(ctx, backPath);
    CGContextStrokePath(ctx);
    CGPathRelease(backPath);
    CGContextRestoreGState(ctx);

    // Front 3x5 index card (generous proportion on transparent Dock canvas)
    CGRect cardRect = CGRectMake(94, 248, 836, 536);
    CGPathRef cardPath = CGPathCreateWithRoundedRect(cardRect, 48, 48, NULL);

    CGContextSaveGState(ctx);
    CGColorRef shadowColor = CGColorCreateGenericRGB(0, 0, 0, 0.30);
    CGContextSetShadowWithColor(ctx, CGSizeMake(0, -20 * scale), 38 * scale, shadowColor);
    CGColorRelease(shadowColor);
    CGContextSetRGBFillColor(ctx, 0.998, 0.991, 0.964, 1.0);
    CGContextAddPath(ctx, cardPath);
    CGContextFillPath(ctx);
    CGContextRestoreGState(ctx);

    // Clipped interior paper gradient + rules + dog-eared corner + pastel pills
    CGContextSaveGState(ctx);
    CGContextAddPath(ctx, cardPath);
    CGContextClip(ctx);

    CGFloat paperComps[] = {
        0.999, 0.994, 0.972, 1.0,
        0.980, 0.968, 0.928, 1.0
    };
    CGFloat locs[] = {0.0, 1.0};
    CGGradientRef paperGrad = CGGradientCreateWithColorComponents(cs, paperComps, locs, 2);
    CGContextDrawLinearGradient(ctx, paperGrad, CGPointMake(512, CGRectGetMaxY(cardRect)), CGPointMake(512, CGRectGetMinY(cardRect)), 0);
    CGGradientRelease(paperGrad);

    // Classic coral-red header rule + subtle double line
    CGFloat redY = 656;
    CGContextSetRGBStrokeColor(ctx, 0.87, 0.44, 0.43, 0.85);
    CGContextSetLineWidth(ctx, 8.5);
    CGContextMoveToPoint(ctx, CGRectGetMinX(cardRect), redY);
    CGContextAddLineToPoint(ctx, CGRectGetMaxX(cardRect), redY);
    CGContextStrokePath(ctx);

    CGContextSetRGBStrokeColor(ctx, 0.87, 0.44, 0.43, 0.30);
    CGContextSetLineWidth(ctx, 3.5);
    CGContextMoveToPoint(ctx, CGRectGetMinX(cardRect), redY - 14);
    CGContextAddLineToPoint(ctx, CGRectGetMaxX(cardRect), redY - 14);
    CGContextStrokePath(ctx);

    // Powder-blue horizontal ruled lines
    CGContextSetRGBStrokeColor(ctx, 0.49, 0.70, 0.89, 0.56);
    CGContextSetLineWidth(ctx, 5.0);
    for (int i = 1; i <= 4; i++) {
        CGFloat y = redY - i * 82;
        CGContextMoveToPoint(ctx, CGRectGetMinX(cardRect), y);
        CGContextAddLineToPoint(ctx, CGRectGetMaxX(cardRect), y);
        CGContextStrokePath(ctx);
    }

    // Peeled top-right corner
    CGFloat fold = 136;
    CGContextSetRGBFillColor(ctx, 0.24, 0.39, 0.58, 0.28);
    CGContextMoveToPoint(ctx, CGRectGetMaxX(cardRect) - fold, CGRectGetMaxY(cardRect));
    CGContextAddLineToPoint(ctx, CGRectGetMaxX(cardRect), CGRectGetMaxY(cardRect));
    CGContextAddLineToPoint(ctx, CGRectGetMaxX(cardRect), CGRectGetMaxY(cardRect) - fold);
    CGContextClosePath(ctx);
    CGContextFillPath(ctx);

    CGContextSaveGState(ctx);
    CGColorRef foldShadow = CGColorCreateGenericRGB(0, 0, 0, 0.22);
    CGContextSetShadowWithColor(ctx, CGSizeMake(-8 * scale, -8 * scale), 14 * scale, foldShadow);
    CGColorRelease(foldShadow);
    CGContextSetRGBFillColor(ctx, 0.95, 0.92, 0.84, 1.0);
    CGContextMoveToPoint(ctx, CGRectGetMaxX(cardRect) - fold, CGRectGetMaxY(cardRect));
    CGContextAddLineToPoint(ctx, CGRectGetMaxX(cardRect), CGRectGetMaxY(cardRect) - fold);
    CGContextAddLineToPoint(ctx, CGRectGetMaxX(cardRect) - fold, CGRectGetMaxY(cardRect) - fold);
    CGContextClosePath(ctx);
    CGContextFillPath(ctx);
    CGContextRestoreGState(ctx);

    // Subtle archival tag pills on bottom-left
    CGPathRef pill1 = CGPathCreateWithRoundedRect(CGRectMake(156, 294, 162, 52), 26, 26, NULL);
    CGContextSetRGBFillColor(ctx, 0.84, 0.91, 0.98, 1.0);
    CGContextAddPath(ctx, pill1);
    CGContextFillPath(ctx);
    CGPathRelease(pill1);

    CGPathRef pill2 = CGPathCreateWithRoundedRect(CGRectMake(340, 294, 138, 52), 26, 26, NULL);
    CGContextSetRGBFillColor(ctx, 0.86, 0.95, 0.88, 1.0);
    CGContextAddPath(ctx, pill2);
    CGContextFillPath(ctx);
    CGPathRelease(pill2);

    CGContextRestoreGState(ctx);

    // Crisp outer cardstock edge
    CGContextSetRGBStrokeColor(ctx, 0.74, 0.69, 0.60, 0.75);
    CGContextSetLineWidth(ctx, 6.0);
    CGContextAddPath(ctx, cardPath);
    CGContextStrokePath(ctx);
    CGPathRelease(cardPath);

    CGImageRef cgImg = CGBitmapContextCreateImage(ctx);
    NSMutableData *pngData = [NSMutableData data];
    CGImageDestinationRef dest = CGImageDestinationCreateWithData((__bridge CFMutableDataRef)pngData, (__bridge CFStringRef)UTTypePNG.identifier, 1, NULL);
    CGImageDestinationAddImage(dest, cgImg, NULL);
    CGImageDestinationFinalize(dest);

    CFRelease(dest);
    CGImageRelease(cgImg);
    CGContextRelease(ctx);
    CGColorSpaceRelease(cs);
    return pngData;
}

static void appendChunk(NSMutableData *icns, const char *fourcc, NSData *png) {
    uint32_t len = CFSwapInt32HostToBig((uint32_t)(8 + png.length));
    [icns appendBytes:fourcc length:4];
    [icns appendBytes:&len length:4];
    [icns appendData:png];
}

int main(int argc, const char * argv[]) {
    @autoreleasepool {
        NSString *outPath = (argc > 1) ? [NSString stringWithUTF8String:argv[1]] : @"AppIcon.icns";
        NSMutableData *body = [NSMutableData data];
        appendChunk(body, "icp4", renderIconPNGData(16));
        appendChunk(body, "ic11", renderIconPNGData(32));
        appendChunk(body, "icp5", renderIconPNGData(32));
        appendChunk(body, "ic12", renderIconPNGData(64));
        appendChunk(body, "ic07", renderIconPNGData(128));
        appendChunk(body, "ic13", renderIconPNGData(256));
        appendChunk(body, "ic08", renderIconPNGData(256));
        appendChunk(body, "ic14", renderIconPNGData(512));
        appendChunk(body, "ic09", renderIconPNGData(512));
        appendChunk(body, "ic10", renderIconPNGData(1024));

        NSMutableData *icns = [NSMutableData data];
        uint32_t totalLen = CFSwapInt32HostToBig((uint32_t)(8 + body.length));
        [icns appendBytes:"icns" length:4];
        [icns appendBytes:&totalLen length:4];
        [icns appendData:body];
        [icns writeToFile:outPath atomically:YES];
    }
    return 0;
}
