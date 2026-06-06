import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_animate/flutter_animate.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'T-Calculator',
      theme: ThemeData(
        brightness: Brightness.dark,
        primaryColor: const Color(0xFF6C63FF),
        scaffoldBackgroundColor: const Color(0xFF1A1A2E),
        useMaterial3: true,
        textTheme: GoogleFonts.outfitTextTheme(ThemeData.dark().textTheme),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6C63FF),
          brightness: Brightness.dark,
          surface: const Color(0xFF16213E),
        ),
      ),
      home: const CalculatorPage(),
    );
  }
}

class Instrument {
  String name;
  double value;

  Instrument({required this.name, required this.value});

  Map<String, dynamic> toJson() => {'name': name, 'value': value};

  factory Instrument.fromJson(Map<String, dynamic> json) {
    return Instrument(
      name: json['name'],
      value: (json['value'] as num).toDouble(),
    );
  }
}

class CalculatorPage extends StatefulWidget {
  const CalculatorPage({super.key});

  @override
  State<CalculatorPage> createState() => _CalculatorPageState();
}

class _CalculatorPageState extends State<CalculatorPage> {
  final TextEditingController _priceController = TextEditingController();
  final TextEditingController _lotSizeController = TextEditingController(text: '1');
  final TextEditingController _pointsController = TextEditingController();
  
  List<Instrument> _instruments = [
    Instrument(name: 'Nifty', value: 65),
    Instrument(name: 'BNF', value: 30),
    Instrument(name: 'SNSX', value: 20),
  ];
  
  Instrument? _selectedInstrument;
  double _result = 0.0;
  double _projectedResult = 0.0;
  final NumberFormat _currencyFormat = NumberFormat.currency(symbol: '₹', decimalDigits: 2);

  @override
  void initState() {
    super.initState();
    _loadInstruments();
    _priceController.addListener(_calculateResult);
    _lotSizeController.addListener(_calculateResult);
    _pointsController.addListener(_calculateResult);
    
    // Select first by default if available
    if (_instruments.isNotEmpty) {
      _selectedInstrument = _instruments.first;
    }
  }

  @override
  void dispose() {
    _priceController.dispose();
    _lotSizeController.dispose();
    _pointsController.dispose();
    super.dispose();
  }

  Future<void> _loadInstruments() async {
    final prefs = await SharedPreferences.getInstance();
    final String? storedInstruments = prefs.getString('instruments');
    if (storedInstruments != null) {
      try {
        final List<dynamic> decoded = jsonDecode(storedInstruments);
        setState(() {
          _instruments = decoded.map((e) => Instrument.fromJson(e)).toList();
          if (_instruments.isNotEmpty) {
            _selectedInstrument = _instruments.first;
          }
        });
      } catch (e) {
        debugPrint('Error loading instruments: $e');
      }
    }
  }

  Future<void> _saveInstruments() async {
    final prefs = await SharedPreferences.getInstance();
    final String encoded = jsonEncode(_instruments.map((e) => e.toJson()).toList());
    await prefs.setString('instruments', encoded);
  }

  void _calculateResult() {
    if (_selectedInstrument == null) return;
    
    double price = double.tryParse(_priceController.text) ?? 0;
    double lotSize = double.tryParse(_lotSizeController.text) ?? 0;
    double points = double.tryParse(_pointsController.text) ?? 0;
    
    setState(() {
      _result = price * lotSize * _selectedInstrument!.value; // Base result
      _projectedResult = (price + points) * lotSize * _selectedInstrument!.value; // Result with points added to price
    });
  }

  void _reset() {
    setState(() {
      _priceController.clear();
      _lotSizeController.text = '1';
      _pointsController.clear();
      _result = 0.0;
      _projectedResult = 0.0;
    });
  }

