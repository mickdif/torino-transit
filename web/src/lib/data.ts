import type { Dataset, Departure, Stop } from './gtfs';

const DATA_BASE = `${import.meta.env.BASE_URL}data`;

async function loadJson<T>(path: string): Promise<T> {
  const response = await fetch(`${DATA_BASE}/${path}`);
  if (!response.ok) throw new Error(`${path}: HTTP ${response.status}`);
  return response.json() as Promise<T>;
}

export async function loadDataset(): Promise<Dataset> {
  const [stops, routes, trips, calendar, shapes, manifest, stopVariants] = await Promise.all([
    loadJson<Stop[]>('stops.json'),
    loadJson<Dataset['routes']>('routes.json'),
    loadJson<Dataset['trips']>('trips.json'),
    loadJson<Dataset['calendar']>('calendar.json'),
    loadJson<Dataset['shapes']>('shapes.json'),
    loadJson<Dataset['manifest']>('manifest.json'),
    loadJson<Dataset['stopVariants']>('stop_variants.json'),
  ]);
  return { stops, routes, trips, calendar, shapes, manifest, stopVariants };
}

export async function loadStopDepartures(stopId: string): Promise<Departure[]> {
  return (await loadJson<{ departures: Departure[] }>(`stops/${stopId}.json`)).departures;
}
