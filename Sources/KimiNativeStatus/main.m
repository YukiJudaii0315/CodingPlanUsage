#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>

static NSString * const ApiBase = @"https://api.kimi.com/coding/v1";

@interface AppDelegate : NSObject <NSApplicationDelegate>
@property NSStatusItem *statusItem;
@property NSMenuItem *summaryItem;
@property NSMenuItem *showItem;
@property NSPanel *panel;
@property NSTextField *statusLabel;
@property NSTextField *weeklyLabel;
@property NSTextField *rateLabel;
@property NSTextField *footerLabel;
@property NSTextField *rateResetLabel;
@property NSProgressIndicator *weeklyProgress;
@property NSProgressIndicator *rateProgress;
@property NSMutableDictionary *latest;
@property NSTimer *refreshTimer;
@property NSTimer *animationTimer;
@property CGFloat phase;
@end

static NSString *configPath(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/kimi-desktop/daimon-share/daimon/config.json"];
}

static NSInteger clampPercent(double value) {
    if (value < 0) return 0;
    if (value > 100) return 100;
    return (NSInteger)value;
}

static NSString *formatResetTime(NSString *value) {
    if (![value isKindOfClass:[NSString class]] || value.length == 0) return @"--";

    NSISO8601DateFormatter *parser = [NSISO8601DateFormatter new];
    parser.formatOptions = NSISO8601DateFormatWithInternetDateTime | NSISO8601DateFormatWithFractionalSeconds;
    NSDate *date = [parser dateFromString:value];
    if (!date) {
        parser.formatOptions = NSISO8601DateFormatWithInternetDateTime;
        date = [parser dateFromString:value];
    }
    if (!date) return value.length > 16 ? [value substringToIndex:16] : value;

    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:8 * 3600];
    formatter.dateFormat = @"MM-dd HH:mm";
    return [formatter stringFromDate:date];
}

static NSImage *waterImage(NSInteger remaining, CGFloat phase, BOOL hasError) {
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(24, 24)];
    [image lockFocus];

    NSRect rect = NSMakeRect(2, 2, 20, 20);
    NSBezierPath *circle = [NSBezierPath bezierPathWithOvalInRect:rect];
    [[NSColor colorWithCalibratedRed:1.0 green:0.87 blue:0.93 alpha:1.0] setFill];
    [circle fill];

    if (hasError) {
        NSDictionary *attrs = @{
            NSFontAttributeName: [NSFont boldSystemFontOfSize:15],
            NSForegroundColorAttributeName: [NSColor colorWithCalibratedRed:0.84 green:0.20 blue:0.52 alpha:1.0]
        };
        [@"!" drawInRect:NSMakeRect(0, 3, 24, 18) withAttributes:attrs];
        [image unlockFocus];
        image.template = NO;
        return image;
    }

    [NSGraphicsContext saveGraphicsState];
    [circle addClip];

    CGFloat top = NSMinY(rect) + NSHeight(rect) * remaining / 100.0;
    NSBezierPath *water = [NSBezierPath bezierPath];
    [water moveToPoint:NSMakePoint(NSMinX(rect), NSMinY(rect))];
    [water lineToPoint:NSMakePoint(NSMinX(rect), top)];
    for (CGFloat x = NSMinX(rect); x <= NSMaxX(rect) + 1; x += 1) {
        CGFloat y = top + sin((x / 4.5) + phase) * 1.4;
        [water lineToPoint:NSMakePoint(x, y)];
    }
    [water lineToPoint:NSMakePoint(NSMaxX(rect), NSMinY(rect))];
    [water closePath];
    [[NSColor colorWithCalibratedRed:0.88 green:0.16 blue:0.46 alpha:1.0] setFill];
    [water fill];

    [[NSColor colorWithCalibratedWhite:1.0 alpha:0.35] setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(6, 14, 7, 4)] fill];
    [NSGraphicsContext restoreGraphicsState];

    [[NSColor colorWithCalibratedWhite:1.0 alpha:0.35] setStroke];
    NSBezierPath *inner = [NSBezierPath bezierPathWithOvalInRect:NSInsetRect(rect, 1.2, 1.2)];
    inner.lineWidth = 0.5;
    [inner stroke];

    [image unlockFocus];
    image.template = NO;
    return image;
}

