import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OfflineRegionPreset {
  const OfflineRegionPreset({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.minLon,
    required this.minLat,
    required this.maxLon,
    required this.maxLat,
    required this.minZoom,
    required this.maxZoom,
  });

  final String id;
  final String title;
  final String subtitle;
  final double minLon;
  final double minLat;
  final double maxLon;
  final double maxLat;
  final int minZoom;
  final int maxZoom;

  LatLngBounds get bounds => LatLngBounds(
        LatLng(minLat, minLon),
        LatLng(maxLat, maxLon),
      );
}

class OfflinePlace {
  const OfflinePlace({
    required this.id,
    required this.name,
    required this.area,
    required this.category,
    required this.latitude,
    required this.longitude,
  });

  final String id;
  final String name;
  final String area;
  final String category;
  final double latitude;
  final double longitude;
}

class SearchPlaceResult {
  const SearchPlaceResult({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.latitude,
    required this.longitude,
    required this.source,
  });

  final String id;
  final String name;
  final String subtitle;
  final double latitude;
  final double longitude;
  final String source;
}

class RouteStep {
  const RouteStep({
    required this.instruction,
    required this.distanceMeters,
    required this.durationSeconds,
  });

  final String instruction;
  final int distanceMeters;
  final int durationSeconds;

  Map<String, dynamic> toJson() => {
        'instruction': instruction,
        'distanceMeters': distanceMeters,
        'durationSeconds': durationSeconds,
      };

  factory RouteStep.fromJson(Map<String, dynamic> j) => RouteStep(
        instruction: (j['instruction'] ?? '').toString(),
        distanceMeters: (j['distanceMeters'] as num?)?.round() ?? 0,
        durationSeconds: (j['durationSeconds'] as num?)?.round() ?? 0,
      );
}

class ComputedRoute {
  const ComputedRoute({
    required this.originName,
    required this.originLat,
    required this.originLon,
    required this.destName,
    required this.destLat,
    required this.destLon,
    required this.profile,
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.steps,
    required this.source,
  });

  final String originName;
  final double originLat;
  final double originLon;
  final String destName;
  final double destLat;
  final double destLon;
  final String profile; // driving | bike | walking
  final List<LatLng> points;
  final int distanceMeters;
  final int durationSeconds;
  final List<RouteStep> steps;
  final String source; // osrm | cached | offline

  Map<String, dynamic> toJson() => {
        'originName': originName,
        'originLat': originLat,
        'originLon': originLon,
        'destName': destName,
        'destLat': destLat,
        'destLon': destLon,
        'profile': profile,
        'points': points.map((p) => [p.latitude, p.longitude]).toList(),
        'distanceMeters': distanceMeters,
        'durationSeconds': durationSeconds,
        'steps': steps.map((s) => s.toJson()).toList(),
        'source': source,
      };

  factory ComputedRoute.fromJson(Map<String, dynamic> j) => ComputedRoute(
        originName: (j['originName'] ?? '').toString(),
        originLat: (j['originLat'] as num).toDouble(),
        originLon: (j['originLon'] as num).toDouble(),
        destName: (j['destName'] ?? '').toString(),
        destLat: (j['destLat'] as num).toDouble(),
        destLon: (j['destLon'] as num).toDouble(),
        profile: (j['profile'] ?? 'driving').toString(),
        points: ((j['points'] as List?) ?? const [])
            .map((e) => LatLng((e[0] as num).toDouble(), (e[1] as num).toDouble()))
            .toList(),
        distanceMeters: (j['distanceMeters'] as num).round(),
        durationSeconds: (j['durationSeconds'] as num).round(),
        steps: ((j['steps'] as List?) ?? const [])
            .map((e) => RouteStep.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        source: (j['source'] ?? 'cached').toString(),
      );
}

class PickedMapLocation {
  const PickedMapLocation({
    required this.locationName,
    required this.latitude,
    required this.longitude,
  });

  final String locationName;
  final double latitude;
  final double longitude;
}

class OfflineMapsService {
  OfflineMapsService._();

