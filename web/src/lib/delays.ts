// Applica le previsioni di GTT agli orari programmati di una fermata.
import type { DelayFeed } from '../../worker/delays';
import type { TodayDeparture } from './gtfs';
import { formatSeconds } from './time';

export type { DelayFeed };

const MAX_AGE_SECONDS = 120;

export interface LiveDeparture extends TodayDeparture {
  // Presente solo se GTT ha una previsione per questa corsa in questa fermata.
  live?: { delayMinutes: number };
  cancelled?: boolean;
}

export async function loadDelays(): Promise<DelayFeed> {
  const response = await fetch(`${import.meta.env.BASE_URL}api/delays`);
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  return (await response.json()) as DelayFeed;
}

// Come nell'app Flutter vale solo la previsione per quella fermata: niente stime nostre.
// `seconds` diventa l'orario previsto, così ordine e conto alla rovescia lo seguono.
export function applyDelays(
  departures: TodayDeparture[],
  feed: DelayFeed | null,
  now: number, // millisecondi Unix
  nowSeconds: number,
): LiveDeparture[] {
  if (!feed || now / 1000 - feed.time > MAX_AGE_SECONDS) return departures;
  return departures
    .map((departure): LiveDeparture => {
      const trip = feed.trips[departure.trip];
      if (!trip || trip.day !== departure.day) return departure;
      if (trip.cancelled) return { ...departure, cancelled: true };
      const stop = departure.sequence === null ? undefined : trip.stops[departure.sequence];
      if (!stop) return departure;
      const seconds =
        stop.time !== null ? nowSeconds + Math.round(stop.time - now / 1000) : departure.seconds + (stop.delay ?? 0);
      return {
        ...departure,
        seconds,
        time: formatSeconds((seconds + 86400) % 86400),
        live: { delayMinutes: Math.round((seconds - departure.seconds) / 60) },
      };
    })
    .sort((a, b) => a.seconds - b.seconds);
}

export function delayLabel(minutes: number): string {
  if (minutes === 0) return 'in orario';
  return minutes > 0 ? `+${minutes} min` : `${minutes} min`;
}
