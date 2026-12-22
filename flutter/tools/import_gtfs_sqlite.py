#!/usr/bin/env python3
import csv
import sqlite3
from pathlib import Path

root = Path(__file__).resolve().parents[1]
assets = root / 'assets' / 'gtfs'
db_path = root / 'dev_transit.sqlite'

print('Assets dir:', assets)
print('DB path:', db_path)

conn = sqlite3.connect(str(db_path))
cur = conn.cursor()

# Create tables
cur.execute('''CREATE TABLE IF NOT EXISTS stops (
    id TEXT PRIMARY KEY,
    name TEXT,
    lat REAL,
    lon REAL
);
''')
cur.execute('''CREATE TABLE IF NOT EXISTS routes (
    id TEXT PRIMARY KEY,
    short_name TEXT,
    long_name TEXT,
    color TEXT
);
''')
cur.execute('''CREATE TABLE IF NOT EXISTS shape_points (
    shape_id TEXT,
    lat REAL,
    lon REAL,
    sequence INTEGER
);
''')
conn.commit()

def import_stops():
    path = assets / 'stops.txt'
    if not path.exists():
        print('stops.txt not found, skipping')
        return 0
    with path.open(newline='') as f:
        reader = csv.DictReader(f)
        to_insert = []
        for row in reader:
            try:
                sid = row.get('stop_id')
                name = row.get('stop_name')
                lat = float(row.get('stop_lat')) if row.get('stop_lat') else None
                lon = float(row.get('stop_lon')) if row.get('stop_lon') else None
                if sid and lat is not None and lon is not None:
                    to_insert.append((sid, name, lat, lon))
            except Exception as e:
                print('skip stop row', e, row)
        cur.executemany('INSERT OR REPLACE INTO stops(id,name,lat,lon) VALUES (?,?,?,?)', to_insert)
        conn.commit()
        print('Imported stops:', len(to_insert))
        return len(to_insert)

def import_routes():
    path = assets / 'routes.txt'
    if not path.exists():
        print('routes.txt not found, skipping')
        return 0
    with path.open(newline='') as f:
        reader = csv.DictReader(f)
        to_insert = []
        for row in reader:
            try:
                rid = row.get('route_id')
                short = row.get('route_short_name') or ''
                long = row.get('route_long_name')
                color = row.get('route_color')
                if rid:
                    to_insert.append((rid, short, long, color))
            except Exception as e:
                print('skip route row', e, row)
        cur.executemany('INSERT OR REPLACE INTO routes(id,short_name,long_name,color) VALUES (?,?,?,?)', to_insert)
        conn.commit()
        print('Imported routes:', len(to_insert))
        return len(to_insert)

def import_shapes(batch_size=50000):
    path = assets / 'shapes.txt'
    if not path.exists():
        print('shapes.txt not found, skipping')
        return 0
    with path.open(newline='') as f:
        reader = csv.DictReader(f)
        to_insert = []
        count = 0
        for row in reader:
            try:
                sid = row.get('shape_id')
                lat = float(row.get('shape_pt_lat')) if row.get('shape_pt_lat') else None
                lon = float(row.get('shape_pt_lon')) if row.get('shape_pt_lon') else None
                seq = int(row.get('shape_pt_sequence')) if row.get('shape_pt_sequence') else None
                if sid and lat is not None and lon is not None and seq is not None:
                    to_insert.append((sid, lat, lon, seq))
                    count += 1
                if len(to_insert) >= batch_size:
                    cur.executemany('INSERT INTO shape_points(shape_id,lat,lon,sequence) VALUES (?,?,?,?)', to_insert)
                    conn.commit()
                    to_insert = []
            except Exception as e:
                print('skip shape row', e)
        if to_insert:
            cur.executemany('INSERT INTO shape_points(shape_id,lat,lon,sequence) VALUES (?,?,?,?)', to_insert)
            conn.commit()
        print('Imported shapes:', count)
        return count

if __name__ == '__main__':
    s = import_stops()
    r = import_routes()
    # shapes are large; import only if needed
    sh = import_shapes()
    print('Done. stops:', s, 'routes:', r, 'shapes rows:', sh)
