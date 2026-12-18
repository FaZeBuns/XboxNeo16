#import "XNPRootListController.h"
#import <GameController/GameController.h>
#import <QuartzCore/QuartzCore.h>
#import <notify.h>

// Private LSApplicationWorkspace helper for jumping to Settings panes from Preferences.app
@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (BOOL)openSensitiveURL:(NSURL *)url withOptions:(NSDictionary *)options;
@end

static UIColor *XNPXboxGreen(void) {
    return [UIColor colorWithRed:0.09 green:0.72 blue:0.20 alpha:1.0];
}

// MARK: - Built-in Live Interactive Controller Tester ViewController

@interface XNPControllerTesterViewController : UIViewController
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic, strong) UILabel *headerStatusLabel;
@property (nonatomic, strong) UIView *headerDot;

@property (nonatomic, strong) UIView *leftStickDot;
@property (nonatomic, strong) UIView *rightStickDot;
@property (nonatomic, strong) UILabel *leftStickCoords;
@property (nonatomic, strong) UILabel *rightStickCoords;

@property (nonatomic, strong) UIProgressView *ltBar;
@property (nonatomic, strong) UIProgressView *rtBar;
@property (nonatomic, strong) UILabel *ltLabel;
@property (nonatomic, strong) UILabel *rtLabel;

@property (nonatomic, strong) NSMutableDictionary<NSString *, UILabel *> *buttonPills;
@end

@implementation XNPControllerTesterViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Live Controller Tester";
    self.view.backgroundColor = [UIColor colorWithRed:0.06 green:0.07 blue:0.09 alpha:1.0];
    self.buttonPills = [NSMutableDictionary dictionary];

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

- (UILabel *)makePillWithTitle:(NSString *)title frame:(CGRect)frame {
    UILabel *lbl = [[UILabel alloc] initWithFrame:frame];
    lbl.text = title;
    lbl.textAlignment = NSTextAlignmentCenter;
    lbl.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
    lbl.textColor = [UIColor colorWithWhite:0.75 alpha:1.0];
    lbl.backgroundColor = [UIColor colorWithRed:0.13 green:0.15 blue:0.18 alpha:1.0];
    lbl.layer.cornerRadius = 10.0;
    lbl.layer.masksToBounds = YES;
    lbl.layer.borderWidth = 1.0;
    lbl.layer.borderColor = [UIColor colorWithWhite:0.25 alpha:1.0].CGColor;
    return lbl;
}

- (void)setPill:(NSString *)key active:(BOOL)active {
    UILabel *lbl = self.buttonPills[key];
    if (!lbl) return;
    if (active) {
        lbl.backgroundColor = XNPXboxGreen();
        lbl.textColor = [UIColor whiteColor];
        lbl.layer.borderColor = [UIColor whiteColor].CGColor;
    } else {
        lbl.backgroundColor = [UIColor colorWithRed:0.13 green:0.15 blue:0.18 alpha:1.0];
        lbl.textColor = [UIColor colorWithWhite:0.75 alpha:1.0];
        lbl.layer.borderColor = [UIColor colorWithWhite:0.25 alpha:1.0].CGColor;
    }
}

