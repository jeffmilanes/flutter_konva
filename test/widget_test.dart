// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:konva/seating_plan_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('parses table-style plan (Ulladulla-style)', () {
    final doc = SeatingPlanDocument.fromJson({
      'id': 1,
      'name': 'Table venue',
      'plan': {
        'dimensions': {
          'width': 200,
          'height': 200,
          'x': 0,
          'y': 0,
        },
        'sections': <dynamic>[],
        'tables': [
          {
            'id': 't1',
            'seatingPlanId': 1,
            'container': {'x': 100, 'y': 100, 'angle': 0},
            'name': 'T1',
            'showLabel': false,
            'shape': 'Rectangle',
            'color': '#E15C32',
            'numberOfSeats': 8,
            'numberOfEdgeSeats': 3,
            'seatsStartWith': '1',
            'seatDirection': 'Clockwise',
            'ticketTypeIds': [1262072],
            'scaleX': 1,
            'scaleY': 1,
          },
        ],
        'images': <dynamic>[],
        'text': <dynamic>[],
        'seats': [
          {
            'id': 's1',
            'sectionId': 't1',
            'tableId': 't1',
            'sectionRowId': '',
            'displayLabel': 'T1, Seat 1',
            'label': '1',
            'hidden': false,
            'ticketTypeIds': [1262072],
            'seatOrder': 1,
          },
        ],
        'tickets': [
          {
            'id': 1262072,
            'seatingPlanId': 0,
            'name': 'Single Reserved Seat',
            'price': 45,
            'capacity': 0,
            'color': '#ff9380',
          },
        ],
        'isBlockingEnabled': false,
        'numberOfSeatsToBlock': 0,
      },
    });
    expect(doc.plan.tables, hasLength(1));
    expect(doc.plan.tables.first.name, 'T1');
    expect(doc.plan.seats.first.tableId, 't1');
  });

  test('parses bundled seating_plan.json', () async {
    final raw = await rootBundle.loadString('assets/seating_plan.json');
    final doc = SeatingPlanDocument.fromJson(
      jsonDecode(raw) as Map<String, dynamic>,
    );
    expect(doc.plan.seats, isNotEmpty);
    expect(doc.plan.tickets.length, greaterThanOrEqualTo(1));
  });

  test('parses wrapped API response', () {
    final doc = SeatingPlanDocument.fromApiResponse({
      'ok': true,
      'data': {
        'id': 2,
        'name': 'Wrapped venue',
        'plan': {
          'dimensions': {'width': 100, 'height': 100, 'x': 0, 'y': 0},
          'sections': <dynamic>[],
          'tables': <dynamic>[],
          'images': <dynamic>[],
          'text': <dynamic>[],
          'seats': <dynamic>[],
          'tickets': <dynamic>[],
        },
      },
    });
    expect(doc.id, 2);
    expect(doc.name, 'Wrapped venue');
    expect(doc.plan.dimensions.width, 100);
  });

  test('throws for invalid API response', () {
    expect(
      () => SeatingPlanDocument.fromApiResponse({'ok': true, 'data': {}}),
      throwsFormatException,
    );
  });
}