  static const LatLng defaultGoaCenter = LatLng(15.4909, 73.8278);
  static const LatLng defaultIndiaCenter = LatLng(20.5937, 78.9629);
  static const double defaultZoom = 10.5;

  static const List<OfflineRegionPreset> presets = [
    OfflineRegionPreset(
      id: 'all-goa',
      title: 'All Goa (Street Detail)',
      subtitle: 'Full Goa coastline, Mopa & Dabolim airports',
      minLon: 73.65,
      minLat: 14.88,
      maxLon: 74.36,
      maxLat: 15.82,
      minZoom: 9,
      maxZoom: 12,
    ),
    OfflineRegionPreset(
      id: 'north-goa',
      title: 'North Goa Beaches & Hubs',
      subtitle: 'Anjuna, Baga, Calangute, Vagator, Mapusa & Panaji',
      minLon: 73.70,
      minLat: 15.44,
      maxLon: 73.98,
      maxLat: 15.78,
      minZoom: 10,
      maxZoom: 13,
    ),
    OfflineRegionPreset(
      id: 'south-goa',
      title: 'South Goa Coast',
      subtitle: 'Colva, Benaulim, Margao, Agonda & Palolem',
      minLon: 73.85,
      minLat: 14.94,
      maxLon: 74.22,
      maxLat: 15.40,
      minZoom: 10,
      maxZoom: 13,
    ),
    OfflineRegionPreset(
      id: 'all-india',
      title: 'All India (Highways & Cities)',
      subtitle: 'Entire India — states, national highways & major cities',
      minLon: 68.1,
      minLat: 6.7,
      maxLon: 97.4,
      maxLat: 35.5,
      minZoom: 4,
      maxZoom: 7,
    ),
  ];

