import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import 'auth_screen.dart';
import 'conversations_screen.dart';

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  String _display = '0';
  String _expression = '';
  String _operator = '';
  double? _firstOperand;
  bool _shouldResetDisplay = false;

  void _onDigitPressed(String digit) {
    setState(() {
      _expression += digit;
      if (_display == '0' || _shouldResetDisplay) {
        _display = digit;
        _shouldResetDisplay = false;
      } else {
        _display += digit;
      }
    });
  }

  void _onOperatorPressed(String op) {
    setState(() {
      _expression += op;
      _firstOperand = double.tryParse(_display);
      _operator = op;
      _shouldResetDisplay = true;
    });
  }

  void _onClear() {
    setState(() {
      _display = '0';
      _expression = '';
      _operator = '';
      _firstOperand = null;
      _shouldResetDisplay = false;
    });
  }

  void _onToggleSign() {
    setState(() {
      if (_display != '0') {
        if (_display.startsWith('-')) {
          _display = _display.substring(1);
        } else {
          _display = '-$_display';
        }
      }
    });
  }

  void _onPercentage() {
    setState(() {
      final value = double.tryParse(_display);
      if (value != null) {
        _display = _formatResult(value / 100);
      }
    });
  }

  void _onDecimal() {
    setState(() {
      if (!_display.contains('.')) {
        _display += '.';
        _expression += '.';
      }
    });
  }

  void _onEqualsPressed() {
    // Secret trigger: user entered "0+0" followed by "="
    final cleanExpr = _expression.replaceAll(' ', '').trim();
    if (cleanExpr == '0+0' || (_firstOperand == 0 && _operator == '+' && _display == '0')) {
      _onClear();
      _unlockSecretVault();
      return;
    }

    // Normal calculation
    if (_firstOperand != null && _operator.isNotEmpty) {
      final secondOperand = double.tryParse(_display);
      if (secondOperand != null) {
        double result = 0;
        switch (_operator) {
          case '+':
            result = _firstOperand! + secondOperand;
            break;
          case '-':
            result = _firstOperand! - secondOperand;
            break;
          case '×':
            result = _firstOperand! * secondOperand;
            break;
          case '÷':
            if (secondOperand != 0) {
              result = _firstOperand! / secondOperand;
            } else {
              _display = 'Error';
              _firstOperand = null;
              _operator = '';
              _shouldResetDisplay = true;
              return;
            }
            break;
        }
        setState(() {
          _display = _formatResult(result);
          _firstOperand = null;
          _operator = '';
          _expression = _display;
          _shouldResetDisplay = true;
        });
      }
    }
  }

  String _formatResult(double val) {
    if (val == val.roundToDouble()) {
      return val.toInt().toString();
    }
    return val.toStringAsFixed(6).replaceAll(RegExp(r'0*$'), '').replaceAll(RegExp(r'\.$'), '');
  }

  void _unlockSecretVault() {
    final auth = context.read<AuthService>();
    if (auth.isAuthenticated) {
      // User is already logged in, enter vault
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ConversationsScreen()),
      );
    } else {
      // Not logged in: ask for ID / login credentials
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const AuthScreen()),
      );
    }
  }

  Widget _buildButton(
    String label, {
    Color? bgColor,
    Color? textColor,
    bool isWide = false,
    required VoidCallback onTap,
  }) {
    final buttonColor = bgColor ?? const Color(0xFF334155);
    final textClr = textColor ?? Colors.white;

    return Expanded(
      flex: isWide ? 2 : 1,
      child: Padding(
        padding: const EdgeInsets.all(7.0),
        child: SizedBox(
          height: 75,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: buttonColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(isWide ? 38 : 38),
              ),
              elevation: 2,
              padding: EdgeInsets.zero,
            ),
            onPressed: onTap,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w500,
                color: textClr,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            // Secret subtle hint or spacer
            const Spacer(),

            // Expression subtext
            Container(
              alignment: Alignment.bottomRight,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
              child: Text(
                _expression,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 22,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),

            // Main Display
            Container(
              alignment: Alignment.bottomRight,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: FittedBox(
                alignment: Alignment.centerRight,
                fit: BoxFit.scaleDown,
                child: Text(
                  _display,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 72,
                    fontWeight: FontWeight.w300,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 10),

            // Keypad
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      _buildButton(
                        'AC',
                        bgColor: const Color(0xFF64748B),
                        textColor: Colors.black,
                        onTap: _onClear,
                      ),
                      _buildButton(
                        '±',
                        bgColor: const Color(0xFF64748B),
                        textColor: Colors.black,
                        onTap: _onToggleSign,
                      ),
                      _buildButton(
                        '%',
                        bgColor: const Color(0xFF64748B),
                        textColor: Colors.black,
                        onTap: _onPercentage,
                      ),
                      _buildButton(
                        '÷',
                        bgColor: const Color(0xFFF59E0B),
                        textColor: Colors.white,
                        onTap: () => _onOperatorPressed('÷'),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      _buildButton('7', onTap: () => _onDigitPressed('7')),
                      _buildButton('8', onTap: () => _onDigitPressed('8')),
                      _buildButton('9', onTap: () => _onDigitPressed('9')),
                      _buildButton(
                        '×',
                        bgColor: const Color(0xFFF59E0B),
                        textColor: Colors.white,
                        onTap: () => _onOperatorPressed('×'),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      _buildButton('4', onTap: () => _onDigitPressed('4')),
                      _buildButton('5', onTap: () => _onDigitPressed('5')),
                      _buildButton('6', onTap: () => _onDigitPressed('6')),
                      _buildButton(
                        '-',
                        bgColor: const Color(0xFFF59E0B),
                        textColor: Colors.white,
                        onTap: () => _onOperatorPressed('-'),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      _buildButton('1', onTap: () => _onDigitPressed('1')),
                      _buildButton('2', onTap: () => _onDigitPressed('2')),
                      _buildButton('3', onTap: () => _onDigitPressed('3')),
                      _buildButton(
                        '+',
                        bgColor: const Color(0xFFF59E0B),
                        textColor: Colors.white,
                        onTap: () => _onOperatorPressed('+'),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      _buildButton(
                        '0',
                        isWide: true,
                        onTap: () => _onDigitPressed('0'),
                      ),
                      _buildButton('.', onTap: _onDecimal),
                      _buildButton(
                        '=',
                        bgColor: const Color(0xFFF59E0B),
                        textColor: Colors.white,
                        onTap: _onEqualsPressed,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

