// Arma el link "Agregar a Google Wallet" de la tarjeta Gar-Gar Recompensas.
// Sin secretos aquí: la llave de Google llega por variables de entorno de Supabase.

const b64url = (bytes) => {
  let s = "";
  const u = bytes instanceof Uint8Array ? bytes : new TextEncoder().encode(bytes);
  for (let i = 0; i < u.length; i++) s += String.fromCharCode(u[i]);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};

async function llavePrivada(pem) {
  const b = atob(pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, ""));
  const der = new Uint8Array(b.length);
  for (let i = 0; i < b.length; i++) der[i] = b.charCodeAt(i);
  return crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
}

export async function firmarJWT(payload, sa) {
  const enc = b64url(JSON.stringify({ alg: "RS256", typ: "JWT", kid: sa.private_key_id })) + "." + b64url(JSON.stringify(payload));
  const firma = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", await llavePrivada(sa.private_key), new TextEncoder().encode(enc));
  return enc + "." + b64url(new Uint8Array(firma));
}

export const COLOR = "#c8006b";

export function clase(issuer, sitio) {
  return {
    id: `${issuer}.gargar_recompensas`,
    issuerName: "Gar-Gar Frappé & Donuts",
    programName: "Gar-Gar Recompensas",
    programLogo: { sourceUri: { uri: `${sitio}/img/wallet-logo.png` }, contentDescription: { defaultValue: { language: "es-MX", value: "Gar-Gar" } } },
    heroImage: { sourceUri: { uri: `${sitio}/img/wallet-banner.png` }, contentDescription: { defaultValue: { language: "es-MX", value: "Cada compra suma: 100 puntos = frappé gratis" } } },
    hexBackgroundColor: COLOR,
    countryCode: "MX",
    reviewStatus: "UNDER_REVIEW",
    linksModuleData: { uris: [
      { uri: `${sitio}/mi/#premios`, description: "Ver mis premios", id: "premios" },
      { uri: `${sitio}/mi/#ordena`, description: "Hacer un pedido", id: "pedido" },
      { uri: `${sitio}/mi/#suc`, description: "Sucursales y cómo llegar", id: "sucursales" },
    ] },
  };
}

export function objeto(issuer, sitio, t) {
  return {
    id: `${issuer}.cli_${t.codigo}`,
    classId: `${issuer}.gargar_recompensas`,
    state: "ACTIVE",
    accountId: t.codigo,
    accountName: t.nombre,
    hexBackgroundColor: COLOR,
    loyaltyPoints: { label: "Puntos", balance: { int: Number(t.puntos) || 0 } },
    barcode: { type: "QR_CODE", value: t.qr, alternateText: t.codigo },
    textModulesData: [{ id: "como", header: "Cómo usarla", body: `Muestra este QR en caja y tu compra suma puntos. Con ${t.meta || 100} puntos te llevas un premio. Los premios se canjean desde tu app.` }],
  };
}

// t = respuesta de cuenta_tarjeta(clave)
export async function linkGuardar({ issuer, sa, sitio, t }) {
  const jwt = await firmarJWT({
    iss: sa.client_email,
    aud: "google",
    typ: "savetowallet",
    iat: Math.floor(Date.now() / 1000),
    origins: [sitio],
    payload: { loyaltyClasses: [clase(issuer, sitio)], loyaltyObjects: [objeto(issuer, sitio, t)] },
  }, sa);
  return "https://pay.google.com/gp/v/save/" + jwt;
}
