#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>

static const CGFloat stripWidth = 364, stripHeight = 16;
static const CGFloat detailWidth = 216, detailHeight = 118;

typedef NS_ENUM(NSInteger, Metric) { MetricNone, MetricCache, MetricContext };

static CGFloat cacheStart(CGFloat width) { return round((width-48)*.5); }
static CGFloat contextStart(CGFloat width) { return width-52; }

static NSString *amount(id number) {
    if (![number isKindOfClass:NSNumber.class]) return @"–";
    double value = [number doubleValue];
    for (NSString *unit in @[@"", @"K", @"M", @"B"]) {
        if (value < 999.95 || [unit isEqual:@"B"]) {
            return [NSString stringWithFormat:unit.length ? @"%.1f%@" : @"%.0f%@", value, unit];
        }
        value /= 1000;
    }
    return @"–";
}

static NSString *percent(id number) {
    return [number isKindOfClass:NSNumber.class] ? [NSString stringWithFormat:@"%.0f%%", [number doubleValue]] : @"–";
}

@interface Strip : NSView
@property(copy) NSDictionary *values;
@property(copy) void (^moved)(void);
@property BOOL dragging;
@end

@implementation Strip
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (void)mouseDown:(NSEvent *)event {
    self.dragging = YES;
    [self.window performWindowDragWithEvent:event];
    self.dragging = NO;
    if (self.moved) self.moved();
}
- (void)drawRect:(NSRect)dirty {
    NSBezierPath *back = [NSBezierPath bezierPathWithRoundedRect:self.bounds xRadius:4 yRadius:4];
    [[NSColor colorWithWhite:.10 alpha:.94] setFill];
    [back fill];
    NSColor *ink = [NSColor colorWithSRGBRed:.75 green:.77 blue:.80 alpha:1];
    NSDictionary *attributes = @{NSFontAttributeName:[NSFont monospacedDigitSystemFontOfSize:10.5 weight:NSFontWeightRegular], NSForegroundColorAttributeName:ink};
    NSDictionary *data = self.values;
    if (!data || data[@"error"]) {
        NSString *message = data[@"error"] ?: @"正在读取本地会话…";
        NSSize size = [message sizeWithAttributes:attributes];
        [message drawAtPoint:NSMakePoint(round((NSWidth(self.bounds)-size.width)/2),round((stripHeight-size.height)/2)) withAttributes:attributes];
        return;
    }
    NSString *speed = [data[@"output_per_second"] isKindOfClass:NSNumber.class] ? [NSString stringWithFormat:@"≈%.0f", [data[@"output_per_second"] doubleValue]] : @"–";
    NSString *first = [NSString stringWithFormat:@"%@轮 %@步 · %@ tok/s",data[@"turns"],data[@"steps"],speed];
    NSString *second = [NSString stringWithFormat:@"%@ tok · 缓存命中 %@",amount(data[@"tokens"]),percent(data[@"cache_percent"])];
    CGFloat width = self.bounds.size.width;
    CGFloat split = cacheStart(width);
    NSArray *labels = @[first,second];
    for (NSInteger index=0; index<2; index++) {
        CGFloat start = index ? split+2 : 8;
        CGFloat end = index ? width-56 : split-5;
        NSImage *symbol = [NSImage imageWithSystemSymbolName:index ? @"cylinder" : @"speedometer" accessibilityDescription:nil];
        NSRect icon = NSMakeRect(start,2.5,11,11);
        [NSGraphicsContext saveGraphicsState];
        [NSAppearance.currentDrawingAppearance performAsCurrentDrawingAppearance:^{
            NSImage *image = [NSImage imageWithSize:icon.size flipped:NO drawingHandler:^BOOL(NSRect area) {
                [symbol drawInRect:area];
                [((!index && [data[@"running"] boolValue]) ? [NSColor colorWithSRGBRed:.49 green:.84 blue:.70 alpha:1] : ink) setFill];
                NSRectFillUsingOperation(area,NSCompositingOperationSourceIn);
                return YES;
            }];
            [image drawInRect:icon];
        }];
        [NSGraphicsContext restoreGraphicsState];
        NSString *text = labels[index];
        CGFloat available = end-start-15;
        CGFloat scale = MIN(1,available/[text sizeWithAttributes:attributes].width);
        [NSGraphicsContext saveGraphicsState];
        NSAffineTransform *transform = NSAffineTransform.transform;
        [transform translateXBy:start+15 yBy:round((stripHeight-[text sizeWithAttributes:attributes].height)/2)];
        [transform scaleXBy:scale yBy:1];
        [transform concat];
        [text drawAtPoint:NSZeroPoint withAttributes:attributes];
        [NSGraphicsContext restoreGraphicsState];
    }
    NSPoint center = NSMakePoint(width-43,stripHeight/2);
    NSBezierPath *ring = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(center.x-4.5,center.y-4.5,9,9)];
    ring.lineWidth = 1.6;
    [[NSColor colorWithWhite:1 alpha:.19] setStroke];
    [ring stroke];
    id context = data[@"context_percent"];
    if ([context isKindOfClass:NSNumber.class]) {
        CGFloat fraction = MIN(1,MAX(0,[context doubleValue]/100));
        NSBezierPath *arc = NSBezierPath.bezierPath;
        arc.lineWidth = ring.lineWidth;
        arc.lineCapStyle = NSLineCapStyleRound;
        [arc appendBezierPathWithArcWithCenter:center radius:4.5 startAngle:90 endAngle:90-360*fraction clockwise:YES];
        [(fraction >= .9 ? NSColor.systemOrangeColor : ink) setStroke];
        [arc stroke];
    }
    NSString *label = percent(context);
    [label drawAtPoint:NSMakePoint(width-34,round((stripHeight-[label sizeWithAttributes:attributes].height)/2)) withAttributes:attributes];
}
@end

