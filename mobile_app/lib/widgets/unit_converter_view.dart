import 'package:flutter/material.dart';
import '../utils/math_evaluator.dart';

class UnitConverterView extends StatefulWidget {
  const UnitConverterView({super.key});

  @override
  State<UnitConverterView> createState() => _UnitConverterViewState();
}

class _UnitConverterViewState extends State<UnitConverterView> {
  String _category = 'Length';
  String _fromUnit = 'm';
  String _toUnit = 'km';
  final TextEditingController _inputController = TextEditingController(text: '100');

  static const Map<String, Map<String, double>> _linearFactors = {
    'Length': {
      'mm': 0.001,
      'cm': 0.01,
      'm': 1.0,
      'km': 1000.0,
      'in': 0.0254,
      'ft': 0.3048,
      'mi': 1609.344,
    },
    'Weight': {
      'mg': 0.001,
      'g': 1.0,
      'kg': 1000.0,
      'oz': 28.3495,
      'lb': 453.592,
    },
    'Data': {
      'B': 1.0,
      'KB': 1024.0,
      'MB': 1024.0 * 1024.0,
      'GB': 1024.0 * 1024.0 * 1024.0,
      'TB': 1024.0 * 1024.0 * 1024.0 * 1024.0,
    },
  };

  static const List<String> _tempUnits = ['°C', '°F', 'K'];
  static const List<String> _categories = ['Length', 'Weight', 'Temperature', 'Data'];

  List<String> get _currentUnits {
    if (_category == 'Temperature') return _tempUnits;
    return _linearFactors[_category]!.keys.toList();
  }

  String get _convertedResult {
    final val = double.tryParse(_inputController.text.trim());
    if (val == null) return '0';

    if (_category == 'Temperature') {
      double celsius;
      if (_fromUnit == '°C') {
        celsius = val;
      } else if (_fromUnit == '°F') {
        celsius = (val - 32.0) * 5.0 / 9.0;
      } else {
        celsius = val - 273.15;
      }

      double output;
      if (_toUnit == '°C') {
        output = celsius;
      } else if (_toUnit == '°F') {
        output = celsius * 9.0 / 5.0 + 32.0;
      } else {
        output = celsius + 273.15;
      }
      return MathEvaluator.formatNumber(output);
    }

    final factors = _linearFactors[_category]!;
    final baseValue = val * factors[_fromUnit]!;
    final output = baseValue / factors[_toUnit]!;
    return MathEvaluator.formatNumber(output);
  }

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  void _onCategoryChanged(String cat) {
    setState(() {
      _category = cat;
      final units = _currentUnits;
      _fromUnit = units.first;
      _toUnit = units.length > 1 ? units[1] : units.first;
    });
  }

  @override
  Widget build(BuildContext context) {
    final units = _currentUnits;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Category Chips
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, idx) {
                final cat = _categories[idx];
                final selected = cat == _category;
                return ChoiceChip(
                  label: Text(cat),
                  selected: selected,
                  selectedColor: const Color(0xFFF59E0B),
                  backgroundColor: const Color(0xFF1E293B),
                  labelStyle: TextStyle(
                    color: selected ? Colors.black : Colors.white70,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (_) => _onCategoryChanged(cat),
                );
              },
            ),
          ),
          const SizedBox(height: 20),

          // Input Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF111827),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('From', style: TextStyle(color: Colors.grey[400], fontSize: 13)),
                    DropdownButton<String>(
                      value: _fromUnit,
                      dropdownColor: const Color(0xFF1E293B),
                      style: const TextStyle(
                        color: Color(0xFFF59E0B),
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                      underline: const SizedBox(),
                      items: units
                          .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _fromUnit = val);
                      },
                    ),
                  ],
                ),
                TextField(
                  controller: _inputController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w400,
                  ),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    hintText: '0',
                    hintStyle: TextStyle(color: Colors.white30),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),

          // Swap Button
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: CircleAvatar(
                backgroundColor: const Color(0xFF1E293B),
                child: IconButton(
                  icon: const Icon(Icons.swap_vert, color: Color(0xFFF59E0B)),
                  onPressed: () {
                    setState(() {
                      final tmp = _fromUnit;
                      _fromUnit = _toUnit;
                      _toUnit = tmp;
                    });
                  },
                ),
              ),
            ),
          ),

          // Output Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF111827),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('To', style: TextStyle(color: Colors.grey[400], fontSize: 13)),
                    DropdownButton<String>(
                      value: _toUnit,
                      dropdownColor: const Color(0xFF1E293B),
                      style: const TextStyle(
                        color: Color(0xFFF59E0B),
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                      underline: const SizedBox(),
                      items: units
                          .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _toUnit = val);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SelectableText(
                  _convertedResult,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 34,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