  static const List<OfflinePlace> offlinePlaces = [
    OfflinePlace(
      id: 'anjuna',
      name: 'Anjuna Beach',
      area: 'North Goa',
      category: 'beach',
      latitude: 15.5736,
      longitude: 73.7407,
    ),
    OfflinePlace(
      id: 'vagator',
      name: 'Vagator & Chapora Fort',
      area: 'North Goa',
      category: 'landmark',
      latitude: 15.6033,
      longitude: 73.7367,
    ),
    OfflinePlace(
      id: 'thalassa',
      name: 'Thalassa, Siolim',
      area: 'North Goa',
      category: 'food',
      latitude: 15.6177,
      longitude: 73.7573,
    ),
    OfflinePlace(
      id: 'baga',
      name: 'Baga Beach & Titos Lane',
      area: 'North Goa',
      category: 'beach',
      latitude: 15.5553,
      longitude: 73.7517,
    ),
    OfflinePlace(
      id: 'calangute',
      name: 'Calangute Beach',
      area: 'North Goa',
      category: 'beach',
      latitude: 15.5439,
      longitude: 73.7553,
    ),
    OfflinePlace(
      id: 'candolim',
      name: 'Candolim & Fort Aguada',
      area: 'North Goa',
      category: 'landmark',
      latitude: 15.5122,
      longitude: 73.7634,
    ),
    OfflinePlace(
      id: 'arambol',
      name: 'Arambol Beach',
      area: 'North Goa',
      category: 'beach',
      latitude: 15.6868,
      longitude: 73.7042,
    ),
    OfflinePlace(
      id: 'morjim',
      name: 'Morjim & Ashwem',
      area: 'North Goa',
      category: 'beach',
      latitude: 15.6305,
      longitude: 73.7330,
    ),
    OfflinePlace(
      id: 'mapusa',
      name: 'Mapusa Market',
      area: 'North Goa',
      category: 'market',
      latitude: 15.5915,
      longitude: 73.8104,
    ),
    OfflinePlace(
      id: 'panaji',
      name: 'Panaji & Fontainhas',
      area: 'Central Goa',
      category: 'landmark',
      latitude: 15.4989,
      longitude: 73.8278,
    ),
    OfflinePlace(
      id: 'old-goa',
      name: 'Old Goa Churches',
      area: 'Central Goa',
      category: 'landmark',
      latitude: 15.5009,
      longitude: 73.9116,
    ),
    OfflinePlace(
      id: 'mopa',
      name: 'Mopa Airport (GOX)',
      area: 'North Goa',
      category: 'transit',
      latitude: 15.7313,
      longitude: 73.8682,
    ),
    OfflinePlace(
      id: 'dabolim',
      name: 'Dabolim Airport (GOI)',
      area: 'South Goa',
      category: 'transit',
      latitude: 15.3808,
      longitude: 73.8314,
    ),
    OfflinePlace(
      id: 'colva',
      name: 'Colva Beach',
      area: 'South Goa',
      category: 'beach',
      latitude: 15.2797,
      longitude: 73.9134,
    ),
    OfflinePlace(
      id: 'benaulim',
      name: 'Benaulim Beach',
      area: 'South Goa',
      category: 'beach',
      latitude: 15.2528,
      longitude: 73.9209,
    ),
    OfflinePlace(
      id: 'margao',
      name: 'Madgaon Railway Station',
      area: 'South Goa',
      category: 'transit',
      latitude: 15.2721,
      longitude: 73.9721,
    ),
    OfflinePlace(
      id: 'palolem',
      name: 'Palolem Beach',
      area: 'South Goa',
      category: 'beach',
      latitude: 15.0100,
      longitude: 74.0232,
    ),
    OfflinePlace(
      id: 'agonda',
      name: 'Agonda Beach',
      area: 'South Goa',
      category: 'beach',
      latitude: 15.0445,
      longitude: 73.9874,
    ),
    OfflinePlace(
      id: 'dudhsagar',
      name: 'Dudhsagar Falls',
      area: 'East Goa',
      category: 'landmark',
      latitude: 15.3144,
      longitude: 74.3143,
    ),
    OfflinePlace(
      id: 'mumbai',
      name: 'Mumbai',
      area: 'Maharashtra',
      category: 'landmark',
      latitude: 19.0760,
      longitude: 72.8777,
    ),
    OfflinePlace(
      id: 'pune',
      name: 'Pune',
      area: 'Maharashtra',
      category: 'landmark',
      latitude: 18.5204,
      longitude: 73.8567,
    ),
    OfflinePlace(
      id: 'bengaluru',
      name: 'Bengaluru',
      area: 'Karnataka',
      category: 'landmark',
      latitude: 12.9716,
      longitude: 77.5946,
    ),
    OfflinePlace(
      id: 'gokarna',
      name: 'Gokarna Beach',
      area: 'Karnataka',
      category: 'beach',
      latitude: 14.5479,
      longitude: 74.3188,
    ),
  ];

  static ({LatLng center, double zoom}) inferDestinationCenter(
    String? destination,
  ) {
    final lower = (destination ?? '').trim().toLowerCase();
    if (lower.contains('north goa') ||
        lower.contains('anjuna') ||
        lower.contains('baga') ||
        lower.contains('calangute') ||
        lower.contains('vagator')) {
      return (center: const LatLng(15.575, 73.755), zoom: 11.5);
    }
    if (lower.contains('south goa') ||
        lower.contains('palolem') ||
        lower.contains('colva') ||
        lower.contains('margao')) {
      return (center: const LatLng(15.16, 73.96), zoom: 11.2);
    }
    if (lower.contains('gokarna')) {
      return (center: const LatLng(14.5479, 74.3188), zoom: 12);
    }
    if (lower.contains('mumbai')) {
      return (center: const LatLng(19.0760, 72.8777), zoom: 11);
    }
    return (center: defaultGoaCenter, zoom: defaultZoom);
  }

