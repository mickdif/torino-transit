// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $StopsTable extends Stops with TableInfo<$StopsTable, Stop> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StopsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _latMeta = const VerificationMeta('lat');
  @override
  late final GeneratedColumn<double> lat = GeneratedColumn<double>(
    'lat',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lonMeta = const VerificationMeta('lon');
  @override
  late final GeneratedColumn<double> lon = GeneratedColumn<double>(
    'lon',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _codeMeta = const VerificationMeta('code');
  @override
  late final GeneratedColumn<String> code = GeneratedColumn<String>(
    'code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _descMeta = const VerificationMeta('desc');
  @override
  late final GeneratedColumn<String> desc = GeneratedColumn<String>(
    'desc',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, lat, lon, code, desc];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'stops';
  @override
  VerificationContext validateIntegrity(
    Insertable<Stop> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('lat')) {
      context.handle(
        _latMeta,
        lat.isAcceptableOrUnknown(data['lat']!, _latMeta),
      );
    } else if (isInserting) {
      context.missing(_latMeta);
    }
    if (data.containsKey('lon')) {
      context.handle(
        _lonMeta,
        lon.isAcceptableOrUnknown(data['lon']!, _lonMeta),
      );
    } else if (isInserting) {
      context.missing(_lonMeta);
    }
    if (data.containsKey('code')) {
      context.handle(
        _codeMeta,
        code.isAcceptableOrUnknown(data['code']!, _codeMeta),
      );
    }
    if (data.containsKey('desc')) {
      context.handle(
        _descMeta,
        desc.isAcceptableOrUnknown(data['desc']!, _descMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Stop map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Stop(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      lat: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}lat'],
      )!,
      lon: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}lon'],
      )!,
      code: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}code'],
      ),
      desc: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}desc'],
      ),
    );
  }

  @override
  $StopsTable createAlias(String alias) {
    return $StopsTable(attachedDatabase, alias);
  }
}

class Stop extends DataClass implements Insertable<Stop> {
  final String id;
  final String name;
  final double lat;
  final double lon;
  final String? code;
  final String? desc;
  const Stop({
    required this.id,
    required this.name,
    required this.lat,
    required this.lon,
    this.code,
    this.desc,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['lat'] = Variable<double>(lat);
    map['lon'] = Variable<double>(lon);
    if (!nullToAbsent || code != null) {
      map['code'] = Variable<String>(code);
    }
    if (!nullToAbsent || desc != null) {
      map['desc'] = Variable<String>(desc);
    }
    return map;
  }

  StopsCompanion toCompanion(bool nullToAbsent) {
    return StopsCompanion(
      id: Value(id),
      name: Value(name),
      lat: Value(lat),
      lon: Value(lon),
      code: code == null && nullToAbsent ? const Value.absent() : Value(code),
      desc: desc == null && nullToAbsent ? const Value.absent() : Value(desc),
    );
  }

  factory Stop.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Stop(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      lat: serializer.fromJson<double>(json['lat']),
      lon: serializer.fromJson<double>(json['lon']),
      code: serializer.fromJson<String?>(json['code']),
      desc: serializer.fromJson<String?>(json['desc']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'lat': serializer.toJson<double>(lat),
      'lon': serializer.toJson<double>(lon),
      'code': serializer.toJson<String?>(code),
      'desc': serializer.toJson<String?>(desc),
    };
  }

  Stop copyWith({
    String? id,
    String? name,
    double? lat,
    double? lon,
    Value<String?> code = const Value.absent(),
    Value<String?> desc = const Value.absent(),
  }) => Stop(
    id: id ?? this.id,
    name: name ?? this.name,
    lat: lat ?? this.lat,
    lon: lon ?? this.lon,
    code: code.present ? code.value : this.code,
    desc: desc.present ? desc.value : this.desc,
  );
  Stop copyWithCompanion(StopsCompanion data) {
    return Stop(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      lat: data.lat.present ? data.lat.value : this.lat,
      lon: data.lon.present ? data.lon.value : this.lon,
      code: data.code.present ? data.code.value : this.code,
      desc: data.desc.present ? data.desc.value : this.desc,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Stop(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('lat: $lat, ')
          ..write('lon: $lon, ')
          ..write('code: $code, ')
          ..write('desc: $desc')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, lat, lon, code, desc);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Stop &&
          other.id == this.id &&
          other.name == this.name &&
          other.lat == this.lat &&
          other.lon == this.lon &&
          other.code == this.code &&
          other.desc == this.desc);
}

class StopsCompanion extends UpdateCompanion<Stop> {
  final Value<String> id;
  final Value<String> name;
  final Value<double> lat;
  final Value<double> lon;
  final Value<String?> code;
  final Value<String?> desc;
  final Value<int> rowid;
  const StopsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.lat = const Value.absent(),
    this.lon = const Value.absent(),
    this.code = const Value.absent(),
    this.desc = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  StopsCompanion.insert({
    required String id,
    required String name,
    required double lat,
    required double lon,
    this.code = const Value.absent(),
    this.desc = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       lat = Value(lat),
       lon = Value(lon);
  static Insertable<Stop> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<double>? lat,
    Expression<double>? lon,
    Expression<String>? code,
    Expression<String>? desc,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (lat != null) 'lat': lat,
      if (lon != null) 'lon': lon,
      if (code != null) 'code': code,
      if (desc != null) 'desc': desc,
      if (rowid != null) 'rowid': rowid,
    });
  }

  StopsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<double>? lat,
    Value<double>? lon,
    Value<String?>? code,
    Value<String?>? desc,
    Value<int>? rowid,
  }) {
    return StopsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      lat: lat ?? this.lat,
      lon: lon ?? this.lon,
      code: code ?? this.code,
      desc: desc ?? this.desc,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (lat.present) {
      map['lat'] = Variable<double>(lat.value);
    }
    if (lon.present) {
      map['lon'] = Variable<double>(lon.value);
    }
    if (code.present) {
      map['code'] = Variable<String>(code.value);
    }
    if (desc.present) {
      map['desc'] = Variable<String>(desc.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StopsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('lat: $lat, ')
          ..write('lon: $lon, ')
          ..write('code: $code, ')
          ..write('desc: $desc, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RoutesTable extends Routes with TableInfo<$RoutesTable, Route> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RoutesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _shortNameMeta = const VerificationMeta(
    'shortName',
  );
  @override
  late final GeneratedColumn<String> shortName = GeneratedColumn<String>(
    'short_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _longNameMeta = const VerificationMeta(
    'longName',
  );
  @override
  late final GeneratedColumn<String> longName = GeneratedColumn<String>(
    'long_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _colorMeta = const VerificationMeta('color');
  @override
  late final GeneratedColumn<String> color = GeneratedColumn<String>(
    'color',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _agencyIdMeta = const VerificationMeta(
    'agencyId',
  );
  @override
  late final GeneratedColumn<String> agencyId = GeneratedColumn<String>(
    'agency_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _routeTypeMeta = const VerificationMeta(
    'routeType',
  );
  @override
  late final GeneratedColumn<int> routeType = GeneratedColumn<int>(
    'route_type',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    shortName,
    longName,
    color,
    agencyId,
    routeType,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'routes';
  @override
  VerificationContext validateIntegrity(
    Insertable<Route> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('short_name')) {
      context.handle(
        _shortNameMeta,
        shortName.isAcceptableOrUnknown(data['short_name']!, _shortNameMeta),
      );
    } else if (isInserting) {
      context.missing(_shortNameMeta);
    }
    if (data.containsKey('long_name')) {
      context.handle(
        _longNameMeta,
        longName.isAcceptableOrUnknown(data['long_name']!, _longNameMeta),
      );
    }
    if (data.containsKey('color')) {
      context.handle(
        _colorMeta,
        color.isAcceptableOrUnknown(data['color']!, _colorMeta),
      );
    }
    if (data.containsKey('agency_id')) {
      context.handle(
        _agencyIdMeta,
        agencyId.isAcceptableOrUnknown(data['agency_id']!, _agencyIdMeta),
      );
    }
    if (data.containsKey('route_type')) {
      context.handle(
        _routeTypeMeta,
        routeType.isAcceptableOrUnknown(data['route_type']!, _routeTypeMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Route map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Route(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      shortName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}short_name'],
      )!,
      longName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}long_name'],
      ),
      color: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color'],
      ),
      agencyId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agency_id'],
      ),
      routeType: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}route_type'],
      ),
    );
  }

  @override
  $RoutesTable createAlias(String alias) {
    return $RoutesTable(attachedDatabase, alias);
  }
}

