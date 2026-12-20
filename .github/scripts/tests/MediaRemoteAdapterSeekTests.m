#import <Foundation/Foundation.h>
#import <math.h>
#import "private/MediaRemote.h"
#import "adapter/globals.h"

static double receivedPosition = -1;
static int completionWaits = 0;
static long environmentPosition = 12500000;
static void capturePosition(double seconds) { receivedPosition = seconds; }

@implementation MediaRemote
- (MRMediaRemoteSetElapsedTime_t)setElapsedTime { return capturePosition; }
@end

MediaRemote *g_mediaRemote;
void waitForCommandCompletion(void) { completionWaits++; }
void failf(NSString *format, ...) { NSLog(@"Unexpected adapter error: %@", format); abort(); }
long getEnvFuncParamLongSafe(NSString *name, int index, NSString *parameter) { return environmentPosition; }
void adapter_seek(long position);
void adapter_seek_env(void);

int main(void) {
    @autoreleasepool {
        g_mediaRemote = [MediaRemote new];
        adapter_seek_env();
        NSCAssert(fabs(receivedPosition - 12.5) < 0.0001, @"Wrong seek position");
        NSCAssert(completionWaits == 1, @"Adapter must wait for command delivery");
        adapter_seek(0);
        NSCAssert(receivedPosition == 0 && completionWaits == 2, @"Seeking to start failed");
        NSLog(@"Adapter seek conversion and completion wait passed (mock MediaRemote).");
    }
    return 0;
}
