import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../utils/math_evaluator.dart';
import '../widgets/unit_converter_view.dart';
import 'auth_screen.dart';
import 'conversations_screen.dart';

enum _CalcMode { standard, scientific, converter }

class _HistoryEntry {
  final String expression;
  final String result;

  _HistoryEntry({required this.expression, required this.result});
}

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  _CalcMode _mode = _CalcMode.standard;
  String _expression = '';
  String _display = '0';
  String _livePreview = '';
  bool _justEvaluated = false;
  bool _isDegrees = true;
  double _memory = 0;
  final List<_HistoryEntry> _history = [];

  void _haptic() => HapticFeedback.lightImpact();

  void _updateLivePreview() {
    if (_expression.isEmpty) {
      _livePreview = '';
      return;
    }
    final cleanExpr = _expression.replaceAll(' ', '');
    if (cleanExpr == '0+0') {
      _livePreview = '= 0';
      return;
    }
    final val = MathEvaluator.evaluate(_expression, isDegrees: _isDegrees);
    if (val != null) {
      _livePreview = '= ${MathEvaluator.formatNumber(val)}';
    } else {
      _livePreview = '';
    }
  }

  void _onDigitPressed(String digit) {
    _haptic();
    setState(() {
      if (_justEvaluated) {
        _expression = digit;
        _display = digit;
        _justEvaluated = false;
      } else {
        _expression += digit;
        _display = _expression;
      }
      _updateLivePreview();
    });
  }

  void _onOperatorPressed(String op) {
    _haptic();
    setState(() {
      _justEvaluated = false;
      if (_expression.isEmpty) {
        _expression = '0$op';
      } else {
        final last = _expression[_expression.length - 1];
        if ('+-×÷^'.contains(last)) {
          _expression = _expression.substring(0, _expression.length - 1) + op;
        } else {
          _expression += op;
        }
      }
      _display = _expression;
      _updateLivePreview();
    });
  }

  void _onTokenPressed(String token) {
    _haptic();
    setState(() {
      if (_justEvaluated) {
        _expression = token;
        _justEvaluated = false;
      } else {
        _expression += token;
      }
      _display = _expression;
      _updateLivePreview();
    });
  }

  void _onDecimal() {
    _haptic();
    setState(() {
      if (_justEvaluated) {
        _expression = '0.';
        _justEvaluated = false;
      } else {
        // Check last number segment for an existing decimal
        final parts = _expression.split(RegExp(r'[+\-×÷^()]'));
        final lastPart = parts.isNotEmpty ? parts.last : '';
        if (!lastPart.contains('.')) {
          _expression += lastPart.isEmpty ? '0.' : '.';
        }
      }
      _display = _expression;
      _updateLivePreview();
    });
  }

  void _onToggleSign() {
    _haptic();
    setState(() {
      if (_expression.isEmpty) return;
      if (_expression.startsWith('-')) {
        _expression = _expression.substring(1);
      } else {
        _expression = '-$_expression';
      }
      _display = _expression.isEmpty ? '0' : _expression;
      _updateLivePreview();
    });
  }

  void _onBackspace() {
    _haptic();
    setState(() {
      _justEvaluated = false;
      if (_expression.isNotEmpty) {
        _expression = _expression.substring(0, _expression.length - 1);
      }
      _display = _expression.isEmpty ? '0' : _expression;
      _updateLivePreview();
    });
  }

  void _onClear() {
    _haptic();
    setState(() {
      _expression = '';
      _display = '0';
      _livePreview = '';
      _justEvaluated = false;
    });
  }

  void _onMemoryAction(String action) {
    _haptic();
    final currentVal = MathEvaluator.evaluate(
          _expression.isEmpty ? _display : _expression,
          isDegrees: _isDegrees,
        ) ??
        0;
    setState(() {
      switch (action) {
        case 'MC':
          _memory = 0;
          break;
        case 'MR':
          final memStr = MathEvaluator.formatNumber(_memory);
          _expression = _justEvaluated ? memStr : '$_expression$memStr';
          _display = _expression;
          _justEvaluated = false;
          _updateLivePreview();
          break;
        case 'M+':
          _memory += currentVal;
          break;
        case 'M-':
          _memory -= currentVal;
          break;
      }
    });
  }

  void _onEqualsPressed() {
    _haptic();
    // Secret trigger: user entered "0+0" followed by "="
    final cleanExpr = _expression.replaceAll(' ', '').trim();
    if (cleanExpr == '0+0') {
      _onClear();
      _unlockSecretVault();
      return;
    }

    if (_expression.isEmpty) return;

    final result = MathEvaluator.evaluate(_expression, isDegrees: _isDegrees);
    setState(() {
      if (result == null) {
        _display = 'Error';
        _livePreview = '';
        _justEvaluated = true;
      } else {
        final formatted = MathEvaluator.formatNumber(result);
        _history.insert(
          0,
          _HistoryEntry(expression: _expression, result: formatted),
        );
        if (_history.length > 50) _history.removeLast();
        _display = formatted;
        _expression = formatted;
        _livePreview = '';
        _justEvaluated = true;
      }
    });
  }

  void _unlockSecretVault() {
    final auth = context.read<AuthService>();
    if (auth.isAuthenticated) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ConversationsScreen()),
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const AuthScreen()),
      );
    }
  }

  void _showHistorySheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF111827),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
              child: Row(
                children: [
                  const Icon(Icons.history, color: Color(0xFFF59E0B)),
                  const SizedBox(width: 8),
                  const Text(
                    'Calculation History',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  if (_history.isNotEmpty)
                    TextButton(
                      onPressed: () {
                        setState(() => _history.clear());
                        Navigator.pop(ctx);
                      },
                      child: const Text('Clear', style: TextStyle(color: Colors.redAccent)),
                    ),
                ],
              ),
            ),
            const Divider(color: Colors.white12, height: 1),
            Expanded(
              child: _history.isEmpty
                  ? Center(
                      child: Text(
                        'No calculations yet',
                        style: TextStyle(color: Colors.grey[500]),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: _history.length,
                      separatorBuilder: (_, __) => const Divider(color: Colors.white10),
                      itemBuilder: (_, idx) {
                        final item = _history[idx];
                        return ListTile(
                          title: Text(
                            item.expression,
                            textAlign: TextAlign.right,
                            style: TextStyle(color: Colors.grey[400], fontSize: 15),
                          ),
                          subtitle: Text(
                            '= ${item.result}',
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          onTap: () {
                            setState(() {
                              _expression = item.result;
                              _display = item.result;
                              _livePreview = '';
                              _justEvaluated = true;
                            });
                            Navigator.pop(ctx);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeTab(String title, _CalcMode mode) {
    final active = _mode == mode;
    return GestureDetector(
      onTap: () {
        _haptic();
        setState(() => _mode = mode);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFF59E0B) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          title,
          style: TextStyle(
            color: active ? Colors.black : Colors.white70,
            fontWeight: active ? FontWeight.bold : FontWeight.w500,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _buildButton(
    String label, {
    Color? bgColor,
    Color? textColor,
    double? fontSize,
    bool isWide = false,
    double height = 66,
    IconData? icon,
    required VoidCallback onTap,
  }) {
    final buttonColor = bgColor ?? const Color(0xFF1E293B);
    final textClr = textColor ?? Colors.white;

    return Expanded(
      flex: isWide ? 2 : 1,
      child: Padding(
        padding: const EdgeInsets.all(5.0),
        child: SizedBox(
          height: height,
          child: Material(
            color: buttonColor,
            borderRadius: BorderRadius.circular(22),
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              splashColor: Colors.white24,
              onTap: onTap,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
                ),
                alignment: Alignment.center,
                child: icon != null
                    ? Icon(icon, color: textClr, size: 24)
                    : Text(
                        label,
                        style: TextStyle(
                          fontSize: fontSize ?? 24,
                          fontWeight: FontWeight.w500,
                          color: textClr,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScientificButton(String label, VoidCallback onTap) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4.0),
        child: SizedBox(
          height: 44,
          child: Material(
            color: const Color(0xFF111827),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white10),
                ),
                alignment: Alignment.center,
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFF93C5FD),
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCalculatorBody() {
    final isScientific = _mode == _CalcMode.scientific;
    final buttonHeight = isScientific ? 56.0 : 68.0;

    return Column(
      children: [
        // Display Panel
        Expanded(
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0B0F19), Color(0xFF111827)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Top indicators row (Memory + DEG/RAD)
                Row(
                  children: [
                    if (_memory != 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'M: ${MathEvaluator.formatNumber(_memory)}',
                          style: const TextStyle(
                            color: Color(0xFFF59E0B),
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    const Spacer(),
                    if (isScientific)
                      GestureDetector(
                        onTap: () {
                          _haptic();
                          setState(() {
                            _isDegrees = !_isDegrees;
                            _updateLivePreview();
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white10,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _isDegrees ? 'DEG' : 'RAD',
                            style: const TextStyle(
                              color: Color(0xFF93C5FD),
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const Spacer(),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: Text(
                    _display,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: _display.length > 10 ? 38 : 54,
                      fontWeight: FontWeight.w300,
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 28,
                  child: Text(
                    _livePreview,
                    style: TextStyle(
                      color: Colors.grey[400],
                      fontSize: 22,
                      fontWeight: FontWeight.w400,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),

        // Memory Row
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: ['MC', 'MR', 'M+', 'M-'].map((m) {
              return TextButton(
                onPressed: () => _onMemoryAction(m),
                style: TextButton.styleFrom(
                  minimumSize: const Size(52, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                ),
                child: Text(
                  m,
                  style: TextStyle(
                    color: (m == 'MC' || m == 'MR') && _memory == 0
                        ? Colors.white30
                        : const Color(0xFFF59E0B),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              );
            }).toList(),
          ),
        ),

        // Scientific Keys (visible in Scientific mode)
        if (isScientific)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              children: [
                Row(
                  children: [
                    _buildScientificButton('sin', () => _onTokenPressed('sin(')),
                    _buildScientificButton('cos', () => _onTokenPressed('cos(')),
                    _buildScientificButton('tan', () => _onTokenPressed('tan(')),
                    _buildScientificButton('log', () => _onTokenPressed('log(')),
                    _buildScientificButton('ln', () => _onTokenPressed('ln(')),
                  ],
                ),
                Row(
                  children: [
                    _buildScientificButton('√', () => _onTokenPressed('√(')),
                    _buildScientificButton('x²', () => _onTokenPressed('^2')),
                    _buildScientificButton('xʸ', () => _onOperatorPressed('^')),
                    _buildScientificButton('(', () => _onTokenPressed('(')),
                    _buildScientificButton(')', () => _onTokenPressed(')')),
                  ],
                ),
              ],
            ),
          ),

        // Main Keypad
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 2, 10, 10),
          child: Column(
            children: [
              Row(
                children: [
                  _buildButton(
                    'AC',
                    bgColor: const Color(0xFF334155),
                    textColor: const Color(0xFFFCA5A5),
                    height: buttonHeight,
                    onTap: _onClear,
                  ),
                  _buildButton(
                    '⌫',
                    icon: Icons.backspace_outlined,
                    bgColor: const Color(0xFF334155),
                    textColor: Colors.white,
                    height: buttonHeight,
                    onTap: _onBackspace,
                  ),
                  _buildButton(
                    '%',
                    bgColor: const Color(0xFF334155),
                    textColor: const Color(0xFFF59E0B),
                    height: buttonHeight,
                    onTap: () => _onTokenPressed('%'),
                  ),
                  _buildButton(
                    '÷',
                    bgColor: const Color(0xFFF59E0B),
                    textColor: Colors.black,
                    fontSize: 28,
                    height: buttonHeight,
                    onTap: () => _onOperatorPressed('÷'),
                  ),
                ],
              ),
              Row(
                children: [
                  _buildButton('7', height: buttonHeight, onTap: () => _onDigitPressed('7')),
                  _buildButton('8', height: buttonHeight, onTap: () => _onDigitPressed('8')),
                  _buildButton('9', height: buttonHeight, onTap: () => _onDigitPressed('9')),
                  _buildButton(
                    '×',
                    bgColor: const Color(0xFFF59E0B),
                    textColor: Colors.black,
                    fontSize: 28,
                    height: buttonHeight,
                    onTap: () => _onOperatorPressed('×'),
                  ),
                ],
              ),
              Row(
                children: [
                  _buildButton('4', height: buttonHeight, onTap: () => _onDigitPressed('4')),
                  _buildButton('5', height: buttonHeight, onTap: () => _onDigitPressed('5')),
                  _buildButton('6', height: buttonHeight, onTap: () => _onDigitPressed('6')),
                  _buildButton(
                    '-',
                    bgColor: const Color(0xFFF59E0B),
                    textColor: Colors.black,
                    fontSize: 30,
                    height: buttonHeight,
                    onTap: () => _onOperatorPressed('-'),
                  ),
                ],
              ),
              Row(
                children: [
                  _buildButton('1', height: buttonHeight, onTap: () => _onDigitPressed('1')),
                  _buildButton('2', height: buttonHeight, onTap: () => _onDigitPressed('2')),
                  _buildButton('3', height: buttonHeight, onTap: () => _onDigitPressed('3')),
                  _buildButton(
                    '+',
                    bgColor: const Color(0xFFF59E0B),
                    textColor: Colors.black,
                    fontSize: 28,
                    height: buttonHeight,
                    onTap: () => _onOperatorPressed('+'),
                  ),
                ],
              ),
              Row(
                children: [
                  if (isScientific)
                    _buildButton(
                      'π',
                      bgColor: const Color(0xFF1E293B),
                      textColor: const Color(0xFF93C5FD),
                      height: buttonHeight,
                      onTap: () => _onTokenPressed('π'),
                    )
                  else
                    _buildButton(
                      '±',
                      bgColor: const Color(0xFF1E293B),
                      height: buttonHeight,
                      onTap: _onToggleSign,
                    ),
                  _buildButton('0', height: buttonHeight, onTap: () => _onDigitPressed('0')),
                  _buildButton('.', height: buttonHeight, onTap: _onDecimal),
                  _buildButton(
                    '=',
                    bgColor: const Color(0xFF10B981),
                    textColor: Colors.black,
                    fontSize: 28,
                    height: buttonHeight,
                    onTap: _onEqualsPressed,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF050811),
      body: SafeArea(
        child: Column(
          children: [
            // Top Mode Bar + History Button
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildModeTab('Standard', _CalcMode.standard),
                        _buildModeTab('Scientific', _CalcMode.scientific),
                        _buildModeTab('Converter', _CalcMode.converter),
                      ],
                    ),
                  ),
                  const Spacer(),
                  if (_mode != _CalcMode.converter)
                    IconButton(
                      icon: const Icon(Icons.history, color: Colors.white70),
                      tooltip: 'History',
                      onPressed: _showHistorySheet,
                    ),
                ],
              ),
            ),

            Expanded(
              child: _mode == _CalcMode.converter
                  ? const UnitConverterView()
                  : _buildCalculatorBody(),
            ),
          ],
        ),
      ),
    );
  }
}