class Route extends DataClass implements Insertable<Route> {
  final String id;
  final String shortName;
  final String? longName;
  final String? color;
  final String? agencyId;
  final int? routeType;
  const Route({
    required this.id,
    required this.shortName,
    this.longName,
    this.color,
    this.agencyId,
    this.routeType,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['short_name'] = Variable<String>(shortName);
    if (!nullToAbsent || longName != null) {
      map['long_name'] = Variable<String>(longName);
    }
    if (!nullToAbsent || color != null) {
      map['color'] = Variable<String>(color);
    }
    if (!nullToAbsent || agencyId != null) {
      map['agency_id'] = Variable<String>(agencyId);
    }
    if (!nullToAbsent || routeType != null) {
      map['route_type'] = Variable<int>(routeType);
    }
    return map;
  }

  RoutesCompanion toCompanion(bool nullToAbsent) {
    return RoutesCompanion(
      id: Value(id),
      shortName: Value(shortName),
      longName: longName == null && nullToAbsent
          ? const Value.absent()
          : Value(longName),
      color: color == null && nullToAbsent
          ? const Value.absent()
          : Value(color),
      agencyId: agencyId == null && nullToAbsent
          ? const Value.absent()
          : Value(agencyId),
      routeType: routeType == null && nullToAbsent
          ? const Value.absent()
          : Value(routeType),
    );
  }

  factory Route.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Route(
      id: serializer.fromJson<String>(json['id']),
      shortName: serializer.fromJson<String>(json['shortName']),
      longName: serializer.fromJson<String?>(json['longName']),
      color: serializer.fromJson<String?>(json['color']),
      agencyId: serializer.fromJson<String?>(json['agencyId']),
      routeType: serializer.fromJson<int?>(json['routeType']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'shortName': serializer.toJson<String>(shortName),
      'longName': serializer.toJson<String?>(longName),
      'color': serializer.toJson<String?>(color),
      'agencyId': serializer.toJson<String?>(agencyId),
      'routeType': serializer.toJson<int?>(routeType),
    };
  }

  Route copyWith({
    String? id,
    String? shortName,
    Value<String?> longName = const Value.absent(),
    Value<String?> color = const Value.absent(),
    Value<String?> agencyId = const Value.absent(),
    Value<int?> routeType = const Value.absent(),
  }) => Route(
    id: id ?? this.id,
    shortName: shortName ?? this.shortName,
    longName: longName.present ? longName.value : this.longName,
    color: color.present ? color.value : this.color,
    agencyId: agencyId.present ? agencyId.value : this.agencyId,
    routeType: routeType.present ? routeType.value : this.routeType,
  );
  Route copyWithCompanion(RoutesCompanion data) {
    return Route(
      id: data.id.present ? data.id.value : this.id,
      shortName: data.shortName.present ? data.shortName.value : this.shortName,
      longName: data.longName.present ? data.longName.value : this.longName,
      color: data.color.present ? data.color.value : this.color,
      agencyId: data.agencyId.present ? data.agencyId.value : this.agencyId,
      routeType: data.routeType.present ? data.routeType.value : this.routeType,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Route(')
          ..write('id: $id, ')
          ..write('shortName: $shortName, ')
          ..write('longName: $longName, ')
          ..write('color: $color, ')
          ..write('agencyId: $agencyId, ')
          ..write('routeType: $routeType')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, shortName, longName, color, agencyId, routeType);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Route &&
          other.id == this.id &&
          other.shortName == this.shortName &&
          other.longName == this.longName &&
          other.color == this.color &&
          other.agencyId == this.agencyId &&
          other.routeType == this.routeType);
}

class RoutesCompanion extends UpdateCompanion<Route> {
  final Value<String> id;
  final Value<String> shortName;
  final Value<String?> longName;
  final Value<String?> color;
  final Value<String?> agencyId;
  final Value<int?> routeType;
  final Value<int> rowid;
  const RoutesCompanion({
    this.id = const Value.absent(),
    this.shortName = const Value.absent(),
    this.longName = const Value.absent(),
    this.color = const Value.absent(),
    this.agencyId = const Value.absent(),
    this.routeType = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RoutesCompanion.insert({
    required String id,
    required String shortName,
    this.longName = const Value.absent(),
    this.color = const Value.absent(),
    this.agencyId = const Value.absent(),
    this.routeType = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       shortName = Value(shortName);
  static Insertable<Route> custom({
    Expression<String>? id,
    Expression<String>? shortName,
    Expression<String>? longName,
    Expression<String>? color,
    Expression<String>? agencyId,
    Expression<int>? routeType,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (shortName != null) 'short_name': shortName,
      if (longName != null) 'long_name': longName,
      if (color != null) 'color': color,
      if (agencyId != null) 'agency_id': agencyId,
      if (routeType != null) 'route_type': routeType,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RoutesCompanion copyWith({
    Value<String>? id,
    Value<String>? shortName,
    Value<String?>? longName,
    Value<String?>? color,
    Value<String?>? agencyId,
    Value<int?>? routeType,
    Value<int>? rowid,
  }) {
    return RoutesCompanion(
      id: id ?? this.id,
      shortName: shortName ?? this.shortName,
      longName: longName ?? this.longName,
      color: color ?? this.color,
      agencyId: agencyId ?? this.agencyId,
      routeType: routeType ?? this.routeType,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (shortName.present) {
      map['short_name'] = Variable<String>(shortName.value);
    }
    if (longName.present) {
      map['long_name'] = Variable<String>(longName.value);
    }
    if (color.present) {
      map['color'] = Variable<String>(color.value);
    }
    if (agencyId.present) {
      map['agency_id'] = Variable<String>(agencyId.value);
    }
    if (routeType.present) {
      map['route_type'] = Variable<int>(routeType.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RoutesCompanion(')
          ..write('id: $id, ')
          ..write('shortName: $shortName, ')
          ..write('longName: $longName, ')
          ..write('color: $color, ')
          ..write('agencyId: $agencyId, ')
          ..write('routeType: $routeType, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ShapePointsTable extends ShapePoints
    with TableInfo<$ShapePointsTable, ShapePoint> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ShapePointsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _shapeIdMeta = const VerificationMeta(
    'shapeId',
  );
  @override
  late final GeneratedColumn<String> shapeId = GeneratedColumn<String>(
    'shape_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _latMeta = const VerificationMeta('lat');
  @override
  late final GeneratedColumn<double> lat = GeneratedColumn<double>(
    'lat',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lonMeta = const VerificationMeta('lon');
  @override
  late final GeneratedColumn<double> lon = GeneratedColumn<double>(
    'lon',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sequenceMeta = const VerificationMeta(
    'sequence',
  );
  @override
  late final GeneratedColumn<int> sequence = GeneratedColumn<int>(
    'sequence',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [shapeId, lat, lon, sequence];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'shape_points';
  @override
  VerificationContext validateIntegrity(
    Insertable<ShapePoint> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('shape_id')) {
      context.handle(
        _shapeIdMeta,
        shapeId.isAcceptableOrUnknown(data['shape_id']!, _shapeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_shapeIdMeta);
    }
    if (data.containsKey('lat')) {
      context.handle(
        _latMeta,
        lat.isAcceptableOrUnknown(data['lat']!, _latMeta),
      );
    } else if (isInserting) {
      context.missing(_latMeta);
    }
    if (data.containsKey('lon')) {
      context.handle(
        _lonMeta,
        lon.isAcceptableOrUnknown(data['lon']!, _lonMeta),
      );
    } else if (isInserting) {
      context.missing(_lonMeta);
    }
    if (data.containsKey('sequence')) {
      context.handle(
        _sequenceMeta,
        sequence.isAcceptableOrUnknown(data['sequence']!, _sequenceMeta),
      );
    } else if (isInserting) {
      context.missing(_sequenceMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => const {};
  @override
  ShapePoint map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ShapePoint(
      shapeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}shape_id'],
      )!,
      lat: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}lat'],
      )!,
      lon: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}lon'],
      )!,
      sequence: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sequence'],
      )!,
    );
  }

  @override
  $ShapePointsTable createAlias(String alias) {
    return $ShapePointsTable(attachedDatabase, alias);
  }
}

class ShapePoint extends DataClass implements Insertable<ShapePoint> {
  final String shapeId;
  final double lat;
  final double lon;
  final int sequence;
  const ShapePoint({
    required this.shapeId,
    required this.lat,
    required this.lon,
    required this.sequence,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['shape_id'] = Variable<String>(shapeId);
    map['lat'] = Variable<double>(lat);
    map['lon'] = Variable<double>(lon);
    map['sequence'] = Variable<int>(sequence);
    return map;
  }

  ShapePointsCompanion toCompanion(bool nullToAbsent) {
    return ShapePointsCompanion(
      shapeId: Value(shapeId),
      lat: Value(lat),
      lon: Value(lon),
      sequence: Value(sequence),
    );
  }

  factory ShapePoint.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ShapePoint(
      shapeId: serializer.fromJson<String>(json['shapeId']),
      lat: serializer.fromJson<double>(json['lat']),
      lon: serializer.fromJson<double>(json['lon']),
      sequence: serializer.fromJson<int>(json['sequence']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'shapeId': serializer.toJson<String>(shapeId),
      'lat': serializer.toJson<double>(lat),
      'lon': serializer.toJson<double>(lon),
      'sequence': serializer.toJson<int>(sequence),
    };
  }

  ShapePoint copyWith({
    String? shapeId,
    double? lat,
    double? lon,
    int? sequence,
  }) => ShapePoint(
    shapeId: shapeId ?? this.shapeId,
    lat: lat ?? this.lat,
    lon: lon ?? this.lon,
    sequence: sequence ?? this.sequence,
  );
  ShapePoint copyWithCompanion(ShapePointsCompanion data) {
    return ShapePoint(
      shapeId: data.shapeId.present ? data.shapeId.value : this.shapeId,
      lat: data.lat.present ? data.lat.value : this.lat,
      lon: data.lon.present ? data.lon.value : this.lon,
      sequence: data.sequence.present ? data.sequence.value : this.sequence,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ShapePoint(')
          ..write('shapeId: $shapeId, ')
          ..write('lat: $lat, ')
          ..write('lon: $lon, ')
          ..write('sequence: $sequence')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(shapeId, lat, lon, sequence);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ShapePoint &&
          other.shapeId == this.shapeId &&
          other.lat == this.lat &&
          other.lon == this.lon &&
          other.sequence == this.sequence);
}

class ShapePointsCompanion extends UpdateCompanion<ShapePoint> {
  final Value<String> shapeId;
  final Value<double> lat;
  final Value<double> lon;
  final Value<int> sequence;
  final Value<int> rowid;
  const ShapePointsCompanion({
    this.shapeId = const Value.absent(),
    this.lat = const Value.absent(),
    this.lon = const Value.absent(),
    this.sequence = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ShapePointsCompanion.insert({
    required String shapeId,
    required double lat,
    required double lon,
    required int sequence,
    this.rowid = const Value.absent(),
  }) : shapeId = Value(shapeId),
       lat = Value(lat),
       lon = Value(lon),
       sequence = Value(sequence);
  static Insertable<ShapePoint> custom({
    Expression<String>? shapeId,
    Expression<double>? lat,
    Expression<double>? lon,
    Expression<int>? sequence,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (shapeId != null) 'shape_id': shapeId,
      if (lat != null) 'lat': lat,
      if (lon != null) 'lon': lon,
      if (sequence != null) 'sequence': sequence,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ShapePointsCompanion copyWith({
    Value<String>? shapeId,
    Value<double>? lat,
    Value<double>? lon,
    Value<int>? sequence,
    Value<int>? rowid,
  }) {
    return ShapePointsCompanion(
      shapeId: shapeId ?? this.shapeId,
      lat: lat ?? this.lat,
      lon: lon ?? this.lon,
      sequence: sequence ?? this.sequence,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (shapeId.present) {
      map['shape_id'] = Variable<String>(shapeId.value);
    }
    if (lat.present) {
      map['lat'] = Variable<double>(lat.value);
    }
    if (lon.present) {
      map['lon'] = Variable<double>(lon.value);
    }
    if (sequence.present) {
      map['sequence'] = Variable<int>(sequence.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ShapePointsCompanion(')
          ..write('shapeId: $shapeId, ')
          ..write('lat: $lat, ')
          ..write('lon: $lon, ')
          ..write('sequence: $sequence, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TripsTable extends Trips with TableInfo<$TripsTable, Trip> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TripsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _routeIdMeta = const VerificationMeta(
    'routeId',
  );
  @override
  late final GeneratedColumn<String> routeId = GeneratedColumn<String>(
    'route_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _serviceIdMeta = const VerificationMeta(
    'serviceId',
  );
  @override
  late final GeneratedColumn<String> serviceId = GeneratedColumn<String>(
    'service_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _shapeIdMeta = const VerificationMeta(
    'shapeId',
  );
  @override
  late final GeneratedColumn<String> shapeId = GeneratedColumn<String>(
    'shape_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _headsignMeta = const VerificationMeta(
    'headsign',
  );
  @override
  late final GeneratedColumn<String> headsign = GeneratedColumn<String>(
    'headsign',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    routeId,
    serviceId,
    shapeId,
    headsign,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'trips';
  @override
  VerificationContext validateIntegrity(
    Insertable<Trip> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('route_id')) {
      context.handle(
        _routeIdMeta,
        routeId.isAcceptableOrUnknown(data['route_id']!, _routeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_routeIdMeta);
    }
    if (data.containsKey('service_id')) {
      context.handle(
        _serviceIdMeta,
        serviceId.isAcceptableOrUnknown(data['service_id']!, _serviceIdMeta),
      );
    }
    if (data.containsKey('shape_id')) {
      context.handle(
        _shapeIdMeta,
        shapeId.isAcceptableOrUnknown(data['shape_id']!, _shapeIdMeta),
      );
    }
    if (data.containsKey('headsign')) {
      context.handle(
        _headsignMeta,
        headsign.isAcceptableOrUnknown(data['headsign']!, _headsignMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Trip map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Trip(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      routeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}route_id'],
      )!,
      serviceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}service_id'],
      ),
      shapeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}shape_id'],
      ),
      headsign: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}headsign'],
      ),
    );
  }

  @override
  $TripsTable createAlias(String alias) {
    return $TripsTable(attachedDatabase, alias);
  }
}

class Trip extends DataClass implements Insertable<Trip> {
  final String id;
  final String routeId;
  final String? serviceId;
  final String? shapeId;
  final String? headsign;
  const Trip({
    required this.id,
    required this.routeId,
    this.serviceId,
    this.shapeId,
    this.headsign,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['route_id'] = Variable<String>(routeId);
    if (!nullToAbsent || serviceId != null) {
      map['service_id'] = Variable<String>(serviceId);
    }
    if (!nullToAbsent || shapeId != null) {
      map['shape_id'] = Variable<String>(shapeId);
    }
    if (!nullToAbsent || headsign != null) {
      map['headsign'] = Variable<String>(headsign);
    }
    return map;
  }

  TripsCompanion toCompanion(bool nullToAbsent) {
    return TripsCompanion(
      id: Value(id),
      routeId: Value(routeId),
      serviceId: serviceId == null && nullToAbsent
          ? const Value.absent()
          : Value(serviceId),
      shapeId: shapeId == null && nullToAbsent
          ? const Value.absent()
          : Value(shapeId),
      headsign: headsign == null && nullToAbsent
          ? const Value.absent()
          : Value(headsign),
    );
  }

  factory Trip.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Trip(
      id: serializer.fromJson<String>(json['id']),
      routeId: serializer.fromJson<String>(json['routeId']),
      serviceId: serializer.fromJson<String?>(json['serviceId']),
      shapeId: serializer.fromJson<String?>(json['shapeId']),
      headsign: serializer.fromJson<String?>(json['headsign']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'routeId': serializer.toJson<String>(routeId),
      'serviceId': serializer.toJson<String?>(serviceId),
      'shapeId': serializer.toJson<String?>(shapeId),
      'headsign': serializer.toJson<String?>(headsign),
    };
  }

  Trip copyWith({
    String? id,
    String? routeId,
    Value<String?> serviceId = const Value.absent(),
    Value<String?> shapeId = const Value.absent(),
    Value<String?> headsign = const Value.absent(),
  }) => Trip(
    id: id ?? this.id,
    routeId: routeId ?? this.routeId,
    serviceId: serviceId.present ? serviceId.value : this.serviceId,
    shapeId: shapeId.present ? shapeId.value : this.shapeId,
    headsign: headsign.present ? headsign.value : this.headsign,
  );
  Trip copyWithCompanion(TripsCompanion data) {
    return Trip(
      id: data.id.present ? data.id.value : this.id,
      routeId: data.routeId.present ? data.routeId.value : this.routeId,
      serviceId: data.serviceId.present ? data.serviceId.value : this.serviceId,
      shapeId: data.shapeId.present ? data.shapeId.value : this.shapeId,
      headsign: data.headsign.present ? data.headsign.value : this.headsign,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Trip(')
          ..write('id: $id, ')
          ..write('routeId: $routeId, ')
          ..write('serviceId: $serviceId, ')
          ..write('shapeId: $shapeId, ')
          ..write('headsign: $headsign')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, routeId, serviceId, shapeId, headsign);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Trip &&
          other.id == this.id &&
          other.routeId == this.routeId &&
          other.serviceId == this.serviceId &&
          other.shapeId == this.shapeId &&
          other.headsign == this.headsign);
}

class TripsCompanion extends UpdateCompanion<Trip> {
  final Value<String> id;
  final Value<String> routeId;
  final Value<String?> serviceId;
  final Value<String?> shapeId;
  final Value<String?> headsign;
  final Value<int> rowid;
  const TripsCompanion({
    this.id = const Value.absent(),
    this.routeId = const Value.absent(),
    this.serviceId = const Value.absent(),
    this.shapeId = const Value.absent(),
    this.headsign = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TripsCompanion.insert({
    required String id,
    required String routeId,
    this.serviceId = const Value.absent(),
    this.shapeId = const Value.absent(),
    this.headsign = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       routeId = Value(routeId);
  static Insertable<Trip> custom({
    Expression<String>? id,
    Expression<String>? routeId,
    Expression<String>? serviceId,
    Expression<String>? shapeId,
    Expression<String>? headsign,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (routeId != null) 'route_id': routeId,
      if (serviceId != null) 'service_id': serviceId,
      if (shapeId != null) 'shape_id': shapeId,
      if (headsign != null) 'headsign': headsign,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TripsCompanion copyWith({
    Value<String>? id,
    Value<String>? routeId,
    Value<String?>? serviceId,
    Value<String?>? shapeId,
    Value<String?>? headsign,
    Value<int>? rowid,
  }) {
    return TripsCompanion(
      id: id ?? this.id,
      routeId: routeId ?? this.routeId,
      serviceId: serviceId ?? this.serviceId,
      shapeId: shapeId ?? this.shapeId,
      headsign: headsign ?? this.headsign,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (routeId.present) {
      map['route_id'] = Variable<String>(routeId.value);
    }
    if (serviceId.present) {
      map['service_id'] = Variable<String>(serviceId.value);
    }
    if (shapeId.present) {
      map['shape_id'] = Variable<String>(shapeId.value);
    }
    if (headsign.present) {
      map['headsign'] = Variable<String>(headsign.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TripsCompanion(')
          ..write('id: $id, ')
          ..write('routeId: $routeId, ')
          ..write('serviceId: $serviceId, ')
          ..write('shapeId: $shapeId, ')
          ..write('headsign: $headsign, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $StopTimesTable extends StopTimes
    with TableInfo<$StopTimesTable, StopTime> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StopTimesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _tripIdMeta = const VerificationMeta('tripId');
  @override
  late final GeneratedColumn<String> tripId = GeneratedColumn<String>(
    'trip_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _arrivalTimeMeta = const VerificationMeta(
    'arrivalTime',
  );
  @override
  late final GeneratedColumn<String> arrivalTime = GeneratedColumn<String>(
    'arrival_time',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _departureTimeMeta = const VerificationMeta(
    'departureTime',
  );
  @override
  late final GeneratedColumn<String> departureTime = GeneratedColumn<String>(
    'departure_time',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stopIdMeta = const VerificationMeta('stopId');
  @override
  late final GeneratedColumn<String> stopId = GeneratedColumn<String>(
    'stop_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stopSequenceMeta = const VerificationMeta(
    'stopSequence',
  );
  @override
  late final GeneratedColumn<int> stopSequence = GeneratedColumn<int>(
    'stop_sequence',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    tripId,
    arrivalTime,
    departureTime,
    stopId,
    stopSequence,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'stop_times';
  @override
  VerificationContext validateIntegrity(
    Insertable<StopTime> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('trip_id')) {
      context.handle(
        _tripIdMeta,
        tripId.isAcceptableOrUnknown(data['trip_id']!, _tripIdMeta),
      );
    } else if (isInserting) {
      context.missing(_tripIdMeta);
    }
    if (data.containsKey('arrival_time')) {
      context.handle(
        _arrivalTimeMeta,
        arrivalTime.isAcceptableOrUnknown(
          data['arrival_time']!,
          _arrivalTimeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_arrivalTimeMeta);
    }
    if (data.containsKey('departure_time')) {
      context.handle(
        _departureTimeMeta,
        departureTime.isAcceptableOrUnknown(
          data['departure_time']!,
          _departureTimeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_departureTimeMeta);
    }
    if (data.containsKey('stop_id')) {
      context.handle(
        _stopIdMeta,
        stopId.isAcceptableOrUnknown(data['stop_id']!, _stopIdMeta),
      );
    } else if (isInserting) {
      context.missing(_stopIdMeta);
    }
    if (data.containsKey('stop_sequence')) {
      context.handle(
        _stopSequenceMeta,
        stopSequence.isAcceptableOrUnknown(
          data['stop_sequence']!,
          _stopSequenceMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_stopSequenceMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {tripId, stopSequence};
  @override
  StopTime map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StopTime(
      tripId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}trip_id'],
      )!,
      arrivalTime: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}arrival_time'],
      )!,
      departureTime: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}departure_time'],
      )!,
      stopId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}stop_id'],
      )!,
      stopSequence: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}stop_sequence'],
      )!,
    );
  }

  @override
  $StopTimesTable createAlias(String alias) {
    return $StopTimesTable(attachedDatabase, alias);
  }
}

class StopTime extends DataClass implements Insertable<StopTime> {
  final String tripId;
  final String arrivalTime;
  final String departureTime;
  final String stopId;
  final int stopSequence;
  const StopTime({
    required this.tripId,
    required this.arrivalTime,
    required this.departureTime,
    required this.stopId,
    required this.stopSequence,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['trip_id'] = Variable<String>(tripId);
    map['arrival_time'] = Variable<String>(arrivalTime);
    map['departure_time'] = Variable<String>(departureTime);
    map['stop_id'] = Variable<String>(stopId);
    map['stop_sequence'] = Variable<int>(stopSequence);
    return map;
  }

  StopTimesCompanion toCompanion(bool nullToAbsent) {
    return StopTimesCompanion(
      tripId: Value(tripId),
      arrivalTime: Value(arrivalTime),
      departureTime: Value(departureTime),
      stopId: Value(stopId),
      stopSequence: Value(stopSequence),
    );
  }

  factory StopTime.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StopTime(
      tripId: serializer.fromJson<String>(json['tripId']),
      arrivalTime: serializer.fromJson<String>(json['arrivalTime']),
      departureTime: serializer.fromJson<String>(json['departureTime']),
      stopId: serializer.fromJson<String>(json['stopId']),
      stopSequence: serializer.fromJson<int>(json['stopSequence']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'tripId': serializer.toJson<String>(tripId),
      'arrivalTime': serializer.toJson<String>(arrivalTime),
      'departureTime': serializer.toJson<String>(departureTime),
      'stopId': serializer.toJson<String>(stopId),
      'stopSequence': serializer.toJson<int>(stopSequence),
    };
  }

  StopTime copyWith({
    String? tripId,
    String? arrivalTime,
    String? departureTime,
    String? stopId,
    int? stopSequence,
  }) => StopTime(
    tripId: tripId ?? this.tripId,
    arrivalTime: arrivalTime ?? this.arrivalTime,
    departureTime: departureTime ?? this.departureTime,
    stopId: stopId ?? this.stopId,
    stopSequence: stopSequence ?? this.stopSequence,
  );
  StopTime copyWithCompanion(StopTimesCompanion data) {
    return StopTime(
      tripId: data.tripId.present ? data.tripId.value : this.tripId,
      arrivalTime: data.arrivalTime.present
          ? data.arrivalTime.value
          : this.arrivalTime,
      departureTime: data.departureTime.present
          ? data.departureTime.value
          : this.departureTime,
      stopId: data.stopId.present ? data.stopId.value : this.stopId,
      stopSequence: data.stopSequence.present
          ? data.stopSequence.value
          : this.stopSequence,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StopTime(')
          ..write('tripId: $tripId, ')
          ..write('arrivalTime: $arrivalTime, ')
          ..write('departureTime: $departureTime, ')
          ..write('stopId: $stopId, ')
          ..write('stopSequence: $stopSequence')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(tripId, arrivalTime, departureTime, stopId, stopSequence);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StopTime &&
          other.tripId == this.tripId &&
          other.arrivalTime == this.arrivalTime &&
          other.departureTime == this.departureTime &&
          other.stopId == this.stopId &&
          other.stopSequence == this.stopSequence);
}

class StopTimesCompanion extends UpdateCompanion<StopTime> {
  final Value<String> tripId;
  final Value<String> arrivalTime;
  final Value<String> departureTime;
  final Value<String> stopId;
  final Value<int> stopSequence;
  final Value<int> rowid;
  const StopTimesCompanion({
    this.tripId = const Value.absent(),
    this.arrivalTime = const Value.absent(),
    this.departureTime = const Value.absent(),
    this.stopId = const Value.absent(),
    this.stopSequence = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  StopTimesCompanion.insert({
    required String tripId,
    required String arrivalTime,
    required String departureTime,
    required String stopId,
    required int stopSequence,
    this.rowid = const Value.absent(),
  }) : tripId = Value(tripId),
       arrivalTime = Value(arrivalTime),
       departureTime = Value(departureTime),
       stopId = Value(stopId),
       stopSequence = Value(stopSequence);
  static Insertable<StopTime> custom({
    Expression<String>? tripId,
    Expression<String>? arrivalTime,
    Expression<String>? departureTime,
    Expression<String>? stopId,
    Expression<int>? stopSequence,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (tripId != null) 'trip_id': tripId,
      if (arrivalTime != null) 'arrival_time': arrivalTime,
      if (departureTime != null) 'departure_time': departureTime,
      if (stopId != null) 'stop_id': stopId,
      if (stopSequence != null) 'stop_sequence': stopSequence,
      if (rowid != null) 'rowid': rowid,
    });
  }

  StopTimesCompanion copyWith({
    Value<String>? tripId,
    Value<String>? arrivalTime,
    Value<String>? departureTime,
    Value<String>? stopId,
    Value<int>? stopSequence,
    Value<int>? rowid,
  }) {
    return StopTimesCompanion(
      tripId: tripId ?? this.tripId,
      arrivalTime: arrivalTime ?? this.arrivalTime,
      departureTime: departureTime ?? this.departureTime,
      stopId: stopId ?? this.stopId,
      stopSequence: stopSequence ?? this.stopSequence,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (tripId.present) {
      map['trip_id'] = Variable<String>(tripId.value);
    }
    if (arrivalTime.present) {
      map['arrival_time'] = Variable<String>(arrivalTime.value);
    }
    if (departureTime.present) {
      map['departure_time'] = Variable<String>(departureTime.value);
    }
    if (stopId.present) {
      map['stop_id'] = Variable<String>(stopId.value);
    }
    if (stopSequence.present) {
      map['stop_sequence'] = Variable<int>(stopSequence.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StopTimesCompanion(')
          ..write('tripId: $tripId, ')
          ..write('arrivalTime: $arrivalTime, ')
          ..write('departureTime: $departureTime, ')
          ..write('stopId: $stopId, ')
          ..write('stopSequence: $stopSequence, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $StopsTable stops = $StopsTable(this);
  late final $RoutesTable routes = $RoutesTable(this);
  late final $ShapePointsTable shapePoints = $ShapePointsTable(this);
  late final $TripsTable trips = $TripsTable(this);
  late final $StopTimesTable stopTimes = $StopTimesTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    stops,
    routes,
    shapePoints,
    trips,
    stopTimes,
  ];
}

typedef $$StopsTableCreateCompanionBuilder =
    StopsCompanion Function({
      required String id,
      required String name,
      required double lat,
      required double lon,
      Value<String?> code,
      Value<String?> desc,
      Value<int> rowid,
    });
typedef $$StopsTableUpdateCompanionBuilder =
    StopsCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<double> lat,
      Value<double> lon,
      Value<String?> code,
      Value<String?> desc,
      Value<int> rowid,
    });

class $$StopsTableFilterComposer extends Composer<_$AppDatabase, $StopsTable> {
  $$StopsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get lat => $composableBuilder(
    column: $table.lat,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get lon => $composableBuilder(
    column: $table.lon,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get desc => $composableBuilder(
    column: $table.desc,
    builder: (column) => ColumnFilters(column),
  );
}

class $$StopsTableOrderingComposer
    extends Composer<_$AppDatabase, $StopsTable> {
  $$StopsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get lat => $composableBuilder(
    column: $table.lat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get lon => $composableBuilder(
    column: $table.lon,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get desc => $composableBuilder(
    column: $table.desc,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$StopsTableAnnotationComposer
    extends Composer<_$AppDatabase, $StopsTable> {
  $$StopsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<double> get lat =>
      $composableBuilder(column: $table.lat, builder: (column) => column);

  GeneratedColumn<double> get lon =>
      $composableBuilder(column: $table.lon, builder: (column) => column);

  GeneratedColumn<String> get code =>
      $composableBuilder(column: $table.code, builder: (column) => column);

  GeneratedColumn<String> get desc =>
      $composableBuilder(column: $table.desc, builder: (column) => column);
}

class $$StopsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $StopsTable,
          Stop,
          $$StopsTableFilterComposer,
          $$StopsTableOrderingComposer,
          $$StopsTableAnnotationComposer,
          $$StopsTableCreateCompanionBuilder,
          $$StopsTableUpdateCompanionBuilder,
          (Stop, BaseReferences<_$AppDatabase, $StopsTable, Stop>),
          Stop,
          PrefetchHooks Function()
        > {
  $$StopsTableTableManager(_$AppDatabase db, $StopsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StopsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StopsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StopsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<double> lat = const Value.absent(),
                Value<double> lon = const Value.absent(),
                Value<String?> code = const Value.absent(),
                Value<String?> desc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => StopsCompanion(
                id: id,
                name: name,
                lat: lat,
                lon: lon,
                code: code,
                desc: desc,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required double lat,
                required double lon,
                Value<String?> code = const Value.absent(),
                Value<String?> desc = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => StopsCompanion.insert(
                id: id,
                name: name,
                lat: lat,
                lon: lon,
                code: code,
                desc: desc,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$StopsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $StopsTable,
      Stop,
      $$StopsTableFilterComposer,
      $$StopsTableOrderingComposer,
      $$StopsTableAnnotationComposer,
      $$StopsTableCreateCompanionBuilder,
      $$StopsTableUpdateCompanionBuilder,
      (Stop, BaseReferences<_$AppDatabase, $StopsTable, Stop>),
      Stop,
      PrefetchHooks Function()
    >;
typedef $$RoutesTableCreateCompanionBuilder =
    RoutesCompanion Function({
      required String id,
      required String shortName,
      Value<String?> longName,
      Value<String?> color,
      Value<String?> agencyId,
      Value<int?> routeType,
      Value<int> rowid,
    });
typedef $$RoutesTableUpdateCompanionBuilder =
    RoutesCompanion Function({
      Value<String> id,
      Value<String> shortName,
      Value<String?> longName,
      Value<String?> color,
      Value<String?> agencyId,
      Value<int?> routeType,
      Value<int> rowid,
    });

class $$RoutesTableFilterComposer
    extends Composer<_$AppDatabase, $RoutesTable> {
  $$RoutesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get shortName => $composableBuilder(
    column: $table.shortName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get longName => $composableBuilder(
    column: $table.longName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get agencyId => $composableBuilder(
    column: $table.agencyId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get routeType => $composableBuilder(
    column: $table.routeType,
    builder: (column) => ColumnFilters(column),
  );
}

class $$RoutesTableOrderingComposer
    extends Composer<_$AppDatabase, $RoutesTable> {
  $$RoutesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get shortName => $composableBuilder(
    column: $table.shortName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get longName => $composableBuilder(
    column: $table.longName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get agencyId => $composableBuilder(
    column: $table.agencyId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get routeType => $composableBuilder(
    column: $table.routeType,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RoutesTableAnnotationComposer
    extends Composer<_$AppDatabase, $RoutesTable> {
  $$RoutesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get shortName =>
      $composableBuilder(column: $table.shortName, builder: (column) => column);

  GeneratedColumn<String> get longName =>
      $composableBuilder(column: $table.longName, builder: (column) => column);

  GeneratedColumn<String> get color =>
      $composableBuilder(column: $table.color, builder: (column) => column);

  GeneratedColumn<String> get agencyId =>
      $composableBuilder(column: $table.agencyId, builder: (column) => column);

  GeneratedColumn<int> get routeType =>
      $composableBuilder(column: $table.routeType, builder: (column) => column);
}

class $$RoutesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RoutesTable,
          Route,
          $$RoutesTableFilterComposer,
          $$RoutesTableOrderingComposer,
          $$RoutesTableAnnotationComposer,
          $$RoutesTableCreateCompanionBuilder,
          $$RoutesTableUpdateCompanionBuilder,
          (Route, BaseReferences<_$AppDatabase, $RoutesTable, Route>),
          Route,
          PrefetchHooks Function()
        > {
  $$RoutesTableTableManager(_$AppDatabase db, $RoutesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RoutesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RoutesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RoutesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> shortName = const Value.absent(),
                Value<String?> longName = const Value.absent(),
                Value<String?> color = const Value.absent(),
                Value<String?> agencyId = const Value.absent(),
                Value<int?> routeType = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RoutesCompanion(
                id: id,
                shortName: shortName,
                longName: longName,
                color: color,
                agencyId: agencyId,
                routeType: routeType,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String shortName,
                Value<String?> longName = const Value.absent(),
                Value<String?> color = const Value.absent(),
                Value<String?> agencyId = const Value.absent(),
                Value<int?> routeType = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RoutesCompanion.insert(
                id: id,
                shortName: shortName,
                longName: longName,
                color: color,
                agencyId: agencyId,
                routeType: routeType,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$RoutesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RoutesTable,
      Route,
      $$RoutesTableFilterComposer,
      $$RoutesTableOrderingComposer,
      $$RoutesTableAnnotationComposer,
      $$RoutesTableCreateCompanionBuilder,
      $$RoutesTableUpdateCompanionBuilder,
      (Route, BaseReferences<_$AppDatabase, $RoutesTable, Route>),
      Route,
      PrefetchHooks Function()
    >;
typedef $$ShapePointsTableCreateCompanionBuilder =
    ShapePointsCompanion Function({
      required String shapeId,
      required double lat,
      required double lon,
      required int sequence,
      Value<int> rowid,
    });
typedef $$ShapePointsTableUpdateCompanionBuilder =
    ShapePointsCompanion Function({
      Value<String> shapeId,
      Value<double> lat,
      Value<double> lon,
      Value<int> sequence,
      Value<int> rowid,
    });

class $$ShapePointsTableFilterComposer
    extends Composer<_$AppDatabase, $ShapePointsTable> {
  $$ShapePointsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get shapeId => $composableBuilder(
    column: $table.shapeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get lat => $composableBuilder(
    column: $table.lat,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get lon => $composableBuilder(
    column: $table.lon,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sequence => $composableBuilder(
    column: $table.sequence,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ShapePointsTableOrderingComposer
    extends Composer<_$AppDatabase, $ShapePointsTable> {
  $$ShapePointsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get shapeId => $composableBuilder(
    column: $table.shapeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get lat => $composableBuilder(
    column: $table.lat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get lon => $composableBuilder(
    column: $table.lon,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sequence => $composableBuilder(
    column: $table.sequence,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ShapePointsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ShapePointsTable> {
  $$ShapePointsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get shapeId =>
      $composableBuilder(column: $table.shapeId, builder: (column) => column);

  GeneratedColumn<double> get lat =>
      $composableBuilder(column: $table.lat, builder: (column) => column);

  GeneratedColumn<double> get lon =>
      $composableBuilder(column: $table.lon, builder: (column) => column);

  GeneratedColumn<int> get sequence =>
      $composableBuilder(column: $table.sequence, builder: (column) => column);
}

class $$ShapePointsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ShapePointsTable,
          ShapePoint,
          $$ShapePointsTableFilterComposer,
          $$ShapePointsTableOrderingComposer,
          $$ShapePointsTableAnnotationComposer,
          $$ShapePointsTableCreateCompanionBuilder,
          $$ShapePointsTableUpdateCompanionBuilder,
          (
            ShapePoint,
            BaseReferences<_$AppDatabase, $ShapePointsTable, ShapePoint>,
          ),
          ShapePoint,
          PrefetchHooks Function()
        > {
  $$ShapePointsTableTableManager(_$AppDatabase db, $ShapePointsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ShapePointsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ShapePointsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ShapePointsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> shapeId = const Value.absent(),
                Value<double> lat = const Value.absent(),
                Value<double> lon = const Value.absent(),
                Value<int> sequence = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ShapePointsCompanion(
                shapeId: shapeId,
                lat: lat,
                lon: lon,
                sequence: sequence,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String shapeId,
                required double lat,
                required double lon,
                required int sequence,
                Value<int> rowid = const Value.absent(),
              }) => ShapePointsCompanion.insert(
                shapeId: shapeId,
                lat: lat,
                lon: lon,
                sequence: sequence,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ShapePointsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ShapePointsTable,
      ShapePoint,
      $$ShapePointsTableFilterComposer,
      $$ShapePointsTableOrderingComposer,
      $$ShapePointsTableAnnotationComposer,
      $$ShapePointsTableCreateCompanionBuilder,
      $$ShapePointsTableUpdateCompanionBuilder,
      (
        ShapePoint,
        BaseReferences<_$AppDatabase, $ShapePointsTable, ShapePoint>,
      ),
      ShapePoint,
      PrefetchHooks Function()
    >;
typedef $$TripsTableCreateCompanionBuilder =
    TripsCompanion Function({
      required String id,
      required String routeId,
      Value<String?> serviceId,
      Value<String?> shapeId,
      Value<String?> headsign,
      Value<int> rowid,
    });
typedef $$TripsTableUpdateCompanionBuilder =
    TripsCompanion Function({
      Value<String> id,
      Value<String> routeId,
      Value<String?> serviceId,
      Value<String?> shapeId,
      Value<String?> headsign,
      Value<int> rowid,
    });

class $$TripsTableFilterComposer extends Composer<_$AppDatabase, $TripsTable> {
  $$TripsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get routeId => $composableBuilder(
    column: $table.routeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get serviceId => $composableBuilder(
    column: $table.serviceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get shapeId => $composableBuilder(
    column: $table.shapeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get headsign => $composableBuilder(
    column: $table.headsign,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TripsTableOrderingComposer
    extends Composer<_$AppDatabase, $TripsTable> {
  $$TripsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get routeId => $composableBuilder(
    column: $table.routeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get serviceId => $composableBuilder(
    column: $table.serviceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get shapeId => $composableBuilder(
    column: $table.shapeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get headsign => $composableBuilder(
    column: $table.headsign,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TripsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TripsTable> {
  $$TripsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get routeId =>
      $composableBuilder(column: $table.routeId, builder: (column) => column);

  GeneratedColumn<String> get serviceId =>
      $composableBuilder(column: $table.serviceId, builder: (column) => column);

  GeneratedColumn<String> get shapeId =>
      $composableBuilder(column: $table.shapeId, builder: (column) => column);

  GeneratedColumn<String> get headsign =>
      $composableBuilder(column: $table.headsign, builder: (column) => column);
}

class $$TripsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TripsTable,
          Trip,
          $$TripsTableFilterComposer,
          $$TripsTableOrderingComposer,
          $$TripsTableAnnotationComposer,
          $$TripsTableCreateCompanionBuilder,
          $$TripsTableUpdateCompanionBuilder,
          (Trip, BaseReferences<_$AppDatabase, $TripsTable, Trip>),
          Trip,
          PrefetchHooks Function()
        > {
  $$TripsTableTableManager(_$AppDatabase db, $TripsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TripsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TripsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TripsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> routeId = const Value.absent(),
                Value<String?> serviceId = const Value.absent(),
                Value<String?> shapeId = const Value.absent(),
                Value<String?> headsign = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TripsCompanion(
                id: id,
                routeId: routeId,
                serviceId: serviceId,
                shapeId: shapeId,
                headsign: headsign,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String routeId,
                Value<String?> serviceId = const Value.absent(),
                Value<String?> shapeId = const Value.absent(),
                Value<String?> headsign = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TripsCompanion.insert(
                id: id,
                routeId: routeId,
                serviceId: serviceId,
                shapeId: shapeId,
                headsign: headsign,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TripsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TripsTable,
      Trip,
      $$TripsTableFilterComposer,
      $$TripsTableOrderingComposer,
      $$TripsTableAnnotationComposer,
      $$TripsTableCreateCompanionBuilder,
      $$TripsTableUpdateCompanionBuilder,
      (Trip, BaseReferences<_$AppDatabase, $TripsTable, Trip>),
      Trip,
      PrefetchHooks Function()
    >;
typedef $$StopTimesTableCreateCompanionBuilder =
    StopTimesCompanion Function({
      required String tripId,
      required String arrivalTime,
      required String departureTime,
      required String stopId,
      required int stopSequence,
      Value<int> rowid,
    });
typedef $$StopTimesTableUpdateCompanionBuilder =
    StopTimesCompanion Function({
      Value<String> tripId,
      Value<String> arrivalTime,
      Value<String> departureTime,
      Value<String> stopId,
      Value<int> stopSequence,
      Value<int> rowid,
    });

class $$StopTimesTableFilterComposer
    extends Composer<_$AppDatabase, $StopTimesTable> {
  $$StopTimesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get tripId => $composableBuilder(
    column: $table.tripId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get arrivalTime => $composableBuilder(
    column: $table.arrivalTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get departureTime => $composableBuilder(
    column: $table.departureTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get stopId => $composableBuilder(
    column: $table.stopId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get stopSequence => $composableBuilder(
    column: $table.stopSequence,
    builder: (column) => ColumnFilters(column),
  );
}

class $$StopTimesTableOrderingComposer
    extends Composer<_$AppDatabase, $StopTimesTable> {
  $$StopTimesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get tripId => $composableBuilder(
    column: $table.tripId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get arrivalTime => $composableBuilder(
    column: $table.arrivalTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get departureTime => $composableBuilder(
    column: $table.departureTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get stopId => $composableBuilder(
    column: $table.stopId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get stopSequence => $composableBuilder(
    column: $table.stopSequence,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$StopTimesTableAnnotationComposer
    extends Composer<_$AppDatabase, $StopTimesTable> {
  $$StopTimesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get tripId =>
      $composableBuilder(column: $table.tripId, builder: (column) => column);

  GeneratedColumn<String> get arrivalTime => $composableBuilder(
    column: $table.arrivalTime,
    builder: (column) => column,
  );

  GeneratedColumn<String> get departureTime => $composableBuilder(
    column: $table.departureTime,
    builder: (column) => column,
  );

  GeneratedColumn<String> get stopId =>
      $composableBuilder(column: $table.stopId, builder: (column) => column);

  GeneratedColumn<int> get stopSequence => $composableBuilder(
    column: $table.stopSequence,
    builder: (column) => column,
  );
}

class $$StopTimesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $StopTimesTable,
          StopTime,
          $$StopTimesTableFilterComposer,
          $$StopTimesTableOrderingComposer,
          $$StopTimesTableAnnotationComposer,
          $$StopTimesTableCreateCompanionBuilder,
          $$StopTimesTableUpdateCompanionBuilder,
          (StopTime, BaseReferences<_$AppDatabase, $StopTimesTable, StopTime>),
          StopTime,
          PrefetchHooks Function()
        > {
  $$StopTimesTableTableManager(_$AppDatabase db, $StopTimesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StopTimesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StopTimesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StopTimesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> tripId = const Value.absent(),
                Value<String> arrivalTime = const Value.absent(),
                Value<String> departureTime = const Value.absent(),
                Value<String> stopId = const Value.absent(),
                Value<int> stopSequence = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => StopTimesCompanion(
                tripId: tripId,
                arrivalTime: arrivalTime,
                departureTime: departureTime,
                stopId: stopId,
                stopSequence: stopSequence,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String tripId,
                required String arrivalTime,
                required String departureTime,
                required String stopId,
                required int stopSequence,
                Value<int> rowid = const Value.absent(),
              }) => StopTimesCompanion.insert(
                tripId: tripId,
                arrivalTime: arrivalTime,
                departureTime: departureTime,
                stopId: stopId,
                stopSequence: stopSequence,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$StopTimesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $StopTimesTable,
      StopTime,
      $$StopTimesTableFilterComposer,
      $$StopTimesTableOrderingComposer,
      $$StopTimesTableAnnotationComposer,
      $$StopTimesTableCreateCompanionBuilder,
      $$StopTimesTableUpdateCompanionBuilder,
      (StopTime, BaseReferences<_$AppDatabase, $StopTimesTable, StopTime>),
      StopTime,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$StopsTableTableManager get stops =>
      $$StopsTableTableManager(_db, _db.stops);
  $$RoutesTableTableManager get routes =>
      $$RoutesTableTableManager(_db, _db.routes);
  $$ShapePointsTableTableManager get shapePoints =>
      $$ShapePointsTableTableManager(_db, _db.shapePoints);
  $$TripsTableTableManager get trips =>
      $$TripsTableTableManager(_db, _db.trips);
  $$StopTimesTableTableManager get stopTimes =>
      $$StopTimesTableTableManager(_db, _db.stopTimes);
}