  static double distanceKm(double lat1, double lon1, double lat2, double lon2) {
    double rad(double deg) => deg * math.pi / 180.0;
    final dLat = rad(lat2 - lat1);
    final dLon = rad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(rad(lat1)) *
            math.cos(rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return 6371.0 * 2.0 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static OfflinePlace? nearestOfflinePlace(
    double lat,
    double lon, {
    double maxDistanceKm = 15,
  }) {
    OfflinePlace? best;
    var bestDist = maxDistanceKm;
    for (final p in offlinePlaces) {
      final d = distanceKm(lat, lon, p.latitude, p.longitude);
      if (d <= bestDist) {
        bestDist = d;
        best = p;
      }
    }
    return best;
  }

  static List<OfflinePlace> searchOfflinePlaces(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return offlinePlaces;
    return offlinePlaces
        .where(
          (p) =>
              p.name.toLowerCase().includes(q) ||
              p.area.toLowerCase().includes(q) ||
              p.category.toLowerCase().includes(q),
        )
        .toList();
  }

  static Future<List<SearchPlaceResult>> searchPlacesOnline(
    String query,
  ) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return const [];
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
          headers: {
            'User-Agent': 'GoaSplitFlutter/1.0',
            'Accept': 'application/json',
          },
        ),
      );
      final resp = await dio.get<dynamic>(
        'https://nominatim.openstreetmap.org/search',
        queryParameters: {'format': 'json', 'limit': 5, 'q': trimmed},
      );
      if (resp.data is! List) return const [];
      final out = <SearchPlaceResult>[];
      for (final raw in resp.data as List) {
        if (raw is! Map) continue;
        final lat = double.tryParse((raw['lat'] ?? '').toString());
        final lon = double.tryParse((raw['lon'] ?? '').toString());
        if (lat == null || lon == null) continue;
        final display = (raw['display_name'] ?? '').toString();
        final parts = display.split(',').map((s) => s.trim()).toList();
        out.add(
          SearchPlaceResult(
            id: 'osm-${raw['place_id']}',
            name: parts.isNotEmpty ? parts.first : display,
            subtitle: parts.length > 1
                ? parts.skip(1).take(2).join(', ')
                : 'OpenStreetMap',
            latitude: lat,
            longitude: lon,
            source: 'online',
          ),
        );
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static Future<ComputedRoute> getRouteBetweenPoints({
    required String originName,
    required double originLat,
    required double originLon,
    required String destName,
    required double destLat,
    required double destLon,
    required String profile,
    required bool isOnline,
  }) async {
    String round3(double n) => n.toStringAsFixed(3);
    final cacheKey =
        '$profile:${round3(originLat)},${round3(originLon)}->${round3(destLat)},${round3(destLon)}';
    final osrmProfile = profile == 'walking'
        ? 'foot'
        : profile == 'bike'
            ? 'bike'
            : 'driving';

    if (isOnline) {
      try {
        final dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 7),
            receiveTimeout: const Duration(seconds: 7),
          ),
        );
        final url =
            'https://router.project-osrm.org/route/v1/$osrmProfile/$originLon,$originLat;$destLon,$destLat';
        final resp = await dio.get<dynamic>(
          url,
          queryParameters: {
            'overview': 'full',
            'geometries': 'geojson',
            'steps': 'true',
          },
        );
        if (resp.data is Map && resp.data['code'] == 'Ok') {
          final routes = resp.data['routes'] as List?;
          final first = routes?.firstOrNull;
          if (first is Map) {
            final coords = ((first['geometry']?['coordinates'] as List?) ?? [])
                .map(
                  (c) => LatLng(
                    (c[1] as num).toDouble(),
                    (c[0] as num).toDouble(),
                  ),
                )
                .toList();
            if (coords.isNotEmpty) {
              final rawSteps =
                  (first['legs'] as List?)?.firstOrNull?['steps'] as List? ??
                      const [];
              final steps = rawSteps.map((s) {
                final m = Map<String, dynamic>.from(s as Map);
                final man = m['maneuver'] is Map
                    ? Map<String, dynamic>.from(m['maneuver'] as Map)
                    : <String, dynamic>{};
                final type = (man['type'] ?? 'continue').toString();
                final mod = man['modifier'] != null ? ' ${man['modifier']}' : '';
                final road = (m['name'] ?? '').toString().isNotEmpty
                    ? ' onto ${m['name']}'
                    : '';
                final instr = type == 'arrive'
                    ? 'Arrive at destination'
                    : type == 'depart'
                        ? 'Head$mod$road'.trim()
                        : '${type[0].toUpperCase()}${type.substring(1)}$mod$road';
                return RouteStep(
                  instruction: instr,
                  distanceMeters: ((m['distance'] as num?) ?? 0).round(),
                  durationSeconds: ((m['duration'] as num?) ?? 0).round(),
                );
              }).toList();
              final route = ComputedRoute(
                originName: originName,
                originLat: originLat,
                originLon: originLon,
                destName: destName,
                destLat: destLat,
                destLon: destLon,
                profile: profile,
                points: coords,
                distanceMeters: ((first['distance'] as num?) ?? 0).round(),
                durationSeconds: ((first['duration'] as num?) ?? 0).round(),
                steps: steps,
                source: 'osrm',
              );
              await _saveCachedRoute(cacheKey, route);
              return route;
            }
          }
        }
      } catch (_) {}
    }

