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

// Data spostata di `days` giorni rispetto a YYYYMMDD.
export function shiftDay(ymd: string, days: number): { ymd: string; weekdayIndex: number } {
  const date = new Date(Date.UTC(Number(ymd.slice(0, 4)), Number(ymd.slice(4, 6)) - 1, Number(ymd.slice(6, 8)) + days));
  return { ymd: date.toISOString().slice(0, 10).replaceAll('-', ''), weekdayIndex: (date.getUTCDay() + 6) % 7 };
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
