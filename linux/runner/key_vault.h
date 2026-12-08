#ifndef RUNNER_KEY_VAULT_H_
#define RUNNER_KEY_VAULT_H_

#include <flutter_linux/flutter_linux.h>

// Saluran "catatku/keyvault": membaca/menulis blob rahasia di Secret Service
// (GNOME Keyring/KWallet) lewat libsecret, tanpa C++ exception. Plugin
// flutter_secure_storage_linux melempar exception yang tidak bisa ditangkap di
// dalam engine Flutter, sehingga aplikasi tertutup paksa bila keyring dibatalkan
// atau tidak tersedia. Formatnya sama dengan plugin itu, jadi kunci lama tetap
// terbaca.
void key_vault_register(FlView* view);

#endif  // RUNNER_KEY_VAULT_H_
