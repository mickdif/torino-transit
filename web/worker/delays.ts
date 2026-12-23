// Previsioni di passaggio: il feed TripUpdate di GTT ridotto a JSON.
import { feedResponse } from './feed.ts';
import { fields, integer, message, messages, text } from './protobuf.ts';

export const DELAYS_URL = 'https://percorsieorari.gtt.to.it/das_gtfsrt/trip_update.aspx';

export interface StopPrediction {
  delay: number | null; // secondi rispetto al programma
  time: number | null; // orario previsto, secondi Unix
}

export interface TripPrediction {
  day: string; // giorno di servizio della corsa, YYYYMMDD
  cancelled: boolean;
  stops: Record<string, StopPrediction>; // per stop_sequence
}

export interface DelayFeed {
  time: number;
  trips: Record<string, TripPrediction>;
}

const TRIP_CANCELED = 3;

export function parseDelays(bytes: Uint8Array): DelayFeed {
  const feed = fields(bytes);
  const trips: Record<string, TripPrediction> = {};
  for (const entity of messages(feed, 2)) {
    const update = message(entity, 3);
    const trip = message(update, 1);
    const id = text(trip, 1);
    if (!id) continue;
    const stops: TripPrediction['stops'] = {};
    for (const stop of messages(update, 2)) {
      const sequence = integer(stop, 1);
      // L'arrivo, o in mancanza la partenza.
      const event = stop.has(2) ? message(stop, 2) : message(stop, 3);
      const prediction = { delay: integer(event, 1), time: integer(event, 2) };
      if (sequence !== null && (prediction.delay !== null || prediction.time !== null)) stops[sequence] = prediction;
    }
    trips[id] = { day: text(trip, 3), cancelled: integer(trip, 4) === TRIP_CANCELED, stops };
  }
  return { time: integer(message(feed, 1), 3) ?? 0, trips };
}

export function delaysResponse(init?: RequestInit): Promise<Response> {
  return feedResponse(DELAYS_URL, parseDelays, init);
}
