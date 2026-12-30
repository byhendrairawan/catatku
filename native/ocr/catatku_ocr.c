// Jembatan kecil ke ONNX Runtime untuk pembaca struk di Windows dan Linux.
// Semua pengolahan gambar ada di Dart (lib/platform/ocr_engine.dart); di sini
// hanya memuat model dan menjalankannya.
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#include <windows.h>
#endif

#include "onnxruntime_c_api.h"

#ifdef _WIN32
#define API __declspec(dllexport)
#else
#define API __attribute__((visibility("default")))
#endif

typedef struct {
  const OrtApi* ort;
  OrtEnv* env;
  OrtSession* session;
  OrtMemoryInfo* memory;
} Model;

API void catatku_ocr_close(Model* m) {
  if (!m) return;
  if (m->memory) m->ort->ReleaseMemoryInfo(m->memory);
  if (m->session) m->ort->ReleaseSession(m->session);
  if (m->env) m->ort->ReleaseEnv(m->env);
  free(m);
}

// 1 bila berhasil. Pesan galatnya sengaja dibuang: pengguna tidak bisa
// berbuat apa-apa dengannya.
static int ok(const OrtApi* ort, OrtStatus* s) {
  if (!s) return 1;
  ort->ReleaseStatus(s);
  return 0;
}

#ifdef _WIN32
// Windows membawa onnxruntime.dll sendiri di System32, versi lama, dan bisa
// termuat lebih dulu. Karena itu milik Celengin dimuat dengan alamat lengkap,
// dari folder yang sama dengan pustaka ini.
static const OrtApiBase* api_base(void) {
  static const wchar_t name[] = L"onnxruntime.dll";
  wchar_t path[1024];
  HMODULE self, lib;
  if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
                              GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                          (LPCWSTR)&api_base, &self))
    return NULL;
  DWORD n = GetModuleFileNameW(self, path, 1024);
  while (n > 0 && path[n - 1] != L'\\' && path[n - 1] != L'/') n--;
  if (n == 0 || n + sizeof(name) / sizeof(name[0]) > 1024) return NULL;
  memcpy(path + n, name, sizeof(name));
  lib = LoadLibraryExW(path, NULL, LOAD_WITH_ALTERED_SEARCH_PATH);
  if (!lib) return NULL;
  typedef const OrtApiBase*(ORT_API_CALL * GetBase)(void);
  GetBase get = (GetBase)GetProcAddress(lib, "OrtGetApiBase");
  return get ? get() : NULL;
}
#else
static const OrtApiBase* api_base(void) { return OrtGetApiBase(); }
#endif

API Model* catatku_ocr_open(const uint8_t* data, int64_t size, int32_t threads) {
  const OrtApiBase* base = api_base();
  const OrtApi* ort = base ? base->GetApi(ORT_API_VERSION) : NULL;
  if (!ort) return NULL;
  Model* m = (Model*)calloc(1, sizeof(Model));
  if (!m) return NULL;
  m->ort = ort;
  OrtSessionOptions* o = NULL;
  int good = ok(ort, ort->CreateEnv(ORT_LOGGING_LEVEL_FATAL, "catatku", &m->env)) &&
             ok(ort, ort->DisableTelemetryEvents(m->env)) &&
             ok(ort, ort->CreateSessionOptions(&o)) &&
             ok(ort, ort->SetIntraOpNumThreads(o, threads)) &&
             ok(ort, ort->SetSessionGraphOptimizationLevel(o, ORT_ENABLE_ALL)) &&
             ok(ort, ort->CreateSessionFromArray(m->env, data, (size_t)size, o, &m->session)) &&
             ok(ort, ort->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &m->memory));
  if (o) ort->ReleaseSessionOptions(o);
  if (good) return m;
  catatku_ocr_close(m);
  return NULL;
}

// Menjalankan model dengan satu gambar 1 x 3 x tinggi x lebar. Hasilnya
// (dibebaskan dengan catatku_ocr_free) dan ukurannya ditulis ke [dims],
// paling banyak empat. NULL bila gagal.
API float* catatku_ocr_run(Model* m, float* pixels, int64_t height, int64_t width,
                           int64_t* dims) {
  const OrtApi* ort = m->ort;
  const int64_t shape[4] = {1, 3, height, width};
  OrtValue* in = NULL;
  OrtValue* out = NULL;
  OrtTensorTypeAndShapeInfo* info = NULL;
  OrtAllocator* alloc = NULL;
  char* in_name = NULL;
  char* out_name = NULL;
  float* result = NULL;
  float* values = NULL;
  size_t rank = 0, count = 0;
  if (ok(ort, ort->GetAllocatorWithDefaultOptions(&alloc)) &&
      ok(ort, ort->SessionGetInputName(m->session, 0, alloc, &in_name)) &&
      ok(ort, ort->SessionGetOutputName(m->session, 0, alloc, &out_name)) &&
      ok(ort, ort->CreateTensorWithDataAsOrtValue(
                  m->memory, pixels, (size_t)(3 * height * width) * sizeof(float),
                  shape, 4, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &in))) {
    const char* ins[1] = {in_name};
    const char* outs[1] = {out_name};
    const OrtValue* given[1] = {in};
    if (ok(ort, ort->Run(m->session, NULL, ins, given, 1, outs, 1, &out)) &&
        ok(ort, ort->GetTensorTypeAndShape(out, &info)) &&
        ok(ort, ort->GetDimensionsCount(info, &rank)) && rank <= 4 &&
        ok(ort, ort->GetDimensions(info, dims, rank)) &&
        ok(ort, ort->GetTensorShapeElementCount(info, &count)) &&
        ok(ort, ort->GetTensorMutableData(out, (void**)&values))) {
      for (size_t i = rank; i < 4; i++) dims[i] = 0;
      result = (float*)malloc(count * sizeof(float));
      if (result) memcpy(result, values, count * sizeof(float));
    }
  }
  if (info) ort->ReleaseTensorTypeAndShapeInfo(info);
  if (out) ort->ReleaseValue(out);
  if (in) ort->ReleaseValue(in);
  if (in_name) ok(ort, ort->AllocatorFree(alloc, in_name));
  if (out_name) ok(ort, ort->AllocatorFree(alloc, out_name));
  return result;
}

API void catatku_ocr_free(float* p) { free(p); }
