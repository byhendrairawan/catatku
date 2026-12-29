# Menaruh pembaca struk ke dalam paket aplikasi. Di-include setelah folder
# tujuannya (INSTALL_BUNDLE_*) ditentukan.
install(TARGETS catatku_ocr
  RUNTIME DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" COMPONENT Runtime
  LIBRARY DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" COMPONENT Runtime)
install(FILES "${CATATKU_ORT_FILE}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
  RENAME "${CATATKU_ORT_NAME}" COMPONENT Runtime)
install(DIRECTORY "${CMAKE_CURRENT_LIST_DIR}/models/"
  DESTINATION "${INSTALL_BUNDLE_DATA_DIR}/ocr" COMPONENT Runtime)
install(FILES ${CATATKU_ORT_LICENSES}
  DESTINATION "${INSTALL_BUNDLE_DATA_DIR}/ocr/onnxruntime" COMPONENT Runtime)

# ONNX Runtime butuh pustaka C++ Microsoft yang cukup baru. Disertakan supaya
# tidak bergantung pada versi yang kebetulan ada di komputer pengguna.
if(WIN32)
  set(CMAKE_INSTALL_SYSTEM_RUNTIME_LIBS_SKIP TRUE)
  include(InstallRequiredSystemLibraries)
  if(NOT CMAKE_INSTALL_SYSTEM_RUNTIME_LIBS)
    message(FATAL_ERROR "Pustaka C++ Microsoft tidak ditemukan")
  endif()
  install(FILES ${CMAKE_INSTALL_SYSTEM_RUNTIME_LIBS}
    DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" COMPONENT Runtime)
endif()
