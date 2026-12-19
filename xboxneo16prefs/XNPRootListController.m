#import "XNPRootListController.h"
#import <GameController/GameController.h>
#import <CoreHaptics/CoreHaptics.h>
#import <QuartzCore/QuartzCore.h>
#import <notify.h>

// Private LSApplicationWorkspace helper for jumping to Settings panes from Preferences.app
@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (BOOL)openSensitiveURL:(NSURL *)url withOptions:(NSDictionary *)options;
@end

static UIColor *XNPNeoBlue(void) {
    return [UIColor colorWithRed:0.0 green:0.66 blue:1.0 alpha:1.0];
}

static UIColor *XNPXboxGreen(void) {
    return [UIColor colorWithRed:0.10 green:0.78 blue:0.28 alpha:1.0];
}

static NSBundle *XNPPrefsBundle(void) {
    return [NSBundle bundleForClass:[XNPRootListController class]];
}

// MARK: - Built-in Live Interactive Controller Overlay Tester

@interface XNPControllerTesterViewController : UIViewController
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic, strong) UILabel *headerStatusLabel;
@property (nonatomic, strong) UILabel *headerBatteryLabel;
@property (nonatomic, strong) UIView *headerDot;

@property (nonatomic, strong) UIImageView *controllerImageView;
@property (nonatomic, assign) CGRect controllerRect;

@property (nonatomic, strong) UIView *leftStickRing;
@property (nonatomic, strong) UIView *leftStickDot;
@property (nonatomic, strong) UIView *rightStickRing;
@property (nonatomic, strong) UIView *rightStickDot;
@property (nonatomic, assign) CGPoint leftStickHome;
@property (nonatomic, assign) CGPoint rightStickHome;

@property (nonatomic, strong) UIProgressView *ltBar;
@property (nonatomic, strong) UIProgressView *rtBar;
@property (nonatomic, strong) UILabel *ltLabel;
@property (nonatomic, strong) UILabel *rtLabel;

@property (nonatomic, strong) UILabel *debugCoordsLabel;
@property (nonatomic, strong) UILabel *debugButtonsLabel;
@property (nonatomic, strong) UILabel *rumbleStatusLabel;
@property (nonatomic, strong) CHHapticEngine *hapticEngine API_AVAILABLE(ios(14.0));

@property (nonatomic, strong) NSMutableDictionary<NSString *, UIView *> *overlayIndicators;
@end

@implementation XNPControllerTesterViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Live Controller Tester";
    self.view.backgroundColor = [UIColor colorWithRed:0.05 green:0.07 blue:0.09 alpha:1.0];
    self.overlayIndicators = [NSMutableDictionary dictionary];

    [self buildUI];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pollController)
                                                 name:GCControllerDidConnectNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(pollController)
                                                 name:GCControllerDidDisconnectNotification
                                               object:nil];

    [GCController startWirelessControllerDiscoveryWithCompletionHandler:nil];

    self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(pollController)];
    [self.displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.displayLink invalidate];
    self.displayLink = nil;
}

- (void)dealloc {
    [self.displayLink invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (UIView *)addOverlayDotAtNormX:(CGFloat)nx normY:(CGFloat)ny size:(CGFloat)sz color:(UIColor *)color key:(NSString *)key inView:(UIView *)parent {
    CGFloat cx = self.controllerRect.origin.x + self.controllerRect.size.width * nx;
    CGFloat cy = self.controllerRect.origin.y + self.controllerRect.size.height * ny;
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(cx - sz / 2.0, cy - sz / 2.0, sz, sz)];
    v.layer.cornerRadius = sz / 2.0;
    v.backgroundColor = [color colorWithAlphaComponent:0.85];
    v.layer.borderWidth = 2.0;
    v.layer.borderColor = [UIColor whiteColor].CGColor;
    v.layer.shadowColor = color.CGColor;
    v.layer.shadowRadius = 8.0;
    v.layer.shadowOpacity = 0.95;
    v.layer.shadowOffset = CGSizeZero;
    v.alpha = 0.0;
    [parent addSubview:v];
    self.overlayIndicators[key] = v;
    return v;
}

- (UIView *)addOverlayBarAtNormX:(CGFloat)nx normY:(CGFloat)ny width:(CGFloat)bw height:(CGFloat)bh color:(UIColor *)color key:(NSString *)key inView:(UIView *)parent {
    CGFloat cx = self.controllerRect.origin.x + self.controllerRect.size.width * nx;
    CGFloat cy = self.controllerRect.origin.y + self.controllerRect.size.height * ny;
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(cx - bw / 2.0, cy - bh / 2.0, bw, bh)];
    v.layer.cornerRadius = bh / 2.0;
    v.backgroundColor = [color colorWithAlphaComponent:0.9];
    v.layer.shadowColor = color.CGColor;
    v.layer.shadowRadius = 7.0;
    v.layer.shadowOpacity = 0.95;
    v.layer.shadowOffset = CGSizeZero;
    v.alpha = 0.0;
    [parent addSubview:v];
    self.overlayIndicators[key] = v;
    return v;
}

