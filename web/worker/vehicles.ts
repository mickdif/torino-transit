// Posizioni dei mezzi: legge il feed GTFS-Realtime di GTT e lo riduce a JSON.
// Usato dal Worker su Cloudflare e, in locale, dal server di Vite.
import { feedResponse } from './feed.ts';
import { fields, float, integer, message, messages, text } from './protobuf.ts';

export const VEHICLES_URL = 'https://percorsieorari.gtt.to.it/das_gtfsrt/vehicle_position.aspx';

// Stessa forma letta dal sito (vedi src/lib/vehicles.ts).
export interface Vehicle {
  id: string;
  trip: string;
  route: string;
  lat: number;
  lon: number;
  bearing: number | null;
}

export interface VehicleFeed {
  time: number; // secondi Unix del feed
  vehicles: Vehicle[];
}

const round = (value: number) => Math.round(value * 1e5) / 1e5;

export function parseVehicles(bytes: Uint8Array): VehicleFeed {
  const feed = fields(bytes);
  const vehicles: Vehicle[] = [];
  for (const entity of messages(feed, 2)) {
    const vehicle = message(entity, 4);
    const trip = message(vehicle, 1);
    const position = message(vehicle, 2);
    const lat = float(position, 1);
    const lon = float(position, 2);
    // Alcuni mezzi dichiarano (0, 0): vale come posizione assente.
    if (lat === null || lon === null || (lat === 0 && lon === 0)) continue;
    const bearing = float(position, 3);
    vehicles.push({
      id: text(message(vehicle, 8), 1) || text(entity, 1),
      trip: text(trip, 1),
      route: text(trip, 5),
      lat: round(lat),
      lon: round(lon),
      bearing: bearing === null ? null : Math.round(bearing),
    });
  }
  return { time: integer(message(feed, 1), 3) ?? 0, vehicles };
}

export function vehiclesResponse(init?: RequestInit): Promise<Response> {
  return feedResponse(VEHICLES_URL, parseVehicles, init);
}
