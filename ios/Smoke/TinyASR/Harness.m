#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <Foundation/Foundation.h>
#import <mach/mach_time.h>
#include <time.h>
#include "tinyasr.h"

static BOOL drain(tinyasr_file *f, NSMutableArray<NSString *> *words, NSString **err) {
    const char *raw;
    while ((raw=tinyasr_file_next(f)) != NULL) {
        NSData *data=[[NSString stringWithUTF8String:raw] dataUsingEncoding:NSUTF8StringEncoding];
        NSError *error=nil;
        id list=[NSJSONSerialization JSONObjectWithData:data options:0 error:&error];
        if(error || ![list isKindOfClass:[NSArray class]]){*err=@"Invalid event JSON"; return NO;}
        for(id item in list){
            if(![item isKindOfClass:[NSDictionary class]] || ![item[@"text"] isKindOfClass:[NSString class]]){*err=@"Invalid word event";return NO;}
            [words addObject:item[@"text"]];
        }
    }
    return YES;
}

static NSDictionary *run(void) {
    NSTimeInterval begin=NSProcessInfo.processInfo.systemUptime;
    NSMutableDictionary *r=[@{@"api":@(tinyasr_version()), @"status":@"failed", @"platform":@"native iOS simulator standalone", @"language":@"en", @"threads":@2} mutableCopy];
    if(tinyasr_version()!=10){r[@"error"]=@"Unexpected API";return r;}
    NSBundle *bundle=NSBundle.mainBundle;
    NSString *asr=[bundle pathForResource:@"english" ofType:@"tzf"], *vad=[bundle pathForResource:@"silero_vad" ofType:@"onnx"], *wav=[bundle pathForResource:@"synthetic" ofType:@"wav"];
    if(!asr||!vad||!wav){r[@"error"]=@"Missing bundled QA fixture or model";return r;}
    // Persist the original before opening the recogniser; errors must not discard it.
    NSURL *documents=[NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *retained=[documents URLByAppendingPathComponent:@"retained.wav"];
    NSError *copyError=nil;
    if([NSFileManager.defaultManager fileExistsAtPath:retained.path] && ![NSFileManager.defaultManager removeItemAtURL:retained error:&copyError]){r[@"error"]=@"Could not reset QA-only retained file"; return r;}
    if(![NSFileManager.defaultManager copyItemAtURL:[NSURL fileURLWithPath:wav] toURL:retained error:&copyError]){r[@"error"]=@"Could not retain original WAV"; return r;}
    wav=retained.path;
    char nativeError[1024]={0};
    tinyasr_models *m=tinyasr_load_file(asr.fileSystemRepresentation,vad.fileSystemRepresentation,nativeError,sizeof(nativeError));
    if(!m){r[@"error"]=[NSString stringWithUTF8String:nativeError]?:@"Could not load model";return r;}
    NSMutableArray *langs=[NSMutableArray array];
    for(uint32_t i=0;i<tinyasr_lang_count(m);i++){const char *l=tinyasr_lang(m,i);if(l)[langs addObject:[NSString stringWithUTF8String:l]];}
    r[@"languages"]=langs; r[@"modelLoadSeconds"]=@(NSProcessInfo.processInfo.systemUptime-begin);
    tinyasr_set_threads(m,2);
    tinyasr_file *f=tinyasr_file_new(m,"en",4,nativeError,sizeof(nativeError));
    if(!f){r[@"error"]=[NSString stringWithUTF8String:nativeError]?:@"Could not create file session";tinyasr_free(m);return r;}
    NSError *error=nil; AVAudioFile *audio=[[AVAudioFile alloc] initForReading:[NSURL fileURLWithPath:wav] commonFormat:AVAudioPCMFormatFloat32 interleaved:NO error:&error];
    NSString *failure=nil;
    NSUInteger frames=0; NSMutableArray<NSString *> *words=[NSMutableArray array];
    NSTimeInterval infer=NSProcessInfo.processInfo.systemUptime;
    if(!audio||error||audio.processingFormat.sampleRate!=16000||audio.processingFormat.channelCount!=1)failure=@"Expected native mono 16 kHz WAV reader";
    if(!failure){
        AVAudioPCMBuffer *buf=[[AVAudioPCMBuffer alloc] initWithPCMFormat:audio.processingFormat frameCapacity:5120];
        if(!buf)failure=@"Audio buffer allocation failed";
        while(!failure&&audio.framePosition<audio.length){
            if(![audio readIntoBuffer:buf error:&error]||error){failure=@"WAV read failed";break;}
            if(buf.frameLength==0||!buf.floatChannelData){failure=@"Unexpected empty/non-float buffer";break;}
            tinyasr_file_push(f,buf.floatChannelData[0],buf.frameLength);frames+=buf.frameLength;
            if(!drain(f,words,&failure))break;
        }
        if(!failure){tinyasr_file_finish(f);drain(f,words,&failure);}
    }
    r[@"frames"]=@(frames);r[@"audioSeconds"]=@((double)frames/16000.0);r[@"inferenceSeconds"]=@(NSProcessInfo.processInfo.systemUptime-infer);r[@"raw"]=[words componentsJoinedByString:@" "];
    if(!failure&&frames==(NSUInteger)audio.length&&words.count>0)r[@"status"]=@"complete";else r[@"error"]=failure?:@"Missing words or incomplete input";
    tinyasr_file_free(f);tinyasr_free(m);return r;
}

@interface QAHarness : UIResponder <UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation QAHarness
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];UIViewController *v=[[UIViewController alloc] init];v.view.backgroundColor=UIColor.systemBackgroundColor;UILabel *l=[[UILabel alloc] initWithFrame:CGRectMake(20,80,320,140)];l.numberOfLines=0;l.text=@"TinyASR local English QA – computing";[v.view addSubview:l];self.window.rootViewController=v;[self.window makeKeyAndVisible];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{ @autoreleasepool {
        NSDictionary *r=run(); NSURL *dir=[NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;NSData *data=[NSJSONSerialization dataWithJSONObject:r options:NSJSONWritingPrettyPrinted error:nil];if(data)[data writeToURL:[dir URLByAppendingPathComponent:@"result.json"] atomically:YES];
        dispatch_async(dispatch_get_main_queue(),^{l.text=[NSString stringWithFormat:@"TinyASR QA: %@\n%@",r[@"status"],r[@"raw"]?:r[@"error"]];});
    }});return YES;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(QAHarness.class));}}