- (void)buildUI {
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:scroll];

    CGFloat w = self.view.bounds.size.width;
    CGFloat pad = 16.0;
    CGFloat y = 16.0;

    // 1. Status bar card
    UIView *statusCard = [[UIView alloc] initWithFrame:CGRectMake(pad, y, w - pad * 2, 52)];
    statusCard.backgroundColor = [UIColor colorWithRed:0.11 green:0.13 blue:0.16 alpha:1.0];
    statusCard.layer.cornerRadius = 14.0;
    self.headerDot = [[UIView alloc] initWithFrame:CGRectMake(14, 19, 14, 14)];
    self.headerDot.layer.cornerRadius = 7.0;
    self.headerDot.backgroundColor = [UIColor systemGrayColor];
    [statusCard addSubview:self.headerDot];

    self.headerStatusLabel = [[UILabel alloc] initWithFrame:CGRectMake(38, 12, statusCard.bounds.size.width - 50, 28)];
    self.headerStatusLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    self.headerStatusLabel.textColor = [UIColor whiteColor];
    self.headerStatusLabel.text = @"Waiting for controller…";
    [statusCard addSubview:self.headerStatusLabel];
    [scroll addSubview:statusCard];
    y += 66;

    // 2. Triggers (LT / RT)
    CGFloat halfW = (w - pad * 3) / 2.0;
    self.ltLabel = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, halfW, 18)];
    self.ltLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightSemibold];
    self.ltLabel.textColor = [UIColor lightGrayColor];
    self.ltLabel.text = @"LT: 0%";
    [scroll addSubview:self.ltLabel];

    self.rtLabel = [[UILabel alloc] initWithFrame:CGRectMake(pad * 2 + halfW, y, halfW, 18)];
    self.rtLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightSemibold];
    self.rtLabel.textColor = [UIColor lightGrayColor];
    self.rtLabel.text = @"RT: 0%";
    [scroll addSubview:self.rtLabel];
    y += 22;

    self.ltBar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    self.ltBar.frame = CGRectMake(pad, y, halfW, 8);
    self.ltBar.progressTintColor = XNPXboxGreen();
    self.ltBar.trackTintColor = [UIColor colorWithWhite:0.2 alpha:1.0];
    self.ltBar.transform = CGAffineTransformMakeScale(1.0, 2.5);
    [scroll addSubview:self.ltBar];

    self.rtBar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    self.rtBar.frame = CGRectMake(pad * 2 + halfW, y, halfW, 8);
    self.rtBar.progressTintColor = XNPXboxGreen();
    self.rtBar.trackTintColor = [UIColor colorWithWhite:0.2 alpha:1.0];
    self.rtBar.transform = CGAffineTransformMakeScale(1.0, 2.5);
    [scroll addSubview:self.rtBar];
    y += 26;

    // 3. Bumpers (LB / RB)
    UILabel *lb = [self makePillWithTitle:@"LB" frame:CGRectMake(pad, y, halfW, 34)];
    UILabel *rb = [self makePillWithTitle:@"RB" frame:CGRectMake(pad * 2 + halfW, y, halfW, 34)];
    [scroll addSubview:lb]; [scroll addSubview:rb];
    self.buttonPills[@"LB"] = lb; self.buttonPills[@"RB"] = rb;
    y += 48;

    // 4. Dual Analog Stick Visualizers
    CGFloat stickSize = MIN(132.0, halfW);
    CGFloat leftPadX = pad + (halfW - stickSize) / 2.0;
    CGFloat rightPadX = pad * 2 + halfW + (halfW - stickSize) / 2.0;

    UIView *leftPad = [[UIView alloc] initWithFrame:CGRectMake(leftPadX, y, stickSize, stickSize)];
    leftPad.backgroundColor = [UIColor colorWithRed:0.11 green:0.13 blue:0.16 alpha:1.0];
    leftPad.layer.cornerRadius = stickSize / 2.0;
    leftPad.layer.borderWidth = 1.5;
    leftPad.layer.borderColor = [UIColor colorWithWhite:0.28 alpha:1.0].CGColor;
    self.leftStickDot = [[UIView alloc] initWithFrame:CGRectMake(stickSize/2.0 - 12, stickSize/2.0 - 12, 24, 24)];
    self.leftStickDot.layer.cornerRadius = 12.0;
    self.leftStickDot.backgroundColor = XNPXboxGreen();
    [leftPad addSubview:self.leftStickDot];
    [scroll addSubview:leftPad];

    UIView *rightPad = [[UIView alloc] initWithFrame:CGRectMake(rightPadX, y, stickSize, stickSize)];
    rightPad.backgroundColor = [UIColor colorWithRed:0.11 green:0.13 blue:0.16 alpha:1.0];
    rightPad.layer.cornerRadius = stickSize / 2.0;
    rightPad.layer.borderWidth = 1.5;
    rightPad.layer.borderColor = [UIColor colorWithWhite:0.28 alpha:1.0].CGColor;
    self.rightStickDot = [[UIView alloc] initWithFrame:CGRectMake(stickSize/2.0 - 12, stickSize/2.0 - 12, 24, 24)];
    self.rightStickDot.layer.cornerRadius = 12.0;
    self.rightStickDot.backgroundColor = XNPXboxGreen();
    [rightPad addSubview:self.rightStickDot];
    [scroll addSubview:rightPad];
    y += stickSize + 6;

    self.leftStickCoords = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, halfW, 18)];
    self.leftStickCoords.textAlignment = NSTextAlignmentCenter;
    self.leftStickCoords.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightMedium];
    self.leftStickCoords.textColor = [UIColor lightGrayColor];
    self.leftStickCoords.text = @"L: 0.00, 0.00";
    [scroll addSubview:self.leftStickCoords];

    self.rightStickCoords = [[UILabel alloc] initWithFrame:CGRectMake(pad * 2 + halfW, y, halfW, 18)];
    self.rightStickCoords.textAlignment = NSTextAlignmentCenter;
    self.rightStickCoords.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightMedium];
    self.rightStickCoords.textColor = [UIColor lightGrayColor];
    self.rightStickCoords.text = @"R: 0.00, 0.00";
    [scroll addSubview:self.rightStickCoords];
    y += 28;

    // 5. Face buttons (A B X Y)
    CGFloat btnW = (w - pad * 2 - 24) / 4.0;
    NSArray *face = @[@"A", @"B", @"X", @"Y"];
    for (NSUInteger i = 0; i < face.count; i++) {
        UILabel *p = [self makePillWithTitle:face[i] frame:CGRectMake(pad + i * (btnW + 8), y, btnW, 42)];
        [scroll addSubview:p];
        self.buttonPills[face[i]] = p;
    }
    y += 52;

    // 6. D-Pad (Up Down Left Right)
    NSArray *dpad = @[@"▲", @"▼", @"◀", @"▶"];
    NSArray *dpadKeys = @[@"UP", @"DOWN", @"LEFT", @"RIGHT"];
    for (NSUInteger i = 0; i < 4; i++) {
        UILabel *p = [self makePillWithTitle:dpad[i] frame:CGRectMake(pad + i * (btnW + 8), y, btnW, 38)];
        [scroll addSubview:p];
        self.buttonPills[dpadKeys[i]] = p;
    }
    y += 48;

    // 7. Stick clicks & System buttons (L3, R3, View, Menu, Xbox)
    NSArray *sys1 = @[@"L3", @"R3", @"View", @"Menu"];
    for (NSUInteger i = 0; i < 4; i++) {
        UILabel *p = [self makePillWithTitle:sys1[i] frame:CGRectMake(pad + i * (btnW + 8), y, btnW, 36)];
        [scroll addSubview:p];
        self.buttonPills[sys1[i]] = p;
    }
    y += 46;

    UILabel *xboxBtn = [self makePillWithTitle:@"Xbox / Home" frame:CGRectMake(pad, y, w - pad * 2, 36)];
    [scroll addSubview:xboxBtn];
    self.buttonPills[@"HOME"] = xboxBtn;
    y += 52;

    scroll.contentSize = CGSizeMake(w, y);
}

