#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>

@interface XNPRootListController : PSListController
- (void)openLiveTester;
- (void)openBluetoothSettings;
- (void)refreshStatus;
- (void)openGitHub;
@end

@interface XNPRemapperListController : PSListController
- (void)applyNintendoPreset;
- (void)resetRemaps;
@end
