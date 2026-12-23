#!/usr/bin/env python3
"""Genera i dati statici della web app a partire dal GTFS di GTT.

Uso:
  python pipeline/build_data.py                              # scarica lo zip ufficiale
  python pipeline/build_data.py --input-dir gtt_gtfs         # usa una cartella locale
  python pipeline/build_data.py --previous-version 20260728  # esce se la feed_version è invariata

Output in pipeline/out (o --out-dir):
  stops.json, routes.json, shapes.json, trips.json, calendar.json, manifest.json
  stop_variants.json    linee (linea|servizio|tracciato) che passano da ogni fermata
  trips.json: {trip_id: [route_id, service_id, headsign, shape_id, prima_partenza, ultima_partenza]}
  stops/<stop_id>.json  partenze della fermata: [[secondi_da_mezzanotte, trip_id, stop_sequence], ...]
"""
from __future__ import annotations

import argparse
import csv
import json
import os
import re
import shutil
import sys
import tempfile
import urllib.request
import zipfile
from collections import defaultdict
from dataclasses import dataclass, field
from datetime import date, datetime, timezone
from pathlib import Path

GTFS_ZIP_URL = 'https://www.gtt.to.it/open_data/gtt_gtfs.zip'
DEFAULT_OUT_DIR = Path(__file__).resolve().parent / 'out'
MAX_FILE_BYTES = 25 * 1024 * 1024  # limite per file di Cloudflare Pages
DAY_COLUMNS = ('monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday')
SAFE_ID = re.compile(r'^[A-Za-z0-9_-]+$')


class ValidationError(Exception):
    pass


@dataclass(frozen=True)
class Thresholds:
    min_stops: int = 1000
    min_routes: int = 50
    min_trips: int = 10000
    # Quota massima di righe non valide (orari, corse o fermate sconosciute) sul totale.
    max_bad_ratio: float = 0.005


@dataclass
class Calendar:
    weekdays: dict[str, tuple[bool, ...]] = field(default_factory=dict)
    ranges: dict[str, tuple[str, str]] = field(default_factory=dict)
    added: defaultdict[str, set[str]] = field(default_factory=lambda: defaultdict(set))
    removed: defaultdict[str, set[str]] = field(default_factory=lambda: defaultdict(set))


@dataclass
class Stats:
    stop_times: int = 0
    bad_time: int = 0
    unknown_trip: int = 0


def parse_gtfs_time(value: str | None) -> int | None:
    """Converte 'HH:MM:SS' in secondi dalla mezzanotte del giorno di servizio.

    GTFS ammette orari oltre le 24:00 (corse notturne), quindi il risultato può superare 86400.
    """
    if not value:
        return None
    try:
        hours, minutes, seconds = (int(part) for part in value.split(':'))
    except ValueError:
        return None
    return hours * 3600 + minutes * 60 + seconds


def service_runs_on(cal: Calendar, service_id: str, day: date) -> bool:
    ymd = day.strftime('%Y%m%d')
    if ymd in cal.removed.get(service_id, ()):
        return False
    if ymd in cal.added.get(service_id, ()):
        return True
    period = cal.ranges.get(service_id)
    if period is None:
        return False
    start, end = period
    return start <= ymd <= end and cal.weekdays[service_id][day.weekday()]


def read_rows(path: Path):
    with path.open(newline='', encoding='utf-8-sig') as handle:
        yield from csv.DictReader(handle)


def download_feed(url: str, workdir: Path) -> Path:
    zip_path = workdir / 'gtt_gtfs.zip'
    request = urllib.request.Request(url, headers={'User-Agent': 'torino-transit-pipeline/1.0'})
    with urllib.request.urlopen(request, timeout=120) as response, zip_path.open('wb') as out:
        shutil.copyfileobj(response, out)
    extract_dir = workdir / 'feed'
    with zipfile.ZipFile(zip_path) as archive:
        archive.extractall(extract_dir)
    matches = list(extract_dir.rglob('feed_info.txt'))
    if not matches:
        raise ValidationError('feed_info.txt non trovato nello zip')
    return matches[0].parent


def read_feed_info(feed_dir: Path) -> dict[str, str]:
    rows = list(read_rows(feed_dir / 'feed_info.txt'))
    if not rows or not rows[0].get('feed_version'):
        raise ValidationError('feed_info.txt senza feed_version')
    return rows[0]


def load_stops(feed_dir: Path) -> dict[str, dict]:
    stops: dict[str, dict] = {}
    for row in read_rows(feed_dir / 'stops.txt'):
        try:
            lat = float(row['stop_lat'])
            lon = float(row['stop_lon'])
        except (KeyError, ValueError):
            continue  # senza coordinate la fermata non è mostrabile; le sue partenze verranno contate come sconosciute
        stops[row['stop_id']] = {
            'id': row['stop_id'],
            'code': row.get('stop_code') or None,
            'name': row.get('stop_name', ''),
            'lat': round(lat, 6),
            'lon': round(lon, 6),
            'wheelchair': row.get('wheelchair_boarding') or '0',
        }
    return stops