  void _adjustValue(TextEditingController controller, double amount) {
    double current = double.tryParse(controller.text) ?? 0;
    double newValue = current + amount;
    if (newValue < 0) newValue = 0;
    
    // If it's lot size, keep as integer if possible visually, though text field handles decimals
    // Assuming Price/Points can be decimal, Lot Size usually int but user might want partial? 
    // Usually lot size is int. Let's format nicely.
    if (controller == _lotSizeController) {
       controller.text = newValue.toInt().toString(); 
    } else {
       // Keep original decimal precision if present, else clean
       controller.text = newValue % 1 == 0 ? newValue.toInt().toString() : newValue.toStringAsFixed(1);
    }
    // _calculateResult is called via listener
  }

  void _addInstrument() {
    final nameCtrl = TextEditingController();
    final valueCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add New Instrument'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Name (e.g. Gold)'),
              autofocus: true,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: valueCtrl,
              decoration: const InputDecoration(labelText: 'Value (e.g. 50)'),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (nameCtrl.text.isNotEmpty && valueCtrl.text.isNotEmpty) {
                final newValue = double.tryParse(valueCtrl.text);
                if (newValue != null) {
                  setState(() {
                    _instruments.add(Instrument(name: nameCtrl.text, value: newValue));
                    _selectedInstrument = _instruments.last;
                  });
                  _saveInstruments();
                  _calculateResult();
                  Navigator.pop(context);
                }
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }
  
  void _editInstrument(Instrument instrument) {
    final nameCtrl = TextEditingController(text: instrument.name);
    final valueCtrl = TextEditingController(text: instrument.value.toString());

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Instrument'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: valueCtrl,
              decoration: const InputDecoration(labelText: 'Value'),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
               setState(() {
                 _instruments.remove(instrument);
                 if (_selectedInstrument == instrument) {
                   _selectedInstrument = _instruments.isNotEmpty ? _instruments.first : null;
                 }
               });
               _saveInstruments();
               _calculateResult();
               Navigator.pop(context);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
          FilledButton(
            onPressed: () {
              if (nameCtrl.text.isNotEmpty && valueCtrl.text.isNotEmpty) {
                final newValue = double.tryParse(valueCtrl.text);
                if (newValue != null) {
                  setState(() {
                    instrument.name = nameCtrl.text;
                    instrument.value = newValue;
                  });
                  _saveInstruments();
                  _calculateResult();
                  Navigator.pop(context);
                }
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Widget _buildStepButton(IconData icon, VoidCallback onPressed) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: IconButton(
        padding: EdgeInsets.zero,
        icon: Icon(icon, color: Colors.white, size: 20),
        onPressed: onPressed,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0F2027), Color(0xFF203A43), Color(0xFF2C5364)],
          ),
        ),
        child: SafeArea(
          // Ensure content scrolls when keyboard is open
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.only(
                  left: 24.0, 
                  right: 24.0, 
                  top: 24.0,
                  bottom: 24.0 + MediaQuery.of(context).viewInsets.bottom
                ),
                child: ConstrainedBox(
                 constraints: BoxConstraints(minHeight: constraints.maxHeight),
                 child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'T-Calculator',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: 1.2,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _reset,
                          icon: const Icon(Icons.refresh_rounded, color: Colors.white70, size: 18),
                          label: const Text('Reset', style: TextStyle(color: Colors.white70)),
                          style: TextButton.styleFrom(
                            backgroundColor: Colors.white.withOpacity(0.1),
                          ),
                        ),
                      ],
                    ).animate().fadeIn(duration: 600.ms).slideY(begin: -0.2, end: 0),
                    
                    const SizedBox(height: 30),
                    
