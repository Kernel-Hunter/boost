// The picture of Boost in the Dock while Boost is closed.
//
// The Dock remembers the icon an app was built with, and macOS puts a tile behind that
// one. It loads this small bundle for a closed app, which is how Apple lets an app draw
// its own place in the Dock. It shows the icon that FileIcon gave to the app. It reads
// nothing else, and the Dock's helper runs it, never Boost.
#import <AppKit/AppKit.h>

@interface BoostDockTile : NSObject <NSDockTilePlugIn>
@property (strong) NSDockTile *tile;
@end

@implementation BoostDockTile
- (NSBundle *)app {
    // Boost.app/Contents/PlugIns/DockTile.docktileplugin
    NSString *path = [NSBundle bundleForClass:self.class].bundlePath;
    for (int i = 0; i < 3; i++) path = path.stringByDeletingLastPathComponent;
    return [NSBundle bundleWithPath:path];
}

// The icon as FileIcon wrote it, in the resource fork of the file "Icon\r". Asking macOS
// for the app's icon instead gives a blank one while it makes its own copies anew.
- (NSImage *)picture {
    NSData *fork = [NSData dataWithContentsOfFile:[self.app.bundlePath stringByAppendingPathComponent:@"Icon\r/..namedfork/rsrc"]];
    if (fork.length < 20) return nil;
    uint32_t start = CFSwapInt32BigToHost(*(const uint32_t *)fork.bytes);
    if ((uint64_t)start + 4 > fork.length) return nil;
    uint32_t size;
    [fork getBytes:&size range:NSMakeRange(start, 4)];
    size = CFSwapInt32BigToHost(size);
    if ((uint64_t)start + 4 + size > fork.length) return nil;
    return [[NSImage alloc] initWithData:[fork subdataWithRange:NSMakeRange(start + 4, size)]];
}

- (void)setDockTile:(NSDockTile *)tile {
    NSDistributedNotificationCenter *center = NSDistributedNotificationCenter.defaultCenter;
    [center removeObserver:self];
    self.tile = tile;
    if (!tile) return;
    [center addObserver:self selector:@selector(show) name:[self.app.bundleIdentifier stringByAppendingString:@".icon"] object:nil];
    [self show];
}

- (void)show {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSImage *picture = self.picture;
        if (picture) {
            // The Dock leaves this much around an icon it draws itself.
            NSRect whole = NSMakeRect(0, 0, self.tile.size.width, self.tile.size.height);
            NSView *view = [[NSView alloc] initWithFrame:whole];
            NSImageView *image = [[NSImageView alloc] initWithFrame:NSInsetRect(whole, whole.size.width * 0.055, whole.size.height * 0.055)];
            image.imageScaling = NSImageScaleProportionallyUpOrDown;
            image.image = picture;
            [view addSubview:image];
            self.tile.contentView = view;
        } else {
            self.tile.contentView = nil;
        }
        [self.tile display];
    });
}

- (void)dealloc { [NSDistributedNotificationCenter.defaultCenter removeObserver:self]; }
@end