- (void)setOverlay:(NSString *)key active:(BOOL)active {
    UIView *v = self.overlayIndicators[key];
    if (!v) return;
    v.alpha = active ? 1.0 : 0.0;
}

- (void)buildUI {
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:scroll];

    CGFloat w = self.view.bounds.size.width;
    CGFloat pad = 16.0;
    CGFloat y = 14.0;

    // 1. Live Status Card
    UIView *statusCard = [[UIView alloc] initWithFrame:CGRectMake(pad, y, w - pad * 2, 50)];
    statusCard.backgroundColor = [UIColor colorWithRed:0.10 green:0.12 blue:0.15 alpha:1.0];
    statusCard.layer.cornerRadius = 14.0;
    statusCard.layer.borderWidth = 1.0;
    statusCard.layer.borderColor = [UIColor colorWithWhite:0.20 alpha:1.0].CGColor;

    self.headerDot = [[UIView alloc] initWithFrame:CGRectMake(14, 18, 14, 14)];
    self.headerDot.layer.cornerRadius = 7.0;
    self.headerDot.backgroundColor = [UIColor systemGrayColor];
    [statusCard addSubview:self.headerDot];

    self.headerStatusLabel = [[UILabel alloc] initWithFrame:CGRectMake(38, 11, statusCard.bounds.size.width - 140, 28)];
    self.headerStatusLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    self.headerStatusLabel.textColor = [UIColor whiteColor];
    self.headerStatusLabel.text = @"Waiting for Xbox Nano…";
    [statusCard addSubview:self.headerStatusLabel];

    self.headerBatteryLabel = [[UILabel alloc] initWithFrame:CGRectMake(statusCard.bounds.size.width - 104, 11, 92, 28)];
    self.headerBatteryLabel.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightBold];
    self.headerBatteryLabel.textAlignment = NSTextAlignmentRight;
    self.headerBatteryLabel.textColor = [UIColor lightGrayColor];
    self.headerBatteryLabel.text = @"";
    [statusCard addSubview:self.headerBatteryLabel];
    [scroll addSubview:statusCard];
    y += 64;

    // 2. Analog Trigger Power Sliders (LT / RT) right above the controller shoulders
    CGFloat halfW = (w - pad * 3) / 2.0;
    self.ltLabel = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, halfW, 18)];
    self.ltLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightBold];
    self.ltLabel.textColor = XNPNeoBlue();
    self.ltLabel.text = @"LT POWER: 0%";
    [scroll addSubview:self.ltLabel];

    self.rtLabel = [[UILabel alloc] initWithFrame:CGRectMake(pad * 2 + halfW, y, halfW, 18)];
    self.rtLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightBold];
    self.rtLabel.textColor = XNPNeoBlue();
    self.rtLabel.textAlignment = NSTextAlignmentRight;
    self.rtLabel.text = @"RT POWER: 0%";
    [scroll addSubview:self.rtLabel];
    y += 22;

    self.ltBar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    self.ltBar.frame = CGRectMake(pad, y, halfW, 8);
    self.ltBar.progressTintColor = XNPNeoBlue();
    self.ltBar.trackTintColor = [UIColor colorWithWhite:0.18 alpha:1.0];
    self.ltBar.transform = CGAffineTransformMakeScale(1.0, 3.0);
    [scroll addSubview:self.ltBar];

    self.rtBar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    self.rtBar.frame = CGRectMake(pad * 2 + halfW, y, halfW, 8);
    self.rtBar.progressTintColor = XNPNeoBlue();
    self.rtBar.trackTintColor = [UIColor colorWithWhite:0.18 alpha:1.0];
    self.rtBar.transform = CGAffineTransformMakeScale(1.0, 3.0);
    [scroll addSubview:self.rtBar];
    y += 22;

    // 3. Interactive Xbox Nano Controller Image Canvas (600x360 aspect ratio = 0.6)
    CGFloat imgW = w - pad * 2;
    CGFloat imgH = round(imgW * 0.60);
    UIView *canvasCard = [[UIView alloc] initWithFrame:CGRectMake(pad, y, imgW, imgH + 16)];
    canvasCard.backgroundColor = [UIColor colorWithRed:0.08 green:0.10 blue:0.13 alpha:1.0];
    canvasCard.layer.cornerRadius = 18.0;
    canvasCard.layer.borderWidth = 1.0;
    canvasCard.layer.borderColor = [UIColor colorWithRed:0.0 green:0.66 blue:1.0 alpha:0.25].CGColor;
    [scroll addSubview:canvasCard];

    self.controllerRect = CGRectMake(0, 8, imgW, imgH);
    self.controllerImageView = [[UIImageView alloc] initWithFrame:self.controllerRect];
    self.controllerImageView.contentMode = UIViewContentModeScaleAspectFit;
    UIImage *ctrlImg = [UIImage imageNamed:@"controller_overlay" inBundle:XNPPrefsBundle() compatibleWithTraitCollection:nil];
    self.controllerImageView.image = ctrlImg;
    [canvasCard addSubview:self.controllerImageView];

    // Overlay indicators positioned directly over the real white Xbox Nano controller buttons!
    // Shoulders (LB / RB)
    [self addOverlayBarAtNormX:0.26 normY:0.16 width:imgW*0.18 height:8 color:XNPNeoBlue() key:@"LB" inView:canvasCard];
    [self addOverlayBarAtNormX:0.74 normY:0.16 width:imgW*0.18 height:8 color:XNPNeoBlue() key:@"RB" inView:canvasCard];

    // Face Buttons (calibrated directly to real white Xbox Nano Y/X/B/A caps)
    [self addOverlayDotAtNormX:0.760 normY:0.295 size:22 color:[UIColor systemYellowColor] key:@"Y" inView:canvasCard];
    [self addOverlayDotAtNormX:0.700 normY:0.375 size:22 color:[UIColor systemBlueColor]   key:@"X" inView:canvasCard];
    [self addOverlayDotAtNormX:0.815 normY:0.375 size:22 color:[UIColor systemRedColor]    key:@"B" inView:canvasCard];
    [self addOverlayDotAtNormX:0.760 normY:0.460 size:22 color:[UIColor systemGreenColor]  key:@"A" inView:canvasCard];

    // D-Pad (4 directions over real D-pad)
    [self addOverlayDotAtNormX:0.370 normY:0.510 size:16 color:XNPNeoBlue() key:@"UP"    inView:canvasCard];
    [self addOverlayDotAtNormX:0.370 normY:0.650 size:16 color:XNPNeoBlue() key:@"DOWN"  inView:canvasCard];
    [self addOverlayDotAtNormX:0.320 normY:0.580 size:16 color:XNPNeoBlue() key:@"LEFT"  inView:canvasCard];
    [self addOverlayDotAtNormX:0.420 normY:0.580 size:16 color:XNPNeoBlue() key:@"RIGHT" inView:canvasCard];

    // Center buttons (calibrated directly to real Xbox / View / Menu)
    [self addOverlayDotAtNormX:0.495 normY:0.305 size:26 color:XNPXboxGreen() key:@"HOME" inView:canvasCard];
    [self addOverlayDotAtNormX:0.415 normY:0.390 size:16 color:XNPNeoBlue()   key:@"View" inView:canvasCard];
    [self addOverlayDotAtNormX:0.565 normY:0.390 size:16 color:XNPNeoBlue()   key:@"Menu" inView:canvasCard];

    // Moving Left Stick & Right Stick overlays calibrated directly over real sticks
    self.leftStickHome  = CGPointMake(self.controllerRect.origin.x + imgW * 0.240, self.controllerRect.origin.y + imgH * 0.390);
    self.rightStickHome = CGPointMake(self.controllerRect.origin.x + imgW * 0.615, self.controllerRect.origin.y + imgH * 0.585);

    self.leftStickRing = [[UIView alloc] initWithFrame:CGRectMake(self.leftStickHome.x - 22, self.leftStickHome.y - 22, 44, 44)];
    self.leftStickRing.layer.cornerRadius = 22.0;
    self.leftStickRing.layer.borderWidth = 2.0;
    self.leftStickRing.layer.borderColor = [XNPNeoBlue() colorWithAlphaComponent:0.75].CGColor;
    [canvasCard addSubview:self.leftStickRing];

    self.leftStickDot = [[UIView alloc] initWithFrame:CGRectMake(self.leftStickHome.x - 8, self.leftStickHome.y - 8, 16, 16)];
    self.leftStickDot.layer.cornerRadius = 8.0;
    self.leftStickDot.backgroundColor = XNPNeoBlue();
    self.leftStickDot.layer.borderWidth = 1.5;
    self.leftStickDot.layer.borderColor = [UIColor whiteColor].CGColor;
    [canvasCard addSubview:self.leftStickDot];

    self.rightStickRing = [[UIView alloc] initWithFrame:CGRectMake(self.rightStickHome.x - 22, self.rightStickHome.y - 22, 44, 44)];
    self.rightStickRing.layer.cornerRadius = 22.0;
    self.rightStickRing.layer.borderWidth = 2.0;
    self.rightStickRing.layer.borderColor = [XNPNeoBlue() colorWithAlphaComponent:0.75].CGColor;
    [canvasCard addSubview:self.rightStickRing];

    self.rightStickDot = [[UIView alloc] initWithFrame:CGRectMake(self.rightStickHome.x - 8, self.rightStickHome.y - 8, 16, 16)];
    self.rightStickDot.layer.cornerRadius = 8.0;
    self.rightStickDot.backgroundColor = XNPNeoBlue();
    self.rightStickDot.layer.borderWidth = 1.5;
    self.rightStickDot.layer.borderColor = [UIColor whiteColor].CGColor;
    [canvasCard addSubview:self.rightStickDot];

    y += imgH + 30;

    // 4. Live Debug Telemetry Readout Card
    UIView *debugCard = [[UIView alloc] initWithFrame:CGRectMake(pad, y, w - pad * 2, 86)];
    debugCard.backgroundColor = [UIColor colorWithRed:0.10 green:0.12 blue:0.15 alpha:1.0];
    debugCard.layer.cornerRadius = 14.0;
    debugCard.layer.borderWidth = 1.0;
    debugCard.layer.borderColor = [UIColor colorWithWhite:0.20 alpha:1.0].CGColor;

    self.debugCoordsLabel = [[UILabel alloc] initWithFrame:CGRectMake(14, 12, debugCard.bounds.size.width - 28, 22)];
    self.debugCoordsLabel.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightSemibold];
    self.debugCoordsLabel.textColor = [UIColor colorWithWhite:0.90 alpha:1.0];
    self.debugCoordsLabel.text = @"L: (0.00, 0.00)   R: (0.00, 0.00)";
    [debugCard addSubview:self.debugCoordsLabel];

    self.debugButtonsLabel = [[UILabel alloc] initWithFrame:CGRectMake(14, 42, debugCard.bounds.size.width - 28, 34)];
    self.debugButtonsLabel.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    self.debugButtonsLabel.textColor = XNPNeoBlue();
    self.debugButtonsLabel.numberOfLines = 2;
    self.debugButtonsLabel.text = @"Pressed: None";
    [debugCard addSubview:self.debugButtonsLabel];

    [scroll addSubview:debugCard];
    y += 98;

    // 5. Rumble / Haptics Test Controls
    UIButton *gripBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    gripBtn.frame = CGRectMake(pad, y, halfW, 42);
    gripBtn.backgroundColor = XNPNeoBlue();
    gripBtn.layer.cornerRadius = 12.0;
    [gripBtn setTitle:@"Test Grip Rumble" forState:UIControlStateNormal];
    [gripBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    gripBtn.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    [gripBtn addTarget:self action:@selector(testGripRumble) forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:gripBtn];

    UIButton *trigBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    trigBtn.frame = CGRectMake(pad * 2 + halfW, y, halfW, 42);
    trigBtn.backgroundColor = [UIColor colorWithRed:0.16 green:0.20 blue:0.26 alpha:1.0];
    trigBtn.layer.cornerRadius = 12.0;
    trigBtn.layer.borderWidth = 1.0;
    trigBtn.layer.borderColor = [XNPNeoBlue() colorWithAlphaComponent:0.6].CGColor;
    [trigBtn setTitle:@"Test Trigger Rumble" forState:UIControlStateNormal];
    [trigBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    trigBtn.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    [trigBtn addTarget:self action:@selector(testTriggerRumble) forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:trigBtn];
    y += 50;

    self.rumbleStatusLabel = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, w - pad * 2, 22)];
    self.rumbleStatusLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.rumbleStatusLabel.textColor = [UIColor lightGrayColor];
    self.rumbleStatusLabel.textAlignment = NSTextAlignmentCenter;
    self.rumbleStatusLabel.text = @"Tap above to test Xbox Nano vibration motors";
    [scroll addSubview:self.rumbleStatusLabel];
    y += 34;

    scroll.contentSize = CGSizeMake(w, y);
}

