// Include the pinned implementation so its private NSView can draw without
// installing it in a window. Only captions and separators are drawn here.
#import "native/math/font.m"

static NSBitmapImageRep *bitmap;
static MoxiMathLayer *offscreen;
static CGFloat captionY;

static void caption(NSString *text, CGFloat x, CGFloat y, BOOL centered) {
    NSDictionary *style = @{
        NSFontAttributeName: [NSFont systemFontOfSize:14 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:0.29 alpha:1]
    };
    NSSize size = [text sizeWithAttributes:style];
    [text drawAtPoint:NSMakePoint(x - (centered ? size.width / 2 : 0), y - size.height / 2)
        withAttributes:style];
}

void sheet_begin(int32_t width, int32_t height, float header) {
    captionY = header / 2;
    bitmap = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
        pixelsWide:width pixelsHigh:height bitsPerSample:8 samplesPerPixel:4
        hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
        bytesPerRow:0 bitsPerPixel:0];
    NSGraphicsContext *context = [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:
        [NSGraphicsContext graphicsContextWithCGContext:context.CGContext flipped:YES]];
    CGContextTranslateCTM(context.CGContext, 0, height);
    CGContextScaleCTM(context.CGContext, 1, -1);
    [NSColor.whiteColor setFill];
    NSRectFill(NSMakeRect(0, 0, width, height));
    offscreen = [[MoxiMathLayer alloc] initWithFrame:NSMakeRect(0, 0, width, height)];
    caption(@"Moxi  /  STIX Two Math", 20, captionY, NO);
}

void sheet_label(const char *label, float y, float h) {
    [[NSColor colorWithWhite:0.88 alpha:1] setFill];
    NSRectFill(NSMakeRect(18, y - 1, offscreen.bounds.size.width - 36, 1));
    caption([NSString stringWithUTF8String:label], 20, y + h / 2, NO);
}

int32_t sheet_draw(float x, float w, int32_t size) {
    if (size) caption([NSString stringWithFormat:@"%d pt", size], x + w / 2, captionY, YES);
    [offscreen drawRect:offscreen.bounds];
    return (int32_t)commands.count;
}

int32_t sheet_save(void) {
    [NSGraphicsContext restoreGraphicsState];
    NSData *png = [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    return [png writeToFile:@"sheet.png" atomically:YES];
}
