// "Linee vicino a te": linee in servizio ora con una fermata entro NEARBY_RADIUS.
import { defaultFilters } from './filters';
import { activeDepartures, type Dataset, type Departure, type Stop } from './gtfs';
import { compareShortName, variantKey, type LineGroup, type Variant } from './lines';
import { toDateFilter, variantsOnDate } from './selection';
import { torinoDay, torinoSecondsOfDay } from './time';

export const NEARBY_RADIUS = 200; // metri, come nell'app Flutter

export interface NearbyStop {
  stop: Stop;
  distance: number;
}

// Una coppia (linea, fermata vicina).
export interface NearbyEntry extends NearbyStop {
  group: LineGroup;
  keys: string[]; // varianti della linea in servizio ora
  minutes: number | null;
  minutes2: number | null;
  headsign: string;
}

function distanceMeters(lat1: number, lon1: number, lat2: number, lon2: number): number {
  const rad = Math.PI / 180;
  const a =
    Math.sin(((lat2 - lat1) * rad) / 2) ** 2 +
    Math.cos(lat1 * rad) * Math.cos(lat2 * rad) * Math.sin(((lon2 - lon1) * rad) / 2) ** 2;
  return 2 * 6371000 * Math.asin(Math.sqrt(a));
}

export function nearbyStops(stops: Stop[], lat: number, lon: number, radius = NEARBY_RADIUS): NearbyStop[] {
  return stops
    .map((stop) => ({ stop, distance: distanceMeters(lat, lon, stop.lat, stop.lon) }))
    .filter((s) => s.distance <= radius)
    .sort((a, b) => a.distance - b.distance);
}

export function nearbyEntries(
  stops: (NearbyStop & { departures: Departure[] })[],
  data: Pick<Dataset, 'trips' | 'calendar'>,
  groups: LineGroup[],
  runningKeys: (group: LineGroup) => string[],
  now: { ymd: string; weekdayIndex: number; seconds: number },
): NearbyEntry[] {
  const groupByRoute = new Map(groups.flatMap((g) => g.routeIds.map((id) => [id, g] as const)));
  const keysByGroup = new Map<LineGroup, Set<string>>();
  const entries: NearbyEntry[] = [];

  for (const { stop, distance, departures } of stops) {
    // Linee che passano di qui in un giorno qualsiasi.
    const serving = new Set(departures.flatMap(([, trip]) => groupByRoute.get(data.trips[trip]?.[0]) ?? []));
    const upcoming = activeDepartures(departures, data, now.ymd, now.weekdayIndex).filter(
      ([seconds]) => seconds >= now.seconds,
    );

    for (const group of serving) {
      let keys = keysByGroup.get(group);
      if (!keys) keysByGroup.set(group, (keys = new Set(runningKeys(group))));
      if (keys.size === 0) continue;

      const next = upcoming.filter(([, trip]) => {
        const [routeId, serviceId, , shapeId] = data.trips[trip];
        return keys.has(variantKey(routeId, serviceId, shapeId));
      });
      const minutesAt = (i: number) => (next[i] ? Math.round((next[i][0] - now.seconds) / 60) : null);
      entries.push({
        stop,
        distance,
        group,
        keys: [...keys],
        minutes: minutesAt(0),
        minutes2: minutesAt(1),
        headsign: next[0] ? data.trips[next[0][1]][2] : '',
      });
    }
  }
  return entries;
}

// Fermate vicine alla posizione e linee in servizio in questo momento.
export async function findNearby(
  position: { latitude: number; longitude: number },
  data: Pick<Dataset, 'stops' | 'trips' | 'calendar'>,
  groups: LineGroup[],
  byRoute: Map<string, Variant[]>,
  now: Date,
  loadDepartures: (stopId: string) => Promise<Departure[]>,
): Promise<{ stopCount: number; entries: NearbyEntry[] }> {
  const found = nearbyStops(data.stops, position.latitude, position.longitude);
  // Le fermate senza partenze non hanno un file.
  const stops = await Promise.all(
    found.map(async (s) => ({ ...s, departures: await loadDepartures(s.stop.id).catch(() => []) })),
  );
  const running = toDateFilter({ ...defaultFilters(now), runningNow: true }, now);
  const runningKeys = (group: LineGroup) => variantsOnDate(group, byRoute, data.calendar, running).map((v) => v.key);
  const entries = nearbyEntries(stops, data, groups, runningKeys, {
    ...torinoDay(now),
    seconds: torinoSecondsOfDay(now),
  });
  return { stopCount: found.length, entries };
}

// Una riga per linea, con la fermata più vicina.
export function byLine(entries: NearbyEntry[]): NearbyEntry[] {
  const best = new Map<LineGroup, NearbyEntry>();
  for (const entry of entries) {
    const current = best.get(entry.group);
    if (!current || entry.distance < current.distance) best.set(entry.group, entry);
  }
  return [...best.values()].sort(
    (a, b) => a.distance - b.distance || compareShortName(a.group.shortName, b.group.shortName),
  );
}

// Fermate in ordine di distanza; dentro ciascuna, le linee per prossima partenza.
export function byStop(entries: NearbyEntry[]): (NearbyStop & { lines: NearbyEntry[] })[] {
  const map = new Map<string, NearbyStop & { lines: NearbyEntry[] }>();
  for (const entry of entries) {
    let item = map.get(entry.stop.id);
    if (!item) map.set(entry.stop.id, (item = { stop: entry.stop, distance: entry.distance, lines: [] }));
    item.lines.push(entry);
  }
  const wait = (e: NearbyEntry) => e.minutes ?? Number.POSITIVE_INFINITY;
  return [...map.values()]
    .sort((a, b) => a.distance - b.distance)
    .map((item) => ({ ...item, lines: item.lines.sort((a, b) => (wait(a) === wait(b) ? 0 : wait(a) - wait(b))) }));
}

export function etaPill(minutes: number | null, minutes2: number | null): string {
  if (minutes === null) return '—';
  const second = minutes2 === null ? '' : ` · ${minutes2}'`;
  return `${minutes <= 0 ? 'in arrivo' : `${minutes}'`}${second}`;
}
