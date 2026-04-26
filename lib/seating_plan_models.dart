import 'dart:ui';

/// Parsed seating plan API payload (`plan` is nested under venue / response root).
class SeatingPlanDocument {
  SeatingPlanDocument({
    required this.id,
    required this.name,
    required this.plan,
    this.ticketTypeIds = const [],
  });

  final int id;
  final String name;
  final SeatingPlan plan;
  final List<int> ticketTypeIds;

  /// Parses either:
  /// - direct plan document (`{ id, name, plan, ... }`)
  /// - wrapped API payloads (e.g. `{ data: {...} }`, `{ result: {...} }`, etc.)
  /// Throws [FormatException] when no object containing `plan` can be found.
  factory SeatingPlanDocument.fromApiResponse(Object? response) {
    final root = _asMap(response);
    if (root == null) {
      throw const FormatException('API response is not a JSON object');
    }
    final doc = _extractDocumentMap(root);
    if (doc == null) {
      throw const FormatException(
        'Could not find a seating-plan document in API response',
      );
    }
    return SeatingPlanDocument.fromJson(doc);
  }

  factory SeatingPlanDocument.fromJson(Map<String, dynamic> json) {
    return SeatingPlanDocument(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      plan: SeatingPlan.fromJson(
        json['plan'] as Map<String, dynamic>? ?? const {},
      ),
      ticketTypeIds: (json['ticketTypeIds'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
    );
  }

  static Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return value.cast<String, dynamic>();
    return null;
  }

  static Map<String, dynamic>? _extractDocumentMap(Map<String, dynamic> root) {
    if (root['plan'] is Map) return root;
    for (final key in const ['data', 'result', 'payload', 'response']) {
      final nested = _asMap(root[key]);
      if (nested == null) continue;
      if (nested['plan'] is Map) return nested;
      final deep = _extractDocumentMap(nested);
      if (deep != null) return deep;
    }
    return null;
  }
}

class SeatingPlan {
  SeatingPlan({
    required this.dimensions,
    required this.sections,
    required this.tables,
    required this.images,
    required this.text,
    required this.seats,
    required this.tickets,
    this.isBlockingEnabled = false,
    this.numberOfSeatsToBlock = 0,
  });

  final PlanDimensions dimensions;
  final List<PlanSection> sections;
  final List<PlanTable> tables;
  final List<PlanImage> images;
  final List<PlanText> text;
  final List<Seat> seats;
  final List<PlanTicket> tickets;
  final bool isBlockingEnabled;
  final int numberOfSeatsToBlock;

