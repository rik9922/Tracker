import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/config.dart';
import '../../core/theme/goa_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/money.dart';
import '../../data/models/models.dart';
import '../../data/offline/offline_maps_service.dart';
import '../../state/app_state.dart';
import '../../widgets/goa_widgets.dart';

class OfflineMapScreen extends ConsumerStatefulWidget {
  const OfflineMapScreen({
    super.key,
    required this.tripId,
    this.pickMode = false,
    this.initialLat,
    this.initialLon,
    this.focusExpenseId,
  });

  final int tripId;
  final bool pickMode;
  final double? initialLat;
  final double? initialLon;
  final int? focusExpenseId;

  @override
  ConsumerState<OfflineMapScreen> createState() => _OfflineMapScreenState();
}

class _OfflineMapScreenState extends ConsumerState<OfflineMapScreen> {
  final MapController _mapCtrl = MapController();
  final TextEditingController _searchCtrl = TextEditingController();

  List<ExpenseModel> _expenses = const [];
  List<SearchPlaceResult> _onlineSearch = const [];
  Set<String> _downloadedPacks = {};
  int _cachedBytes = 0;

  late LatLng _center;
  late double _zoom;
  LatLng? _pickedPoint;
  LatLng? _userPoint;
  ExpenseModel? _selectedExpense;
  ComputedRoute? _route;
  String _routeProfile = 'driving';
  bool _showSearchResults = false;
  bool _routing = false;

