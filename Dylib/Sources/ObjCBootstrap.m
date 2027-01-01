#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>

@interface RezkaCDNSwizzleBridge : NSObject
+ (NSURL *)rewriteURL:(NSURL *)url;
+ (NSURLRequest *)rewriteRequest:(NSURLRequest *)request;
+ (NSData *)rewritePlaylistData:(NSData *)data;
+ (NSURL *)rewriteInfuseOpenURL:(NSURL *)url;
+ (void)attachSettingsButtonIfNeededTo:(UIViewController *)vc;
+ (nullable UIBarButtonItem *)associatedProfileButtonFor:(UINavigationItem *)navItem;
+ (void)startBackgroundHealthCheck;
@end

static Class _Nullable RezkaBridgeClass(void) {
    return NSClassFromString(@"RezkaCDNSwizzleBridge");
}

static void RezkaSwizzleInstanceMethod(Class cls, SEL origSel, SEL swizSel) {
    if (!cls) return;
    Method origMethod = class_getInstanceMethod(cls, origSel);
    Method swizMethod = class_getInstanceMethod(cls, swizSel);
    if (!origMethod || !swizMethod) return;

    IMP origIMP = method_getImplementation(origMethod);
    IMP swizIMP = method_getImplementation(swizMethod);
    const char *origTypes = method_getTypeEncoding(origMethod);
    const char *swizTypes = method_getTypeEncoding(swizMethod);

    // Ensure both selectors have direct entries on `cls` (safe for private class-cluster subclasses like __NSURLSessionLocal)
    class_addMethod(cls, origSel, origIMP, origTypes);
    class_addMethod(cls, swizSel, swizIMP, swizTypes);

    Method directOrig = class_getInstanceMethod(cls, origSel);
    Method directSwiz = class_getInstanceMethod(cls, swizSel);
    if (directOrig && directSwiz) {
        method_exchangeImplementations(directOrig, directSwiz);
    }
}

static void RezkaSwizzleSessionSelector(Class baseCls, Class concreteCls, SEL origSel, SEL swizSel) {
    if (concreteCls && concreteCls != baseCls &&
        class_getInstanceMethod(concreteCls, origSel) != class_getInstanceMethod(baseCls, origSel)) {
        RezkaSwizzleInstanceMethod(concreteCls, origSel, swizSel);
    } else {
        RezkaSwizzleInstanceMethod(baseCls, origSel, swizSel);
    }
}

static void RezkaSwizzleClassMethod(Class cls, SEL origSel, SEL swizSel) {
    if (!cls) return;
    Class meta = object_getClass(cls);
    RezkaSwizzleInstanceMethod(meta, origSel, swizSel);
}

#pragma mark - NSURLSession Hooks (Alamofire, downloads, direct fetches)

@implementation NSURLSession (RezkaCDNSwitcher)

- (NSURLSessionDataTask *)rezka_dataTaskWithRequest:(NSURLRequest *)request {
    Class b = RezkaBridgeClass();
    NSURLRequest *next = b ? [b rewriteRequest:request] : request;
    return [self rezka_dataTaskWithRequest:next];
}

- (NSURLSessionDataTask *)rezka_dataTaskWithRequest:(NSURLRequest *)request
                                  completionHandler:(void (^)(NSData * _Nullable, NSURLResponse * _Nullable, NSError * _Nullable))completionHandler {
    Class b = RezkaBridgeClass();
    NSURLRequest *next = b ? [b rewriteRequest:request] : request;
    return [self rezka_dataTaskWithRequest:next completionHandler:completionHandler];
}

- (NSURLSessionDataTask *)rezka_dataTaskWithURL:(NSURL *)url {
    Class b = RezkaBridgeClass();
    NSURL *next = b ? [b rewriteURL:url] : url;
    return [self rezka_dataTaskWithURL:next];
}

- (NSURLSessionDataTask *)rezka_dataTaskWithURL:(NSURL *)url
                              completionHandler:(void (^)(NSData * _Nullable, NSURLResponse * _Nullable, NSError * _Nullable))completionHandler {
    Class b = RezkaBridgeClass();
    NSURL *next = b ? [b rewriteURL:url] : url;
    return [self rezka_dataTaskWithURL:next completionHandler:completionHandler];
}

- (NSURLSessionDownloadTask *)rezka_downloadTaskWithRequest:(NSURLRequest *)request {
    Class b = RezkaBridgeClass();
    NSURLRequest *next = b ? [b rewriteRequest:request] : request;
    return [self rezka_downloadTaskWithRequest:next];
}

- (NSURLSessionDownloadTask *)rezka_downloadTaskWithRequest:(NSURLRequest *)request
                                          completionHandler:(void (^)(NSURL * _Nullable, NSURLResponse * _Nullable, NSError * _Nullable))completionHandler {
    Class b = RezkaBridgeClass();
    NSURLRequest *next = b ? [b rewriteRequest:request] : request;
    return [self rezka_downloadTaskWithRequest:next completionHandler:completionHandler];
}

