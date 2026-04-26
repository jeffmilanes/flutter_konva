import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'seating_plan_models.dart';

/// Horizontal centre-to-centre spacing ≈ `scaleX * factor` (tuned to Konva exports).
const double _kSeatPitchFactor = 20.5;
const double _kSeatRadiusFactor = 6.2;
/// Half-width / half-height of a cabaret table in **plan coordinates** (Konva-style).
/// Too small reads as a blob at full-venue scale; ~32 matches Ulladulla exports.
const double _kTableHalfBase = 32.0;

/// Seat centres sit slightly **outside** the table rect so circles do not cover the square.
const double _kTableSeatOutsetFactor = 1.12;

/// When `plan.images[].width/height` are 0, Konva-style exports still scale a logical
/// rect. Using one base for **both** axes makes shallow banners (stage) far too tall;
/// separate bases match theatre plans (wide + short stage band).
const double _kImageZeroBaseW = 68;
const double _kImageZeroBaseH = 13;

/// Called when the user taps a visible seat. [primaryTicketTypeId] is the first
/// non-zero id in [Seat.ticketTypeIds], or null if none.
typedef SeatingPlanSeatCallback = void Function(
  Seat seat,
  int? primaryTicketTypeId,
);

typedef SeatingPlanMaxSelectionCallback = void Function(
  int? ticketTypeId,
  int maxAllowed,
);

/// Renders a server-style seating plan (Konva-like coordinates) in Flutter with
/// pan/zoom and per-seat tap callbacks.
class SeatingPlanView extends StatefulWidget {
  const SeatingPlanView({
    super.key,
    required this.plan,
    this.onSeatTap,
    this.onSelectedSeatsChanged,
    this.maxSelectionsByTicketType = const {},
    this.defaultMaxSelectionsPerTicketType,
    this.onMaxSelectionReached,
    this.backgroundColor = const Color(0xFFE8E8E8),
    this.unavailableColor = const Color(0xFF5B2D86),
    this.fitPadding = 16,
  });

  final SeatingPlan plan;
  final SeatingPlanSeatCallback? onSeatTap;

  /// Fired after the user toggles selection on an **available** seat (unavailable
  /// seats are not selectable). Argument is an unmodifiable copy of current ids.
  final ValueChanged<Set<String>>? onSelectedSeatsChanged;
  final Map<int, int> maxSelectionsByTicketType;
  final int? defaultMaxSelectionsPerTicketType;
  final SeatingPlanMaxSelectionCallback? onMaxSelectionReached;

  final Color backgroundColor;
  final Color unavailableColor;
  final double fitPadding;

  @override
  State<SeatingPlanView> createState() => _SeatingPlanViewState();
}

class _SeatingPlanViewState extends State<SeatingPlanView> {
  final TransformationController _transform = TransformationController();

  bool _didInitialFit = false;
  BoxConstraints? _lastConstraints;
  final Set<String> _selectedSeatIds = <String>{};
  final Map<String, int?> _selectedTicketIdBySeatKey = <String, int?>{};