- (void)pollController {
    NSArray<GCController *> *controllers = [GCController controllers];
    if (controllers.count == 0) {
        self.headerDot.backgroundColor = [UIColor systemGrayColor];
        self.headerStatusLabel.text = @"No Controller Connected";
        return;
    }

    GCController *ctl = controllers.firstObject;
    self.headerDot.backgroundColor = XNPXboxGreen();
    self.headerStatusLabel.text = ctl.vendorName ?: @"Xbox Wireless Controller";

    GCExtendedGamepad *gp = ctl.extendedGamepad;
    if (!gp) return;

    // Sticks
    float lx = gp.leftThumbstick.xAxis.value;
    float ly = gp.leftThumbstick.yAxis.value;
    float rx = gp.rightThumbstick.xAxis.value;
    float ry = gp.rightThumbstick.yAxis.value;

    CGFloat lRad = (self.leftStickDot.superview.bounds.size.width / 2.0) - 14.0;
    CGFloat lCenter = self.leftStickDot.superview.bounds.size.width / 2.0;
    self.leftStickDot.center = CGPointMake(lCenter + lx * lRad, lCenter - ly * lRad);
    self.leftStickCoords.text = [NSString stringWithFormat:@"L: %.2f, %.2f", lx, ly];

    CGFloat rRad = (self.rightStickDot.superview.bounds.size.width / 2.0) - 14.0;
    CGFloat rCenter = self.rightStickDot.superview.bounds.size.width / 2.0;
    self.rightStickDot.center = CGPointMake(rCenter + rx * rRad, rCenter - ry * rRad);
    self.rightStickCoords.text = [NSString stringWithFormat:@"R: %.2f, %.2f", rx, ry];

    // Triggers
    float lt = gp.leftTrigger.value;
    float rt = gp.rightTrigger.value;
    self.ltBar.progress = lt;
    self.rtBar.progress = rt;
    self.ltLabel.text = [NSString stringWithFormat:@"LT: %d%%", (int)(lt * 100)];
    self.rtLabel.text = [NSString stringWithFormat:@"RT: %d%%", (int)(rt * 100)];

    // Buttons
    [self setPill:@"A" active:gp.buttonA.isPressed];
    [self setPill:@"B" active:gp.buttonB.isPressed];
    [self setPill:@"X" active:gp.buttonX.isPressed];
    [self setPill:@"Y" active:gp.buttonY.isPressed];
    [self setPill:@"LB" active:gp.leftShoulder.isPressed];
    [self setPill:@"RB" active:gp.rightShoulder.isPressed];
    [self setPill:@"UP" active:gp.dpad.up.isPressed];
    [self setPill:@"DOWN" active:gp.dpad.down.isPressed];
    [self setPill:@"LEFT" active:gp.dpad.left.isPressed];
    [self setPill:@"RIGHT" active:gp.dpad.right.isPressed];
    [self setPill:@"L3" active:gp.leftThumbstickButton.isPressed];
    [self setPill:@"R3" active:gp.rightThumbstickButton.isPressed];
    [self setPill:@"View" active:gp.buttonOptions.isPressed];
    [self setPill:@"Menu" active:gp.buttonMenu.isPressed];
    if (@available(iOS 14.0, *)) {
        [self setPill:@"HOME" active:gp.buttonHome.isPressed];
    }
}

