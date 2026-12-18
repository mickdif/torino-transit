import { serviceActiveOn, type Calendar, type Route, type Trip } from './gtfs';

// Colori Material usati dall'app Flutter (route_style.dart).
export const METRO_RED = '#F44336';
export const TRAM_GREEN = '#4CAF50';
export const URBAN_BUS_BLUE = '#2196F3';
export const EXTRAURBANO_ORANGE = '#FF9800';
export const OTHER_PURPLE = '#9C27B0';
export const NIGHT_FILL = '#191970';
export const NIGHT_BORDER = '#FFB300';

export interface LineGroup {
  shortName: string;
  longName: string;
  routeIds: string[];
}

// Una variante è una combinazione linea + tracciato (shape) attiva oggi.
export interface Variant {
  key: string;
  routeId: string;
  shapeId: string;
}

export function isNightRoute(route: Route | undefined): boolean {
  return (route?.long ?? '').trim().toLowerCase().startsWith('notturna');
}

// Colore della linea sulla mappa: categoria (metro, tram, bus urbano, extraurbano, altro).
export function lineColor(route: Route | undefined): string {
  if (!route) return URBAN_BUS_BLUE;
  if (route.type === 1) return METRO_RED;
  if (route.agency === 'E') return EXTRAURBANO_ORANGE;
  if (route.agency === 'U') return route.type === 0 ? TRAM_GREEN : URBAN_BUS_BLUE;
  return OTHER_PURPLE;
}

// Colore del badge: le linee notturne hanno uno stile dedicato.
export function badgeColors(route: Route | undefined): { fill: string; border: string | null } {
  if (isNightRoute(route)) return { fill: NIGHT_FILL, border: NIGHT_BORDER };
  return { fill: lineColor(route), border: null };
}

export function cleanStopName(raw: string): string {
  const stripped = raw.replace(/^Fermata\s+\S+\s*-\s*/i, '');
  return stripped.length > 0 ? stripped : raw;
}

// 0 = esatto, 1 = inizio, 2 = contiene, 3 = nessuna corrispondenza (come in Flutter).
export function matchRank(value: string, query: string): number {
  const v = value.toLowerCase();
  if (v === query) return 0;
  if (v.startsWith(query)) return 1;
  if (v.includes(query)) return 2;
  return 3;
}

export function groupLines(routes: Record<string, Route>): LineGroup[] {
  const byShortName = new Map<string, LineGroup>();
  for (const [routeId, route] of Object.entries(routes)) {
    let group = byShortName.get(route.short);
    if (!group) {
      group = { shortName: route.short, longName: route.long, routeIds: [] };
      byShortName.set(route.short, group);
    }
    if (!group.longName && route.long) group.longName = route.long;
    group.routeIds.push(routeId);
  }
  return [...byShortName.values()];
}

export function searchLines(groups: LineGroup[], query: string, limit = 10): LineGroup[] {
  const q = query.trim().toLowerCase();
  if (!q) return [];
  return groups
    .filter((g) => g.shortName.toLowerCase().includes(q) || g.longName.toLowerCase().includes(q))
    .sort((a, b) => {
      const rank = matchRank(a.shortName, q) - matchRank(b.shortName, q);
      return rank !== 0 ? rank : a.shortName.length - b.shortName.length;
    })
    .slice(0, limit);
}

// Varianti (linea + tracciato) con almeno una corsa in programma nel giorno indicato.
export function activeVariants(
  trips: Record<string, Trip>,
  calendar: Record<string, Calendar>,
  ymd: string,
  weekdayIndex: number,
): Variant[] {
  const byKey = new Map<string, Variant>();
  for (const [routeId, serviceId, , shapeId] of Object.values(trips)) {
    if (!shapeId) continue;
    if (!serviceActiveOn(calendar[serviceId], ymd, weekdayIndex)) continue;
    const key = `${routeId}|${shapeId}`;
    if (!byKey.has(key)) byKey.set(key, { key, routeId, shapeId });
  }
  return [...byKey.values()];
}

// Tutte le varianti del dataset, senza filtro di data ("Tutte le varianti").
export function allVariants(trips: Record<string, Trip>): Variant[] {
  const byKey = new Map<string, Variant>();
  for (const [routeId, , , shapeId] of Object.values(trips)) {
    if (!shapeId) continue;
    const key = `${routeId}|${shapeId}`;
    if (!byKey.has(key)) byKey.set(key, { key, routeId, shapeId });
  }
  return [...byKey.values()];
}

export interface LineFilters {
  agency: string; // 'ALL' oppure il codice agenzia
  nightOnly: boolean;
}

export function routeMatchesFilters(route: Route, filters: LineFilters): boolean {
  if (filters.agency !== 'ALL' && route.agency !== filters.agency) return false;
  if (filters.nightOnly && !isNightRoute(route)) return false;
  return true;
}

export function agencies(routes: Record<string, Route>): string[] {
  return [...new Set(Object.values(routes).map((r) => r.agency).filter(Boolean))].sort();
}

export function variantsOfGroup(group: LineGroup, variants: Variant[]): Variant[] {
  const ids = new Set(group.routeIds);
  return variants.filter((v) => ids.has(v.routeId));
}