- (NSURLSessionDownloadTask *)rezka_downloadTaskWithURL:(NSURL *)url {
    Class b = RezkaBridgeClass();
    NSURL *next = b ? [b rewriteURL:url] : url;
    return [self rezka_downloadTaskWithURL:next];
}

- (NSURLSessionDownloadTask *)rezka_downloadTaskWithURL:(NSURL *)url
                                      completionHandler:(void (^)(NSURL * _Nullable, NSURLResponse * _Nullable, NSError * _Nullable))completionHandler {
    Class b = RezkaBridgeClass();
    NSURL *next = b ? [b rewriteURL:url] : url;
    return [self rezka_downloadTaskWithURL:next completionHandler:completionHandler];
}

@end

#pragma mark - AVFoundation Hooks (AVURLAsset, AVPlayerItem, CustomAVAssetResourceLoaderDelegate)

@implementation AVURLAsset (RezkaCDNSwitcher)

+ (instancetype)rezka_URLAssetWithURL:(NSURL *)URL options:(NSDictionary<NSString *, id> *)options {
    Class b = RezkaBridgeClass();
    NSURL *next = (b && URL) ? [b rewriteURL:URL] : URL;
    return [self rezka_URLAssetWithURL:next options:options];
}

- (instancetype)rezka_initWithURL:(NSURL *)URL options:(NSDictionary<NSString *, id> *)options {
    Class b = RezkaBridgeClass();
    NSURL *next = (b && URL) ? [b rewriteURL:URL] : URL;
    return [self rezka_initWithURL:next options:options];
}

@end

@implementation AVPlayerItem (RezkaCDNSwitcher)

- (instancetype)rezka_initWithURL:(NSURL *)URL {
    Class b = RezkaBridgeClass();
    NSURL *next = (b && URL) ? [b rewriteURL:URL] : URL;
    return [self rezka_initWithURL:next];
}

@end

@implementation AVAssetResourceLoadingDataRequest (RezkaCDNSwitcher)

- (void)rezka_respondWithData:(NSData *)data {
    Class b = RezkaBridgeClass();
    NSData *next = (b && data) ? [b rewritePlaylistData:data] : data;
    [self rezka_respondWithData:next];
}

@end

@implementation AVAssetResourceLoadingRequest (RezkaCDNSwitcher)

- (void)rezka_setRedirect:(NSURLRequest *)redirect {
    Class b = RezkaBridgeClass();
    NSURLRequest *next = (b && redirect) ? [b rewriteRequest:redirect] : redirect;
    [self rezka_setRedirect:next];
}

@end

#pragma mark - UIApplication Hook (Infuse external player URLs)

@implementation UIApplication (RezkaCDNSwitcher)

- (void)rezka_openURL:(NSURL *)url
              options:(NSDictionary<UIApplicationOpenExternalURLOptionsKey, id> *)options
    completionHandler:(void (^)(BOOL success))completion {
    Class b = RezkaBridgeClass();
    NSURL *next = (b && url) ? [b rewriteInfuseOpenURL:url] : url;
    [self rezka_openURL:next options:options completionHandler:completion];
}

@end

#pragma mark - UIViewController & UINavigationItem Hooks (Profile Top-Left CDN Button)

@implementation UIViewController (RezkaCDNSwitcher)

- (void)rezka_viewWillAppear:(BOOL)animated {
    [self rezka_viewWillAppear:animated];
    Class b = RezkaBridgeClass();
    if (b) {
        [b attachSettingsButtonIfNeededTo:self];
    }
}

- (void)rezka_viewDidAppear:(BOOL)animated {
    [self rezka_viewDidAppear:animated];
    Class b = RezkaBridgeClass();
    if (b) {
        [b attachSettingsButtonIfNeededTo:self];
    }
}

- (void)rezka_viewDidLayoutSubviews {
    [self rezka_viewDidLayoutSubviews];
    Class b = RezkaBridgeClass();
    if (b) {
        [b attachSettingsButtonIfNeededTo:self];
    }
}

@end

@implementation UINavigationItem (RezkaCDNSwitcher)

- (void)rezka_setLeftBarButtonItem:(UIBarButtonItem *)item animated:(BOOL)animated {
    Class b = RezkaBridgeClass();
    if (b && (!item || item.tag != 948271)) {
        UIBarButtonItem *cdnBtn = [b associatedProfileButtonFor:self];
        if (cdnBtn) {
            if (!item) {
                [self rezka_setLeftBarButtonItem:cdnBtn animated:animated];
                return;
            }
            [self rezka_setLeftBarButtonItems:@[cdnBtn, item] animated:animated];
            return;
        }
    }
    [self rezka_setLeftBarButtonItem:item animated:animated];
}