  factory SeatingPlan.fromJson(Map<String, dynamic> json) {
    return SeatingPlan(
      dimensions: PlanDimensions.fromJson(
        json['dimensions'] as Map<String, dynamic>? ?? const {},
      ),
      sections: (json['sections'] as List<dynamic>?)
              ?.map((e) => PlanSection.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      tables: (json['tables'] as List<dynamic>?)
              ?.map((e) => PlanTable.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      images: (json['images'] as List<dynamic>?)
              ?.map((e) => PlanImage.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      text: (json['text'] as List<dynamic>?)
              ?.map((e) => PlanText.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      seats: (json['seats'] as List<dynamic>?)
              ?.map((e) => Seat.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      tickets: (json['tickets'] as List<dynamic>?)
              ?.map((e) => PlanTicket.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      isBlockingEnabled: json['isBlockingEnabled'] as bool? ?? false,
      numberOfSeatsToBlock:
          (json['numberOfSeatsToBlock'] as num?)?.toInt() ?? 0,
    );
  }

  Map<int, PlanTicket> ticketById() {
    return {for (final t in tickets) t.id: t};
  }
}

/// Floor table (e.g. cabaret / dinner layout). [container] is center + rotation.
class PlanTable {
  PlanTable({
    required this.id,
    required this.container,
    required this.name,
    required this.showLabel,
    required this.shape,
    required this.color,
    required this.numberOfSeats,
    required this.numberOfEdgeSeats,
    required this.seatsStartWith,
    required this.seatDirection,
    required this.ticketTypeIds,
    required this.scaleX,
    required this.scaleY,
  });

  final String id;
  final PlanContainer container;
  final String name;
  final bool showLabel;
  final String shape;
  final String color;
  final int numberOfSeats;
  final int numberOfEdgeSeats;
  final String seatsStartWith;
  final String seatDirection;
  final List<int> ticketTypeIds;
  final double scaleX;
  final double scaleY;

  factory PlanTable.fromJson(Map<String, dynamic> json) {
    return PlanTable(
      id: json['id'] as String? ?? '',
      container: PlanContainer.fromJson(
        json['container'] as Map<String, dynamic>? ?? const {},
      ),
      name: json['name'] as String? ?? '',
      showLabel: json['showLabel'] as bool? ?? false,
      shape: json['shape'] as String? ?? 'Rectangle',
      color: json['color'] as String? ?? '#E15C32',
      numberOfSeats: (json['numberOfSeats'] as num?)?.toInt() ?? 8,
      numberOfEdgeSeats: (json['numberOfEdgeSeats'] as num?)?.toInt() ?? 0,
      seatsStartWith: json['seatsStartWith'] as String? ?? '1',
      seatDirection: json['seatDirection'] as String? ?? 'Clockwise',
      ticketTypeIds: (json['ticketTypeIds'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
      scaleX: (json['scaleX'] as num?)?.toDouble() ?? 1,
      scaleY: (json['scaleY'] as num?)?.toDouble() ?? 1,
    );
  }
}

class PlanDimensions {
  PlanDimensions({
    required this.width,
    required this.height,
    required this.x,
    required this.y,
  });

  final double width;
  final double height;
  final double x;
  final double y;

  factory PlanDimensions.fromJson(Map<String, dynamic> json) {
    return PlanDimensions(
      width: (json['width'] as num?)?.toDouble() ?? 0,
      height: (json['height'] as num?)?.toDouble() ?? 0,
      x: (json['x'] as num?)?.toDouble() ?? 0,
      y: (json['y'] as num?)?.toDouble() ?? 0,
    );
  }
}

class PlanContainer {
  PlanContainer({
    required this.x,
    required this.y,
    required this.angle,
  });

  final double x;
  final double y;
  final double angle;

  factory PlanContainer.fromJson(Map<String, dynamic> json) {
    return PlanContainer(
      x: (json['x'] as num?)?.toDouble() ?? 0,
      y: (json['y'] as num?)?.toDouble() ?? 0,
      angle: (json['angle'] as num?)?.toDouble() ?? 0,
    );
  }
}

class SectionRow {
  SectionRow({
    required this.id,
    required this.sectionId,
    required this.label,
    required this.showLabel,
    required this.seatsStartWith,
    required this.seatDirectionReversed,
    required this.ticketTypeIds,
  });

  final String id;
  final String sectionId;
  final String label;
  final bool showLabel;
  final String seatsStartWith;
  final bool seatDirectionReversed;
  final List<int> ticketTypeIds;

  factory SectionRow.fromJson(Map<String, dynamic> json) {
    return SectionRow(
      id: json['id'] as String? ?? '',
      sectionId: json['sectionId'] as String? ?? '',
      label: json['label'] as String? ?? '',
      showLabel: json['showLabel'] as bool? ?? false,
      seatsStartWith: json['seatsStartWith'] as String? ?? '1',
      seatDirectionReversed: json['seatDirectionReversed'] as bool? ?? false,
      ticketTypeIds: (json['ticketTypeIds'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
    );
  }
}

class PlanSection {
  PlanSection({
    required this.id,
    required this.container,
    required this.name,
    required this.showLabel,
    required this.numberOfRows,
    required this.rowLabelsStartWith,
    required this.rowLabelsSwitched,
    required this.rowDirectionReversed,
    required this.seatsPerRow,
    required this.seatsStartWith,
    required this.seatDirectionReversed,
    required this.ticketTypeIds,
    required this.skew,
    required this.curve,
    required this.sectionRows,
    required this.scaleX,
    required this.scaleY,
  });

  final String id;
  final PlanContainer container;
  final String name;
  final bool showLabel;
  final int numberOfRows;
  final String rowLabelsStartWith;
  final bool rowLabelsSwitched;
  final bool rowDirectionReversed;
  final int seatsPerRow;
  final String seatsStartWith;
  final bool seatDirectionReversed;
  final List<int> ticketTypeIds;
  final double skew;
  final double curve;
  final List<SectionRow> sectionRows;
  final double scaleX;
  final double scaleY;

  factory PlanSection.fromJson(Map<String, dynamic> json) {
    return PlanSection(
      id: json['id'] as String? ?? '',
      container: PlanContainer.fromJson(
        json['container'] as Map<String, dynamic>? ?? const {},
      ),
      name: json['name'] as String? ?? '',
      showLabel: json['showLabel'] as bool? ?? false,
      numberOfRows: (json['numberOfRows'] as num?)?.toInt() ?? 1,
      rowLabelsStartWith: json['rowLabelsStartWith'] as String? ?? 'A',
      rowLabelsSwitched: json['rowLabelsSwitched'] as bool? ?? false,
      rowDirectionReversed: json['rowDirectionReversed'] as bool? ?? false,
      seatsPerRow: (json['seatsPerRow'] as num?)?.toInt() ?? 0,
      seatsStartWith: json['seatsStartWith'] as String? ?? '1',
      seatDirectionReversed: json['seatDirectionReversed'] as bool? ?? false,
      ticketTypeIds: (json['ticketTypeIds'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
      skew: (json['skew'] as num?)?.toDouble() ?? 0,
      curve: (json['curve'] as num?)?.toDouble() ?? 0,
      sectionRows: (json['sectionRows'] as List<dynamic>?)
              ?.map((e) => SectionRow.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      scaleX: (json['scaleX'] as num?)?.toDouble() ?? 1,
      scaleY: (json['scaleY'] as num?)?.toDouble() ?? 1,
    );
  }
}

class PlanImage {
  PlanImage({
    required this.id,
    required this.container,
    required this.height,
    required this.width,
    required this.iconType,
    required this.color,
    required this.scaleX,
    required this.scaleY,
    this.label,
  });

  final String id;
  final PlanContainer container;
  final double height;
  final double width;
  final String iconType;
  final String color;
  final double scaleX;
  final double scaleY;
  final String? label;

  factory PlanImage.fromJson(Map<String, dynamic> json) {
    return PlanImage(
      id: json['id'] as String? ?? '',
      container: PlanContainer.fromJson(
        json['container'] as Map<String, dynamic>? ?? const {},
      ),
      height: (json['height'] as num?)?.toDouble() ?? 0,
      width: (json['width'] as num?)?.toDouble() ?? 0,
      iconType: json['iconType'] as String? ?? 'rectangle',
      color: json['color'] as String? ?? '#ffffff',
      scaleX: (json['scaleX'] as num?)?.toDouble() ?? 1,
      scaleY: (json['scaleY'] as num?)?.toDouble() ?? 1,
      label: json['label'] as String?,
    );
  }
}

class PlanText {
  PlanText({
    required this.id,
    required this.container,
    required this.label,
    required this.size,
    required this.color,
    required this.scaleX,
    required this.scaleY,
  });

  final String id;
  final PlanContainer container;
  final String label;
  final double size;
  final String color;
  final double scaleX;
  final double scaleY;

  factory PlanText.fromJson(Map<String, dynamic> json) {
    return PlanText(
      id: json['id'] as String? ?? '',
      container: PlanContainer.fromJson(
        json['container'] as Map<String, dynamic>? ?? const {},
      ),
      label: json['label'] as String? ?? '',
      size: (json['size'] as num?)?.toDouble() ?? 0,
      color: json['color'] as String? ?? '#000000',
      scaleX: (json['scaleX'] as num?)?.toDouble() ?? 1,
      scaleY: (json['scaleY'] as num?)?.toDouble() ?? 1,
    );
  }
}

class PlanTicket {
  PlanTicket({
    required this.id,
    required this.name,
    required this.price,
    required this.capacity,
    required this.color,
  });

  final int id;
  final String name;
  final double price;
  final int capacity;
  final String color;

  factory PlanTicket.fromJson(Map<String, dynamic> json) {
    return PlanTicket(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      price: (json['price'] as num?)?.toDouble() ?? 0,
      capacity: (json['capacity'] as num?)?.toInt() ?? 0,
      color: json['color'] as String? ?? '#cccccc',
    );
  }
}

class Seat {
  Seat({
    required this.id,
    required this.sectionId,
    required this.sectionRowId,
    required this.tableId,
    required this.displayLabel,
    required this.label,
    required this.hidden,
    required this.ticketTypeIds,
    required this.seatOrder,
  });

  final String id;
  final String sectionId;
  final String sectionRowId;
  /// Present for table-style plans; may duplicate [sectionId].
  final String tableId;
  final String displayLabel;
  final String label;
  final bool hidden;
  final List<int> ticketTypeIds;
  final int seatOrder;

  factory Seat.fromJson(Map<String, dynamic> json) {
    return Seat(
      id: json['id'] as String? ?? '',
      sectionId: json['sectionId'] as String? ?? '',
      sectionRowId: json['sectionRowId'] as String? ?? '',
      tableId: json['tableId'] as String? ?? '',
      displayLabel: json['displayLabel'] as String? ?? '',
      label: json['label'] as String? ?? '',
      hidden: json['hidden'] as bool? ?? false,
      ticketTypeIds: (json['ticketTypeIds'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
      seatOrder: (json['seatOrder'] as num?)?.toInt() ?? 0,
    );
  }
}

Color parseHexColor(String input, {Color fallback = const Color(0xFFCCCCCC)}) {
  var s = input.trim();
  if (s.isEmpty) return fallback;
  if (s.startsWith('#')) s = s.substring(1);
  if (s.length == 6) s = 'FF$s';
  if (s.length != 8) return fallback;
  final v = int.tryParse(s, radix: 16);
  if (v == null) return fallback;
  return Color(v);
}
