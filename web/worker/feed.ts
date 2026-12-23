// Scarica un feed di GTT e lo restituisce come JSON.
export async function feedResponse(url: string, parse: (bytes: Uint8Array) => unknown, init?: RequestInit): Promise<Response> {
  try {
    const upstream = await fetch(url, { ...init, signal: AbortSignal.timeout(10000) });
    if (!upstream.ok) throw new Error(`GTT: HTTP ${upstream.status}`);
    const body = parse(new Uint8Array(await upstream.arrayBuffer()));
    return Response.json(body, { headers: { 'Cache-Control': 'public, max-age=10' } });
  } catch (e) {
    console.error(e);
    return Response.json({ error: 'Dati in tempo reale non disponibili' }, { status: 502, headers: { 'Cache-Control': 'no-store' } });
  }
}
