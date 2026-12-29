# Pembaca struk untuk Windows dan Linux: ONNX Runtime + model PaddleOCR.
# Dipanggil dari windows/CMakeLists.txt dan linux/CMakeLists.txt.
cmake_minimum_required(VERSION 3.14)
project(catatku_ocr LANGUAGES C)

include(FetchContent)
set(ORT_VERSION "1.20.1")
set(ORT_URL "https://github.com/microsoft/onnxruntime/releases/download/v${ORT_VERSION}")
if(WIN32)
  FetchContent_Declare(onnxruntime
    URL "${ORT_URL}/onnxruntime-win-x64-${ORT_VERSION}.zip"
    URL_HASH SHA256=78d447051e48bd2e1e778bba378bec4ece11191c9e538cf7b2c4a4565e8f5581)
else()
  FetchContent_Declare(onnxruntime
    URL "${ORT_URL}/onnxruntime-linux-x64-${ORT_VERSION}.tgz"
    URL_HASH SHA256=67db4dc1561f1e3fd42e619575c82c601ef89849afc7ea85a003abbac1a1a105)
endif()
FetchContent_MakeAvailable(onnxruntime)

add_library(catatku_ocr SHARED catatku_ocr.c)
target_include_directories(catatku_ocr PRIVATE "${onnxruntime_SOURCE_DIR}/include")
if(WIN32)
  target_link_libraries(catatku_ocr PRIVATE "${onnxruntime_SOURCE_DIR}/lib/onnxruntime.lib")
  set(ORT_LIBRARY "${onnxruntime_SOURCE_DIR}/lib/onnxruntime.dll")
else()
  # Tautan ke nama .so.1, nama yang dicari saat dijalankan.
  set(ORT_LIBRARY "${onnxruntime_SOURCE_DIR}/lib/libonnxruntime.so.1")
  target_link_libraries(catatku_ocr PRIVATE "${ORT_LIBRARY}")
  set_target_properties(catatku_ocr PROPERTIES
    C_VISIBILITY_PRESET hidden
    BUILD_WITH_INSTALL_RPATH TRUE
    INSTALL_RPATH "$ORIGIN")
endif()

# Dipakai install.cmake. Berkas aslinya disalin memakai nama yang dicari saat
# dijalankan, bukan sebagai tautan.
get_filename_component(ORT_LIBRARY_FILE "${ORT_LIBRARY}" REALPATH)
get_filename_component(ORT_LIBRARY_NAME "${ORT_LIBRARY}" NAME)
set(CATATKU_ORT_FILE "${ORT_LIBRARY_FILE}" PARENT_SCOPE)
set(CATATKU_ORT_LICENSES
  "${onnxruntime_SOURCE_DIR}/LICENSE"
  "${onnxruntime_SOURCE_DIR}/ThirdPartyNotices.txt" PARENT_SCOPE)
set(CATATKU_ORT_NAME "${ORT_LIBRARY_NAME}" PARENT_SCOPE)
