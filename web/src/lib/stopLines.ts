// Legame tra fermate e linee: fermate delle linee selezionate e stazioni della metro.
import type { Dataset, Stop, StopVariants } from './gtfs';
import { stationName } from './metro';

// Fermate toccate da almeno una delle varianti scelte.
export function stopsOfVariants(stops: Stop[], index: StopVariants, selected: ReadonlySet<string>): Stop[] {
  if (selected.size === 0) return [];
  const wanted = new Set(index.variants.flatMap((key, i) => (selected.has(key) ? [i] : [])));
  return stops.filter((stop) => index.stops[stop.id]?.some((i) => wanted.has(i)));
}

// Etichetta delle fermate servite solo dalla metro ("M1 - FERMI"), per id.
export function metroLabels(data: Pick<Dataset, 'stops' | 'routes' | 'stopVariants'>): Map<string, string> {
  const routes = data.stopVariants.variants.map((key) => data.routes[key.split('|')[0]]);
  const labels = new Map<string, string>();
  for (const stop of data.stops) {
    const serving = data.stopVariants.stops[stop.id];
    if (!serving?.length || !serving.every((i) => routes[i]?.type === 1)) continue;
    const lines = [...new Set(serving.map((i) => routes[i]!.short))].sort().join(' ');
    labels.set(stop.id, `${lines} - ${stationName(stop.name)}`);
  }
  return labels;
}
