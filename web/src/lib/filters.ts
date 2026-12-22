import { torinoDay } from './time';

export interface FilterState {
  agency: string; // 'ALL' oppure il codice agenzia
  nightOnly: boolean;
  runningNow: boolean;
  dateMode: 'today' | 'all' | 'date';
  pickedDate: string; // YYYY-MM-DD, come <input type="date">
}

export function defaultFilters(now = new Date()): FilterState {
  const { ymd } = torinoDay(now);
  return {
    agency: 'U',
    nightOnly: false,
    runningNow: false,
    dateMode: 'today',
    pickedDate: `${ymd.slice(0, 4)}-${ymd.slice(4, 6)}-${ymd.slice(6, 8)}`,
  };
}

export function filtersChanged(filters: FilterState): boolean {
  return filters.agency !== 'U' || filters.nightOnly || filters.runningNow || filters.dateMode !== 'today';
}