@interface MetricDetail : NSView
@property Metric metric;
@property(copy) NSDictionary *values;
@end

@implementation MetricDetail
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)dirty {
    BOOL context = self.metric == MetricContext;
    NSNumber *used = self.values[context ? @"context_used" : @"cached_input_tokens"];
    NSNumber *total = self.values[context ? @"context_capacity" : @"input_tokens"];
    BOOL valid = [total isKindOfClass:NSNumber.class] && total.longLongValue > 0 && [used isKindOfClass:NSNumber.class];
    CGFloat fraction = valid ? used.doubleValue / total.doubleValue : 0;
    NSColor *accent = context && fraction >= .9 ? NSColor.systemOrangeColor :
        [NSColor colorWithSRGBRed:.49 green:.84 blue:.70 alpha:1];
    NSBezierPath *background = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds,.5,.5) xRadius:8 yRadius:8];
    [[NSColor colorWithWhite:.12 alpha:.99] setFill];
    [background fill];
    [[NSColor colorWithWhite:1 alpha:.16] setStroke];
    [background stroke];
    NSDictionary *heading = @{NSFontAttributeName:[NSFont systemFontOfSize:12 weight:NSFontWeightSemibold],
                              NSForegroundColorAttributeName:NSColor.whiteColor};
    NSDictionary *caption = @{NSFontAttributeName:[NSFont systemFontOfSize:11],
                              NSForegroundColorAttributeName:[NSColor colorWithWhite:.74 alpha:1]};
    [(context ? @"上下文占用（估算）" : @"会话缓存命中率") drawAtPoint:NSMakePoint(12,10) withAttributes:heading];
    if (!valid) {
        [@"等待 Token 统计…" drawAtPoint:NSMakePoint(12,48) withAttributes:caption];
        return;
    }
    NSString *rate = [NSString stringWithFormat:@"%.1f%%",100*fraction];
    [accent setFill];
    [rate drawAtPoint:NSMakePoint(detailWidth-12-[rate sizeWithAttributes:heading].width,10)
       withAttributes:@{NSFontAttributeName:heading[NSFontAttributeName],NSForegroundColorAttributeName:accent}];
    NSRect track = NSMakeRect(12,34,detailWidth-24,3);
    [[NSColor colorWithWhite:1 alpha:.13] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:track xRadius:1.5 yRadius:1.5] fill];
    track.size.width *= MIN(1,MAX(0,fraction));
    [accent setFill];
    [[NSBezierPath bezierPathWithRoundedRect:track xRadius:1.5 yRadius:1.5] fill];
    NSArray *labels = context ? @[@"已用",@"剩余",@"窗口容量"] : @[@"已命中",@"未命中",@"累计输入"];
    NSArray *numbers = @[used,@(MAX(0,total.longLongValue-used.longLongValue)),total];
    NSDictionary *digits = @{NSFontAttributeName:[NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightMedium],
                             NSForegroundColorAttributeName:[NSColor colorWithWhite:.93 alpha:1]};
    for (NSInteger row=0; row<3; row++) {
        NSString *count = [NSNumberFormatter localizedStringFromNumber:numbers[row] numberStyle:NSNumberFormatterDecimalStyle];
        NSString *value = [count stringByAppendingString:@" tok"];
        CGFloat top = 47 + row*21;
        [labels[row] drawAtPoint:NSMakePoint(12,top) withAttributes:caption];
        [value drawAtPoint:NSMakePoint(detailWidth-12-[value sizeWithAttributes:digits].width,top) withAttributes:digits];
    }
}
@end