                    // Main Card
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.05),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.white.withOpacity(0.1)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.2),
                            blurRadius: 20,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Instrument Section
                          Text(
                            'Instrument',
                            style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 14),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<Instrument>(
                                      value: _selectedInstrument,
                                      isExpanded: true,
                                      dropdownColor: const Color(0xFF2C5364),
                                      icon: const Icon(Icons.arrow_drop_down_rounded, color: Colors.white),
                                      style: const TextStyle(color: Colors.white, fontSize: 16),
                                      items: _instruments.map((Instrument instrument) {
                                        return DropdownMenuItem<Instrument>(
                                          value: instrument,
                                          child: Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(instrument.name),
                                              Text(
                                                '${instrument.value}',
                                                style: TextStyle(
                                                  color: Colors.white.withOpacity(0.5),
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                      onChanged: (Instrument? newValue) {
                                        setState(() {
                                          _selectedInstrument = newValue;
                                          _calculateResult();
                                        });
                                      },
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filledTonal(
                                onPressed: () => _selectedInstrument != null ? _editInstrument(_selectedInstrument!) : null,
                                icon: const Icon(Icons.edit_rounded, size: 20),
                                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filled(
                                onPressed: _addInstrument,
                                icon: const Icon(Icons.add_rounded, size: 20),
                                style: IconButton.styleFrom(backgroundColor: const Color(0xFF6C63FF)),
                                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                              ),
                            ],
                          ),
                          
                          const SizedBox(height: 24),
                          
                          // Price Row
                          Text('Price', style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 14)),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              _buildStepButton(Icons.remove, () => _adjustValue(_priceController, -1)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _priceController,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white, fontSize: 18),
                                  decoration: InputDecoration(
                                    filled: true,
                                    fillColor: Colors.white.withOpacity(0.1),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                    prefixIcon: const Icon(Icons.currency_rupee, color: Colors.white54, size: 16),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _buildStepButton(Icons.add, () => _adjustValue(_priceController, 1)),
                            ],
                          ),

                          const SizedBox(height: 16),

                          // Lot Size Row
                          Text('Lot Size', style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 14)),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              _buildStepButton(Icons.remove, () => _adjustValue(_lotSizeController, -1)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _lotSizeController,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white, fontSize: 18),
                                  decoration: InputDecoration(
                                    filled: true,
                                    fillColor: Colors.white.withOpacity(0.1),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _buildStepButton(Icons.add, () => _adjustValue(_lotSizeController, 1)),
                            ],
                          ),

                          const SizedBox(height: 16),

                          // Points Adjustment Row
                          Text('Target Points (+/-)', style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 14)),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              _buildStepButton(Icons.remove, () => _adjustValue(_pointsController, -5)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _pointsController,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white, fontSize: 18),
                                  decoration: InputDecoration(
                                    filled: true,
                                    fillColor: Colors.white.withOpacity(0.1),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                                    hintText: 'e.g. 20',
                                    hintStyle: TextStyle(color: Colors.white.withOpacity(0.3)),
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _buildStepButton(Icons.add, () => _adjustValue(_pointsController, 5)),
                            ],
                          ),

                          const SizedBox(height: 32),
                          const Divider(color: Colors.white10),
                          const SizedBox(height: 24),

                          // Results Section
                          Column(
                            children: [
                              // Entry Value
                              Text(
                                'TOTAL VALUE (ENTRY)',
                                style: TextStyle(color: Colors.white.withOpacity(0.5), letterSpacing: 1.5, fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _currencyFormat.format(_result),
                                style: GoogleFonts.outfit(
                                  fontSize: 32,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                              
                              const SizedBox(height: 24),

                              // Projected Value
                              if (_pointsController.text.isNotEmpty && _projectedResult != _result) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF4ADE80).withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: const Color(0xFF4ADE80).withOpacity(0.3)),
                                  ),
                                  child: Column(
                                    children: [
                                      Text(
                                        'PROJECTED VALUE (+${_pointsController.text} PTS)',
                                        style: TextStyle(color: const Color(0xFF4ADE80).withOpacity(0.9), letterSpacing: 1.5, fontSize: 11, fontWeight: FontWeight.w600),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        _currencyFormat.format(_projectedResult),
                                        style: GoogleFonts.outfit(
                                          fontSize: 42,
                                          fontWeight: FontWeight.bold,
                                          color: const Color(0xFF4ADE80),
                                          shadows: [
                                            BoxShadow(
                                              color: const Color(0xFF4ADE80).withOpacity(0.3),
                                              blurRadius: 20,
                                              spreadRadius: 2,
                                            )
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ).animate().scale(duration: 300.ms, curve: Curves.easeOutBack),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ).animate().fadeIn(delay: 200.ms).slideY(begin: 0.1, end: 0),
                    
                    const SizedBox(height: 24),
                   ],
                  ),
                ),
              );
            }
          ),
        ),
      ),
    );
  }
}
