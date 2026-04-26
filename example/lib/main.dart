import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:konva/konva.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const KonvaPackageExampleApp());
}

class KonvaPackageExampleApp extends StatelessWidget {
  const KonvaPackageExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Konva Package Example',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: const SeatingPlanScreen(),
    );
  }
}

class SeatingPlanScreen extends StatefulWidget {
  const SeatingPlanScreen({super.key});

  @override
  State<SeatingPlanScreen> createState() => _SeatingPlanScreenState();
}

class _SeatingPlanScreenState extends State<SeatingPlanScreen> {
  SeatingPlanDocument? _document;
  Object? _loadError;
  String _lastTap = 'Tap a seat';
  static const int _defaultMaxPerTicketType = 6;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final raw = await rootBundle.loadString(
        'packages/konva/assets/seating_plan.json',
      );
      final map = jsonDecode(raw) as Map<String, dynamic>;
      setState(() {
        _document = SeatingPlanDocument.fromApiResponse(map);
        _loadError = null;
      });
    } catch (e, st) {
      debugPrint('$e\n$st');
      setState(() {
        _document = null;
        _loadError = e;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = _document;
    return Scaffold(
      appBar: AppBar(
        title: Text(doc?.name ?? 'Seating plan'),
        actions: [
          IconButton(
            tooltip: 'Reload JSON',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(
                _lastTap,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ),
          Expanded(
            child: doc == null
                ? Center(
                    child: _loadError != null
                        ? Text('Failed to load plan: $_loadError')
                        : const CircularProgressIndicator(),
                  )
                : SeatingPlanView(
                    plan: doc.plan,
                    defaultMaxSelectionsPerTicketType: _defaultMaxPerTicketType,
                    onMaxSelectionReached: (ticketTypeId, maxAllowed) {
                      final name = _ticketTypeName(doc, ticketTypeId);
                      setState(() {
                        _lastTap =
                            'You have selected the maximum tickets allowed for '
                            '"$name" ($maxAllowed)';
                      });
                    },
                    onSeatTap: (seat, ticketTypeId) {
                      setState(() {
                        _lastTap =
                            '${seat.displayLabel} - ticketTypeId: $ticketTypeId';
                      });
                    },
                  ),
          ),
        ],
      ),
    );
  }

  String _ticketTypeName(SeatingPlanDocument doc, int? ticketTypeId) {
    if (ticketTypeId == null) return 'this ticket type';
    for (final t in doc.plan.tickets) {
      if (t.id == ticketTypeId && t.name.isNotEmpty) return t.name;
    }
    return 'ticketTypeId $ticketTypeId';
  }
}
