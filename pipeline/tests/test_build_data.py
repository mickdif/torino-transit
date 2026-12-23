import json
import sys
import tempfile
import unittest
from datetime import date
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import build_data as bd  # noqa: E402

MONDAY = date(2026, 9, 7)
SATURDAY = date(2026, 9, 5)


class ParseGtfsTimeTests(unittest.TestCase):
    def test_orari_oltre_mezzanotte(self):
        self.assertEqual(bd.parse_gtfs_time('25:10:00'), 25 * 3600 + 600)

    def test_valori_non_validi(self):
        self.assertIsNone(bd.parse_gtfs_time(''))
        self.assertIsNone(bd.parse_gtfs_time('ab:cd:ef'))


class ServiceRunsOnTests(unittest.TestCase):
    def setUp(self):
        self.cal = bd.Calendar(
            weekdays={'FERIALE': (True,) * 5 + (False, False)},
            ranges={'FERIALE': ('20260901', '20261231')},
        )

    def test_corre_solo_nei_giorni_previsti(self):
        self.assertTrue(bd.service_runs_on(self.cal, 'FERIALE', MONDAY))
        self.assertFalse(bd.service_runs_on(self.cal, 'FERIALE', SATURDAY))

    def test_eccezione_rimuove_la_corsa(self):
        self.cal.removed['FERIALE'].add('20260907')
        self.assertFalse(bd.service_runs_on(self.cal, 'FERIALE', MONDAY))

    def test_eccezione_aggiunge_fuori_periodo(self):
        self.cal.added['FERIALE'].add('20260905')
        self.assertTrue(bd.service_runs_on(self.cal, 'FERIALE', SATURDAY))


FEED_INFO = {'feed_version': 'test-1', 'feed_start_date': '20260901', 'feed_end_date': '20261231'}


def write_feed(feed_dir: Path, stop_times: list[str]) -> None:
    files = {
        'stops.txt': 'stop_id,stop_code,stop_name,stop_lat,stop_lon\n1,867,MARSIGLI,45.07,7.68\n2,868,ALTRA,45.08,7.69\n',
        'routes.txt': 'route_id,route_short_name,route_long_name,route_type\nR1,42,Linea 42,3\n',
        'trips.txt': 'route_id,service_id,trip_id,trip_headsign,shape_id\nR1,FERIALE,T1,CENTRO,SH1\nR1,FERIALE,T2,PERIFERIA,\n',
        'calendar.txt': 'service_id,monday,tuesday,wednesday,thursday,friday,saturday,sunday,start_date,end_date\n'
                        'FERIALE,1,1,1,1,1,0,0,20260901,20261231\n',
        'shapes.txt': 'shape_id,shape_pt_lat,shape_pt_lon,shape_pt_sequence\nSH1,45.07,7.68,2\nSH1,45.06,7.67,1\n',
        'feed_info.txt': 'feed_version\ntest-1\n',
        'stop_times.txt': 'trip_id,arrival_time,departure_time,stop_id,stop_sequence\n' + ''.join(stop_times),
    }
    for name, content in files.items():
        (feed_dir / name).write_text(content, encoding='utf-8')


class BuildTests(unittest.TestCase):
    def test_genera_partenze_ordinate_per_fermata(self):
        with tempfile.TemporaryDirectory() as tmp:
            feed_dir, out_dir = Path(tmp) / 'feed', Path(tmp) / 'out'
            feed_dir.mkdir()
            write_feed(feed_dir, [
                'T2,08:30:00,08:30:00,1,1\n',
                'T1,07:15:00,07:15:00,1,1\n',
                'T1,07:20:00,07:20:00,2,2\n',
            ])
            thresholds = bd.Thresholds(min_stops=2, min_routes=1, min_trips=2)

            manifest = bd.build(feed_dir, out_dir, FEED_INFO, thresholds)

            departures = json.loads((out_dir / 'stops' / '1.json').read_text(encoding='utf-8'))['departures']
            self.assertEqual(departures, [[7 * 3600 + 900, 'T1', 1], [8 * 3600 + 30 * 60, 'T2', 1]])
            self.assertEqual(manifest['counts']['departures'], 3)
            index = json.loads((out_dir / 'stop_variants.json').read_text(encoding='utf-8'))
            self.assertEqual(set(index['stops']), {'1', '2'})
            route, service, shape = index['variants'][index['stops']['2'][0]].split('|')
            self.assertTrue(route and service and shape)
            trips = json.loads((out_dir / 'trips.json').read_text(encoding='utf-8'))
            self.assertEqual(trips['T1'][4:], [7 * 3600 + 900, 7 * 3600 + 1200])

    def test_fermata_sconosciuta_blocca_il_build(self):
        with tempfile.TemporaryDirectory() as tmp:
            feed_dir, out_dir = Path(tmp) / 'feed', Path(tmp) / 'out'
            feed_dir.mkdir()
            write_feed(feed_dir, ['T1,07:15:00,07:15:00,999,1\n', 'T2,08:00:00,08:00:00,1,1\n'])
            thresholds = bd.Thresholds(min_stops=2, min_routes=1, min_trips=2)

            with self.assertRaises(bd.ValidationError):
                bd.build(feed_dir, out_dir, FEED_INFO, thresholds)


if __name__ == '__main__':
    unittest.main()