    final cached = await _readCachedRoute(cacheKey);
    if (cached != null) return cached;

    final straightKm = distanceKm(originLat, originLon, destLat, destLon);
    final roadMeters = math.max(100, (straightKm * 1.25 * 1000).round());
    final speedKmh = profile == 'walking'
        ? 4.8
        : profile == 'bike'
            ? 28.0
            : 42.0;
    final durationSec =
        math.max(60, (((roadMeters / 1000.0) / speedKmh) * 3600).round());
    return ComputedRoute(
      originName: originName,
      originLat: originLat,
      originLon: originLon,
      destName: destName,
      destLat: destLat,
      destLon: destLon,
      profile: profile,
      points: [LatLng(originLat, originLon), LatLng(destLat, destLon)],
      distanceMeters: roadMeters,
      durationSeconds: durationSec,
      steps: [
        RouteStep(
          instruction: 'Head from $originName toward $destName',
          distanceMeters: roadMeters,
          durationSeconds: durationSec,
        ),
        RouteStep(
          instruction: 'Arrive at $destName',
          distanceMeters: 0,
          durationSeconds: 0,
        ),
      ],
      source: 'offline',
    );
  }

  static Future<void> _saveCachedRoute(String key, ComputedRoute route) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('goasplit.route_cache');
      final map = raw != null
          ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
          : <String, dynamic>{};
      map[key] = route.toJson();
      await prefs.setString('goasplit.route_cache', jsonEncode(map));
    } catch (_) {}
  }

  static Future<ComputedRoute?> _readCachedRoute(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('goasplit.route_cache');
      if (raw == null) return null;
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      if (map[key] is Map) {
        return ComputedRoute.fromJson(Map<String, dynamic>.from(map[key] as Map));
      }
    } catch (_) {}
    return null;
  }

  static String formatDistance(int meters) {
    if (meters <= 0) return '0 m';
    if (meters < 1000) return '$meters m';
    final km = meters / 1000.0;
    return km >= 100 ? '${km.round()} km' : '${km.toStringAsFixed(1)} km';
  }

  static String formatDuration(int seconds) {
    if (seconds <= 0) return '1 min';
    final mins = math.max(1, (seconds / 60.0).round());
    if (mins < 60) return '$mins min';
    final hours = mins ~/ 60;
    final rem = mins % 60;
    return rem > 0 ? '$hours hr $rem min' : '$hours hr';
  }

  static Future<Directory> tileCacheDir() async {
    final doc = await getApplicationDocumentsDirectory();
    final dir = Directory('${doc.path}/goasplit/map_tiles');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static int _lonToTileX(double lon, int z) =>
      ((lon + 180.0) / 360.0 * (1 << z)).floor().clamp(0, (1 << z) - 1);

  static int _latToTileY(double lat, int z) {
    final rad = lat * math.pi / 180.0;
    final y = (1.0 -
            math.log(math.tan(rad) + 1.0 / math.cos(rad)) / math.pi) /
        2.0 *
        (1 << z);
    return y.floor().clamp(0, (1 << z) - 1);
  }

  static Future<void> downloadPresetTiles(
    OfflineRegionPreset preset, {
    required void Function(double progress, int completed, int total) onProgress,
  }) async {
    final dir = await tileCacheDir();
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 6),
        headers: {'User-Agent': 'GoaSplitFlutter/1.0'},
      ),
    );
    final coords = <(int z, int x, int y)>[];
    for (var z = preset.minZoom; z <= preset.maxZoom; z++) {
      final xMin = _lonToTileX(preset.minLon, z);
      final xMax = _lonToTileX(preset.maxLon, z);
      final yMin = _latToTileY(preset.maxLat, z);
      final yMax = _latToTileY(preset.minLat, z);
      for (var x = xMin; x <= xMax; x++) {
        for (var y = yMin; y <= yMax; y++) {
          coords.add((z, x, y));
          if (coords.length >= 220) break;
        }
        if (coords.length >= 220) break;
      }
      if (coords.length >= 220) break;
    }

    var done = 0;
    for (final (z, x, y) in coords) {
      final file = File('${dir.path}/$z-$x-$y.png');
      if (!await file.exists()) {
        try {
          final res = await dio.get<List<int>>(
            'https://tile.openstreetmap.org/$z/$x/$y.png',
            options: Options(responseType: ResponseType.bytes),
          );
          if (res.data != null && res.data!.isNotEmpty) {
            await file.writeAsBytes(res.data!, flush: true);
          }
        } catch (_) {}
      }
      done++;
      onProgress(done / math.max(1, coords.length), done, coords.length);
    }

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('goasplit.downloaded_packs');
    final set = raw != null ? Set<String>.from(jsonDecode(raw) as List) : <String>{};
    set.add(preset.id);
    await prefs.setString('goasplit.downloaded_packs', jsonEncode(set.toList()));
  }

  static Future<Set<String>> downloadedPackIds() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('goasplit.downloaded_packs');
    if (raw == null) return <String>{};
    return Set<String>.from(jsonDecode(raw) as List);
  }

  static Future<int> cachedTileBytes() async {
    final dir = await tileCacheDir();
    var total = 0;
    if (!await dir.exists()) return 0;
    await for (final entity in dir.list()) {
      if (entity is File) {
        total += await entity.length();
      }
    }
    return total;
  }

  static Future<void> clearTileCache() async {
    final dir = await tileCacheDir();
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('goasplit.downloaded_packs');
  }
}

