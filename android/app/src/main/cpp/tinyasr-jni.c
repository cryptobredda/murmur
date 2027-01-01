#include <jni.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include "tinyasr.h"
#include "tinylid.h"

// Each handle is owned exclusively by NativeSpeech's single inference worker.
typedef struct {
    tinyasr_models *models;
    TinylidModel *lid;
    tinyasr_file *file;
} Recognizer;

#define JNI(name) Java_app_murmur_mobile_TinyAsrRecognizer_##name
#define ENV (*env)
static void fail(JNIEnv *env, const char *message) {
    if (!ENV->ExceptionCheck(env))
        ENV->ThrowNew(env, ENV->FindClass(env, "java/io/IOException"), message);
}

static void release(Recognizer *r) {
    if (!r) return;
    tinyasr_file_free(r->file);
    tinylid_free(r->lid);
    tinyasr_free(r->models);
    free(r);
}

JNIEXPORT jlong JNICALL JNI(create)(JNIEnv *env, jclass cls, jstring asrPath, jstring vadPath,
                                     jbyteArray lidBytes, jbyteArray vadBytes, jint version) {
    if (tinyasr_version() < (uint32_t)version) {
        fail(env, "This TinyASR pack needs a newer app version.");
        return 0;
    }
    Recognizer *r = calloc(1, sizeof(*r));
    if (!r) { fail(env, "Insufficient memory for TinyASR."); return 0; }
    const char *asr = ENV->GetStringUTFChars(env, asrPath, NULL);
    const char *vad = asr ? ENV->GetStringUTFChars(env, vadPath, NULL) : NULL;
    if (vad) {
        r->models = tinyasr_load_file(asr, vad, NULL, 0);
        ENV->ReleaseStringUTFChars(env, vadPath, vad);
    }
    if (asr) ENV->ReleaseStringUTFChars(env, asrPath, asr);
    if (!r->models) goto invalid;

    jbyte *bytes = ENV->GetByteArrayElements(env, lidBytes, NULL);
    if (!bytes) goto invalid;
    r->lid = tinylid_load((uint8_t *)bytes, ENV->GetArrayLength(env, lidBytes));
    ENV->ReleaseByteArrayElements(env, lidBytes, bytes, JNI_ABORT);
    if (!r->lid) goto invalid;
    bytes = ENV->GetByteArrayElements(env, vadBytes, NULL);
    if (!bytes) goto invalid;
    int status = tinylid_set_vad(r->lid, (uint8_t *)bytes, ENV->GetArrayLength(env, vadBytes));
    ENV->ReleaseByteArrayElements(env, vadBytes, bytes, JNI_ABORT);
    if (status != 0) goto invalid;
    tinyasr_set_threads(r->models, 2);
    return (jlong)(intptr_t)r;
invalid:
    release(r);
    fail(env, "Cannot load TinyASR. Remove this download and try again.");
    return 0;
}

JNIEXPORT jstring JNICALL JNI(detect)(JNIEnv *env, jclass cls, jlong handle, jfloatArray pcm, jint count) {
    Recognizer *r = (Recognizer *)(intptr_t)handle;
    if (count < 0 || count > ENV->GetArrayLength(env, pcm)) {
        fail(env, "Invalid language detection buffer.");
        return NULL;
    }
    jfloat *audio = ENV->GetFloatArrayElements(env, pcm, NULL);
    if (!audio) return NULL;
    char code[32];
    float score = 0;
    int found = tinylid_detect(r->lid, audio, count, "en,ru,uk", code, sizeof code, &score);
    ENV->ReleaseFloatArrayElements(env, pcm, audio, JNI_ABORT);
    if (found < 0) { fail(env, "TinyASR language detection failed."); return NULL; }
    return ENV->NewStringUTF(env, found && score >= 0.4f ? code : "");
}

JNIEXPORT void JNICALL JNI(start)(JNIEnv *env, jclass cls, jlong handle, jstring language, jint beam, jbyteArray hints) {
    Recognizer *r = (Recognizer *)(intptr_t)handle;
    const char *code = ENV->GetStringUTFChars(env, language, NULL);
    if (!code) return;
    tinyasr_file_free(r->file);
    r->file = tinyasr_file_new(r->models, code, beam, NULL, 0);
    ENV->ReleaseStringUTFChars(env, language, code);
    if (!r->file) { fail(env, "Choose English, Russian or Ukrainian for TinyASR."); return; }
    if (hints) {
        jbyte *data = ENV->GetByteArrayElements(env, hints, NULL);
        if (!data) return;
        jsize len = ENV->GetArrayLength(env, hints);
        if (len && data[len-1] == 0)
            tinyasr_file_set_context(r->file, NULL, (const char *)data, NULL, 0);
        ENV->ReleaseByteArrayElements(env, hints, data, JNI_ABORT);
    }
}

JNIEXPORT void JNICALL JNI(push)(JNIEnv *env, jclass cls, jlong handle, jfloatArray pcm) {
    Recognizer *r = (Recognizer *)(intptr_t)handle;
    if (!pcm) { tinyasr_file_finish(r->file); return; }
    jfloat *audio = ENV->GetFloatArrayElements(env, pcm, NULL);
    if (!audio) return;
    tinyasr_file_push(r->file, audio, ENV->GetArrayLength(env, pcm));
    ENV->ReleaseFloatArrayElements(env, pcm, audio, JNI_ABORT);
}

// Copy standard UTF-8 before the next API call invalidates the returned JSON.
JNIEXPORT jbyteArray JNICALL JNI(next)(JNIEnv *env, jclass cls, jlong handle) {
    Recognizer *r = (Recognizer *)(intptr_t)handle;
    const char *json = tinyasr_file_next(r->file);
    if (!json) return NULL;
    jsize n = (jsize)strlen(json);
    jbyteArray result = ENV->NewByteArray(env, n);
    if (result) ENV->SetByteArrayRegion(env, result, 0, n, (const jbyte *)json);
    return result;
}

JNIEXPORT void JNICALL JNI(destroy)(JNIEnv *env, jclass cls, jlong handle) {
    release((Recognizer *)(intptr_t)handle);
}
