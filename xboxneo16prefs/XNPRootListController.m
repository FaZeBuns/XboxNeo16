#import "XNPRootListController.h"
#import <GameController/GameController.h>
#import <notify.h>

@interface XNPRootListController ()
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

    UIColor *xboxGreen = [UIColor colorWithRed:0.06 green:0.49 blue:0.06 alpha:1.0];
    self.view.tintColor = xboxGreen;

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

    self.statusDot = [[UIView alloc] initWithFrame:CGRectMake(18, 38, 16, 16)];
    self.statusDot.layer.cornerRadius = 8.0;
    self.statusDot.backgroundColor = [UIColor systemGrayColor];
    [card addSubview:self.statusDot];

    self.statusTitleLabel = [[UILabel alloc] initWithFrame:CGRectMake(46, 20, card.bounds.size.width - 62, 24)];
    self.statusTitleLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.statusTitleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    self.statusTitleLabel.text = @"Checking controller…";
    [card addSubview:self.statusTitleLabel];

    self.statusDetailLabel = [[UILabel alloc] initWithFrame:CGRectMake(46, 46, card.bounds.size.width - 62, 32)];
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
        NSArray<GCController *> *controllers = [GCController controllers];
        if (controllers.count > 0) {
            GCController *ctl = controllers.firstObject;
            NSString *name = ctl.vendorName ?: @"Xbox Wireless Controller";
            self.statusDot.backgroundColor = [UIColor colorWithRed:0.10 green:0.75 blue:0.22 alpha:1.0];
            self.statusTitleLabel.text = [NSString stringWithFormat:@"Connected: %@", name];
            self.statusDetailLabel.text = @"Ready for games, emulators & Xbox Remote Play.";
        } else {
            self.statusDot.backgroundColor = [UIColor systemGray3Color];
            self.statusTitleLabel.text = @"No Controller Connected";
            self.statusDetailLabel.text = @"Hold Pair on Xbox Nano and connect via Bluetooth below.";
        }
    });
}

- (void)refreshStatus {
    notify_post("com.fazebuns.xboxneo16/ReloadPrefs");
    [GCController startWirelessControllerDiscoveryWithCompletionHandler:nil];
    [self updateControllerStatus];
}

- (void)openBluetoothSettings {
    NSURL *url = [NSURL URLWithString:@"App-Prefs:root=Bluetooth"];
    [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
}

- (void)openGameControllerSettings {
    NSURL *url = [NSURL URLWithString:@"App-Prefs:root=General&path=GAME_CONTROLLER"];
    [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
}

- (void)openGitHub {
    NSURL *url = [NSURL URLWithString:@"https://github.com/FaZeBuns/XboxNeo16"];
    [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
}

@end