static NSRect codexFrame(void) {
    NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (![@[@"com.openai.codex",@"com.openai.chat"] containsObject:front.bundleIdentifier]) return NSZeroRect;
    NSArray *windows = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly|kCGWindowListExcludeDesktopElements,kCGNullWindowID));
    for (NSDictionary *window in windows) {
        if ([window[@"kCGWindowOwnerPID"] intValue] != front.processIdentifier || [window[@"kCGWindowLayer"] intValue] != 0) continue;
        CGRect frame;
        if (!CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)window[@"kCGWindowBounds"], &frame)) continue;
        if (frame.size.width < 395 || frame.size.height < 235) continue;
        frame.origin.y = NSMaxY(NSScreen.screens.firstObject.frame) - NSMaxY(frame);
        return frame;
    }
    return NSZeroRect;
}

static id attribute(AXUIElementRef element, CFStringRef name) {
    CFTypeRef value = NULL;
    AXUIElementCopyAttributeValue(element,name,&value);
    return CFBridgingRelease(value);
}

static CGFloat composerCenter(AXUIElementRef element, CGRect band, NSInteger depth, NSInteger *remaining) {
    if (!element || depth > 32 || --*remaining < 0) return NAN;
    CGPoint point;
    CGSize size;
    id position = attribute(element,kAXPositionAttribute);
    id dimensions = attribute(element,kAXSizeAttribute);
    if (position && dimensions && AXValueGetValue((__bridge AXValueRef)position,kAXValueCGPointType,&point) &&
        AXValueGetValue((__bridge AXValueRef)dimensions,kAXValueCGSizeType,&size)) {
        CGRect rect = (CGRect){point,size};
        if (!CGRectIntersectsRect(rect,band)) return NAN;
        if (size.width > 200 && [attribute(element,kAXRoleAttribute) isEqual:@"AXTextArea"]) return CGRectGetMidX(rect);
    }
    for (id child in [attribute(element,kAXChildrenAttribute) reverseObjectEnumerator]) {
        CGFloat center = composerCenter((__bridge AXUIElementRef)child,band,depth+1,remaining);
        if (isfinite(center)) return center;
        if (*remaining <= 0) break;
    }
    return NAN;
}

@interface Pulse : NSObject <NSApplicationDelegate>
@property(strong) NSPanel *panel;
@property(strong) Strip *strip;
@property(strong) NSPanel *tooltip;
@property(strong) MetricDetail *detail;
@property NSTimeInterval hoverStart;
@property(strong) NSStatusItem *status;
@property(strong) NSMenuItem *toggle;
@property(strong) NSMenuItem *summary;
@property(strong) NSTask *worker;
@property BOOL hidden;
@property NSRect host;
@property pid_t hostPID;
@property CGFloat inset;
@property BOOL measuring;
@property NSTimeInterval nextMeasurement;
@end

