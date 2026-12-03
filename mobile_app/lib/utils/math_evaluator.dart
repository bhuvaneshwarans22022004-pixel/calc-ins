import 'dart:math' as math;

/// Recursive-descent mathematical expression evaluator supporting
/// +, -, ×, ÷, %, ^, parentheses, π, e, √, sin, cos, tan, log, ln.
class MathEvaluator {
  static double? evaluate(String rawExpression, {bool isDegrees = true}) {
    if (rawExpression.trim().isEmpty) return null;

    var expr = rawExpression
        .replaceAll(' ', '')
        .replaceAll('×', '*')
        .replaceAll('÷', '/')
        .replaceAll('−', '-')
        .replaceAll('√', 'sqrt');

    // Auto-close any unclosed parentheses for smooth live preview
    final openCount = '('.allMatches(expr).length;
    final closeCount = ')'.allMatches(expr).length;
    if (openCount > closeCount) {
      expr += ')' * (openCount - closeCount);
    }

    try {
      final parser = _Parser(expr, isDegrees: isDegrees);
      final value = parser.parseExpression();
      if (parser.pos != expr.length) return null;
      if (value.isNaN || value.isInfinite) return null;
      return value;
    } catch (_) {
      return null;
    }
  }

  static String formatNumber(double val) {
    if (val == -0.0) val = 0.0;
    if (val.abs() >= 1e12 || (val != 0 && val.abs() < 1e-7)) {
      return val.toStringAsExponential(6).replaceAll(RegExp(r'0+e'), 'e');
    }
    if (val == val.roundToDouble()) {
      return val.toInt().toString();
    }
    return val
        .toStringAsFixed(8)
        .replaceAll(RegExp(r'0*$'), '')
        .replaceAll(RegExp(r'\.$'), '');
  }
}

class _Parser {
  final String input;
  final bool isDegrees;
  int pos = 0;

  _Parser(this.input, {required this.isDegrees});

  String? get _current => pos < input.length ? input[pos] : null;

  double parseExpression() {
    var x = parseTerm();
    while (_current == '+' || _current == '-') {
      final op = input[pos++];
      final y = parseTerm();
      x = op == '+' ? x + y : x - y;
    }
    return x;
  }

  double parseTerm() {
    var x = parsePower();
    while (_current == '*' || _current == '/') {
      final op = input[pos++];
      final y = parsePower();
      if (op == '*') {
        x *= y;
      } else {
        if (y == 0) throw Exception('Division by zero');
        x /= y;
      }
    }
    return x;
  }

  double parsePower() {
    var x = parseUnary();
    if (_current == '^') {
      pos++;
      final y = parsePower(); // right-associative
      x = math.pow(x, y).toDouble();
    }
    return x;
  }

  double parseUnary() {
    if (_current == '+') {
      pos++;
      return parseUnary();
    }
    if (_current == '-') {
      pos++;
      return -parseUnary();
    }
    return parsePostfix();
  }

  double parsePostfix() {
    var x = parsePrimary();
    while (_current == '%') {
      pos++;
      x = x / 100.0;
    }
    return x;
  }

  double parsePrimary() {
    if (_current == '(') {
      pos++;
      final x = parseExpression();
      if (_current == ')') {
        pos++;
      } else {
        throw Exception('Missing closing parenthesis');
      }
      return x;
    }

    if (_current == 'π') {
      pos++;
      return math.pi;
    }

    // Check function / constant identifiers
    if (_current != null && RegExp(r'[a-zA-Z]').hasMatch(_current!)) {
      final start = pos;
      while (_current != null && RegExp(r'[a-zA-Z]').hasMatch(_current!)) {
        pos++;
      }
      final name = input.substring(start, pos).toLowerCase();
      if (name == 'e') return math.e;
      if (name == 'pi') return math.pi;

      final arg = parsePrimary();
      switch (name) {
        case 'sin':
          return math.sin(isDegrees ? arg * math.pi / 180.0 : arg);
        case 'cos':
          return math.cos(isDegrees ? arg * math.pi / 180.0 : arg);
        case 'tan':
          return math.tan(isDegrees ? arg * math.pi / 180.0 : arg);
        case 'log':
          if (arg <= 0) throw Exception('Invalid log domain');
          return math.log(arg) / math.ln10;
        case 'ln':
          if (arg <= 0) throw Exception('Invalid ln domain');
          return math.log(arg);
        case 'sqrt':
          if (arg < 0) throw Exception('Invalid sqrt domain');
          return math.sqrt(arg);
        default:
          throw Exception('Unknown function: $name');
      }
    }

    // Parse numeric literal
    final start = pos;
    while (_current != null &&
        (RegExp(r'[0-9.]').hasMatch(_current!))) {
      pos++;
    }
    if (start == pos) {
      throw Exception('Expected number at $pos');
    }
    return double.parse(input.substring(start, pos));
  }
}