@end

// MARK: - Main Settings Controller

@interface XNPRootListController ()
@property (nonatomic, strong) UIView *statusCard;
@property (nonatomic, strong) UIView *statusDot;
@property (nonatomic, strong) UILabel *statusTitleLabel;
@property (nonatomic, strong) UILabel *statusDetailLabel;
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
    self.view.tintColor = XNPXboxGreen();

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

- (void)setupStatusHeader {
    UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 116)];
    container.backgroundColor = [UIColor clearColor];

    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(16, 12, self.view.bounds.size.width - 32, 92)];
    card.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    card.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    card.layer.cornerRadius = 16.0;
    card.layer.masksToBounds = YES;
    self.statusCard = card;

    self.statusDot = [[UIView alloc] initWithFrame:CGRectMake(18, 38, 16, 16)];
    self.statusDot.layer.cornerRadius = 8.0;
    self.statusDot.backgroundColor = [UIColor systemGrayColor];
    [card addSubview:self.statusDot];

    self.statusTitleLabel = [[UILabel alloc] initWithFrame:CGRectMake(46, 18, card.bounds.size.width - 62, 24)];
    self.statusTitleLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.statusTitleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    self.statusTitleLabel.text = @"Checking controller…";
    [card addSubview:self.statusTitleLabel];

    self.statusDetailLabel = [[UILabel alloc] initWithFrame:CGRectMake(46, 44, card.bounds.size.width - 62, 36)];
    self.statusDetailLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.statusDetailLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    self.statusDetailLabel.textColor = [UIColor secondaryLabelColor];
    self.statusDetailLabel.numberOfLines = 2;
    self.statusDetailLabel.text = @"Pair your Xbox Nano (Neo) in Bluetooth Settings.";
    [card addSubview:self.statusDetailLabel];

    [container addSubview:card];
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
            self.statusDetailLabel.text = [NSString stringWithFormat:@"Active & ready (%@)", nowStr];
        } else {
            self.statusDot.backgroundColor = [UIColor systemGray3Color];
            self.statusTitleLabel.text = @"No Controller Connected";
            self.statusDetailLabel.text = [NSString stringWithFormat:@"Pair Xbox Nano in Bluetooth (%@)", nowStr];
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

- (void)openGameControllerSettings {
    [self openSensitiveSettingsURL:@"prefs:root=General&path=GAME_CONTROLLER"];
}

- (void)openGitHub {
    NSURL *url = [NSURL URLWithString:@"https://github.com/FaZeBuns/XboxNeo16"];
    [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
}

@end
