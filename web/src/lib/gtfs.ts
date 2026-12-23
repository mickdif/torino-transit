import { formatSeconds, serviceActiveOn, shiftDay } from './time';

export interface Stop {
  id: string;
  code: string;
  name: string;
  lat: number;
  lon: number;
  wheelchair: string;
}

export interface Route {
  short: string;
  long: string;
  agency: string; // agency_id: U urbano, E extraurbano, F ferroviario, T turistico
  color: string;
  type: number; // route_type GTFS: 0 tram, 1 metro, 3 bus
}

// [route_id, service_id, headsign, shape_id (null se assente), prima partenza, ultima partenza]
export type Trip = [string, string, string, string | null, (number | null)?, (number | null)?];

export interface Calendar {
  days: boolean[]; // indice 0 = lunedì
  start: string; // YYYYMMDD
  end: string;
  added: string[];
  removed: string[];
}

// [secondi dalla mezzanotte del giorno di servizio (può superare 86400), trip_id]
export type Departure = [number, string];

export interface Manifest {
  feed_version: string;
  feed_start_date: string;
  feed_end_date: string;
  generated_at: string;
  counts: Record<string, number>;
}

// Varianti che passano da ogni fermata, come indici in `variants`.
export interface StopVariants {
  variants: string[];
  stops: Record<string, number[]>;
}

export interface Dataset {
  stops: Stop[];
  routes: Record<string, Route>;
  trips: Record<string, Trip>;
  calendar: Record<string, Calendar>;
  shapes: Record<string, [number, number][]>;
  manifest: Manifest;
  stopVariants: StopVariants;
}

export interface TodayDeparture {
  time: string;
  seconds: number;
  route: Route | undefined;
  headsign: string;
}

// Corse di ieri ancora utili dopo mezzanotte: dalle 23:55 del giorno di servizio in poi.
const CARRY_OVER_FROM = 86400 - 5 * 60;

// Partenze riferite alla mezzanotte di oggi, comprese quelle del servizio di ieri
// (che hanno orari oltre le 24:00 e quindi qui diventano le prime ore di oggi).
export function activeDepartures(
  departures: Departure[],
  data: Pick<Dataset, 'trips' | 'calendar'>,
  ymd: string,
  weekdayIndex: number,
): Departure[] {
  const yesterday = shiftDay(ymd, -1);
  const out: Departure[] = [];
  for (const [seconds, trip] of departures) {
    const info = data.trips[trip];
    if (info === undefined) continue;
    const calendar = data.calendar[info[1]];
    if (serviceActiveOn(calendar, ymd, weekdayIndex)) out.push([seconds, trip]);
    if (seconds >= CARRY_OVER_FROM && serviceActiveOn(calendar, yesterday.ymd, yesterday.weekdayIndex)) {
      out.push([seconds - 86400, trip]);
    }
  }
  return out.sort((a, b) => a[0] - b[0]);
}

export function departuresToday(
  departures: Departure[],
  data: Pick<Dataset, 'trips' | 'routes' | 'calendar'>,
  ymd: string,
  weekdayIndex: number,
): TodayDeparture[] {
  return activeDepartures(departures, data, ymd, weekdayIndex).map(([seconds, trip]) => {
    const [routeId, , headsign] = data.trips[trip];
    return { time: formatSeconds((seconds + 86400) % 86400), seconds, route: data.routes[routeId], headsign };
  });
}
