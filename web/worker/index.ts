// Worker su Cloudflare: i file del sito sono serviti direttamente, qui arriva solo il resto.
import { delaysResponse } from './delays.ts';
import { vehiclesResponse } from './vehicles.ts';

const API = { '/api/vehicles': vehiclesResponse, '/api/delays': delaysResponse };

export default {
  async fetch(request: Request): Promise<Response> {
    const { pathname } = new URL(request.url);
    if (request.method === 'GET' && Object.hasOwn(API, pathname)) {
      // Cloudflare tiene la risposta di GTT per 10 secondi, per tutti gli utenti.
      return API[pathname as keyof typeof API]({ cf: { cacheTtl: 10, cacheEverything: true } } as RequestInit);
    }
    return new Response('Pagina non trovata', { status: 404 });
  },
};