  @override
  void initState() {
    super.initState();
    final trip = ref
        .read(tripsProvider)
        .trips
        .where((t) => t.id == widget.tripId)
        .firstOrNull;
    final inferred =
        OfflineMapsService.inferDestinationCenter(trip?.destination);
    _center = (widget.initialLat != null && widget.initialLon != null)
        ? LatLng(widget.initialLat!, widget.initialLon!)
        : inferred.center;
    _zoom = (widget.initialLat != null && widget.initialLon != null)
        ? 14
        : inferred.zoom;
    if (widget.pickMode) {
      _pickedPoint = _center;
    }
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final exps = await ref.read(apiProvider).listExpenses(widget.tripId);
      final packs = await OfflineMapsService.downloadedPackIds();
      final bytes = await OfflineMapsService.cachedTileBytes();
      if (mounted) {
        setState(() {
          _expenses =
              exps.where((e) => e.latitude != null && e.longitude != null).toList();
          _downloadedPacks = packs;
          _cachedBytes = bytes;
          if (widget.focusExpenseId != null) {
            _selectedExpense = _expenses
                .where((e) => e.id == widget.focusExpenseId)
                .firstOrNull;
            if (_selectedExpense != null) {
              _center = LatLng(
                _selectedExpense!.latitude!,
                _selectedExpense!.longitude!,
              );
              _zoom = 14.5;
              _mapCtrl.move(_center, _zoom);
            }
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _locateMe() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        if (mounted) {
          showGoaToast(context, 'Location permission denied', isError: true);
        }
        return;
      }
      final pos = await Geolocator.getCurrentPosition();
      final pt = LatLng(pos.latitude, pos.longitude);
      setState(() => _userPoint = pt);
      _mapCtrl.move(pt, 14.5);
    } catch (e) {
      if (mounted) showGoaToast(context, 'Could not fetch GPS position');
    }
  }

  Future<void> _routeTo(double lat, double lon, String name) async {
    setState(() => _routing = true);
    final origin = _userPoint ?? OfflineMapsService.defaultGoaCenter;
    final originName = _userPoint != null ? 'Your Location' : 'Panaji Hub';
    final route = await OfflineMapsService.getRouteBetweenPoints(
      originName: originName,
      originLat: origin.latitude,
      originLon: origin.longitude,
      destName: name,
      destLat: lat,
      destLon: lon,
      profile: _routeProfile,
      isOnline: ref.read(offlineQueueProvider).isOnline,
    );
    if (mounted) {
      setState(() {
        _route = route;
        _routing = false;
      });
    }
  }

  void _openOfflinePacksSheet() {
    var activeDownload = '';
    var progress = 0.0;
    showGoaSheet<void>(
      context: context,
      title: 'Offline Map Packs (${formatBytes(_cachedBytes)})',
      child: StatefulBuilder(
        builder: (ctx, setS) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final preset in OfflineMapsService.presets)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GoaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  preset.title,
                                  style: Theme.of(ctx).textTheme.titleMedium,
                                ),
                                Text(
                                  preset.subtitle,
                                  style: Theme.of(ctx).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          if (_downloadedPacks.contains(preset.id))
                            const GoaBadge(
                              label: 'Saved',
                              tone: GoaBadgeTone.success,
                            )
                          else
                            GoaButton(
                              label: 'Download',
                              compact: true,
                              loading: activeDownload == preset.id,
                              onPressed: activeDownload.isNotEmpty
                                  ? null
                                  : () async {
                                      setS(() {
                                        activeDownload = preset.id;
                                        progress = 0;
                                      });
                                      await OfflineMapsService
                                          .downloadPresetTiles(
                                        preset,
                                        onProgress: (pVal, _, _) {
                                          if (ctx.mounted) {
                                            setS(() => progress = pVal);
                                          }
                                        },
                                      );
                                      final packs = await OfflineMapsService
                                          .downloadedPackIds();
                                      final bytes = await OfflineMapsService
                                          .cachedTileBytes();
                                      if (mounted) {
                                        setState(() {
                                          _downloadedPacks = packs;
                                          _cachedBytes = bytes;
                                        });
                                      }
                                      if (ctx.mounted) {
                                        setS(() => activeDownload = '');
                                      }
                                    },
                            ),
                        ],
                      ),
                      if (activeDownload == preset.id) ...[
                        const SizedBox(height: 8),
                        GoaProgressBar(value: progress),
                      ],
                    ],
                  ),
                ),
              ),
            if (_cachedBytes > 0)
              GoaButton(
                label: 'Clear Cached Tiles',
                style: GoaButtonStyle.danger,
                expanded: true,
                onPressed: () async {
                  await OfflineMapsService.clearTileCache();
                  setState(() {
                    _downloadedPacks = {};
                    _cachedBytes = 0;
                  });
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    final offlineMatches =
        OfflineMapsService.searchOfflinePlaces(_searchCtrl.text);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.pickMode ? 'Pick Location' : 'Goa & Trip Map'),
        actions: [
          IconButton(
            tooltip: 'Offline Map Packs',
            icon: const Icon(LucideIcons.hardDriveDownload),
            onPressed: _openOfflinePacksSheet,
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapCtrl,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: _zoom,
              onTap: (_, point) {
                setState(() {
                  _showSearchResults = false;
                  _selectedExpense = null;
                  if (widget.pickMode) {
                    _pickedPoint = point;
                  }
                });
              },
            ),
            children: [
              TileLayer(
                urlTemplate: AppConfig.osmRasterTileUrl,
                userAgentPackageName: 'com.goasplit.goasplit',
                tileProvider: CachedDiskTileProvider(),
              ),
              if (_route != null && _route!.points.isNotEmpty)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _route!.points,
                      color: p.primary,
                      strokeWidth: 4.5,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  for (final exp in _expenses)
                    Marker(
                      point: LatLng(exp.latitude!, exp.longitude!),
                      width: 40,
                      height: 40,
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedExpense = exp),
                        child: Container(
                          decoration: BoxDecoration(
                            color: p.secondary,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2.5),
                          ),
                          child: const Icon(
                            LucideIcons.receiptText,
                            size: 18,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  for (final place in OfflineMapsService.offlinePlaces.take(12))
                    Marker(
                      point: LatLng(place.latitude, place.longitude),
                      width: 28,
                      height: 28,
                      child: GestureDetector(
                        onTap: () {
                          if (widget.pickMode) {
                            setState(() => _pickedPoint =
                                LatLng(place.latitude, place.longitude));
                          } else {
                            _routeTo(place.latitude, place.longitude, place.name);
                          }
                        },
                        child: Icon(
                          Icons.place,
                          color: p.primary,
                          size: 26,
                        ),
                      ),
                    ),
                  if (_userPoint != null)
                    Marker(
                      point: _userPoint!,
                      child: const Icon(
                        Icons.my_location,
                        color: Colors.blue,
                        size: 28,
                      ),
                    ),
                  if (_pickedPoint != null)
                    Marker(
                      point: _pickedPoint!,
                      child: Icon(
                        Icons.location_pin,
                        color: p.danger,
                        size: 40,
                      ),
                    ),
                ],
              ),
            ],
          ),

          // Search box overlay
          Positioned(
            top: 12,
            left: 14,
            right: 14,
            child: Column(
              children: [
                Material(
                  elevation: 4,
                  borderRadius: BorderRadius.circular(14),
                  color: p.surface,
                  child: TextField(
                    controller: _searchCtrl,
                    onTap: () => setState(() => _showSearchResults = true),
                    onChanged: (q) async {
                      setState(() => _showSearchResults = true);
                      if (q.trim().length >= 2 &&
                          ref.read(offlineQueueProvider).isOnline) {
                        final res =
                            await OfflineMapsService.searchPlacesOnline(q);
                        if (mounted) setState(() => _onlineSearch = res);
                      }
                    },
                    decoration: InputDecoration(
                      hintText: 'Search Goa spots, beaches, addresses...',
                      border: InputBorder.none,
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {
                                  _onlineSearch = [];
                                  _showSearchResults = false;
                                });
                              },
                            )
                          : null,
                    ),
                  ),
                ),
                if (_showSearchResults)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    constraints: const BoxConstraints(maxHeight: 240),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.border),
                    ),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final r in _onlineSearch)
                          ListTile(
                            dense: true,
                            leading: Icon(LucideIcons.globe, color: p.info),
                            title: Text(r.name),
                            subtitle: Text(r.subtitle),
                            onTap: () {
                              final pt = LatLng(r.latitude, r.longitude);
                              _mapCtrl.move(pt, 14);
                              setState(() {
                                _showSearchResults = false;
                                if (widget.pickMode) _pickedPoint = pt;
                              });
                            },
                          ),
                        for (final pl in offlineMatches.take(8))
                          ListTile(
                            dense: true,
                            leading: Icon(LucideIcons.mapPin, color: p.primary),
                            title: Text(pl.name),
                            subtitle: Text('${pl.area} · Offline'),
                            onTap: () {
                              final pt = LatLng(pl.latitude, pl.longitude);
                              _mapCtrl.move(pt, 14);
                              setState(() {
                                _showSearchResults = false;
                                if (widget.pickMode) _pickedPoint = pt;
                              });
                            },
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          // Zoom + Locate controls
          Positioned(
            right: 14,
            bottom: (_selectedExpense != null || _route != null || widget.pickMode)
                ? 170
                : 24,
            child: Column(
              children: [
                FloatingActionButton.small(
                  heroTag: 'loc',
                  onPressed: _locateMe,
                  child: const Icon(Icons.my_location),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'zin',
                  onPressed: () =>
                      _mapCtrl.move(_mapCtrl.camera.center, _mapCtrl.camera.zoom + 1),
                  child: const Icon(Icons.add),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'zout',
                  onPressed: () =>
                      _mapCtrl.move(_mapCtrl.camera.center, _mapCtrl.camera.zoom - 1),
                  child: const Icon(Icons.remove),
                ),
              ],
            ),
          ),

          // Pick mode confirm bar
          if (widget.pickMode && _pickedPoint != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 18,
              child: GoaCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      OfflineMapsService.nearestOfflinePlace(
                            _pickedPoint!.latitude,
                            _pickedPoint!.longitude,
                          )?.name ??
                          'Pinned (${_pickedPoint!.latitude.toStringAsFixed(4)}, ${_pickedPoint!.longitude.toStringAsFixed(4)})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 10),
                    GoaButton(
                      label: 'Use This Location',
                      onPressed: () {
                        final nearest = OfflineMapsService.nearestOfflinePlace(
                          _pickedPoint!.latitude,
                          _pickedPoint!.longitude,
                        );
                        context.pop(
                          PickedMapLocation(
                            locationName: nearest?.name ??
                                'Goa (${_pickedPoint!.latitude.toStringAsFixed(4)}, ${_pickedPoint!.longitude.toStringAsFixed(4)})',
                            latitude: _pickedPoint!.latitude,
                            longitude: _pickedPoint!.longitude,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),

          // Selected expense bottom card
          if (_selectedExpense != null && !widget.pickMode)
            Positioned(
              left: 16,
              right: 16,
              bottom: 18,
              child: GoaCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _selectedExpense!.title,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        Text(
                          formatMinor(
                            _selectedExpense!.amountMinor,
                            currency: _selectedExpense!.currency,
                          ),
                          style: TextStyle(
                            color: p.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    if (_selectedExpense!.locationName != null)
                      Text(
                        _selectedExpense!.locationName!,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        GoaButton(
                          label: 'Open Bill',
                          compact: true,
                          onPressed: () => context.push(
                            '/trips/${widget.tripId}/expenses/${_selectedExpense!.id}',
                          ),
                        ),
                        const SizedBox(width: 8),
                        GoaButton(
                          label: 'Directions',
                          compact: true,
                          style: GoaButtonStyle.outline,
                          loading: _routing,
                          icon: LucideIcons.navigation,
                          onPressed: () => _routeTo(
                            _selectedExpense!.latitude!,
                            _selectedExpense!.longitude!,
                            _selectedExpense!.locationName ??
                                _selectedExpense!.title,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

          // Active route info bar
          if (_route != null && _selectedExpense == null && !widget.pickMode)
            Positioned(
              left: 16,
              right: 16,
              bottom: 18,
              child: GoaCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Route to ${_route!.destName}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() => _route = null),
                        ),
                      ],
                    ),
                    Text(
                      '${OfflineMapsService.formatDistance(_route!.distanceMeters)} · ${OfflineMapsService.formatDuration(_route!.durationSeconds)} (${_route!.source})',
                      style: TextStyle(
                        color: p.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (final mode in const ['driving', 'bike', 'walking'])
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(titleCase(mode)),
                              selected: _routeProfile == mode,
                              onSelected: (_) {
                                setState(() => _routeProfile = mode);
                                _routeTo(
                                  _route!.destLat,
                                  _route!.destLon,
                                  _route!.destName,
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
