// Llamadas a la base de datos (funciones RPC de Supabase)
window.GG = (function () {
  const C = window.GG_CONFIG;
  async function rpc(fn, args) {
    const r = await fetch(C.SUPABASE_URL.replace(/\/$/, "") + "/rest/v1/rpc/" + fn, {
      method: "POST",
      headers: { "Content-Type": "application/json", apikey: C.SUPABASE_KEY, Authorization: "Bearer " + C.SUPABASE_KEY },
      body: JSON.stringify(args || {})
    });
    const txt = await r.text();
    let data = null; try { data = txt ? JSON.parse(txt) : null; } catch (e) { data = txt; }
    if (!r.ok) throw new Error((data && (data.message || data.hint)) || ("Error " + r.status));
    return data;
  }
  const money = n => "$" + Number(n || 0).toLocaleString("es-MX", { minimumFractionDigits: 0, maximumFractionDigits: 2 });
  const esc = s => String(s == null ? "" : s).replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  function qrSvg(text, cell) {
    const q = qrcode(0, "M"); q.addData(text); q.make();
    return q.createSvgTag({ cellSize: cell || 6, margin: 2, scalable: true });
  }
  function ticketUrl(token) { return location.origin + "/t/" + encodeURIComponent(token); }
  function ticketUrlCorta(token) { return location.host.replace(/^www\./, "") + "/t/" + token; }
  function waLink(text) { return "https://wa.me/" + C.WHATSAPP + "?text=" + encodeURIComponent(text); }
  return { rpc, money, esc, qrSvg, ticketUrl, ticketUrlCorta, waLink, C };
})();
