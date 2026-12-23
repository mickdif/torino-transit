// Mezzi in tempo reale: scarico e direzione di marcia.
import type { Vehicle, VehicleFeed } from '../../worker/vehicles';

export type { Vehicle };

// Come nell'app Flutter.
export const REFRESH_MS = 15000;
// Posizioni più vecchie di così non vengono mostrate.
const MAX_AGE_SECONDS = 120;
const MAX_DISTANCE_METERS = 300;
// Linee di cui si mostrano i mezzi nello stesso momento.
export const MAX_LIVE_LINES = 4;

export async function loadVehicles(now = Date.now()): Promise<Vehicle[]> {
  const response = await fetch(`${import.meta.env.BASE_URL}api/vehicles`);
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  const feed = (await response.json()) as VehicleFeed;
  return now / 1000 - feed.time > MAX_AGE_SECONDS ? [] : feed.vehicles;
}

// Le linee (per sigla) di cui mostrare i mezzi: le ultime selezionate, fino al limite.
export function liveLines(
  selected: ReadonlySet<string>,
  lineOf: ReadonlyMap<string, string>,
): { live: Set<string>; total: number } {
  const lines = new Set<string>();
  // Il Set conserva l'ordine di selezione.
  for (const key of selected) {
    const line = lineOf.get(key);
    if (line !== undefined) lines.add(line);
  }
  return { live: new Set([...lines].slice(-MAX_LIVE_LINES)), total: lines.size };
}

// La direzione si ricava dal tracciato, più stabile del GPS. Se il tracciato è lontano,
// o va al contrario rispetto al mezzo (è l'altro senso di marcia), vale il dato del mezzo.
export function heading(vehicle: Vehicle, shapes: [number, number][][]): number | null {
  const scale = Math.cos((vehicle.lat * Math.PI) / 180);
  const xy = ([lat, lon]: [number, number]) => [(lon - vehicle.lon) * 111320 * scale, (lat - vehicle.lat) * 111320];
  let best = MAX_DISTANCE_METERS;
  let tangent: number | null = null;
  for (const shape of shapes) {
    for (let i = 1; i < shape.length; i++) {
      const [ax, ay] = xy(shape[i - 1]);
      const [bx, by] = xy(shape[i]);
      const dx = bx - ax;
      const dy = by - ay;
      const length = dx * dx + dy * dy;
      if (length === 0) continue;
      const t = Math.min(1, Math.max(0, -(ax * dx + ay * dy) / length));
      const distance = Math.hypot(ax + t * dx, ay + t * dy);
      if (distance < best) {
        best = distance;
        tangent = ((Math.atan2(dx, dy) * 180) / Math.PI + 360) % 360;
      }
    }
  }
  if (tangent === null) return vehicle.bearing;
  if (vehicle.bearing !== null) {
    const diff = Math.abs(tangent - vehicle.bearing) % 360;
    if (Math.min(diff, 360 - diff) > 100) return vehicle.bearing;
  }
  return tangent;
}