extension _IncludesExt on String {
  bool includes(String q) => contains(q);
}

class CachedDiskTileProvider extends TileProvider {
  CachedDiskTileProvider();

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 6),
      headers: {'User-Agent': 'GoaSplitFlutter/1.0'},
    ),
  );

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return _DiskCachedTileImage(
      url: getTileUrl(coordinates, options),
      z: coordinates.z,
      x: coordinates.x,
      y: coordinates.y,
      dio: _dio,
    );
  }
}

class _DiskCachedTileImage extends ImageProvider<_DiskCachedTileImage> {
  const _DiskCachedTileImage({
    required this.url,
    required this.z,
    required this.x,
    required this.y,
    required this.dio,
  });

  final String url;
  final int z;
  final int x;
  final int y;
  final Dio dio;

  @override
  Future<_DiskCachedTileImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_DiskCachedTileImage>(this);

  @override
  ImageStreamCompleter loadImage(
    _DiskCachedTileImage key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadAsync(decode),
      scale: 1,
    );
  }

  Future<ui.Codec> _loadAsync(ImageDecoderCallback decode) async {
    final dir = await OfflineMapsService.tileCacheDir();
    final file = File('${dir.path}/$z-$x-$y.png');
    if (await file.exists()) {
      final bytes = await file.readAsBytes();
      if (bytes.isNotEmpty) {
        final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
        return decode(buffer);
      }
    }
    final res = await dio.get<List<int>>(
      url,
      options: Options(responseType: ResponseType.bytes),
    );
    final data = Uint8List.fromList(res.data ?? const []);
    if (data.isNotEmpty) {
      unawaited(file.writeAsBytes(data, flush: false));
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(data);
    return decode(buffer);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _DiskCachedTileImage &&
          z == other.z &&
          x == other.x &&
          y == other.y &&
          url == other.url;

  @override
  int get hashCode => Object.hash(url, z, x, y);
}