@implementation AppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    self.latest = [@{@"weekly_remaining_pct": @100, @"weekly_pct": @0, @"rate_pct": @0, @"level": @"..."} mutableCopy];
    self.phase = 0;

    self.statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSSquareStatusItemLength];
    self.statusItem.button.image = waterImage(100, 0, NO);
    self.statusItem.button.imagePosition = NSImageOnly;
    self.statusItem.button.toolTip = @"Kimi Coding Plan";

    NSMenu *menu = [NSMenu new];
    self.summaryItem = [[NSMenuItem alloc] initWithTitle:@"Kimi Coding Plan" action:nil keyEquivalent:@""];
    self.summaryItem.enabled = NO;
    [menu addItem:self.summaryItem];
    [menu addItem:[NSMenuItem separatorItem]];

    self.showItem = [[NSMenuItem alloc] initWithTitle:@"显示详情" action:@selector(togglePanel:) keyEquivalent:@""];
    self.showItem.target = self;
    [menu addItem:self.showItem];

    NSMenuItem *refresh = [[NSMenuItem alloc] initWithTitle:@"刷新" action:@selector(refresh:) keyEquivalent:@""];
    refresh.target = self;
    [menu addItem:refresh];

    [menu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *quit = [[NSMenuItem alloc] initWithTitle:@"退出" action:@selector(quit:) keyEquivalent:@""];
    quit.target = self;
    [menu addItem:quit];
    self.statusItem.menu = menu;

    [self buildPanel];
    [self refresh:nil];
    self.refreshTimer = [NSTimer scheduledTimerWithTimeInterval:300 target:self selector:@selector(refresh:) userInfo:nil repeats:YES];
    self.animationTimer = [NSTimer scheduledTimerWithTimeInterval:0.14 target:self selector:@selector(animate:) userInfo:nil repeats:YES];
}

- (NSTextField *)labelWithFrame:(NSRect)frame text:(NSString *)text size:(CGFloat)size bold:(BOOL)bold {
    NSTextField *label = [[NSTextField alloc] initWithFrame:frame];
    label.stringValue = text;
    label.font = bold ? [NSFont boldSystemFontOfSize:size] : [NSFont systemFontOfSize:size];
    label.textColor = [NSColor colorWithCalibratedRed:0.35 green:0.24 blue:0.36 alpha:0.85];
    label.bezeled = NO;
    label.drawsBackground = NO;
    label.editable = NO;
    label.selectable = NO;
    return label;
}

- (void)buildPanel {
    self.panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 300, 220)
                                            styleMask:NSWindowStyleMaskBorderless
                                              backing:NSBackingStoreBuffered
                                                defer:NO];
    self.panel.opaque = NO;
    self.panel.backgroundColor = [NSColor clearColor];
    self.panel.hasShadow = YES;
    self.panel.level = NSFloatingWindowLevel;
    self.panel.alphaValue = 0.0;

    NSView *content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300, 220)];
    content.wantsLayer = YES;
    content.layer.cornerRadius = 24;
    content.layer.backgroundColor = [[NSColor colorWithCalibratedRed:1.0 green:0.94 blue:0.96 alpha:0.72] CGColor];
    content.layer.borderWidth = 1;
    content.layer.borderColor = [[NSColor colorWithCalibratedWhite:1 alpha:0.45] CGColor];
    self.panel.contentView = content;

    NSTextField *logo = [self labelWithFrame:NSMakeRect(20, 168, 32, 32) text:@"K" size:15 bold:YES];
    logo.alignment = NSTextAlignmentCenter;
    logo.textColor = [NSColor whiteColor];
    logo.wantsLayer = YES;
    logo.layer.cornerRadius = 10;
    logo.layer.backgroundColor = [[NSColor colorWithCalibratedRed:1.0 green:0.56 blue:0.63 alpha:1.0] CGColor];
    [content addSubview:logo];

    NSTextField *title = [self labelWithFrame:NSMakeRect(64, 172, 150, 24) text:@"Kimi Coding Plan" size:15 bold:YES];
    [content addSubview:title];

    self.statusLabel = [self labelWithFrame:NSMakeRect(210, 174, 70, 20) text:@"..." size:10 bold:NO];
    self.statusLabel.alignment = NSTextAlignmentCenter;
    [content addSubview:self.statusLabel];

    [content addSubview:[self labelWithFrame:NSMakeRect(20, 132, 130, 18) text:@"周额度" size:12 bold:NO]];
    self.weeklyLabel = [self labelWithFrame:NSMakeRect(150, 132, 130, 18) text:@"0%" size:12 bold:NO];
    self.weeklyLabel.alignment = NSTextAlignmentRight;
    [content addSubview:self.weeklyLabel];
    self.weeklyProgress = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(20, 116, 260, 8)];
    self.weeklyProgress.indeterminate = NO;
    self.weeklyProgress.minValue = 0;
    self.weeklyProgress.maxValue = 100;
    self.weeklyProgress.doubleValue = 0;
    [content addSubview:self.weeklyProgress];

    [content addSubview:[self labelWithFrame:NSMakeRect(20, 84, 130, 18) text:@"5小时额度" size:12 bold:NO]];
    self.rateLabel = [self labelWithFrame:NSMakeRect(150, 84, 130, 18) text:@"0%" size:12 bold:NO];
    self.rateLabel.alignment = NSTextAlignmentRight;
    [content addSubview:self.rateLabel];
    self.rateProgress = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(20, 68, 260, 8)];
    self.rateProgress.indeterminate = NO;
    self.rateProgress.minValue = 0;
    self.rateProgress.maxValue = 100;
    self.rateProgress.doubleValue = 0;
    [content addSubview:self.rateProgress];

    self.footerLabel = [self labelWithFrame:NSMakeRect(20, 32, 260, 18) text:@"周重置: --" size:10 bold:NO];
    self.footerLabel.alignment = NSTextAlignmentCenter;
    [content addSubview:self.footerLabel];
    self.rateResetLabel = [self labelWithFrame:NSMakeRect(20, 14, 260, 18) text:@"5h重置: --" size:10 bold:NO];
    self.rateResetLabel.alignment = NSTextAlignmentCenter;
    [content addSubview:self.rateResetLabel];
}