- (void)rezka_setLeftBarButtonItems:(NSArray<UIBarButtonItem *> *)items animated:(BOOL)animated {
    Class b = RezkaBridgeClass();
    if (b) {
        UIBarButtonItem *cdnBtn = [b associatedProfileButtonFor:self];
        if (cdnBtn) {
            BOOL hasCDN = NO;
            for (UIBarButtonItem *it in items) {
                if (it.tag == 948271) {
                    hasCDN = YES;
                    break;
                }
            }
            if (!hasCDN) {
                NSMutableArray<UIBarButtonItem *> *merged = [NSMutableArray arrayWithObject:cdnBtn];
                if (items.count > 0) {
                    [merged addObjectsFromArray:items];
                }
                [self rezka_setLeftBarButtonItems:merged animated:animated];
                return;
            }
        }
    }
    [self rezka_setLeftBarButtonItems:items animated:animated];
}

@end

#pragma mark - Constructor Entry Point

__attribute__((constructor))
static void RezkaCDNSwitcherInitialize(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        // 1. NSURLSession (handles CFNetwork's __NSURLSessionLocal concrete subclass used by Alamofire & URLSession)
        Class baseSessionCls = [NSURLSession class];
        Class localSessionCls = [[NSURLSession sharedSession] class];
        RezkaSwizzleSessionSelector(baseSessionCls, localSessionCls, @selector(dataTaskWithRequest:), @selector(rezka_dataTaskWithRequest:));
        RezkaSwizzleSessionSelector(baseSessionCls, localSessionCls, @selector(dataTaskWithRequest:completionHandler:), @selector(rezka_dataTaskWithRequest:completionHandler:));
        RezkaSwizzleSessionSelector(baseSessionCls, localSessionCls, @selector(dataTaskWithURL:), @selector(rezka_dataTaskWithURL:));
        RezkaSwizzleSessionSelector(baseSessionCls, localSessionCls, @selector(dataTaskWithURL:completionHandler:), @selector(rezka_dataTaskWithURL:completionHandler:));
        RezkaSwizzleSessionSelector(baseSessionCls, localSessionCls, @selector(downloadTaskWithRequest:), @selector(rezka_downloadTaskWithRequest:));
        RezkaSwizzleSessionSelector(baseSessionCls, localSessionCls, @selector(downloadTaskWithRequest:completionHandler:), @selector(rezka_downloadTaskWithRequest:completionHandler:));
        RezkaSwizzleSessionSelector(baseSessionCls, localSessionCls, @selector(downloadTaskWithURL:), @selector(rezka_downloadTaskWithURL:));
        RezkaSwizzleSessionSelector(baseSessionCls, localSessionCls, @selector(downloadTaskWithURL:completionHandler:), @selector(rezka_downloadTaskWithURL:completionHandler:));

        // 2. AVFoundation playback & custom HLS resource loader
        RezkaSwizzleClassMethod([AVURLAsset class], @selector(URLAssetWithURL:options:), @selector(rezka_URLAssetWithURL:options:));
        RezkaSwizzleInstanceMethod([AVURLAsset class], @selector(initWithURL:options:), @selector(rezka_initWithURL:options:));
        RezkaSwizzleInstanceMethod([AVPlayerItem class], @selector(initWithURL:), @selector(rezka_initWithURL:));
        RezkaSwizzleInstanceMethod([AVAssetResourceLoadingDataRequest class], @selector(respondWithData:), @selector(rezka_respondWithData:));
        RezkaSwizzleInstanceMethod([AVAssetResourceLoadingRequest class], @selector(setRedirect:), @selector(rezka_setRedirect:));

        // 3. Infuse deep links
        RezkaSwizzleInstanceMethod([UIApplication class], @selector(openURL:options:completionHandler:), @selector(rezka_openURL:options:completionHandler:));

        // 4. Profile screen top-left CDN button + SwiftUI toolbar reconciliation guard
        RezkaSwizzleInstanceMethod([UIViewController class], @selector(viewWillAppear:), @selector(rezka_viewWillAppear:));
        RezkaSwizzleInstanceMethod([UIViewController class], @selector(viewDidAppear:), @selector(rezka_viewDidAppear:));
        RezkaSwizzleInstanceMethod([UIViewController class], @selector(viewDidLayoutSubviews), @selector(rezka_viewDidLayoutSubviews));
        RezkaSwizzleInstanceMethod([UINavigationItem class], @selector(setLeftBarButtonItem:animated:), @selector(rezka_setLeftBarButtonItem:animated:));
        RezkaSwizzleInstanceMethod([UINavigationItem class], @selector(setLeftBarButtonItems:animated:), @selector(rezka_setLeftBarButtonItems:animated:));

        // 5. Silent background cdns.json sync + auto-failover if selected node went offline
        dispatch_async(dispatch_get_main_queue(), ^{
            Class b = RezkaBridgeClass();
            if (b) {
                [b startBackgroundHealthCheck];
            }
        });
    });
}
