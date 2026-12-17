import 'package:flutter/material.dart';
import 'data/local/database.dart';
import 'data/gtfs/gtfs_importer.dart';
import 'presentation/map/map_screen_fixed.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final db = AppDatabase();
  final existingStops = await db.select(db.stops).get();
  // Note: schema migrations only add new columns (e.g. stops.code,
  // trips.headsign) — they don't backfill them. An existing install that
  // upgrades in place keeps stops, so those columns stay null until a fresh
  // import (e.g. reinstall) runs.
  if (existingStops.isEmpty) {
    print('DB empty — importing GTFS data from assets...');
    final importer = GtfsImporter(db);
    await importer.importStops();
    await importer.importRoutes();
    await importer.importTrips();
    await importer.importShapes();
    await importer.importStopTimes();
    print('GTFS import completed.');
  } else {
    print(
      'DB already has ${existingStops.length} stops — skipping GTFS import.',
    );
  }

  runApp(const TorinoTransitApp());
}

class TorinoTransitApp extends StatelessWidget {
  const TorinoTransitApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Torino Transit',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
      home: const MapScreenFixed(),
    );
  }
}

// A minimal app used by the widget tests (test/widget_test.dart) which expects
// a `MyApp` widget with a counter and a '+' button.
class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  int _counter = 0;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('Test App')),
        body: Center(
          child: Text('$_counter', style: const TextStyle(fontSize: 24)),
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () => setState(() => _counter++),
          child: const Icon(Icons.add),
        ),
      ),
    );
  }
}
