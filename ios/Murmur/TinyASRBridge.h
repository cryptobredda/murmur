#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
@interface MurmurTinyASRBridge : NSObject
+ (nullable NSString *)transcribeAudio:(NSURL *)audio model:(NSURL *)model vad:(NSURL *)vad cancelled:(BOOL (^)(void))cancelled error:(NSError **)error NS_SWIFT_NAME(transcribe(audio:model:vad:cancelled:));
@end
NS_ASSUME_NONNULL_END
