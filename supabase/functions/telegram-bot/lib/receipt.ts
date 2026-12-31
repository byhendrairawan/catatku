// Membaca foto struk dengan Gemini (opsional, paket gratis Google AI Studio).
// Tanpa GEMINI_API_KEY, foto tetap dikirim terenkripsi ke aplikasi dan dibaca
// di sana (OCR di HP Android/iOS) atau diisi manual.

import { b64encode } from "./seal.ts";

export interface ReceiptGuess {
  total: number | null;
  merchant: string;
  /** YYYY-MM-DD bila tertera. */
  date: string | null;
}

export type ReceiptReader = (
  photo: Uint8Array,
  mime: string,
) => Promise<ReceiptGuess | null>;

const PROMPT = "Ini foto struk belanja dari Indonesia. Balas JSON saja: " +
  '{"total": angka total yang dibayar dalam rupiah tanpa titik/koma (null bila tidak terbaca), ' +
  '"merchant": nama toko (string, boleh kosong), ' +
  '"date": tanggal transaksi format YYYY-MM-DD (null bila tidak ada)}. ' +
  'Bila foto bukan struk/nota, balas {"total": null, "merchant": "", "date": null}.';

export function geminiReader(
  apiKey: string,
  model = "gemini-flash-latest",
): ReceiptReader {
  return async (photo, mime) => {
    const res = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
      {
        // Telegram mengirim ulang pesan bila balasan terlalu lama.
        signal: AbortSignal.timeout(20_000),
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-goog-api-key": apiKey,
        },
        body: JSON.stringify({
          contents: [{
            parts: [
              { inline_data: { mime_type: mime, data: b64encode(photo) } },
              { text: PROMPT },
            ],
          }],
          generationConfig: {
            responseMimeType: "application/json",
            temperature: 0,
          },
        }),
      },
    );
    if (!res.ok) {
      console.error("Gemini", res.status, await res.text());
      return null;
    }
    const j = await res.json();
    const text: string = j?.candidates?.[0]?.content?.parts?.[0]?.text ?? "";
    return parseGuess(text);
  };
}

export function parseGuess(text: string): ReceiptGuess | null {
  try {
    const o = JSON.parse(text.replace(/^```(?:json)?|```$/g, "").trim());
    const t = typeof o.total === "number"
      ? Math.round(o.total)
      : typeof o.total === "string"
      ? Number.parseInt(o.total.replace(/\D/g, ""), 10)
      : NaN;
    const date =
      typeof o.date === "string" && /^\d{4}-\d{2}-\d{2}$/.test(o.date)
        ? o.date
        : null;
    return {
      total: Number.isFinite(t) && t > 0 && t < 1e12 ? t : null,
      merchant: typeof o.merchant === "string" ? o.merchant.slice(0, 80) : "",
      date,
    };
  } catch {
    return null;
  }
}