def load_routes(feed_dir: Path) -> dict[str, dict]:
    return {
        row['route_id']: {
            'short': row.get('route_short_name', ''),
            'long': row.get('route_long_name', ''),
            'agency': row.get('agency_id', ''),
            'color': row.get('route_color', ''),
            'type': int(row.get('route_type') or 3),
        }
        for row in read_rows(feed_dir / 'routes.txt')
    }


def load_trips(feed_dir: Path) -> dict[str, dict]:
    return {
        row['trip_id']: {
            'route': row['route_id'],
            'service': row['service_id'],
            'headsign': row.get('trip_headsign', ''),
            'shape': row.get('shape_id') or None,
        }
        for row in read_rows(feed_dir / 'trips.txt')
    }


def load_calendar(feed_dir: Path) -> Calendar:
    cal = Calendar()
    calendar_path = feed_dir / 'calendar.txt'
    if calendar_path.exists():
        for row in read_rows(calendar_path):
            service = row['service_id']
            cal.weekdays[service] = tuple(row[day] == '1' for day in DAY_COLUMNS)
            cal.ranges[service] = (row['start_date'], row['end_date'])
    dates_path = feed_dir / 'calendar_dates.txt'
    if dates_path.exists():
        for row in read_rows(dates_path):
            target = cal.added if row['exception_type'] == '1' else cal.removed
            target[row['service_id']].add(row['date'])
    return cal


def load_shapes(feed_dir: Path) -> dict[str, list[list[float]]]:
    points: defaultdict[str, list[tuple[int, float, float]]] = defaultdict(list)
    for row in read_rows(feed_dir / 'shapes.txt'):
        points[row['shape_id']].append(
            (int(row['shape_pt_sequence']), round(float(row['shape_pt_lat']), 5), round(float(row['shape_pt_lon']), 5))
        )
    return {
        shape_id: [[lat, lon] for _, lat, lon in sorted(pts)]
        for shape_id, pts in points.items()
    }


def group_departures(feed_dir: Path, trips: dict[str, dict]) -> tuple[dict[str, list], Stats]:
    by_stop: defaultdict[str, list[tuple[int, str, int]]] = defaultdict(list)
    stats = Stats()
    for row in read_rows(feed_dir / 'stop_times.txt'):
        stats.stop_times += 1
        seconds = parse_gtfs_time(row['departure_time'])
        if seconds is None:
            stats.bad_time += 1
            continue
        if row['trip_id'] not in trips:
            stats.unknown_trip += 1
            continue
        by_stop[row['stop_id']].append((seconds, row['trip_id'], int(row['stop_sequence'])))
    return by_stop, stats


def trip_time_spans(by_stop: dict[str, list]) -> dict[str, tuple[int, int]]:
    """Prima e ultima partenza di ogni corsa, per il filtro "in servizio ora"."""
    spans: dict[str, tuple[int, int]] = {}
    for departures in by_stop.values():
        for seconds, trip_id, _ in departures:
            first, last = spans.get(trip_id, (seconds, seconds))
            spans[trip_id] = (min(first, seconds), max(last, seconds))
    return spans


def stop_variants(trips: dict[str, dict], by_stop: dict[str, list]) -> dict:
    """Per ogni fermata, gli indici delle combinazioni linea|servizio|tracciato che vi passano."""
    index: dict[str, int] = {}
    stops: dict[str, list[int]] = {}
    for stop_id, departures in sorted(by_stop.items()):
        keys = set()
        for _, trip_id, _ in departures:
            trip = trips[trip_id]
            keys.add(f"{trip['route']}|{trip['service']}|{trip['shape'] or 'null'}")
        stops[stop_id] = [index.setdefault(key, len(index)) for key in sorted(keys)]
    return {'variants': list(index), 'stops': stops}


def validate(stops, routes, trips, by_stop, stats: Stats, thresholds: Thresholds) -> None:
    errors: list[str] = []
    if len(stops) < thresholds.min_stops:
        errors.append(f'troppe poche fermate: {len(stops)} (minimo {thresholds.min_stops})')
    if len(routes) < thresholds.min_routes:
        errors.append(f'troppe poche linee: {len(routes)} (minimo {thresholds.min_routes})')
    if len(trips) < thresholds.min_trips:
        errors.append(f'troppo poche corse: {len(trips)} (minimo {thresholds.min_trips})')

    unknown_stop = sum(len(deps) for stop_id, deps in by_stop.items() if stop_id not in stops)
    trips_unknown_route = sum(1 for trip in trips.values() if trip['route'] not in routes)
    checks = (
        ('orari non validi', stats.bad_time, stats.stop_times),
        ('corse sconosciute negli orari', stats.unknown_trip, stats.stop_times),
        ('fermate sconosciute negli orari', unknown_stop, stats.stop_times),
        ('corse con linea sconosciuta', trips_unknown_route, len(trips)),
    )
    for label, bad, total in checks:
        if total and bad / total > thresholds.max_bad_ratio:
            errors.append(f'{label}: {bad} su {total}')

    invalid_ids = [stop_id for stop_id in by_stop if not SAFE_ID.match(stop_id)]
    if invalid_ids:
        errors.append(f'id fermata non sicuri come nome di file: {invalid_ids[:5]}')

    if errors:
        raise ValidationError('; '.join(errors))


