#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static NSString *const kOld = @"MRzefv";
static NSString *const kNew = @"ᴍƦᴢᴇꜰΛ";

static void (*orig_setText)(UILabel *, SEL, NSString *);
static void (*orig_setAttributedText)(UILabel *, SEL, NSAttributedString *);

static void new_setText(UILabel *self, SEL _cmd, NSString *text) {
    if ([text isKindOfClass:[NSString class]] &&
        [text rangeOfString:kOld options:NSCaseInsensitiveSearch].location != NSNotFound) {
        text = [text stringByReplacingOccurrencesOfString:kOld
                                               withString:kNew
                                                  options:NSCaseInsensitiveSearch
                                                    range:NSMakeRange(0, text.length)];
    }
    orig_setText(self, _cmd, text);
}

// Preserves colors/fonts (e.g. the orange name in "Made By:")
static void new_setAttributedText(UILabel *self, SEL _cmd, NSAttributedString *attr) {
    if ([attr isKindOfClass:[NSAttributedString class]] &&
        [attr.string rangeOfString:kOld options:NSCaseInsensitiveSearch].location != NSNotFound) {
        NSMutableAttributedString *m = [attr mutableCopy];
        NSUInteger pos = 0;
        while (pos < m.length) {
            NSRange r = [m.string rangeOfString:kOld
                                        options:NSCaseInsensitiveSearch
                                          range:NSMakeRange(pos, m.length - pos)];
            if (r.location == NSNotFound) break;
            [m replaceCharactersInRange:r withString:kNew];
            pos = r.location + kNew.length;
        }
        attr = m;
    }
    orig_setAttributedText(self, _cmd, attr);
}

// ---- "Made by" credit under the profile row on My Library ----
static NSString *const kVCMatch = @"Library";   // substring of the My Library view controller class name
static const CGFloat kCreditX = 16;             // points from screen left (under the Audiomack logo)
static const CGFloat kCreditY = 100;            // points from screen top (just under the logo/Plus bar)
static const NSInteger kCreditTag = 0x4D52;

static void (*orig_viewDidAppear)(UIViewController *, SEL, BOOL);

static UIScrollView *findScroll(UIView *v) {
    if ([v isKindOfClass:[UIScrollView class]]) return (UIScrollView *)v;
    for (UIView *s in v.subviews) {
        UIScrollView *r = findScroll(s);
        if (r) return r;
    }
    return nil;
}

static void addCredit(UIViewController *vc) {
    UIView *host = vc.view;   // fixed to the screen (the header bar doesn't scroll)
    if (!host || [host viewWithTag:kCreditTag]) return;

    NSString *prefix = @"Made by ";
    NSMutableAttributedString *a = [[NSMutableAttributedString alloc]
        initWithString:[prefix stringByAppendingString:kNew]
            attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:11 weight:UIFontWeightMedium],
                         NSForegroundColorAttributeName: [UIColor grayColor]}];
    [a addAttribute:NSForegroundColorAttributeName
              value:[UIColor orangeColor]
              range:NSMakeRange(prefix.length, kNew.length)];

    UILabel *l = [[UILabel alloc] init];
    l.tag = kCreditTag;
    l.attributedText = a;
    [l sizeToFit];

    // window coords -> host view coords
    CGPoint p = [host convertPoint:CGPointMake(kCreditX, kCreditY) fromView:nil];
    l.frame = CGRectMake(p.x, p.y, l.bounds.size.width, l.bounds.size.height);
    [host addSubview:l];
}

static void new_viewDidAppear(UIViewController *self, SEL _cmd, BOOL animated) {
    orig_viewDidAppear(self, _cmd, animated);
    if ([NSStringFromClass([self class]) containsString:kVCMatch]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ addCredit(self); });
    }
}

static void swizzle(Class c, SEL sel, IMP newImp, IMP *origOut) {
    Method m = class_getInstanceMethod(c, sel);
    if (!m) return;
    *origOut = method_getImplementation(m);
    // Replace on UILabel itself so subclasses inherit the hook
    if (!class_addMethod(c, sel, newImp, method_getTypeEncoding(m))) {
        method_setImplementation(m, newImp);
    }
}

