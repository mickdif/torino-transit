// Tabellone delle stazioni metro: prossime partenze per direzione.
import { type Dataset, type Departure, type Route } from './gtfs';
import { cleanStopName } from './lines';
import { formatSeconds, serviceActiveOn, shiftDay, torinoDay } from './time';

type MetroData = Pick<Dataset, 'trips' | 'routes' | 'calendar'>;

// Un treno resta sul tabellone per mezzo minuto dopo l'orario di partenza.
const LEAVING_SECONDS = 30;

export interface MetroDirection {
  destination: string;
  // Secondi mancanti e orario delle prossime partenze, in ordine.
  next: { wait: number; time: string }[];
}

// Una stazione è "metro" se tutte le sue corse, di qualsiasi giorno, sono di metropolitana.
export function isMetroOnly(departures: Departure[], data: MetroData): boolean {
  return departures.length > 0 && departures.every(([, trip]) => data.routes[data.trips[trip]?.[0]]?.type === 1);
}

// Le linee metro che passano dalla stazione.
export function metroLines(departures: Departure[], data: MetroData): Route[] {
  const ids = new Set(departures.map(([, trip]) => data.trips[trip][0]));
  return [...new Map([...ids].map((id) => [data.routes[id].short, data.routes[id]])).values()];
}

export function stationName(stopName: string): string {
  return cleanStopName(stopName).replace(/^metro\s+/i, '');
}

export function metroBoard(
  departures: Departure[],
  data: MetroData,
  stopName: string,
  now: Date,
  nowSeconds: number,
  count = 3,
): MetroDirection[] {
  const here = stationName(stopName).toUpperCase();
  const today = torinoDay(now).ymd;
  // Ieri copre le corse dopo mezzanotte, domani la prima corsa a servizio chiuso.
  const days = [-1, 0, 1].map((offset) => ({ offset, ...shiftDay(today, offset) }));
  const waits = new Map<string, number[]>();

  for (const [seconds, tripId] of departures) {
    const [, serviceId, headsign] = data.trips[tripId];
    const destination = stationName(headsign);
    // Al capolinea le corse "verso qui" sono arrivi, non partenze.
    if (destination.toUpperCase() === here) continue;
    let list = waits.get(destination);
    if (!list) waits.set(destination, (list = []));
    for (const day of days) {
      const wait = day.offset * 86400 + seconds - nowSeconds;
      if (wait < -LEAVING_SECONDS) continue;
      if (serviceActiveOn(data.calendar[serviceId], day.ymd, day.weekdayIndex)) list.push(wait);
    }
  }

  return [...waits]
    .sort(([a], [b]) => a.localeCompare(b))
    .map(([destination, list]) => ({
      destination,
      next: list
        .sort((a, b) => a - b)
        .slice(0, count)
        .map((wait) => ({ wait, time: formatSeconds((nowSeconds + wait + 86400) % 86400) })),
    }));
}

// "in arrivo", "3 min", oppure l'orario quando l'attesa supera l'ora.
export function waitLabel(next: { wait: number; time: string }): string {
  if (next.wait > 60 * 60) return next.time;
  const minutes = Math.floor(next.wait / 60);
  return minutes < 1 ? 'in arrivo' : `${minutes} min`;
}