- (void)fireRumbleLocality:(GCHapticsLocality)locality label:(NSString *)label API_AVAILABLE(ios(14.0)) {
    GCController *ctl = [GCController controllers].firstObject;
    if (!ctl) {
        self.rumbleStatusLabel.text = @"No controller connected.";
        return;
    }
    if (!ctl.haptics) {
        self.rumbleStatusLabel.text = @"Controller did not expose CoreHaptics.";
        return;
    }
    CHHapticEngine *engine = [ctl.haptics createEngineWithLocality:locality];
    if (!engine) {
        engine = [ctl.haptics createEngineWithLocality:GCHapticsLocalityDefault];
    }
    if (!engine) {
        self.rumbleStatusLabel.text = @"Unable to create haptic engine for this motor.";
        return;
    }
    NSError *err = nil;
    [engine startAndReturnError:&err];
    if (err) {
        self.rumbleStatusLabel.text = [NSString stringWithFormat:@"Haptics error: %@", err.localizedDescription];
        return;
    }
    self.hapticEngine = engine;
    CHHapticEventParameter *intensity = [[CHHapticEventParameter alloc] initWithParameterID:CHHapticEventParameterIDHapticIntensity value:1.0f];
    CHHapticEventParameter *sharpness = [[CHHapticEventParameter alloc] initWithParameterID:CHHapticEventParameterIDHapticSharpness value:0.5f];
    CHHapticEvent *ev = [[CHHapticEvent alloc] initWithEventType:CHHapticEventTypeHapticContinuous
                                                      parameters:@[intensity, sharpness]
                                                    relativeTime:0.0
                                                        duration:0.45];
    CHHapticPattern *pat = [[CHHapticPattern alloc] initWithEvents:@[ev] parameters:@[] error:&err];
    if (pat && !err) {
        id<CHHapticPatternPlayer> player = [engine createPlayerWithPattern:pat error:&err];
        [player startAtTime:CHHapticTimeImmediate error:&err];
    }
    self.rumbleStatusLabel.text = err
        ? [NSString stringWithFormat:@"Rumble failed: %@", err.localizedDescription]
        : [NSString stringWithFormat:@"Sent %@ pulse (0.45s)!", label];
}