- (NSString *)apiKey {
    NSData *data = [NSData dataWithContentsOfFile:configPath()];
    if (!data) return nil;
    NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![json isKindOfClass:[NSDictionary class]]) return nil;
    return json[@"credentials"][@"kimiCode"][@"apiKey"];
}

- (NSMutableDictionary *)fetchUsage {
    NSString *key = [self apiKey];
    if (!key.length) return [@{@"error": @"No API key"} mutableCopy];

    NSURL *url = [NSURL URLWithString:[ApiBase stringByAppendingString:@"/usages"]];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    [request setValue:[@"Bearer " stringByAppendingString:key] forHTTPHeaderField:@"Authorization"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [request setTimeoutInterval:10];

    NSURLResponse *response = nil;
    NSError *error = nil;
    NSData *data = [NSURLConnection sendSynchronousRequest:request returningResponse:&response error:&error];
    if (!data) return [@{@"error": error.localizedDescription ?: @"Network error"} mutableCopy];

    NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:&error];
    if (![json isKindOfClass:[NSDictionary class]]) return [@{@"error": error.localizedDescription ?: @"JSON error"} mutableCopy];
    return [[self parseUsage:json] mutableCopy];
}

- (NSDictionary *)parseUsage:(NSDictionary *)data {
    NSDictionary *usage = data[@"usage"] ?: @{};
    double weeklyLimit = [usage[@"limit"] doubleValue];
    double weeklyRemaining = [usage[@"remaining"] doubleValue];
    NSInteger weeklyPct = weeklyLimit > 0 ? clampPercent(((weeklyLimit - weeklyRemaining) / weeklyLimit) * 100) : 0;
    NSInteger remainingPct = weeklyLimit > 0 ? clampPercent((weeklyRemaining / weeklyLimit) * 100) : 100;

    NSArray *limits = data[@"limits"];
    NSDictionary *detail = limits.count ? (limits.firstObject[@"detail"] ?: @{}) : @{};
    double rateLimit = [detail[@"limit"] doubleValue];
    double rateRemaining = [detail[@"remaining"] doubleValue];
    NSInteger ratePct = rateLimit > 0 ? clampPercent(((rateLimit - rateRemaining) / rateLimit) * 100) : 0;

    NSString *level = data[@"user"][@"membership"][@"level"] ?: @"unknown";
    level = [level stringByReplacingOccurrencesOfString:@"LEVEL_" withString:@""];

    return @{
        @"level": level,
        @"weekly_pct": @(weeklyPct),
        @"weekly_remaining_pct": @(remainingPct),
        @"rate_pct": @(ratePct),
        @"weekly_reset": formatResetTime(usage[@"resetTime"]),
        @"rate_reset": formatResetTime(detail[@"resetTime"])
    };
}

