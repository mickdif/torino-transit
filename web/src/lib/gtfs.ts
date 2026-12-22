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

export interface Dataset {
  stops: Stop[];
  routes: Record<string, Route>;
  trips: Record<string, Trip>;
  calendar: Record<string, Calendar>;
  shapes: Record<string, [number, number][]>;
  manifest: Manifest;
}

export interface TodayDeparture {
  time: string;
  seconds: number;
  route: Route | undefined;
  headsign: string;
}

export const DATA_BASE = `${import.meta.env.BASE_URL}data`;

export function serviceActiveOn(calendar: Calendar | undefined, ymd: string, weekdayIndex: number): boolean {
  if (!calendar) return false;
  if (calendar.removed.includes(ymd)) return false;
  if (calendar.added.includes(ymd)) return true;
  return ymd >= calendar.start && ymd <= calendar.end && calendar.days[weekdayIndex] === true;
}

export function formatSeconds(seconds: number): string {
  const total = Math.floor(seconds / 60) % (24 * 60);
  const hh = String(Math.floor(total / 60)).padStart(2, '0');
  const mm = String(total % 60).padStart(2, '0');
  return `${hh}:${mm}`;
}

// Data e giorno della settimana (0 = lunedì) nel fuso orario di Torino.
export function torinoDay(now: Date): { ymd: string; weekdayIndex: number } {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Europe/Rome',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(now);
  const get = (type: string) => parts.find((p) => p.type === type)?.value ?? '';
  const year = get('year');
  const month = get('month');
  const day = get('day');
  const jsWeekday = new Date(Date.UTC(Number(year), Number(month) - 1, Number(day))).getUTCDay();
  return { ymd: `${year}${month}${day}`, weekdayIndex: (jsWeekday + 6) % 7 };
}

export function departuresToday(
  departures: Departure[],
  data: Pick<Dataset, 'trips' | 'routes' | 'calendar'>,
  ymd: string,
  weekdayIndex: number,
): TodayDeparture[] {
  return departures
    .filter(([, trip]) => {
      const info = data.trips[trip];
      return info !== undefined && serviceActiveOn(data.calendar[info[1]], ymd, weekdayIndex);
    })
    .map(([seconds, trip]) => {
      const [routeId, , headsign] = data.trips[trip];
      return { time: formatSeconds(seconds), seconds, route: data.routes[routeId], headsign };
    })
    .sort((a, b) => a.seconds - b.seconds);
}
