#include "key_vault.h"

#include <libsecret/secret.h>

// Sama dengan atribut plugin flutter_secure_storage_linux supaya kunci yang
// sudah tersimpan oleh versi sebelumnya tetap terbaca. Nama skema tidak
// dicocokkan: plugin itu menyimpan atribut xdg:schema yang rusak (penunjuk ke
// string yang sudah berubah), jadi yang dicocokkan hanya atribut "account".
#define KV_LABEL APPLICATION_ID "/FlutterSecureStorage"
#define KV_ACCOUNT APPLICATION_ID ".secureStorage"

static const SecretSchema* kv_schema() {
  static const SecretSchema schema = {
      KV_LABEL,
      SECRET_SCHEMA_DONT_MATCH_NAME,
      {
          {"account", SECRET_SCHEMA_ATTRIBUTE_STRING},
          {nullptr, SECRET_SCHEMA_ATTRIBUTE_STRING},
      },
      0, nullptr, nullptr, nullptr, nullptr, nullptr, nullptr, nullptr};
  return &schema;
}

static FlMethodResponse* kv_error(GError* error) {
  const gchar* code = "Libsecret error";
  if (error != nullptr && g_error_matches(error, SECRET_ERROR,
                                          SECRET_ERROR_IS_LOCKED)) {
    code = "KeyringLocked";
  } else if (error != nullptr &&
             g_error_matches(error, G_IO_ERROR, G_IO_ERROR_CANCELLED)) {
    code = "Cancelled";
  }
  return FL_METHOD_RESPONSE(fl_method_error_response_new(
      code, error != nullptr ? error->message : "unknown", nullptr));
}

static void kv_lookup_done(GObject* source, GAsyncResult* result,
                           gpointer user_data) {
  g_autoptr(FlMethodCall) call = FL_METHOD_CALL(user_data);
  g_autoptr(GError) error = nullptr;
  gchar* value = secret_password_lookup_finish(result, &error);
  g_autoptr(FlMethodResponse) response = nullptr;
  if (error != nullptr) {
    response = kv_error(error);
  } else {
    g_autoptr(FlValue) v =
        value == nullptr ? fl_value_new_null() : fl_value_new_string(value);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(v));
  }
  if (value != nullptr) secret_password_free(value);
  fl_method_call_respond(call, response, nullptr);
}

static void kv_store_done(GObject* source, GAsyncResult* result,
                          gpointer user_data) {
  g_autoptr(FlMethodCall) call = FL_METHOD_CALL(user_data);
  g_autoptr(GError) error = nullptr;
  gboolean ok = secret_password_store_finish(result, &error);
  g_autoptr(FlMethodResponse) response = nullptr;
  if (error != nullptr || !ok) {
    response = kv_error(error);
  } else {
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  }
  fl_method_call_respond(call, response, nullptr);
}

static void kv_method_call(FlMethodChannel* channel, FlMethodCall* call,
                           gpointer user_data) {
  const gchar* method = fl_method_call_get_name(call);
  if (g_strcmp0(method, "read") == 0) {
    secret_password_lookup(kv_schema(), nullptr, kv_lookup_done,
                           g_object_ref(call), "account", KV_ACCOUNT,
                           nullptr);
    return;
  }
  if (g_strcmp0(method, "write") == 0) {
    FlValue* args = fl_method_call_get_args(call);
    if (fl_value_get_type(args) != FL_VALUE_TYPE_STRING) {
      fl_method_call_respond_error(call, "Bad arguments", "blob is not a string",
                                   nullptr, nullptr);
      return;
    }
    secret_password_store(kv_schema(), SECRET_COLLECTION_DEFAULT, KV_LABEL,
                          fl_value_get_string(args), nullptr, kv_store_done,
                          g_object_ref(call), "account", KV_ACCOUNT, nullptr);
    return;
  }
  fl_method_call_respond_not_implemented(call, nullptr);
}

void key_vault_register(FlView* view) {
  FlEngine* engine = fl_view_get_engine(view);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  // Saluran hidup selama aplikasi berjalan.
  FlMethodChannel* channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(engine), "catatku/keyvault",
      FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, kv_method_call, nullptr,
                                            nullptr);
}
