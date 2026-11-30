import 'package:material_ui/material_ui.dart';

Color getExecutionTimeColor(num executionTimeMs) => switch (executionTimeMs) {
  < 200 => const Color(0xFF198754),
  < 500 => const Color(0xFF20A779),
  < 1000 => const Color(0xFFEAB308),
  < 2000 => const Color(0xFFFD7E14),
  < 5000 => const Color(0xFFDC3545),
  _ => const Color(0xFF842029),
};
