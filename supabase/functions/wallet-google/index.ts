// Edge Function "wallet-google": recibe la clave del cliente y devuelve el link para guardar su tarjeta en Google Wallet.
// Secretos (se ponen en Supabase → Edge Functions → Secrets, nunca en el código):
//   GOOGLE_WALLET_ISSUER_ID  = número de emisor de Google Wallet
//   GOOGLE_WALLET_SA_JSON    = contenido completo del archivo JSON de la cuenta de servicio
import { linkGuardar } from "./wallet.js";

const SITIO = "https://rewards.sistemagargar.com";
const CORS = {
  "Access-Control-Allow-Origin": SITIO,
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "content-type, apikey, authorization, x-client-info",
};
const resp = (obj: unknown, status = 200) =>
  new Response(JSON.stringify(obj), { status, headers: { ...CORS, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: CORS });
  if (req.method !== "POST") return resp({ error: "Método no permitido" }, 405);
  try {
    const { clave } = await req.json().catch(() => ({}));
    if (typeof clave !== "string" || clave.length < 16 || clave.length > 200) return resp({ error: "Link no válido" }, 400);

    const issuer = Deno.env.get("GOOGLE_WALLET_ISSUER_ID");
    const saTxt = Deno.env.get("GOOGLE_WALLET_SA_JSON");
    if (!issuer || !saTxt) return resp({ error: "Google Wallet todavía no está configurado" }, 503);
    const sa = JSON.parse(saTxt);

    // La tarjeta se pide con la llave pública (anon): la base valida la clave del cliente.
    const url = Deno.env.get("SUPABASE_URL")!;
    const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
    const r = await fetch(`${url}/rest/v1/rpc/cuenta_tarjeta`, {
      method: "POST",
      headers: { "Content-Type": "application/json", apikey: anon, Authorization: `Bearer ${anon}` },
      body: JSON.stringify({ p_clave: clave }),
    });
    const t = await r.json();
    if (!r.ok) return resp({ error: t?.message || "No se pudo leer tu cuenta" }, r.status === 401 || r.status === 403 ? 401 : 400);

    return resp({ url: await linkGuardar({ issuer, sa, sitio: SITIO, t }) });
  } catch (e) {
    console.error("wallet-google", e);
    return resp({ error: "No se pudo crear tu tarjeta. Intenta otra vez." }, 500);
  }
});
