// Quali linee e varianti mostrare, in base ai filtri e alla selezione.
import type { FilterState } from './filters';
import type { Calendar, Route } from './gtfs';
import {
  routeMatchesFilters,
  variantMatchesDate,
  type DateFilter,
  type LineGroup,
  type Variant,
} from './lines';
import { torinoDay, torinoSecondsOfDay } from './time';

// Una linea con le varianti che interessano in quel contesto.
export interface PickerLine {
  group: LineGroup;
  route: Route;
  variants: Variant[];
}

export function indexByRoute(variants: Variant[]): Map<string, Variant[]> {
  const out = new Map<string, Variant[]>();
  for (const v of variants) {
    const list = out.get(v.routeId);
    if (list) list.push(v);
    else out.set(v.routeId, [v]);
  }
  return out;
}

export function toDateFilter(filters: FilterState, now: Date): DateFilter {
  // Mezzogiorno evita che il fuso sposti la data scelta al giorno vicino.
  const day = torinoDay(filters.dateMode === 'date' ? new Date(`${filters.pickedDate}T12:00:00`) : now);
  return { mode: filters.dateMode, ...day, runningNow: filters.runningNow, nowSeconds: torinoSecondsOfDay(now) };
}

export function groupVariants(group: LineGroup, byRoute: Map<string, Variant[]>): Variant[] {
  return group.routeIds.flatMap((id) => byRoute.get(id) ?? []);
}

export function variantsOnDate(
  group: LineGroup,
  byRoute: Map<string, Variant[]>,
  calendar: Record<string, Calendar>,
  filter: DateFilter,
): Variant[] {
  return groupVariants(group, byRoute).filter((v) => variantMatchesDate(v, calendar, filter));
}

// Linee della griglia: filtri di agenzia, notturne e data; la metro per prima.
export function pickerLines(
  groups: LineGroup[],
  byRoute: Map<string, Variant[]>,
  data: { routes: Record<string, Route>; calendar: Record<string, Calendar> },
  filters: FilterState,
  now: Date,
): PickerLine[] {
  const filter = toDateFilter(filters, now);
  const lines: PickerLine[] = [];
  for (const group of groups) {
    const routeIds = group.routeIds.filter((id) => routeMatchesFilters(data.routes[id], filters));
    if (routeIds.length === 0) continue;
    const variants = variantsOnDate({ ...group, routeIds }, byRoute, data.calendar, filter);
    if (variants.length > 0) lines.push({ group, route: data.routes[routeIds[0]], variants });
  }
  const isMetro = (line: PickerLine) => line.route.type === 1;
  return [...lines.filter(isMetro), ...lines.filter((l) => !isMetro(l))];
}

// Linee con almeno una variante selezionata, indipendentemente dai filtri.
export function selectedLines(
  groups: LineGroup[],
  byRoute: Map<string, Variant[]>,
  routes: Record<string, Route>,
  selected: ReadonlySet<string>,
): PickerLine[] {
  return groups.flatMap((group) => {
    const variants = groupVariants(group, byRoute).filter((v) => selected.has(v.key));
    return variants.length > 0 ? [{ group, route: routes[variants[0].routeId], variants }] : [];
  });
}