- (void)testGripRumble {
    if (@available(iOS 14.0, *)) {
        [self fireRumbleLocality:GCHapticsLocalityHandles label:@"Grip Rumble"];
    }
}

- (void)testTriggerRumble {
    if (@available(iOS 14.0, *)) {
        [self fireRumbleLocality:GCHapticsLocalityTriggers label:@"Trigger Rumble"];
    }
}

static NSString *XNPFormatBattery(GCController *ctl, UIColor **outColor) {
    if (@available(iOS 14.0, *)) {
        GCDeviceBattery *bat = ctl.battery;
        if (bat && bat.batteryState != GCDeviceBatteryStateUnknown && bat.batteryLevel >= 0.0f) {
            int pct = (int)roundf(bat.batteryLevel * 100.0f);
            if (outColor) {
                if (bat.batteryState == GCDeviceBatteryStateCharging) *outColor = XNPNeoBlue();
                else if (pct <= 20) *outColor = [UIColor systemRedColor];
                else if (pct <= 50) *outColor = [UIColor systemOrangeColor];
                else *outColor = XNPXboxGreen();
            }
            if (bat.batteryState == GCDeviceBatteryStateCharging) {
                return [NSString stringWithFormat:@"⚡ %d%%", pct];
            } else if (bat.batteryState == GCDeviceBatteryStateFull) {
                return [NSString stringWithFormat:@"🔋 %d%%", pct];
            }
            return [NSString stringWithFormat:@"🔋 %d%%", pct];
        }
    }
    if (outColor) *outColor = [UIColor lightGrayColor];
    return @"";
}

