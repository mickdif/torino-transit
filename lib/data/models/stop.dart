class Stop {
  final String id;
  final String name;
  final double lat;
  final double lon;

  const Stop({
    required this.id,
    required this.name,
    required this.lat,
    required this.lon,
  });

  factory Stop.fromGtfsRow(List<dynamic> row) {
    return Stop(
      id: row[0].toString(),
      name: row[2].toString(),
      lat: double.parse(row[4].toString()),
      lon: double.parse(row[5].toString()),
    );
  }
}
