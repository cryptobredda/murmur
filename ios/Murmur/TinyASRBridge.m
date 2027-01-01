#import "TinyASRBridge.h"
#import <AVFoundation/AVFoundation.h>
#import "tinyasr.h"

static NSString * const Domain = @"MurmurTinyASR";
static NSError *Error(NSString *message) {
    return [NSError errorWithDomain:Domain code:1 userInfo:@{NSLocalizedDescriptionKey:message}];
}
static BOOL drain(tinyasr_file *file, NSMutableArray<NSString *> *words, NSError **error) {
    const char *raw;
    while ((raw=tinyasr_file_next(file)) != NULL) {
        NSString *json=[NSString stringWithUTF8String:raw];
        id list=json ? [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:error] : nil;
        if(![list isKindOfClass:[NSArray class]]){if(error)*error=Error(@"Invalid recognition event");return NO;}
        for(id item in list){
            if(![item isKindOfClass:[NSDictionary class]] || ![item[@"text"] isKindOfClass:[NSString class]]){if(error)*error=Error(@"Invalid recognized word");return NO;}
            [words addObject:item[@"text"]];
        }
    }
    return YES;
}
@implementation MurmurTinyASRBridge
+ (NSString *)transcribeAudio:(NSURL *)audio model:(NSURL *)model vad:(NSURL *)vad cancelled:(BOOL (^)(void))cancelled error:(NSError **)error {
    if(tinyasr_version()!=10 || cancelled()){if(error)*error=Error(@"Incompatible or cancelled local engine");return nil;}
    char nativeError[1024]={0};
    tinyasr_models *m=tinyasr_load_file(model.fileSystemRepresentation,vad.fileSystemRepresentation,nativeError,sizeof(nativeError));
    if(!m){if(error)*error=Error([NSString stringWithUTF8String:nativeError]?:@"Could not load local model");return nil;}
    tinyasr_set_threads(m,2);
    tinyasr_file *f=tinyasr_file_new(m,"en",4,nativeError,sizeof(nativeError));
    if(!f){tinyasr_free(m);if(error)*error=Error([NSString stringWithUTF8String:nativeError]?:@"Could not start local recognition");return nil;}
    NSError *failure=nil;
    AVAudioFile *input=[[AVAudioFile alloc] initForReading:audio commonFormat:AVAudioPCMFormatFloat32 interleaved:NO error:&failure];
    NSMutableArray<NSString *> *words=[NSMutableArray array];
    NSUInteger frames=0;
    // Native Murmur records PCM mono 16k; never mutate the original, and never guess a different format.
    if(!input||failure||input.processingFormat.sampleRate!=16000||input.processingFormat.channelCount!=1)failure=Error(@"Expected mono 16 kHz saved recording. Original retained.");
    if(!failure){
        AVAudioPCMBuffer *buf=[[AVAudioPCMBuffer alloc] initWithPCMFormat:input.processingFormat frameCapacity:5120];
        if(!buf)failure=Error(@"Audio buffer allocation failed");
        while(!failure&&input.framePosition<input.length){
            if(cancelled()){failure=Error(@"Recognition cancelled");break;}
            if(![input readIntoBuffer:buf error:&failure]||failure||buf.frameLength==0||!buf.floatChannelData){failure=failure?:Error(@"Saved audio could not be read");break;}
            tinyasr_file_push(f,buf.floatChannelData[0],buf.frameLength);frames+=buf.frameLength;
            if(!drain(f,words,&failure))break;
        }
        if(!failure&&!cancelled()){tinyasr_file_finish(f);drain(f,words,&failure);}
    }
    tinyasr_file_free(f);tinyasr_free(m);
    if(cancelled())failure=Error(@"Recognition cancelled");
    if(!failure && (frames!=(NSUInteger)input.length || words.count==0))failure=Error(@"No complete speech recognized. Original retained.");
    if(failure){if(error)*error=failure;return nil;}
    return [words componentsJoinedByString:@" "];
}
@end
