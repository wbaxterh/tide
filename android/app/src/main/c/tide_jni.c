// JNI shim between Kotlin and the MoonBit core. Bytes in, bytes out.
// The core is single threaded: call these from the main thread only.
#include <jni.h>
#include <moonbit.h>

moonbit_bytes_t tide_first_frame(void);
moonbit_bytes_t tide_handle(moonbit_bytes_t request);

static int started = 0;

static jbyteArray to_java(JNIEnv *env, moonbit_bytes_t bytes) {
  jsize length = (jsize)Moonbit_array_length(bytes);
  jbyteArray out = (*env)->NewByteArray(env, length);
  (*env)->SetByteArrayRegion(env, out, 0, length, (const jbyte *)bytes);
  moonbit_decref(bytes);
  return out;
}

JNIEXPORT jbyteArray JNICALL
Java_com_hubersoftware_sudoku_TideCore_firstFrame(JNIEnv *env, jclass type) {
  (void)type;
  if (!started) {
    moonbit_init();
    started = 1;
  }
  return to_java(env, tide_first_frame());
}

JNIEXPORT jbyteArray JNICALL
Java_com_hubersoftware_sudoku_TideCore_handle(JNIEnv *env, jclass type,
                                              jbyteArray request) {
  (void)type;
  jsize length = (*env)->GetArrayLength(env, request);
  moonbit_bytes_t in = moonbit_make_bytes_raw((int32_t)length);
  (*env)->GetByteArrayRegion(env, request, 0, length, (jbyte *)in);
  return to_java(env, tide_handle(in)); // tide_handle releases `in`
}
