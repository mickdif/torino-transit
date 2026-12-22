import type { TodayDeparture } from './gtfs';

// Una partenza resta "attuale" per 5 minuti dopo l'orario, come kPastTolerance in Flutter.
const PAST_TOLERANCE_SECONDS = 5 * 60;

// Secondi dalla mezzanotte di oggi nel fuso di Torino.
export function torinoSecondsOfDay(now: Date): number {
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Europe/Rome',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hourCycle: 'h23',
  }).formatToParts(now);
  const get = (type: string) => Number(parts.find((p) => p.type === type)?.value ?? 0);
  return get('hour') * 3600 + get('minute') * 60 + get('second');
}

export function isPast(seconds: number, nowSeconds: number): boolean {
  return seconds < nowSeconds - PAST_TOLERANCE_SECONDS;
}

// Fino a `count` righe centrate su "adesso": prima le future, poi le passate più vicine.
export function pickDisplayRows(
  sorted: TodayDeparture[],
  nowSeconds: number,
  count = 3,
): TodayDeparture[] {
  const future = sorted.filter((d) => !isPast(d.seconds, nowSeconds));
  const past = sorted.filter((d) => isPast(d.seconds, nowSeconds));
  if (future.length >= count) return future.slice(0, count);
  const needed = count - future.length;
  const fromPast = past.length > needed ? past.slice(past.length - needed) : past;
  return [...fromPast, ...future];
}

// "tra 3 min"; vuoto oltre 99 minuti, dove l'orario dell'istante è più utile.
export function minutesUntilLabel(seconds: number, nowSeconds: number): string {
  const diff = Math.trunc((seconds - nowSeconds) / 60);
  if (diff <= 0) return 'in arrivo';
  if (diff > 99) return '';
  return `tra ${diff} min`;
}

// Riepilogo di una linea: "tra 4 min e 12 min" con le prime due corse future.
export function etaPhrase(minutes: number | null, minutes2: number | null): string {
  if (minutes === null) return 'nessuna corsa in programma';
  if (minutes > 99) return '';
  const first = minutes <= 0 ? 'in arrivo' : `tra ${minutes} min`;
  if (minutes2 === null) return `${first} - ultima corsa`;
  if (minutes2 > 99) return first;
  return `${first} e ${minutes2} min`;
}

// Destinazione e riepilogo ETA di un gruppo, dalle corse future della linea.
export function lineSummary(
  rows: TodayDeparture[],
  nowSeconds: number,
): { headsign: string; phrase: string } {
  const future = rows.filter((d) => !isPast(d.seconds, nowSeconds));
  const minutesAt = (i: number) =>
    future[i] ? Math.trunc((future[i].seconds - nowSeconds) / 60) : null;
  return {
    headsign: future[0]?.headsign.trim() ?? '',
    phrase: etaPhrase(minutesAt(0), minutesAt(1)),
  };
}

// Raggruppa per linea mantenendo l'ordine cronologico di prima comparsa.
export function groupByLine(rows: TodayDeparture[]): Map<string, TodayDeparture[]> {
  const groups = new Map<string, TodayDeparture[]>();
  for (const row of rows) {
    const key = row.route?.short ?? 'linea';
    const list = groups.get(key);
    if (list) list.push(row);
    else groups.set(key, [row]);
  }
  return groups;
}
