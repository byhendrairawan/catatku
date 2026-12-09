// Enkripsi kotak masuk untuk aplikasi ("sealed box"):
//   kunci sekali pakai X25519 + kunci publik aplikasi -> rahasia bersama
//   -> HKDF-SHA256 -> AES-256-GCM.
// Format (base64): 0x01 | kunci publik sekali pakai (32) | nonce (12) | sandi+tag.
// Pasangannya di aplikasi: lib/data/inbox_crypto.dart.

const INFO = new TextEncoder().encode("catatku-inbox-v1");

export function b64encode(bytes: Uint8Array): string {
  let s = "";
  for (let i = 0; i < bytes.length; i += 0x8000) {
    s += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  }
  return btoa(s);
}

export function b64decode(s: string): Uint8Array<ArrayBuffer> {
  const bin = atob(s);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

async function aesKey(
  shared: ArrayBuffer,
  ephPub: Uint8Array<ArrayBuffer>,
  recipient: Uint8Array<ArrayBuffer>,
): Promise<CryptoKey> {
  const ikm = await crypto.subtle.importKey("raw", shared, "HKDF", false, [
    "deriveKey",
  ]);
  const salt = new Uint8Array(64);
  salt.set(ephPub, 0);
  salt.set(recipient, 32);
  return crypto.subtle.deriveKey(
    { name: "HKDF", hash: "SHA-256", salt, info: INFO },
    ikm,
    { name: "AES-GCM", length: 256 },
    false,
    ["encrypt", "decrypt"],
  );
}

/** Mengenkripsi [plain] untuk pemilik kunci publik [recipientB64]. */
export async function seal(
  plain: string,
  recipientB64: string,
): Promise<string> {
  const recipient = b64decode(recipientB64);
  if (recipient.length !== 32) throw new Error("Kunci publik tidak sah");
  const pub = await crypto.subtle.importKey(
    "raw",
    recipient,
    { name: "X25519" },
    false,
    [],
  );
  const eph = (await crypto.subtle.generateKey({ name: "X25519" }, true, [
    "deriveBits",
  ])) as CryptoKeyPair;
  const ephPub = new Uint8Array(
    await crypto.subtle.exportKey("raw", eph.publicKey),
  );
  const shared = await crypto.subtle.deriveBits(
    { name: "X25519", public: pub } as unknown as EcdhKeyDeriveParams,
    eph.privateKey,
    256,
  );
  const key = await aesKey(shared, ephPub, recipient);
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const ct = new Uint8Array(
    await crypto.subtle.encrypt(
      { name: "AES-GCM", iv },
      key,
      new TextEncoder().encode(plain),
    ),
  );
  const out = new Uint8Array(1 + 32 + 12 + ct.length);
  out[0] = 1;
  out.set(ephPub, 1);
  out.set(iv, 33);
  out.set(ct, 45);
  return b64encode(out);
}

/** Hanya untuk pengujian: membuka dengan kunci privat (PKCS8 base64). */
export async function openForTest(
  blob: string,
  privateKey: CryptoKey,
  recipientB64: string,
): Promise<string> {
  const b = b64decode(blob);
  if (b[0] !== 1) throw new Error("Versi tidak dikenal");
  const ephPub = b.slice(1, 33);
  const iv = b.slice(33, 45);
  const pub = await crypto.subtle.importKey(
    "raw",
    ephPub,
    { name: "X25519" },
    false,
    [],
  );
  const shared = await crypto.subtle.deriveBits(
    { name: "X25519", public: pub } as unknown as EcdhKeyDeriveParams,
    privateKey,
    256,
  );
  const key = await aesKey(shared, ephPub, b64decode(recipientB64));
  const pt = await crypto.subtle.decrypt(
    { name: "AES-GCM", iv },
    key,
    b.slice(45),
  );
  return new TextDecoder().decode(pt);
}
