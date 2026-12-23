// Date, orari e calendario di servizio, nel fuso di Torino.
import type { Calendar } from './gtfs';

export function serviceActiveOn(calendar: Calendar | undefined, ymd: string, weekdayIndex: number): boolean {
  if (!calendar) return false;
  if (calendar.removed.includes(ymd)) return false;
  if (calendar.added.includes(ymd)) return true;
  return ymd >= calendar.start && ymd <= calendar.end && calendar.days[weekdayIndex] === true;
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

export function formatSeconds(seconds: number): string {
  const total = Math.floor(seconds / 60) % (24 * 60);
  const hh = String(Math.floor(total / 60)).padStart(2, '0');
  const mm = String(total % 60).padStart(2, '0');
  return `${hh}:${mm}`;
}

// "20261222" -> "22/12/2026"; null se non è una data.
export function formatYmd(value: string): string | null {
  const m = /^(\d{4})(\d{2})(\d{2})/.exec(value);
  return m ? `${m[3]}/${m[2]}/${m[1]}` : null;
}