- (void)pollController {
    NSArray<GCController *> *controllers = [GCController controllers];
    if (controllers.count == 0) {
        self.headerDot.backgroundColor = [UIColor systemGrayColor];
        self.headerStatusLabel.text = @"No Controller Connected";
        self.headerBatteryLabel.text = @"";
        self.debugButtonsLabel.text = @"Pressed: None (pair Xbox Nano in Bluetooth)";
        return;
    }

    GCController *ctl = controllers.firstObject;
    self.headerDot.backgroundColor = XNPXboxGreen();
    self.headerStatusLabel.text = ctl.vendorName ?: @"Xbox Wireless Controller";
    UIColor *batColor = nil;
    self.headerBatteryLabel.text = XNPFormatBattery(ctl, &batColor);
    if (batColor) self.headerBatteryLabel.textColor = batColor;

    GCExtendedGamepad *gp = ctl.extendedGamepad;
    if (!gp) return;

    // Live analog stick overlays directly on top of the controller image
    float lx = gp.leftThumbstick.xAxis.value;
    float ly = gp.leftThumbstick.yAxis.value;
    float rx = gp.rightThumbstick.xAxis.value;
    float ry = gp.rightThumbstick.yAxis.value;

    CGFloat travel = 18.0;
    self.leftStickDot.center  = CGPointMake(self.leftStickHome.x + lx * travel,  self.leftStickHome.y - ly * travel);
    self.rightStickDot.center = CGPointMake(self.rightStickHome.x + rx * travel, self.rightStickHome.y - ry * travel);

    // L3 / R3 click highlight on stick rings
    self.leftStickRing.backgroundColor  = gp.leftThumbstickButton.isPressed  ? [XNPNeoBlue() colorWithAlphaComponent:0.45] : [UIColor clearColor];
    self.rightStickRing.backgroundColor = gp.rightThumbstickButton.isPressed ? [XNPNeoBlue() colorWithAlphaComponent:0.45] : [UIColor clearColor];

    // Analog Trigger Power Sliders
    float lt = gp.leftTrigger.value;
    float rt = gp.rightTrigger.value;
    self.ltBar.progress = lt;
    self.rtBar.progress = rt;
    self.ltLabel.text = [NSString stringWithFormat:@"LT POWER: %d%%", (int)(lt * 100)];
    self.rtLabel.text = [NSString stringWithFormat:@"RT POWER: %d%%", (int)(rt * 100)];

    // Live button overlays
    NSMutableArray<NSString *> *activeNames = [NSMutableArray array];
    void (^checkBtn)(NSString *, BOOL) = ^(NSString *key, BOOL pressed) {
        [self setOverlay:key active:pressed];
        if (pressed) [activeNames addObject:key];
    };

    checkBtn(@"A", gp.buttonA.isPressed);
    checkBtn(@"B", gp.buttonB.isPressed);
    checkBtn(@"X", gp.buttonX.isPressed);
    checkBtn(@"Y", gp.buttonY.isPressed);
    checkBtn(@"LB", gp.leftShoulder.isPressed);
    checkBtn(@"RB", gp.rightShoulder.isPressed);
    checkBtn(@"UP", gp.dpad.up.isPressed);
    checkBtn(@"DOWN", gp.dpad.down.isPressed);
    checkBtn(@"LEFT", gp.dpad.left.isPressed);
    checkBtn(@"RIGHT", gp.dpad.right.isPressed);
    checkBtn(@"View", gp.buttonOptions.isPressed);
    checkBtn(@"Menu", gp.buttonMenu.isPressed);
    if (gp.leftThumbstickButton.isPressed)  [activeNames addObject:@"L3"];
    if (gp.rightThumbstickButton.isPressed) [activeNames addObject:@"R3"];
    if (@available(iOS 14.0, *)) {
        checkBtn(@"HOME", gp.buttonHome.isPressed);
    }

    self.debugCoordsLabel.text = [NSString stringWithFormat:@"L: (%.2f, %.2f)   R: (%.2f, %.2f)", lx, ly, rx, ry];
    self.debugButtonsLabel.text = activeNames.count > 0
        ? [NSString stringWithFormat:@"Pressed: %@", [activeNames componentsJoinedByString:@", "]]
        : @"Pressed: None";
}