- (void)refresh:(id)sender {
    (void)sender;
    self.latest = [self fetchUsage];
    [self updateUI];
}

- (void)updateUI {
    if (self.latest[@"error"]) {
        self.summaryItem.title = @"Kimi: 获取失败";
        self.statusItem.button.toolTip = [@"Kimi Coding Plan\n错误: " stringByAppendingString:self.latest[@"error"]];
        self.statusLabel.stringValue = @"ERROR";
        self.weeklyLabel.stringValue = @"--";
        self.rateLabel.stringValue = @"--";
        self.footerLabel.stringValue = @"周重置: --";
        self.rateResetLabel.stringValue = @"5h重置: --";
        self.statusItem.button.image = waterImage(100, self.phase, YES);
        return;
    }

    NSInteger remaining = [self.latest[@"weekly_remaining_pct"] integerValue];
    NSInteger weekly = [self.latest[@"weekly_pct"] integerValue];
    NSInteger rate = [self.latest[@"rate_pct"] integerValue];

    self.summaryItem.title = [NSString stringWithFormat:@"剩余 %ld%% · 周用量 %ld%% · 5h %ld%%", remaining, weekly, rate];
    self.statusItem.button.toolTip = [NSString stringWithFormat:@"Kimi Coding Plan\n周剩余: %ld%%\n周用量: %ld%%\n5h用量: %ld%%", remaining, weekly, rate];
    self.statusLabel.stringValue = self.latest[@"level"];
    self.weeklyLabel.stringValue = [NSString stringWithFormat:@"%ld%%", weekly];
    self.rateLabel.stringValue = [NSString stringWithFormat:@"%ld%%", rate];
    self.weeklyProgress.doubleValue = weekly;
    self.rateProgress.doubleValue = rate;
    self.footerLabel.stringValue = [@"周重置: " stringByAppendingString:self.latest[@"weekly_reset"]];
    self.rateResetLabel.stringValue = [@"5h重置: " stringByAppendingString:self.latest[@"rate_reset"]];
    self.statusItem.button.image = waterImage(remaining, self.phase, NO);
}

- (void)animate:(NSTimer *)timer {
    (void)timer;
    self.phase += 0.35;
    if (self.phase > M_PI * 2) self.phase = 0;
    BOOL hasError = self.latest[@"error"] != nil;
    NSInteger remaining = [self.latest[@"weekly_remaining_pct"] integerValue] ?: 100;
    self.statusItem.button.image = waterImage(remaining, self.phase, hasError);
}

- (void)togglePanel:(id)sender {
    (void)sender;
    if (self.panel.visible) {
        NSRect endFrame = self.panel.frame;
        endFrame.origin.y += 12;
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
            context.duration = 0.16;
            context.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
            self.panel.animator.alphaValue = 0.0;
            [self.panel.animator setFrame:endFrame display:YES];
        } completionHandler:^{
            [self.panel orderOut:nil];
        }];
        self.showItem.title = @"显示详情";
        return;
    }

    NSScreen *screen = NSScreen.mainScreen;
    NSRect frame = screen.visibleFrame;
    NSRect finalFrame = NSMakeRect(NSMaxX(frame) - 324, NSMaxY(frame) - 260, 300, 220);
    NSRect startFrame = finalFrame;
    startFrame.origin.y += 14;
    self.panel.alphaValue = 0.0;
    [self.panel setFrame:startFrame display:NO];
    [NSApp activateIgnoringOtherApps:YES];
    [self.panel orderFrontRegardless];
    [self.panel makeKeyAndOrderFront:nil];
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
        context.duration = 0.20;
        context.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        self.panel.animator.alphaValue = 1.0;
        [self.panel.animator setFrame:finalFrame display:YES];
    } completionHandler:nil];
    self.showItem.title = @"隐藏详情";
}

- (void)quit:(id)sender {
    (void)sender;
    [NSApp terminate:nil];
}

@end

int main(int argc, const char * argv[]) {
    (void)argc;
    (void)argv;
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        AppDelegate *delegate = [AppDelegate new];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