// ---- Replace the AUDIOMACK footer image ("main_screen_footer") with text ----
// Same layout as the original: two stacked lines of fat letters stretched edge to edge,
// with the original center logo kept on top. DELvEK.NeT = "DELvE" over "K.NeT".
static NSString *const kFooterLine1 = @"DELvE";
static NSString *const kFooterLine2 = @"K.NeT";
static UIImage *gFooter;
static void (*orig_setImage)(UIImageView *, SEL, UIImage *);

// Draw one line stretched to fill `box` (cap height -> box height, text width -> box width)
static void drawStretched(NSString *text, CGRect box) {
    UIFont *font = [UIFont systemFontOfSize:100 weight:UIFontWeightBlack];
    NSDictionary *attrs = @{NSFontAttributeName: font,
                            NSForegroundColorAttributeName: [UIColor whiteColor]};
    CGSize ts = [text sizeWithAttributes:attrs];
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGContextSaveGState(c);
    CGContextTranslateCTM(c, box.origin.x, box.origin.y);
    CGContextScaleCTM(c, box.size.width / ts.width, box.size.height / font.capHeight);
    [text drawAtPoint:CGPointMake(0, -(font.ascender - font.capHeight)) withAttributes:attrs];
    CGContextRestoreGState(c);
}

static UIImage *makeFooter(UIImage *orig) {
    CGSize size = orig.size;
    UIGraphicsImageRendererFormat *f = [UIGraphicsImageRendererFormat preferredFormat];
    f.scale = orig.scale;
    f.opaque = NO;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:size format:f];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGFloat m = 2, gap = 3, w = size.width - 2 * m;
        CGFloat h = (size.height - 2 * m - gap) / 2;
        drawStretched(kFooterLine1, CGRectMake(m, m, w, h));
        drawStretched(kFooterLine2, CGRectMake(m, m + h + gap, w, h));

        // keep the original center logo (rounded square, clipped so letters don't leak in)
        CGRect logo = CGRectMake(size.width * 0.40, size.height * 0.26,
                                 size.width * 0.20, size.height * 0.50);
        CGContextRef c = ctx.CGContext;
        CGContextSaveGState(c);
        [[UIBezierPath bezierPathWithRoundedRect:logo cornerRadius:24] addClip];
        [orig drawInRect:CGRectMake(0, 0, size.width, size.height)];
        CGContextRestoreGState(c);
    }];
}

static BOOL isFooter(UIImage *img) {
    if (![img isKindOfClass:[UIImage class]] || img == gFooter) return NO;
    NSString *name = nil;
    @try { name = [img.imageAsset valueForKey:@"assetName"]; } @catch (__unused NSException *e) {}
    if ([name isEqualToString:@"main_screen_footer"]) return YES;
    // fallback: same size as the original asset (359 x 127 pt)
    return !name && fabs(img.size.width - 359) < 1 && fabs(img.size.height - 127) < 1;
}

static void new_setImage(UIImageView *self, SEL _cmd, UIImage *img) {
    if (isFooter(img)) {
        if (!gFooter) gFooter = makeFooter(img);
        img = gFooter;
    }
    orig_setImage(self, _cmd, img);
}

__attribute__((constructor))
static void init(void) {
    @autoreleasepool {
        Class c = [UILabel class];
        swizzle(c, @selector(setText:), (IMP)new_setText, (IMP *)&orig_setText);
        swizzle(c, @selector(setAttributedText:), (IMP)new_setAttributedText, (IMP *)&orig_setAttributedText);
        swizzle([UIViewController class], @selector(viewDidAppear:),
                (IMP)new_viewDidAppear, (IMP *)&orig_viewDidAppear);
        swizzle([UIImageView class], @selector(setImage:),
                (IMP)new_setImage, (IMP *)&orig_setImage);
    }
}