  @override
  void didUpdateWidget(SeatingPlanView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.plan, widget.plan)) {
      _didInitialFit = false;
      _selectedSeatIds.clear();
      _selectedTicketIdBySeatKey.clear();
    }
  }

  /// Stable id for selection (API `id` is usually non-empty).
  String _selectionKey(Seat seat) {
    if (seat.id.isNotEmpty) return seat.id;
    return '${seat.sectionId}|${seat.sectionRowId}|${seat.seatOrder}|${seat.tableId}';
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  /// Union of everything drawn inside the plan [SizedBox] (same coords as seats).
  Rect _contentFitRect() {
    final plan = widget.plan;
    final d = plan.dimensions;
    final ox = d.x;
    final oy = d.y;
    Rect? acc;

    void mergeLocal(Rect r) {
      if (acc == null) {
        acc = r;
      } else {
        final a = acc!;
        acc = Rect.fromLTRB(
          math.min(a.left, r.left),
          math.min(a.top, r.top),
          math.max(a.right, r.right),
          math.max(a.bottom, r.bottom),
        );
      }
    }

    void mergeWorldRect(Rect world) {
      mergeLocal(Rect.fromLTRB(
        world.left - ox,
        world.top - oy,
        world.right - ox,
        world.bottom - oy,
      ));
    }

    for (final img in plan.images) {
      final iw = img.width > 0 ? img.width : _kImageZeroBaseW;
      final ih = img.height > 0 ? img.height : _kImageZeroBaseH;
      mergeWorldRect(Rect.fromLTWH(
        img.container.x,
        img.container.y,
        iw * img.scaleX,
        ih * img.scaleY,
      ));
    }

    for (final t in plan.text) {
      final fs = t.size > 0 ? t.size : 11 * t.scaleX;
      final tp = TextPainter(
        text: TextSpan(
          text: t.label,
          style: TextStyle(
            color: parseHexColor(t.color),
            fontSize: fs,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      mergeWorldRect(Rect.fromLTWH(
        t.container.x - tp.width / 2,
        t.container.y - tp.height / 2,
        tp.width,
        tp.height,
      ));
    }

    for (final table in plan.tables) {
      mergeWorldRect(_tableWorldAxisBounds(table));
    }

    for (final section in plan.sections) {
      if (section.sectionRows.isEmpty) continue;
      final row = section.sectionRows.first;
      if (row.label.isEmpty) continue;
      final pitch = section.scaleX * _kSeatPitchFactor;
      final cy = section.container.y;
      final cx = section.container.x - pitch * 0.55;
      final rr = section.scaleX * 5.2;
      mergeWorldRect(Rect.fromCircle(center: Offset(cx, cy), radius: rr));
    }

    for (final L in _computeSeatLayouts()) {
      mergeLocal(Rect.fromCircle(center: L.center, radius: L.radius));
    }

    if (acc == null || acc!.width < 1 || acc!.height < 1) {
      return Rect.fromLTWH(0, 0, d.width, d.height);
    }
    const edge = 20.0;
    return acc!.inflate(edge);
  }

  Rect _tableWorldAxisBounds(PlanTable table) {
    final hw = _kTableHalfBase * table.scaleX;
    final hh = _kTableHalfBase * table.scaleY;
    final cx = table.container.x;
    final cy = table.container.y;
    final pts = [
      _rotateDeg(Offset(-hw, -hh), table.container.angle) + Offset(cx, cy),
      _rotateDeg(Offset(hw, -hh), table.container.angle) + Offset(cx, cy),
      _rotateDeg(Offset(hw, hh), table.container.angle) + Offset(cx, cy),
      _rotateDeg(Offset(-hw, hh), table.container.angle) + Offset(cx, cy),
    ];
    var minX = pts.first.dx;
    var minY = pts.first.dy;
    var maxX = pts.first.dx;
    var maxY = pts.first.dy;
    for (final p in pts.skip(1)) {
      minX = math.min(minX, p.dx);
      minY = math.min(minY, p.dy);
      maxX = math.max(maxX, p.dx);
      maxY = math.max(maxY, p.dy);
    }
    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  List<_SeatLayout> _computeSeatLayouts() {
    final plan = widget.plan;
    final d = plan.dimensions;
    final sections = _sectionById();
    final tables = _tableById();
    final origin = Offset(d.x, d.y);
    final out = <_SeatLayout>[];
    for (final seat in plan.seats) {
      if (seat.hidden) continue;
      final tid = _seatTableLookupId(seat);
      final table = tables[tid];
      if (table != null) {
        final world = _seatWorldCenterTable(table, seat);
        out.add(_SeatLayout(
          seat: seat,
          center: world - origin,
          radius: _seatRadiusTable(table),
        ));
        continue;
      }
      final sec = sections[seat.sectionId];
      if (sec == null) continue;
      final world = _seatWorldCenter(sec, seat);
      out.add(_SeatLayout(
        seat: seat,
        center: world - origin,
        radius: _seatRadius(sec),
      ));
    }
    return out;
  }

  void fitToScreen(BoxConstraints constraints) {
    final d = widget.plan.dimensions;
    if (d.width <= 0 || d.height <= 0) return;
    final fitRect = _contentFitRect();
    final pad = widget.fitPadding;
    final vw = constraints.maxWidth;
    final vh = constraints.maxHeight;
    final innerW = vw - pad * 2;
    final innerH = vh - pad * 2;
    if (innerW <= 0 || innerH <= 0) return;
    final scale = math.min(
      innerW / fitRect.width,
      innerH / fitRect.height,
    ).clamp(0.02, 80.0);
    final tx = pad + (innerW - scale * fitRect.width) / 2 - scale * fitRect.left;
    final ty = pad + (innerH - scale * fitRect.height) / 2 - scale * fitRect.top;
    _transform.value = Matrix4.identity()
      // ignore: deprecated_member_use
      ..translate(tx, ty)
      // ignore: deprecated_member_use
      ..scale(scale);
    setState(() {});
  }

  void resetView() {
    final c = _lastConstraints;
    if (c != null &&
        c.maxWidth > 0 &&
        c.maxHeight > 0 &&
        mounted) {
      fitToScreen(c);
    } else {
      _transform.value = Matrix4.identity();
      setState(() {});
    }
  }

  Map<String, PlanSection> _sectionById() {
    return {for (final s in widget.plan.sections) s.id: s};
  }

  Map<String, PlanTable> _tableById() {
    return {for (final t in widget.plan.tables) t.id: t};
  }

  String _seatTableLookupId(Seat seat) {
    if (seat.tableId.isNotEmpty) return seat.tableId;
    return seat.sectionId;
  }

  SectionRow? _rowForSeat(PlanSection section, Seat seat) {
    for (final r in section.sectionRows) {
      if (r.id == seat.sectionRowId) return r;
    }
    return section.sectionRows.isEmpty ? null : section.sectionRows.first;
  }

  Offset _seatWorldCenter(PlanSection section, Seat seat) {
    final row = _rowForSeat(section, seat);
    final n = math.max(1, section.seatsPerRow);
    var idx = seat.seatOrder - 1;
    if (idx < 0) idx = 0;
    if (idx >= n) idx = n - 1;

    final secRev = section.seatDirectionReversed;
    final rowRev = row?.seatDirectionReversed == true;
    final reversed = secRev != rowRev;
    final visualIndex = reversed ? (n - 1 - idx) : idx;

    final pitch = section.scaleX * _kSeatPitchFactor;
    final cx = section.container.x + visualIndex * pitch;
    final cy = section.container.y;
    return Offset(cx, cy);
  }

  double _seatRadius(PlanSection section) {
    return math.max(4.5, section.scaleX * _kSeatRadiusFactor);
  }

  bool _tableClockwise(PlanTable table) {
    final s = table.seatDirection.toLowerCase();
    return !s.contains('counter');
  }

  Offset _rotateDeg(Offset v, double deg) {
    final r = deg * math.pi / 180;
    final c = math.cos(r);
    final s = math.sin(r);
    return Offset(v.dx * c - v.dy * s, v.dx * s + v.dy * c);
  }

  List<Offset> _rectPerimeterSeatLocals(double hw, double hh, int n) {
    final corners = [
      Offset(-hw, -hh),
      Offset(hw, -hh),
      Offset(hw, hh),
      Offset(-hw, hh),
    ];
    final lens = List<double>.generate(
      4,
      (i) => (corners[(i + 1) % 4] - corners[i]).distance,
    );
    final total = lens.fold<double>(0, (a, b) => a + b);
    if (total < 1e-6) return List.filled(n, Offset.zero);
    final out = <Offset>[];
    for (var i = 0; i < n; i++) {
      var dist = total * (i + 0.5) / n;
      for (var e = 0; e < 4; e++) {
        final len = lens[e];
        if (dist < len - 1e-9 || e == 3) {
          final t = (len <= 1e-9) ? 0.0 : (dist / len).clamp(0.0, 1.0);
          final p1 = corners[e];
          final p2 = corners[(e + 1) % 4];
          out.add(Offset(
            p1.dx + (p2.dx - p1.dx) * t,
            p1.dy + (p2.dy - p1.dy) * t,
          ));
          break;
        }
        dist -= len;
      }
    }
    return out;
  }

  Offset _seatWorldCenterTable(PlanTable table, Seat seat) {
    final n = math.max(1, table.numberOfSeats);
    final baseW = _kTableHalfBase * table.scaleX;
    final baseH = _kTableHalfBase * table.scaleY;
    final r = _seatRadiusTable(table);
    final out = r * _kTableSeatOutsetFactor;
    final hw = baseW + out;
    final hh = baseH + out;
    final locals = _rectPerimeterSeatLocals(hw, hh, n);
    final cw = _tableClockwise(table);
    var idx = seat.seatOrder - 1;
    if (idx < 0) idx = 0;
    if (idx >= n) idx = n - 1;
    if (!cw) idx = n - 1 - idx;
    final local = locals[idx];
    final c = Offset(table.container.x, table.container.y);
    return c + _rotateDeg(local, table.container.angle);
  }

  double _seatRadiusTable(PlanTable table) {
    return math.max(
      5.2,
      math.min(table.scaleX, table.scaleY) * 9.0,
    );
  }

  int? _primaryTicketId(Seat seat) {
    for (final id in seat.ticketTypeIds) {
      if (id != 0) return id;
    }
    return null;
  }

  bool _isUnavailable(Seat seat) {
    if (seat.hidden) return true;
    if (seat.ticketTypeIds.isEmpty) return true;
    if (seat.ticketTypeIds.length == 1 && seat.ticketTypeIds.first == 0) {
      return true;
    }
    return false;
  }

  Color _defaultAvailableFill(Map<int, PlanTicket> tickets) {
    for (final t in tickets.values) {
      if (t.id != 0) return parseHexColor(t.color);
    }
    return const Color(0xFFFF9380);
  }

  Color _seatFill(Seat seat, Map<int, PlanTicket> tickets) {
    final id = _primaryTicketId(seat);
    if (id != null && tickets.containsKey(id)) {
      return parseHexColor(tickets[id]!.color);
    }
    if (_isUnavailable(seat)) return widget.unavailableColor;
    return _defaultAvailableFill(tickets);
  }

  String _seatCenterLabel(Seat seat, {required bool selected}) {
    if (_isUnavailable(seat)) return 'X';
    if (selected) return '\u2713';
    return seat.label;
  }

  Color _seatLabelColor(Seat seat, {required bool selected}) {
    if (_isUnavailable(seat)) return Colors.white;
    if (selected) return Colors.white;
    return Colors.black87;
  }

  void _onSeatPressed(Seat seat) {
    if (_isUnavailable(seat)) return;
    final key = _selectionKey(seat);
    final ticketId = _primaryTicketId(seat);
    final maxForType = ticketId == null
        ? widget.defaultMaxSelectionsPerTicketType
        : widget.maxSelectionsByTicketType[ticketId] ??
            widget.defaultMaxSelectionsPerTicketType;
    setState(() {
      if (_selectedSeatIds.contains(key)) {
        _selectedSeatIds.remove(key);
        _selectedTicketIdBySeatKey.remove(key);
      } else {
        if (maxForType != null && maxForType > 0) {
          final sameTypeCount = _selectedTicketIdBySeatKey.values
              .where((id) => id == ticketId)
              .length;
          if (sameTypeCount >= maxForType) {
            widget.onMaxSelectionReached?.call(ticketId, maxForType);
            return;
          }
        }
        _selectedSeatIds.add(key);
        _selectedTicketIdBySeatKey[key] = ticketId;
      }
    });
    widget.onSelectedSeatsChanged?.call(Set.unmodifiable(_selectedSeatIds));
    widget.onSeatTap?.call(seat, ticketId);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.plan.dimensions;
    final tickets = widget.plan.ticketById();
    final seatLayouts = _computeSeatLayouts();

    return LayoutBuilder(
      builder: (context, constraints) {
        _lastConstraints = constraints;
        if (!_didInitialFit &&
            constraints.maxWidth > 0 &&
            constraints.maxHeight > 0) {
          _didInitialFit = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) fitToScreen(constraints);
          });
        }
        return Stack(
          children: [
            InteractiveViewer(
              transformationController: _transform,
              constrained: false,
              boundaryMargin: const EdgeInsets.all(4000),
              minScale: 0.08,
              maxScale: 6,
              child: SizedBox(
                width: d.width,
                height: d.height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: d.width,
                      height: d.height,
                      color: widget.backgroundColor,
                    ),
                    CustomPaint(
                      size: Size(d.width, d.height),
                      painter: _PlanDecorPainter(plan: widget.plan),
                    ),
                    ...seatLayouts.map((L) {
                      final left = L.center.dx - L.radius;
                      final top = L.center.dy - L.radius;
                      final size = L.radius * 2;
                      final key = _selectionKey(L.seat);
                      final selected =
                          !_isUnavailable(L.seat) && _selectedSeatIds.contains(key);
                      final interactive = !_isUnavailable(L.seat);
                      return Positioned(
                        left: left,
                        top: top,
                        width: size,
                        height: size,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: interactive ? () => _onSeatPressed(L.seat) : null,
                            child: Tooltip(
                              message: L.seat.displayLabel,
                              child: Container(
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _seatFill(L.seat, tickets),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.black26,
                                    width: 0.8,
                                  ),
                                ),
                                child: Text(
                                  _seatCenterLabel(L.seat, selected: selected),
                                  style: TextStyle(
                                    fontSize: math.min(
                                      13,
                                      L.radius * (selected ? 0.85 : 0.95),
                                    ),
                                    fontWeight: FontWeight.w600,
                                    color: _seatLabelColor(
                                      L.seat,
                                      selected: selected,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: Material(
                elevation: 3,
                borderRadius: BorderRadius.circular(10),
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 10,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Fit screen',
                        onPressed: () => fitToScreen(constraints),
                        icon: const Icon(Icons.fit_screen_outlined),
                      ),
                      const Text(
                        'Fit',
                        style: TextStyle(fontSize: 11),
                      ),
                      const Divider(height: 16),
                      IconButton(
                        tooltip: 'Reset zoom',
                        onPressed: resetView,
                        icon: const Icon(Icons.center_focus_strong_outlined),
                      ),
                      const Text(
                        'Reset',
                        style: TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SeatLayout {
  _SeatLayout({
    required this.seat,
    required this.center,
    required this.radius,
  });

  final Seat seat;
  final Offset center;
  final double radius;
}

class _PlanDecorPainter extends CustomPainter {
  _PlanDecorPainter({required this.plan});

  final SeatingPlan plan;

  void _paintImage(Canvas canvas, PlanImage img, double rw, double rh) {
    final rect = Rect.fromLTWH(img.container.x, img.container.y, rw, rh);
    final paint = Paint()..color = parseHexColor(img.color);
    final t = img.iconType.toLowerCase();

    if (t == 'triangle') {
      final path = Path()
        ..moveTo(rect.center.dx, rect.top)
        ..lineTo(rect.right, rect.bottom)
        ..lineTo(rect.left, rect.bottom)
        ..close();
      canvas.drawPath(path, paint);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.black45,
      );
    } else {
      canvas.drawRect(rect, paint);
      canvas.drawRect(
        rect.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.black54,
      );
    }

    final label = img.label;
    if (label != null && label.isNotEmpty) {
      final fs = math.max(10.0, math.min(rw, rh) * 0.14);
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: parseHexColor(img.color == '#000000' ? '#ffffff' : '#000000'),
            fontSize: fs,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: rw);
      tp.paint(
        canvas,
        Offset(
          rect.center.dx - tp.width / 2,
          rect.center.dy - tp.height / 2,
        ),
      );
    }
  }

  void _paintTable(Canvas canvas, PlanTable table) {
    final hw = _kTableHalfBase * table.scaleX;
    final hh = _kTableHalfBase * table.scaleY;
    final cx = table.container.x;
    final cy = table.container.y;
    final rad = table.container.angle * math.pi / 180;
    final fill = parseHexColor(table.color);
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: 2 * hw,
      height: 2 * hh,
    );
    final shape = table.shape.toLowerCase();
    final asRectangle = shape.contains('rect');

    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(rad);
    final fillPaint = Paint()..color = fill;
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..color = Colors.black54;

    if (asRectangle) {
      canvas.drawRect(rect, fillPaint);
      canvas.drawRect(rect.deflate(0.5), strokePaint);
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(3)),
        fillPaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect.deflate(0.5), const Radius.circular(3)),
        strokePaint,
      );
    }

    if (table.showLabel && table.name.isNotEmpty) {
      final fs = math.min(2 * hw, 2 * hh) * 0.22;
      final tp = TextPainter(
        text: TextSpan(
          text: table.name,
          style: TextStyle(
            color: Colors.white,
            fontSize: fs,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 2 * hw);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    } else {
      final cabaret =
          plan.sections.isEmpty && plan.tables.isNotEmpty && table.name.isNotEmpty;
      if (cabaret) {
        final fs = math.min(2 * hw, 2 * hh) * 0.22;
        final tp = TextPainter(
          text: TextSpan(
            text: table.name,
            style: TextStyle(
              color: Colors.black87,
              fontSize: fs,
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: 2 * hw + 40);
        tp.paint(canvas, Offset(-tp.width / 2, hh + fs * 0.2));
      }
    }
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final d = plan.dimensions;
    final dx = -d.x;
    final dy = -d.y;
    canvas.translate(dx, dy);

    for (final img in plan.images) {
      final w = img.width > 0 ? img.width : _kImageZeroBaseW;
      final h = img.height > 0 ? img.height : _kImageZeroBaseH;
      final rw = w * img.scaleX;
      final rh = h * img.scaleY;
      _paintImage(canvas, img, rw, rh);
    }

    for (final table in plan.tables) {
      _paintTable(canvas, table);
    }

    for (final t in plan.text) {
      final fs = t.size > 0 ? t.size : 11 * t.scaleX;
      final tp = TextPainter(
        text: TextSpan(
          text: t.label,
          style: TextStyle(
            color: parseHexColor(t.color),
            fontSize: fs,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final ox = t.container.x - tp.width / 2;
      final oy = t.container.y - tp.height / 2;
      tp.paint(canvas, Offset(ox, oy));
    }

    for (final section in plan.sections) {
      if (section.sectionRows.isEmpty) continue;
      final row = section.sectionRows.first;
      if (row.label.isEmpty) continue;
      final pitch = section.scaleX * _kSeatPitchFactor;
      final cy = section.container.y;
      final cx = section.container.x - pitch * 0.55;
      final r = section.scaleX * 5.2;
      final bg = Paint()..color = const Color(0xFFBDBDBD);
      canvas.drawCircle(Offset(cx, cy), r, bg);
      final lp = TextPainter(
        text: TextSpan(
          text: row.label,
          style: TextStyle(
            fontSize: r * 1.05,
            color: Colors.black87,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      lp.paint(canvas, Offset(cx - lp.width / 2, cy - lp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _PlanDecorPainter oldDelegate) {
    return !identical(oldDelegate.plan, plan);
  }
}
