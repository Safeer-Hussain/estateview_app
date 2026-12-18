import 'package:flutter/material.dart';

import '../../../core/services/solar_ephemeris_service.dart';
import '../../../core/services/sunlight_ray_tracer.dart';
import '../../../data/models/floorplan_model.dart';
import '../../../data/models/sunlight_simulation_model.dart';
import '../../ar_scanner/widgets/sunlight_ray_trace_canvas.dart';

class RoomHotspotCanvas extends StatefulWidget {
  final FloorplanData floorplan;
  final ValueChanged<RoomHotspot>? onRoomSelected;
  final double latitudeDeg;
  final double longitudeDeg;

  const RoomHotspotCanvas({
    super.key,
    required this.floorplan,
    this.onRoomSelected,
    this.latitudeDeg = 31.4720,
    this.longitudeDeg = 74.4390,
  });

  @override
  State<RoomHotspotCanvas> createState() => _RoomHotspotCanvasState();
}

class _RoomHotspotCanvasState extends State<RoomHotspotCanvas>
    with SingleTickerProviderStateMixin {
  RoomHotspot? _selectedRoom;
  bool _sunlightEnabled = true;
  bool _isAnimatingSun = false;
  double _hourOfDay = 14.5;
  SolarSeason _selectedSeason = SolarSeason.springEquinox;

  late final AnimationController _sunAnimController;
  final SolarEphemerisService _ephemeris = SolarEphemerisService();
  final SunlightRayTracer _rayTracer = SunlightRayTracer();

  @override
  void initState() {
    super.initState();
    if (widget.floorplan.rooms.isNotEmpty) {
      _selectedRoom = widget.floorplan.rooms.first;
    }
    _sunAnimController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..addListener(_handleSunTick);
  }

  void _handleSunTick() {
    if (!_isAnimatingSun || !mounted) return;
    setState(() {
      _hourOfDay = 5.5 + (_sunAnimController.value * 14.5);
    });
  }

  void _toggleSunAnimation() {
    setState(() {
      _isAnimatingSun = !_isAnimatingSun;
      if (_isAnimatingSun) {
        _sunlightEnabled = true;
        _sunAnimController.value = ((_hourOfDay - 5.5) / 14.5).clamp(0.0, 1.0);
        _sunAnimController.repeat();
      } else {
        _sunAnimController.stop();
      }
    });
  }

  @override
  void dispose() {
    _sunAnimController.dispose();
    super.dispose();
  }

  void _selectRoom(RoomHotspot room) {
    setState(() {
      _selectedRoom = room;
    });
    widget.onRoomSelected?.call(room);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final solarPos = _ephemeris.calculateSolarPosition(
      latitudeDeg: widget.latitudeDeg,
      longitudeDeg: widget.longitudeDeg,
      dayOfYear: _selectedSeason.dayOfYear,
      hourOfDay: _hourOfDay,
    );

    SunlightFrameResult? latestFrame;

    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Interactive Blueprint Vector Canvas + Real-time Ray-Traced Sunlight Layer
          RepaintBoundary(
            child: AspectRatio(
              aspectRatio: 1.5,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final canvasSize = Size(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );

                  final (windows, blockers) = _rayTracer.buildBlueprintGeometry(
                    floorplan: widget.floorplan,
                    canvasSize: canvasSize,
                  );

                  final frame = _rayTracer.traceFloorplan(
                    solarPosition: solarPos,
                    canvasSize: canvasSize,
                    windows: windows,
                    blockers: blockers,
                    hotspots: widget.floorplan.rooms,
                  );
                  latestFrame = frame;

                  return Stack(
                    children: [
                      // Vector Floorplan Base Layer
                      CustomPaint(
                        size: canvasSize,
                        painter: _BlueprintPainter(
                          colorScheme: colors,
                          selectedRoom: _selectedRoom,
                        ),
                      ),

                      // Ray-Traced Sunbeams, Shadows & Solar Orb Layer
                      if (_sunlightEnabled)
                        CustomPaint(
                          size: canvasSize,
                          painter: SunlightOverlayPainter(
                            frame: frame,
                            colors: colors,
                            hotspots: widget.floorplan.rooms,
                          ),
                        ),

                      // Room Hotspot Touch Targets
                      ...widget.floorplan.rooms.map((room) {
                        final left =
                            room.relativePosition.dx * constraints.maxWidth -
                            20;
                        final top =
                            room.relativePosition.dy * constraints.maxHeight -
                            20;
                        final isSelected = _selectedRoom?.id == room.id;
                        final metric = frame.hotspotMetrics
                            .cast<HotspotIrradianceMetric?>()
                            .firstWhere(
                              (m) => m?.hotspotId == room.id,
                              orElse: () => null,
                            );
                        final isLit =
                            _sunlightEnabled &&
                            (metric?.inDirectSunbeam ?? false);

                        return Positioned(
                          left: left,
                          top: top,
                          child: GestureDetector(
                            onTap: () => _selectRoom(room),
                            behavior: HitTestBehavior.opaque,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: isSelected ? 44 : 38,
                              height: isSelected ? 44 : 38,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isSelected
                                    ? colors.primary
                                    : (isLit
                                          ? colors.secondaryContainer
                                                .withOpacity(0.95)
                                          : colors.surfaceContainerHighest
                                                .withOpacity(0.9)),
                                border: Border.all(
                                  color: isSelected
                                      ? colors.onPrimary
                                      : (isLit
                                            ? colors.secondary
                                            : colors.outline),
                                  width: isSelected ? 2.5 : (isLit ? 2.0 : 1.2),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color:
                                        (isSelected
                                                ? colors.primary
                                                : (isLit
                                                      ? colors.secondary
                                                      : colors.shadow))
                                            .withOpacity(0.45),
                                    blurRadius: isSelected || isLit ? 12 : 4,
                                    spreadRadius: isSelected ? 2 : 0,
                                  ),
                                ],
                              ),
                              child: Icon(
                                isSelected
                                    ? Icons.check
                                    : (isLit
                                          ? Icons.wb_sunny_rounded
                                          : Icons.touch_app),
                                size: 18,
                                color: isSelected
                                    ? colors.onPrimary
                                    : (isLit
                                          ? colors.onSecondaryContainer
                                          : colors.primary),
                              ),
                            ),
                          ),
                        );
                      }),

                      // Top-Right Compact Sun Telemetry Pill
                      if (_sunlightEnabled)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceContainer.withOpacity(0.9),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: colors.outlineVariant),
                            ),
                            child: Text(
                              'Elev ${solarPos.elevationDeg.toStringAsFixed(0)}° | Az ${solarPos.azimuthDeg.toStringAsFixed(0)}°',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: colors.secondary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Room Selection Chips Row
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: widget.floorplan.rooms.map((room) {
                final isSelected = _selectedRoom?.id == room.id;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(room.name),
                    selected: isSelected,
                    selectedColor: colors.primaryContainer,
                    labelStyle: TextStyle(
                      color: isSelected
                          ? colors.onPrimaryContainer
                          : colors.onSurface,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      fontSize: 12,
                    ),
                    onSelected: (selected) {
                      if (selected) _selectRoom(room);
                    },
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 12),

          // Selected Room Detail Card
          if (_selectedRoom != null)
            Builder(
              builder: (context) {
                final hotspotSolar = latestFrame?.hotspotMetrics
                    .cast<HotspotIrradianceMetric?>()
                    .firstWhere(
                      (m) => m?.hotspotId == _selectedRoom!.id,
                      orElse: () => null,
                    );

                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainer,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              _selectedRoom!.name,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: colors.onSurface,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: colors.primary.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${_selectedRoom!.widthFt.toInt()}ft x ${_selectedRoom!.lengthFt.toInt()}ft (${_selectedRoom!.areaSqFt.toInt()} sq.ft)',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: colors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            Icons.layers_outlined,
                            size: 14,
                            color: colors.secondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Flooring: ${_selectedRoom!.flooringType}',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.wb_sunny_outlined,
                            size: 14,
                            color: colors.secondary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Orientation: ${_selectedRoom!.sunOrientation}',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (hotspotSolar != null && _sunlightEnabled) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: hotspotSolar.inDirectSunbeam
                                ? colors.secondaryContainer
                                : colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                hotspotSolar.inDirectSunbeam
                                    ? Icons.flare
                                    : Icons.brightness_medium_outlined,
                                size: 13,
                                color: hotspotSolar.inDirectSunbeam
                                    ? colors.onSecondaryContainer
                                    : colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${hotspotSolar.estimatedIndoorLux.toStringAsFixed(0)} Lux | ${hotspotSolar.solarHeatGainWm2.toStringAsFixed(0)} W/m2 (${hotspotSolar.rating.replaceAll('_', ' ')})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: hotspotSolar.inDirectSunbeam
                                        ? colors.onSecondaryContainer
                                        : colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        _selectedRoom!.description,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),

          const SizedBox(height: 10),

          // Interactive Sunlight Ray-Tracing Time-of-Day Deck
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: colors.surfaceContainer,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.wb_sunny_outlined,
                      size: 16,
                      color: colors.secondary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Sunlight Ray-Tracer • ${solarPos.formattedClockTime}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        _isAnimatingSun
                            ? Icons.pause_circle_filled
                            : Icons.play_circle_filled,
                        color: colors.primary,
                        size: 22,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 30,
                        minHeight: 30,
                      ),
                      tooltip: _isAnimatingSun
                          ? 'Pause Sun Animation'
                          : 'Animate 60 FPS Sun Path',
                      onPressed: _toggleSunAnimation,
                    ),
                    Switch.adaptive(
                      value: _sunlightEnabled,
                      onChanged: (val) {
                        setState(() {
                          _sunlightEnabled = val;
                          if (!val && _isAnimatingSun) {
                            _isAnimatingSun = false;
                            _sunAnimController.stop();
                          }
                        });
                      },
                    ),
                  ],
                ),
                if (_sunlightEnabled) ...[
                  Row(
                    children: [
                      Text(
                        '5 AM',
                        style: TextStyle(
                          fontSize: 10,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      Expanded(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 7,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 12,
                            ),
                          ),
                          child: Slider(
                            value: _hourOfDay.clamp(5.0, 21.0),
                            min: 5.0,
                            max: 21.0,
                            onChanged: (val) {
                              if (_isAnimatingSun) {
                                _isAnimatingSun = false;
                                _sunAnimController.stop();
                              }
                              setState(() => _hourOfDay = val);
                            },
                          ),
                        ),
                      ),
                      Text(
                        '9 PM',
                        style: TextStyle(
                          fontSize: 10,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: SolarSeason.values.map((season) {
                        final isSelected = _selectedSeason == season;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(
                              season.shortLabel,
                              style: const TextStyle(fontSize: 10),
                            ),
                            selected: isSelected,
                            selectedColor: colors.secondaryContainer,
                            onSelected: (sel) {
                              if (sel) {
                                setState(() => _selectedSeason = season);
                              }
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BlueprintPainter extends CustomPainter {
  final ColorScheme colorScheme;
  final RoomHotspot? selectedRoom;

  _BlueprintPainter({required this.colorScheme, required this.selectedRoom});

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Background blueprint fill
    final bgPaint = Paint()
      ..color = colorScheme.surfaceContainerHighest.withOpacity(0.35)
      ..style = PaintingStyle.fill;
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height),
      const Radius.circular(16),
    );
    canvas.drawRRect(rrect, bgPaint);

    // 2. Architectural Blueprint Grid
    final gridPaint = Paint()
      ..color = colorScheme.outline.withOpacity(0.2)
      ..strokeWidth = 0.8;
    const step = 24.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // 3. Exterior architectural perimeter walls
    final wallPaint = Paint()
      ..color = colorScheme.onSurface.withOpacity(0.7)
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke;

    const inset = 24.0;
    final outerRect = Rect.fromLTWH(
      inset,
      inset,
      size.width - inset * 2,
      size.height - inset * 2,
    );
    canvas.drawRect(outerRect, wallPaint);

    // 4. Interior partition walls
    final partitionPaint = Paint()
      ..color = colorScheme.onSurface.withOpacity(0.5)
      ..strokeWidth = 1.8;

    final midX = size.width * 0.52;
    final midY = size.height * 0.52;

    // Vertical partition
    canvas.drawLine(
      Offset(midX, inset),
      Offset(midX, size.height - inset),
      partitionPaint,
    );
    // Horizontal partition
    canvas.drawLine(
      Offset(inset, midY),
      Offset(size.width - inset, midY),
      partitionPaint,
    );

    // Doorway opening gaps
    final doorGapPaint = Paint()
      ..color = colorScheme.surface
      ..strokeWidth = 4.0;
    canvas.drawLine(
      Offset(midX, midY - 24),
      Offset(midX, midY + 4),
      doorGapPaint,
    );
    canvas.drawLine(
      Offset(midX - 24, midY),
      Offset(midX + 4, midY),
      doorGapPaint,
    );

    // 5. Highlight zone for selected room
    if (selectedRoom != null) {
      final highlightPaint = Paint()
        ..color = colorScheme.primary.withOpacity(0.12)
        ..style = PaintingStyle.fill;

      Rect highlightRect;
      if (selectedRoom!.relativePosition.dx < 0.5 &&
          selectedRoom!.relativePosition.dy < 0.5) {
        highlightRect = Rect.fromLTWH(inset, inset, midX - inset, midY - inset);
      } else if (selectedRoom!.relativePosition.dx >= 0.5 &&
          selectedRoom!.relativePosition.dy < 0.5) {
        highlightRect = Rect.fromLTWH(
          midX,
          inset,
          size.width - inset - midX,
          midY - inset,
        );
      } else if (selectedRoom!.relativePosition.dx < 0.5 &&
          selectedRoom!.relativePosition.dy >= 0.5) {
        highlightRect = Rect.fromLTWH(
          inset,
          midY,
          midX - inset,
          size.height - inset - midY,
        );
      } else {
        highlightRect = Rect.fromLTWH(
          midX,
          midY,
          size.width - inset - midX,
          size.height - inset - midY,
        );
      }
      canvas.drawRect(highlightRect, highlightPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _BlueprintPainter oldDelegate) {
    return oldDelegate.colorScheme != colorScheme ||
        oldDelegate.selectedRoom?.id != selectedRoom?.id;
  }
}