def write_json(path: Path, data) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open('w', encoding='utf-8') as handle:
        json.dump(data, handle, ensure_ascii=False, separators=(',', ':'))


def write_outputs(out_dir: Path, stops, routes, trips, shapes, cal: Calendar, by_stop, manifest: dict) -> None:
    if out_dir.exists():
        shutil.rmtree(out_dir)
    out_dir.mkdir(parents=True)

    write_json(out_dir / 'stops.json', sorted(stops.values(), key=lambda stop: stop['id']))
    write_json(out_dir / 'routes.json', routes)
    spans = trip_time_spans(by_stop)
    write_json(out_dir / 'trips.json', {
        trip_id: [trip['route'], trip['service'], trip['headsign'], trip['shape'], *spans.get(trip_id, (None, None))]
        for trip_id, trip in trips.items()
    })
    write_json(out_dir / 'shapes.json', shapes)
    write_json(out_dir / 'stop_variants.json', stop_variants(trips, by_stop))

    services = {trip['service'] for trip in trips.values()}
    write_json(out_dir / 'calendar.json', {
        service: {
            'days': list(cal.weekdays.get(service, (False,) * 7)),
            'start': cal.ranges.get(service, (None, None))[0],
            'end': cal.ranges.get(service, (None, None))[1],
            'added': sorted(cal.added.get(service, ())),
            'removed': sorted(cal.removed.get(service, ())),
        }
        for service in sorted(services)
    })

    for stop_id, departures in by_stop.items():
        departures.sort()
        write_json(out_dir / 'stops' / f'{stop_id}.json', {'departures': [list(d) for d in departures]})

    write_json(out_dir / 'manifest.json', manifest)

    too_big = [p.name for p in out_dir.rglob('*.json') if p.stat().st_size > MAX_FILE_BYTES]
    if too_big:
        raise ValidationError(f'file oltre il limite di Cloudflare Pages: {too_big[:5]}')


def build(feed_dir: Path, out_dir: Path, feed_info: dict[str, str], thresholds: Thresholds) -> dict:
    stops = load_stops(feed_dir)
    routes = load_routes(feed_dir)
    trips = load_trips(feed_dir)
    cal = load_calendar(feed_dir)
    shapes = load_shapes(feed_dir)
    by_stop, stats = group_departures(feed_dir, trips)

    validate(stops, routes, trips, by_stop, stats, thresholds)

    manifest = {
        'feed_version': feed_info['feed_version'],
        'feed_start_date': feed_info.get('feed_start_date'),
        'feed_end_date': feed_info.get('feed_end_date'),
        'generated_at': datetime.now(timezone.utc).isoformat(timespec='seconds'),
        'counts': {
            'stops': len(stops),
            'stops_with_departures': sum(1 for stop_id in by_stop if stop_id in stops),
            'routes': len(routes),
            'trips': len(trips),
            'shapes': len(shapes),
            'departures': stats.stop_times - stats.bad_time - stats.unknown_trip,
        },
    }
    write_outputs(out_dir, stops, routes, trips, shapes, cal, by_stop, manifest)
    return manifest


def write_github_output(**values) -> None:
    target = os.environ.get('GITHUB_OUTPUT')
    if not target:
        return
    with open(target, 'a', encoding='utf-8') as handle:
        for key, value in values.items():
            handle.write(f'{key}={str(value).lower()}\n')


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--input-dir', type=Path, help='cartella con i file GTFS (salta il download)')
    parser.add_argument('--zip-url', default=GTFS_ZIP_URL)
    parser.add_argument('--out-dir', type=Path, default=DEFAULT_OUT_DIR)
    parser.add_argument('--previous-version', default='', help='feed_version già pubblicata: se uguale, non ricostruisce')
    args = parser.parse_args(argv)

    with tempfile.TemporaryDirectory() as tmp:
        feed_dir = args.input_dir or download_feed(args.zip_url, Path(tmp))
        feed_info = read_feed_info(feed_dir)
        version = feed_info['feed_version']
        if version == args.previous_version:
            print(f'feed_version {version} invariata: nessuna ricostruzione')
            write_github_output(changed=False, feed_version=version)
            return 0
        manifest = build(feed_dir, args.out_dir, feed_info, Thresholds())

    print(f"feed_version {version}: {manifest['counts']}")
    write_github_output(changed=True, feed_version=version)
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except ValidationError as error:
        print(f'ERRORE validazione: {error}', file=sys.stderr)
        sys.exit(1)