@implementation Pulse
- (void)updateHover {
    NSPoint pointer = NSEvent.mouseLocation;
    NSRect frame = self.panel.frame;
    Metric metric = MetricNone;
    if (self.panel.visible && !self.strip.dragging && !NSEvent.pressedMouseButtons &&
        !(NSEvent.modifierFlags & NSEventModifierFlagOption) && self.strip.values && !self.strip.values[@"error"] &&
        NSPointInRect(pointer,frame) && NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier == self.hostPID) {
        CGFloat local = pointer.x-NSMinX(frame);
        if (local >= contextStart(NSWidth(frame))) metric = MetricContext;
        else if (local >= cacheStart(NSWidth(frame))) metric = MetricCache;
    }
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (metric != self.detail.metric) {
        self.detail.metric = metric;
        self.detail.needsDisplay = YES;
        self.hoverStart = now;
    }
    if (metric == MetricNone) {
        if (self.tooltip.visible) [self.tooltip orderOut:nil];
        return;
    }
    if (!self.tooltip.visible && now-self.hoverStart < .18) return;
    if (self.detail.values != self.strip.values) {
        self.detail.values = self.strip.values;
        self.detail.needsDisplay = YES;
    }
    NSRect screen = self.panel.screen.visibleFrame;
    CGFloat anchor = metric == MetricContext ? NSMaxX(frame)-26 :
        NSMinX(frame)+(cacheStart(NSWidth(frame))+contextStart(NSWidth(frame)))/2;
    CGFloat left = MAX(NSMinX(screen)+6,MIN(anchor-detailWidth/2,NSMaxX(screen)-detailWidth-6));
    CGFloat bottom = NSMaxY(frame)+6;
    if (bottom+detailHeight > NSMaxY(screen)) bottom = NSMinY(frame)-detailHeight-6;
    NSPoint origin = NSMakePoint(round(left),bottom);
    if (!NSEqualPoints(self.tooltip.frame.origin,origin)) [self.tooltip setFrameOrigin:origin];
    if (!self.tooltip.visible) [self.tooltip orderFrontRegardless];
}
- (void)updateCenter {
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (self.measuring || now < self.nextMeasurement) return;
    self.nextMeasurement = now + 2;
    if (!AXIsProcessTrusted()) return;
    NSRect host = self.host;
    CGRect band = CGRectMake(NSMinX(host),NSMaxY(NSScreen.screens.firstObject.frame)-NSMinY(host)-112,NSWidth(host),62);
    pid_t pid = NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier;
    self.measuring = YES;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        AXUIElementRef app = AXUIElementCreateApplication(pid);
        AXUIElementSetMessagingTimeout(app,.15);
        id window = attribute(app,kAXFocusedWindowAttribute);
        NSInteger remaining = 120;
        CGFloat center = composerCenter((__bridge AXUIElementRef)window,band,0,&remaining);
        CFRelease(app);
        dispatch_async(dispatch_get_main_queue(), ^{
            self.measuring = NO;
            if (isfinite(center) && NSEqualRects(self.host,host)) self.inset = 2*(center-NSMidX(host));
        });
    });
}
- (void)place {
    if (self.strip.dragging) return;
    self.host = codexFrame();
    if (self.hidden || NSIsEmptyRect(self.host)) {
        if (self.tooltip.visible) [self.tooltip orderOut:nil];
        self.detail.metric = MetricNone;
        if (self.panel.visible) [self.panel orderOut:nil];
        return;
    }
    self.hostPID = NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier;
    [self updateCenter];
    self.panel.ignoresMouseEvents = !(NSEvent.modifierFlags & NSEventModifierFlagOption);
    CGFloat width = MIN(stripWidth,NSWidth(self.host)-20);
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    CGFloat inset = NSWidth(self.host) < 720 && !AXIsProcessTrusted() ? 0 : self.inset;
    CGFloat offset = [prefs doubleForKey:@"compactOffset"];
    CGFloat bottom = [prefs objectForKey:@"compactBottom"] ? [prefs doubleForKey:@"compactBottom"] : 2;
    CGFloat left = MAX(6,MIN(NSWidth(self.host)-width-6,(NSWidth(self.host)+inset-width)/2+offset));
    NSRect frame = NSMakeRect(round(NSMinX(self.host)+left),round(NSMinY(self.host)+MAX(2,MIN(NSHeight(self.host)-stripHeight-2,bottom))),width,stripHeight);
    if (!NSEqualRects(frame,self.panel.frame)) [self.panel setFrame:frame display:YES];
    if (!self.panel.visible) [self.panel orderFrontRegardless];
}
- (void)reset:(id)sender {
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"compactOffset"];
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"compactBottom"];
    [self show:YES];
}
- (void)show:(BOOL)visible {
    self.hidden = !visible;
    self.toggle.title = visible ? @"隐藏状态条" : @"显示状态条";
    [self place];
}
- (void)toggle:(id)sender { [self show:self.hidden]; }
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)visible { [self show:YES]; return YES; }
- (void)startWorker {
    NSTask *task = NSTask.new;
    self.worker = task;
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/python3"];
    task.arguments = @[@"-I", @"-B", [NSBundle.mainBundle pathForResource:@"pulse" ofType:@"py"], @"watch"];
    NSPipe *pipe = NSPipe.pipe;
    task.standardOutput = pipe;
    __weak Pulse *owner = self;
    NSMutableData *buffer = NSMutableData.data;
    pipe.fileHandleForReading.readabilityHandler = ^(NSFileHandle *handle) {
        NSData *chunk = handle.availableData;
        if (!chunk.length) { handle.readabilityHandler = nil; return; }
        [buffer appendData:chunk];
        NSData *newline = [@"\n" dataUsingEncoding:NSUTF8StringEncoding];
        while (buffer.length) {
            NSRange line = [buffer rangeOfData:newline options:0 range:NSMakeRange(0,buffer.length)];
            if (line.location == NSNotFound) break;
            NSDictionary *data = [NSJSONSerialization JSONObjectWithData:[buffer subdataWithRange:NSMakeRange(0,line.location)] options:0 error:nil];
            [buffer replaceBytesInRange:NSMakeRange(0,line.location+1) withBytes:NULL length:0];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (![data isKindOfClass:NSDictionary.class] || [owner.strip.values isEqual:data]) return;
                owner.strip.values = data;
                owner.strip.needsDisplay = YES;
                owner.summary.title = data[@"error"] ?: [NSString stringWithFormat:@"%@ · %@ · 上下文已用 %@",[data[@"source"] isEqual:@"latest"] ? @"最近活动" : @"所选对话", [data[@"running"] boolValue] ? @"执行中" : @"已停止", percent(data[@"context_percent"])];
            });
        }
    };
    task.terminationHandler = ^(NSTask *done) {
        dispatch_async(dispatch_get_main_queue(), ^{
            owner.strip.values = @{@"error":@"采集已停止，请退出后重新打开 Codex Pulse"};
            owner.strip.needsDisplay = YES;
        });
    };
    if (![task launchAndReturnError:NULL]) self.strip.values = @{@"error":@"无法启动本地采集器"};
}
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    self.inset = [NSUserDefaults.standardUserDefaults doubleForKey:@"sidebarInset"];
    NSRect bounds = NSMakeRect(0,0,stripWidth,stripHeight);
    self.panel = [[NSPanel alloc] initWithContentRect:bounds styleMask:NSWindowStyleMaskBorderless|NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
    self.panel.title = @"Codex Pulse";
    self.panel.opaque = NO;
    self.panel.backgroundColor = NSColor.clearColor;
    self.panel.hasShadow = NO;
    self.panel.ignoresMouseEvents = YES;
    self.panel.hidesOnDeactivate = NO;
    self.panel.level = NSFloatingWindowLevel;
    self.panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorIgnoresCycle;
    self.strip = [[Strip alloc] initWithFrame:bounds];
    self.panel.contentView = self.strip;
    NSRect detailBounds = NSMakeRect(0,0,detailWidth,detailHeight);
    self.tooltip = [[NSPanel alloc] initWithContentRect:detailBounds styleMask:self.panel.styleMask backing:NSBackingStoreBuffered defer:NO];
    self.tooltip.opaque = NO;
    self.tooltip.backgroundColor = NSColor.clearColor;
    self.tooltip.hidesOnDeactivate = NO;
    self.tooltip.ignoresMouseEvents = YES;
    self.tooltip.collectionBehavior = self.panel.collectionBehavior;
    self.tooltip.level = self.panel.level+1;
    self.tooltip.animationBehavior = NSWindowAnimationBehaviorNone;
    self.detail = [[MetricDetail alloc] initWithFrame:detailBounds];
    self.tooltip.contentView = self.detail;
    __weak Pulse *owner = self;
    self.strip.moved = ^{
        NSRect frame = owner.panel.frame;
        CGFloat inset = NSWidth(owner.host) < 720 && !AXIsProcessTrusted() ? 0 : owner.inset;
        [NSUserDefaults.standardUserDefaults setDouble:NSMidX(frame)-NSMidX(owner.host)-inset/2 forKey:@"compactOffset"];
        [NSUserDefaults.standardUserDefaults setDouble:NSMinY(frame)-NSMinY(owner.host) forKey:@"compactBottom"];
    };
    self.status = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    self.status.button.image = [NSImage imageWithSystemSymbolName:@"waveform.path.ecg" accessibilityDescription:@"Codex Pulse"];
    self.status.button.toolTip = @"Codex Pulse · 按住 Option 可拖动浮条";
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Codex Pulse"];
    self.summary = [menu addItemWithTitle:@"读取中…" action:nil keyEquivalent:@""];
    [menu addItem:NSMenuItem.separatorItem];
    self.toggle = [menu addItemWithTitle:@"隐藏状态条" action:@selector(toggle:) keyEquivalent:@""];
    self.toggle.target = self;
    [menu addItemWithTitle:@"恢复默认位置" action:@selector(reset:) keyEquivalent:@""].target = self;
    [menu addItemWithTitle:@"退出 Codex Pulse" action:@selector(terminate:) keyEquivalent:@"q"].target = NSApp;
    self.status.menu = menu;
    self.strip.menu = menu;
    [self startWorker];
    [self place];
    [NSTimer scheduledTimerWithTimeInterval:.075 repeats:YES block:^(NSTimer *timer) { [owner updateHover]; }];
    [NSTimer scheduledTimerWithTimeInterval:.5 repeats:YES block:^(NSTimer *timer) { [owner place]; }];
}
- (void)applicationWillTerminate:(NSNotification *)note { if (self.worker.running) [self.worker terminate]; }
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        if (argc == 3 && !strcmp(argv[1],"--preview")) {
            Strip *strip = [[Strip alloc] initWithFrame:NSMakeRect(0,0,stripWidth,stripHeight)];
            strip.values = [NSJSONSerialization JSONObjectWithData:NSFileHandle.fileHandleWithStandardInput.readDataToEndOfFile options:0 error:NULL];
            NSBitmapImageRep *image = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:stripWidth*2 pixelsHigh:stripHeight*2 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
            [NSGraphicsContext saveGraphicsState];
            NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:image];
            CGContextScaleCTM(NSGraphicsContext.currentContext.CGContext,2,2);
            [strip drawRect:strip.bounds];
            [NSGraphicsContext restoreGraphicsState];
            NSLog(@"Host visible: %@",NSStringFromRect(codexFrame()));
            return [[image representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:@(argv[2]) atomically:YES] ? 0 : 1;
        }
        Pulse *delegate = Pulse.new;
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