@end

// MARK: - Main Settings Controller

@interface XNPRootListController ()
@property (nonatomic, strong) UIView *statusCard;
@property (nonatomic, strong) UIView *statusDot;
@property (nonatomic, strong) UILabel *statusTitleLabel;
@property (nonatomic, strong) UILabel *statusDetailLabel;
@property (nonatomic, strong) UILabel *batteryPctLabel;
@property (nonatomic, strong) UIView *batteryTrack;
@property (nonatomic, strong) UIView *batteryMaskView;
@property (nonatomic, strong) CAGradientLayer *batteryGradient;
@property (nonatomic, assign) float lastBatteryLevel;
@end

@implementation XNPRootListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"XboxNeo16";
    self.view.tintColor = XNPNeoBlue();

    [self setupStatusHeader];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(updateControllerStatus)
                                                 name:GCControllerDidConnectNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(updateControllerStatus)
                                                 name:GCControllerDidDisconnectNotification
                                               object:nil];

    [GCController startWirelessControllerDiscoveryWithCompletionHandler:nil];
    [self updateControllerStatus];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self updateControllerStatus];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutBatteryFillAnimated:NO];
}

- (void)layoutBatteryFillAnimated:(BOOL)animated {
    CGFloat trackW = self.batteryTrack.bounds.size.width;
    if (trackW <= 0) return;
    self.batteryGradient.frame = CGRectMake(0, 0, trackW, 14);
    CGFloat fillW = (self.lastBatteryLevel >= 0.0f) ? (trackW * self.lastBatteryLevel) : 0.0f;
    if (animated) {
        [UIView animateWithDuration:0.25 animations:^{
            self.batteryMaskView.frame = CGRectMake(0, 0, fillW, 14);
        }];
    } else {
        self.batteryMaskView.frame = CGRectMake(0, 0, fillW, 14);
    }
}

