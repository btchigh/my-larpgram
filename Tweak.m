#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

static NSString *const kEnabledKey = @"lg_enabled";
static NSString *const kFindKey    = @"lg_find";
static NSString *const kReplaceKey = @"lg_replace";

static void LGSwizzle(Class cls, SEL origSel, SEL swizzSel) {
    Method orig = class_getInstanceMethod(cls, origSel);
    Method swizz = class_getInstanceMethod(cls, swizzSel);
    if (orig && swizz) {
        method_exchangeImplementations(orig, swizz);
    }
}

@implementation UILabel (LarpGram)
- (void)lg_setText:(NSString *)text {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    if (text.length > 0 && [d boolForKey:kEnabledKey]) {
        NSString *find = [d stringForKey:kFindKey];
        NSString *repl = [d stringForKey:kReplaceKey] ?: @"";
        if (find.length > 0 && [text containsString:find]) {
            text = [text stringByReplacingOccurrencesOfString:find withString:repl];
        }
    }
    [self lg_setText:text];
}
@end

@interface LGMenu : NSObject
+ (instancetype)shared;
- (void)attach;
@end

@implementation LGMenu

+ (instancetype)shared {
    static LGMenu *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ inst = [LGMenu new]; });
    return inst;
}

- (UIWindow *)keyWindow {
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if ([s isKindOfClass:[UIWindowScene class]]) {
            UIWindowScene *ws = (UIWindowScene *)s;
            for (UIWindow *w in ws.windows) {
                if (w.isKeyWindow) return w;
            }
            if (ws.windows.firstObject) return ws.windows.firstObject;
        }
    }
    return nil;
}

- (void)attach {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        UIWindow *win = [self keyWindow];
        if (!win) return;
        UILongPressGestureRecognizer *gr = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(onPress:)];
        gr.numberOfTouchesRequired = 3;
        gr.minimumPressDuration = 0.6;
        [win addGestureRecognizer:gr];
    });
}

- (void)onPress:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    UIViewController *vc = [self keyWindow].rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    if (!vc) return;

    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    BOOL enabled = [d boolForKey:kEnabledKey];

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"My LarpGram"
                                                                   message:enabled ? @"Статус: ВКЛ" : @"Статус: ВЫКЛ"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"Что заменить (например, имя или число)";
        tf.text = [d stringForKey:kFindKey] ?: @"";
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"На что заменить";
        tf.text = [d stringForKey:kReplaceKey] ?: @"";
    }];

    [alert addAction:[UIAlertAction actionWithTitle:@"Сохранить и включить" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [d setObject:alert.textFields[0].text ?: @"" forKey:kFindKey];
        [d setObject:alert.textFields[1].text ?: @"" forKey:kReplaceKey];
        [d setBool:YES forKey:kEnabledKey];
        [d synchronize];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:enabled ? @"Выключить" : @"Включить" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        [d setBool:!enabled forKey:kEnabledKey];
        [d synchronize];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Закрыть" style:UIAlertActionStyleCancel handler:nil]];
    [vc presentViewController:alert animated:YES completion:nil];
}

@end

__attribute__((constructor))
static void LGInit(void) {
    LGSwizzle([UILabel class], @selector(setText:), @selector(lg_setText:));
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *n) {
        static dispatch_once_t once;
        dispatch_once(&once, ^{ [[LGMenu shared] attach]; });
    }];
}
