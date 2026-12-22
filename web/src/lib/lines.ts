import { type Calendar, type Route, type Trip } from './gtfs';
import { serviceActiveOn, shiftDay } from './time';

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

// Una variante è una combinazione linea + servizio + tracciato, come in Flutter.
export interface Variant {
  key: string;
  routeId: string;
  serviceId: string;
  shapeId: string;
  headsign: string;
  // Prima e ultima partenza in secondi (può superare 86400); null se ignote.
  first: number | null;
  last: number | null;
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

// Ordine numerico: "2" < "10" < "10N"; le linee senza numero in coda.
export function compareShortName(a: string, b: string): number {
  const na = /^\d+/.exec(a)?.[0];
  const nb = /^\d+/.exec(b)?.[0];
  if (na !== undefined && nb !== undefined) {
    return Number(na) - Number(nb) || a.slice(na.length).localeCompare(b.slice(nb.length));
  }
  if (na !== undefined) return -1;
  if (nb !== undefined) return 1;
  return a.localeCompare(b);
}

export function groupLines(routes: Record<string, Route>): LineGroup[] {
  const byShortName = new Map<string, LineGroup>();
  for (const [routeId, route] of Object.entries(routes)) {
    const shortName = route.short.trim() || routeId;
    let group = byShortName.get(shortName);
    if (!group) {
      group = { shortName, longName: route.long, routeIds: [] };
      byShortName.set(shortName, group);
    }
    if (!group.longName && route.long) group.longName = route.long;
    group.routeIds.push(routeId);
  }
  return [...byShortName.values()].sort((a, b) => compareShortName(a.shortName, b.shortName));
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

export function variantKey(routeId: string, serviceId: string, shapeId: string | null): string {
  return `${routeId}|${serviceId}|${shapeId}`;
}

export function buildVariants(trips: Record<string, Trip>): Variant[] {
  const byKey = new Map<string, Variant>();
  for (const [routeId, serviceId, headsign, shapeId, first = null, last = null] of Object.values(trips)) {
    if (!shapeId) continue;
    const key = variantKey(routeId, serviceId, shapeId);
    const variant = byKey.get(key);
    if (!variant) {
      byKey.set(key, { key, routeId, serviceId, shapeId, headsign: headsign.trim(), first, last });
      continue;
    }
    if (first !== null && (variant.first === null || first < variant.first)) variant.first = first;
    if (last !== null && (variant.last === null || last > variant.last)) variant.last = last;
  }
  return [...byKey.values()];
}

export interface DateFilter {
  mode: 'today' | 'all' | 'date';
  // Giorno da controllare: oggi, oppure quello scelto.
  ymd: string;
  weekdayIndex: number;
  runningNow: boolean; // considerato solo con mode 'today'
  nowSeconds: number;
}

// La variante ha una corsa in questo momento del suo giorno di servizio.
function isRunningAt(variant: Variant, seconds: number): boolean {
  const { first, last } = variant;
  if (first === null || last === null) return true;
  return seconds >= first && seconds <= last;
}

export function variantMatchesDate(
  variant: Variant,
  calendar: Record<string, Calendar>,
  filter: DateFilter,
): boolean {
  if (filter.mode === 'all') return true;
  const service = calendar[variant.serviceId];
  const today = serviceActiveOn(service, filter.ymd, filter.weekdayIndex);
  if (filter.mode !== 'today' || !filter.runningNow) return today;
  if (today && isRunningAt(variant, filter.nowSeconds)) return true;
  // Dopo mezzanotte può essere in corso il servizio di ieri (orari oltre le 24:00).
  const yesterday = shiftDay(filter.ymd, -1);
  return (
    serviceActiveOn(service, yesterday.ymd, yesterday.weekdayIndex) && isRunningAt(variant, filter.nowSeconds + 86400)
  );
}

export function serviceLabel(calendar: Calendar | undefined): string {
  const days = calendar?.days.map((d) => (d ? '1' : '0')).join('') ?? '';
  if (days === '1111100') return 'feriale';
  if (days === '0000010') return 'sabato';
  if (days === '0000001') return 'festivo';
  if (days === '1111111') return 'tutti i giorni';
  if (days.slice(0, 5).includes('1') && days.slice(5).includes('1')) return 'misto';
  return 'alcuni giorni';
}

const LANDMARKS = [
  'STAZIONE', 'AUTOSTAZIONE', 'METRO', 'LINGOTTO', 'PARELLA', 'PARRELLA', 'POZZO STRADA',
  'PIAZZA VITTORIO', 'SAN PAOLO', 'CROCETTA', 'SUPERGA', 'SASSI', 'SAN SALVARIO', 'PARCO',
];

export function isLandmark(text: string): boolean {
  const upper = text.toUpperCase();
  return LANDMARKS.some((word) => upper.includes(word));
}

// Voce del menu direzioni: raccoglie le varianti che per l'utente si leggono uguali.
export interface VariantEntry {
  id: string;
  label: string;
  landmark: boolean;
  keys: string[];
}

export function variantEntries(variants: Variant[], calendar: Record<string, Calendar>): VariantEntry[] {
  const byId = new Map<string, VariantEntry>();
  for (const v of variants) {
    const direction = v.headsign || `tracciato ${v.shapeId}`;
    const label = `${direction} · ${serviceLabel(calendar[v.serviceId])}`;
    const id = label;
    const entry = byId.get(id);
    if (entry) entry.keys.push(v.key);
    else byId.set(id, { id, label, landmark: isLandmark(v.headsign), keys: [v.key] });
  }
  return [...byId.values()].sort((a, b) => a.label.localeCompare(b.label));
}

export type SelectionState = 'all' | 'some' | 'none';

export function selectionState(keys: string[], selected: ReadonlySet<string>): SelectionState {
  const count = keys.filter((k) => selected.has(k)).length;
  if (count === 0) return 'none';
  return count === keys.length ? 'all' : 'some';
}