- (void)setupStatusHeader {
    self.lastBatteryLevel = -1.0f;
    CGFloat w = [UIScreen mainScreen].bounds.size.width;
    UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 266)];
    container.backgroundColor = [UIColor clearColor];

    // Big centered blue-glow white Xbox Nano app icon
    UIImageView *logoView = [[UIImageView alloc] init];
    logoView.translatesAutoresizingMaskIntoConstraints = NO;
    logoView.contentMode = UIViewContentModeScaleAspectFill;
    logoView.layer.cornerRadius = 24.0;
    logoView.layer.masksToBounds = YES;
    logoView.layer.borderWidth = 1.5;
    logoView.layer.borderColor = [XNPNeoBlue() colorWithAlphaComponent:0.65].CGColor;
    UIImage *logoImg = [UIImage imageNamed:@"logo_header" inBundle:XNPPrefsBundle() compatibleWithTraitCollection:nil];
    if (!logoImg) {
        logoImg = [UIImage imageNamed:@"icon" inBundle:XNPPrefsBundle() compatibleWithTraitCollection:nil];
    }
    logoView.image = logoImg;
    [container addSubview:logoView];

    // Status + Gradient Battery Bar card using Auto Layout so nothing ever clips!
    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    card.layer.cornerRadius = 16.0;
    card.layer.masksToBounds = YES;
    self.statusCard = card;
    [container addSubview:card];

    self.statusDot = [[UIView alloc] init];
    self.statusDot.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusDot.layer.cornerRadius = 6.0;
    self.statusDot.backgroundColor = [UIColor systemGrayColor];
    [card addSubview:self.statusDot];

    self.statusTitleLabel = [[UILabel alloc] init];
    self.statusTitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusTitleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    self.statusTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    self.statusTitleLabel.text = @"Checking controller…";
    [card addSubview:self.statusTitleLabel];

    self.statusDetailLabel = [[UILabel alloc] init];
    self.statusDetailLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusDetailLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.statusDetailLabel.textColor = [UIColor secondaryLabelColor];
    self.statusDetailLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    self.statusDetailLabel.text = @"Battery";
    [card addSubview:self.statusDetailLabel];

    self.batteryPctLabel = [[UILabel alloc] init];
    self.batteryPctLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.batteryPctLabel.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightBold];
    self.batteryPctLabel.textAlignment = NSTextAlignmentRight;
    self.batteryPctLabel.textColor = [UIColor secondaryLabelColor];
    self.batteryPctLabel.text = @"--";
    [self.batteryPctLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.batteryPctLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [card addSubview:self.batteryPctLabel];

    self.batteryTrack = [[UIView alloc] init];
    self.batteryTrack.translatesAutoresizingMaskIntoConstraints = NO;
    self.batteryTrack.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.22];
    self.batteryTrack.layer.cornerRadius = 7.0;
    self.batteryTrack.layer.masksToBounds = YES;

    self.batteryMaskView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 0, 14)];
    self.batteryMaskView.layer.cornerRadius = 7.0;
    self.batteryMaskView.layer.masksToBounds = YES;

    self.batteryGradient = [CAGradientLayer layer];
    self.batteryGradient.frame = CGRectMake(0, 0, w - 64, 14);
    self.batteryGradient.startPoint = CGPointMake(0.0, 0.5);
    self.batteryGradient.endPoint = CGPointMake(1.0, 0.5);
    self.batteryGradient.colors = @[
        (id)[UIColor colorWithRed:0.96 green:0.24 blue:0.21 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:1.00 green:0.58 blue:0.00 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.13 green:0.78 blue:0.35 alpha:1.0].CGColor
    ];
    self.batteryGradient.locations = @[@0.0, @0.48, @1.0];
    [self.batteryMaskView.layer addSublayer:self.batteryGradient];
    [self.batteryTrack addSubview:self.batteryMaskView];
    [card addSubview:self.batteryTrack];

    [NSLayoutConstraint activateConstraints:@[
        [logoView.topAnchor constraintEqualToAnchor:container.topAnchor constant:16],
        [logoView.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [logoView.widthAnchor constraintEqualToConstant:112],
        [logoView.heightAnchor constraintEqualToConstant:112],

        [card.topAnchor constraintEqualToAnchor:logoView.bottomAnchor constant:16],
        [card.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:16],
        [card.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-16],
        [card.heightAnchor constraintEqualToConstant:108],

        [self.statusDot.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [self.statusDot.centerYAnchor constraintEqualToAnchor:self.statusTitleLabel.centerYAnchor],
        [self.statusDot.widthAnchor constraintEqualToConstant:12],
        [self.statusDot.heightAnchor constraintEqualToConstant:12],

        [self.statusTitleLabel.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],
        [self.statusTitleLabel.leadingAnchor constraintEqualToAnchor:self.statusDot.trailingAnchor constant:10],
        [self.statusTitleLabel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],

        [self.statusDetailLabel.topAnchor constraintEqualToAnchor:self.statusTitleLabel.bottomAnchor constant:8],
        [self.statusDetailLabel.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [self.statusDetailLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.batteryPctLabel.leadingAnchor constant:-8],

        [self.batteryPctLabel.centerYAnchor constraintEqualToAnchor:self.statusDetailLabel.centerYAnchor],
        [self.batteryPctLabel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],

        [self.batteryTrack.topAnchor constraintEqualToAnchor:self.statusDetailLabel.bottomAnchor constant:12],
        [self.batteryTrack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [self.batteryTrack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [self.batteryTrack.heightAnchor constraintEqualToConstant:14],
    ]];

    self.table.tableHeaderView = container;
}

- (void)updateControllerStatus {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
        fmt.timeStyle = NSDateFormatterMediumStyle;
        NSString *nowStr = [fmt stringFromDate:[NSDate date]];

        NSArray<GCController *> *controllers = [GCController controllers];
        if (controllers.count > 0) {
            GCController *ctl = controllers.firstObject;
            NSString *name = ctl.vendorName ?: @"Xbox Wireless Controller";
            self.statusDot.backgroundColor = XNPXboxGreen();
            self.statusTitleLabel.text = [NSString stringWithFormat:@"Connected: %@", name];

            float level = -1.0f;
            BOOL charging = NO;
            if (@available(iOS 14.0, *)) {
                GCDeviceBattery *bat = ctl.battery;
                if (bat && bat.batteryState != GCDeviceBatteryStateUnknown && bat.batteryLevel >= 0.0f) {
                    level = MAX(0.0f, MIN(1.0f, bat.batteryLevel));
                    charging = (bat.batteryState == GCDeviceBatteryStateCharging);
                }
            }

            self.lastBatteryLevel = level;
            if (level >= 0.0f) {
                int pct = (int)roundf(level * 100.0f);
                self.statusDetailLabel.text = charging
                    ? [NSString stringWithFormat:@"⚡ Charging • %@", nowStr]
                    : [NSString stringWithFormat:@"Battery Level • %@", nowStr];
                self.batteryPctLabel.text = [NSString stringWithFormat:@"%d%%", pct];
                self.batteryPctLabel.textColor = (pct <= 20) ? [UIColor systemRedColor] : ((pct <= 55) ? [UIColor systemOrangeColor] : XNPXboxGreen());
                [self layoutBatteryFillAnimated:YES];
            } else {
                self.statusDetailLabel.text = [NSString stringWithFormat:@"Active & ready • %@", nowStr];
                self.batteryPctLabel.text = @"--";
                self.batteryPctLabel.textColor = [UIColor secondaryLabelColor];
                [self layoutBatteryFillAnimated:NO];
            }
        } else {
            self.lastBatteryLevel = -1.0f;
            self.statusDot.backgroundColor = [UIColor systemGray3Color];
            self.statusTitleLabel.text = @"No Controller Connected";
            self.statusDetailLabel.text = [NSString stringWithFormat:@"Pair in Bluetooth • %@", nowStr];
            self.batteryPctLabel.text = @"--";
            self.batteryPctLabel.textColor = [UIColor secondaryLabelColor];
            [self layoutBatteryFillAnimated:NO];
        }
    });
}

- (void)openLiveTester {
    XNPControllerTesterViewController *tester = [[XNPControllerTesterViewController alloc] init];
    [self.navigationController pushViewController:tester animated:YES];
}

- (void)refreshStatus {
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [haptic impactOccurred];

    notify_post("com.fazebuns.xboxneo16/ReloadPrefs");
    [GCController startWirelessControllerDiscoveryWithCompletionHandler:nil];
    [self updateControllerStatus];

    [UIView animateWithDuration:0.12 animations:^{
        self.statusCard.alpha = 0.5;
    } completion:^(BOOL finished) {
        [UIView animateWithDuration:0.2 animations:^{
            self.statusCard.alpha = 1.0;
        }];
    }];
}

- (void)openSensitiveSettingsURL:(NSString *)urlString {
    NSURL *url = [NSURL URLWithString:urlString];
    Class wsClass = NSClassFromString(@"LSApplicationWorkspace");
    if (wsClass && [wsClass respondsToSelector:@selector(defaultWorkspace)]) {
        id ws = [wsClass performSelector:@selector(defaultWorkspace)];
        if ([ws respondsToSelector:@selector(openSensitiveURL:withOptions:)]) {
            [ws openSensitiveURL:url withOptions:nil];
            return;
        }
    }
    [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
}

- (void)openBluetoothSettings {
    [self openSensitiveSettingsURL:@"prefs:root=Bluetooth"];
}

- (void)openGitHub {
    NSURL *url = [NSURL URLWithString:@"https://github.com/FaZeBuns/xboxneo16"];
    [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
}

@end

// MARK: - Button Remapper Subpage Controller

@implementation XNPRemapperListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Remapper" target:self];
    }
    return _specifiers;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Button Remapper";
    self.view.tintColor = XNPNeoBlue();
}

- (void)writeRemapDict:(NSDictionary *)values {
    NSString *path = [[NSFileManager defaultManager] fileExistsAtPath:@"/var/jb"]
        ? @"/var/jb/var/mobile/Library/Preferences/com.fazebuns.xboxneo16.plist"
        : @"/var/mobile/Library/Preferences/com.fazebuns.xboxneo16.plist";
    NSMutableDictionary *prefs = [NSMutableDictionary dictionaryWithContentsOfFile:path] ?: [NSMutableDictionary dictionary];
    [prefs addEntriesFromDictionary:values];
    [prefs writeToFile:path atomically:YES];
    notify_post("com.fazebuns.xboxneo16/ReloadPrefs");
    [self reloadSpecifiers];

    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [haptic impactOccurred];
}

- (void)applyNintendoPreset {
    [self writeRemapDict:@{
        @"remapEnabled": @YES,
        @"remapA": @(1),  // A -> B
        @"remapB": @(0),  // B -> A
        @"remapX": @(4),  // X -> Y
        @"remapY": @(3),  // Y -> X
        @"remapLB": @(6),
        @"remapRB": @(7),
        @"remapL3": @(13),
        @"remapR3": @(14),
    }];
}

- (void)resetRemaps {
    [self writeRemapDict:@{
        @"remapEnabled": @NO,
        @"remapA": @(0),
        @"remapB": @(1),
        @"remapX": @(3),
        @"remapY": @(4),
        @"remapLB": @(6),
        @"remapRB": @(7),
        @"remapL3": @(13),
        @"remapR3": @(14),
    }];
}

@end
