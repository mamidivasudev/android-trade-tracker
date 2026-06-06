import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

void main() {
  runApp(const TraderApp());
}

class TraderApp extends StatelessWidget {
  const TraderApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Trading Tracker',
      theme: ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF5F5F5), // Light gray
        primaryColor: const Color(0xFF2196F3), // Blue
        textTheme: GoogleFonts.outfitTextTheme(ThemeData.light().textTheme),
        useMaterial3: true,
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      home: const CalculatorPage(),
    );
  }
}

class Instrument {
  String name;
  int lotSize;
  
  Instrument(this.name, this.lotSize);

  Map<String, dynamic> toJson() => {'name': name, 'lotSize': lotSize};
  
  factory Instrument.fromJson(Map<String, dynamic> json) => 
      Instrument(json['name'], json['lotSize']);
}

class TradeRecord {
  final String id;
  final String instrument;
  final String strikePrice;
  final String tradeType; // 'CE' or 'PE'
  final String dateString;
  final DateTime timestamp;
  final String entry;
  final String sl;
  final String t1;
  final String t2;
  final String t3;
  final String note;
  String status; // 'Pending', 'SL', 'T1', 'T2', 'T3', 'NA'

  TradeRecord({
    required this.id,
    required this.instrument,
    required this.strikePrice,
    required this.tradeType,
    required this.dateString,
    required this.timestamp,
    required this.entry,
    required this.sl,
    required this.t1,
    required this.t2,
    required this.t3,
    required this.note,
    required this.status,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'instrument': instrument,
    'strikePrice': strikePrice,
    'tradeType': tradeType,
    'dateString': dateString,
    'timestamp': timestamp.toIso8601String(),
    'entry': entry,
    'sl': sl,
    't1': t1,
    't2': t2,
    't3': t3,
    'note': note,
    'status': status,
  };

  factory TradeRecord.fromJson(Map<String, dynamic> json) => TradeRecord(
    id: json['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
    instrument: json['instrument'] ?? '',
    strikePrice: json['strikePrice'] ?? '',
    tradeType: json['tradeType'] ?? '',
    dateString: json['dateString'] ?? '',
    timestamp: DateTime.parse(json['timestamp']),
    entry: json['entry'] ?? '',
    sl: json['sl'] ?? '',
    t1: json['t1'] ?? '',
    t2: json['t2'] ?? '',
    t3: json['t3'] ?? '',
    note: json['note'] ?? '',
    status: json['status'] ?? 'Pending',
  );
}

class CalculatorPage extends StatefulWidget {
  const CalculatorPage({super.key});

  @override
  State<CalculatorPage> createState() => _CalculatorPageState();
}

class _CalculatorPageState extends State<CalculatorPage> {
  // Instruments
  List<Instrument> _instruments = [
    Instrument('NIFTY', 25),
    Instrument('BANKNIFTY', 15),
    Instrument('FINNIFTY', 25),
    Instrument('MIDCPNIFTY', 50),
    Instrument('SENSEX', 10),
    Instrument('BANKEX', 15),
    Instrument('CRUDE', 100),
  ];
  
  Instrument? _selectedInstrument;
  List<TradeRecord> _tradeRecords = [];
  DateTime _selectedEntryDate = DateTime.now();
  String _selectedTradeType = 'CE';
  TradeRecord? _editingRecord;
  final Set<String> _selectedRecords = {};
  String? _exportPath;

  // Controllers & Focus
  final TextEditingController _strikePriceCtrl = TextEditingController();
  final TextEditingController _entryCtrl = TextEditingController(); 
  final TextEditingController _slCtrl = TextEditingController(); 
  final TextEditingController _t1Ctrl = TextEditingController(); 
  final TextEditingController _t2Ctrl = TextEditingController(); 
  final TextEditingController _t3Ctrl = TextEditingController(); 
  final TextEditingController _noteCtrl = TextEditingController(); 
  final TextEditingController _customLotSizeCtrl = TextEditingController(); 
  
  String _activeField = 'entry'; 
  String _selectedStatus = 'Pending';
  final FocusNode _noteFocusNode = FocusNode();
  
  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    
    // Load Instruments
    final String? instData = prefs.getString('instruments');
    if (instData != null) {
      final List decoded = jsonDecode(instData);
      setState(() {
        _instruments = decoded.map((e) => Instrument.fromJson(e)).toList();
        _selectedInstrument = _instruments.first;
        _customLotSizeCtrl.text = _selectedInstrument!.lotSize.toString();
      });
    } else {
      setState(() {
        _selectedInstrument = _instruments.first;
        _customLotSizeCtrl.text = _selectedInstrument!.lotSize.toString();
      });
    }

    // Load Trade Records
    final String? tradeData = prefs.getString('trade_records');
    if (tradeData != null) {
      final List decoded = jsonDecode(tradeData);
      setState(() {
        _tradeRecords = decoded.map((e) => TradeRecord.fromJson(e)).toList();
      });
    }

    // Load Export Path
    _exportPath = prefs.getString('export_path');
    if (_exportPath == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _selectExportPath());
    }
  }

  Future<void> _selectExportPath() async {
    String? selectedDirectory = await FilePicker.platform.getDirectoryPath();
    if (selectedDirectory != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('export_path', selectedDirectory);
      setState(() {
        _exportPath = selectedDirectory;
      });
      _saveTradeRecords(); // Initial save
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Backup folder set to: $selectedDirectory')),
        );
      }
    }
  }

  Future<void> _saveTradeRecords() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonData = jsonEncode(_tradeRecords.map((e) => e.toJson()).toList());
    await prefs.setString('trade_records', jsonData);

    // Auto-save to local folder if path exists
    if (_exportPath != null) {
      try {
        final file = File(p.join(_exportPath!, 'trades.json'));
        await file.writeAsString(jsonData);
      } catch (e) {
        debugPrint('Error auto-saving to local folder: $e');
      }
    }
  }

  Future<void> _saveInstruments() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('instruments', jsonEncode(_instruments.map((e) => e.toJson()).toList()));
  }

  void _onInstrumentChanged(Instrument inst) {
    setState(() {
      _selectedInstrument = inst;
      _customLotSizeCtrl.text = inst.lotSize.toString();
      _activeField = 'entry'; 
    });
  }

  void _onKeyPair(String value) {
    if (value == 'RESET') {
      _clearAll();
      return;
    }

    final ctrl = _getActiveController();
    if (value == 'CLEAR') {
      if (ctrl.text.isNotEmpty) {
        ctrl.text = ctrl.text.substring(0, ctrl.text.length - 1);
      }
    } else if (value == '.') {
      if (!ctrl.text.contains('.')) {
        ctrl.text += value;
      }
    } else if (value == 'Next') {
      _cycleField();
    } else {
      ctrl.text += value;
    }
    setState(() {}); 
  }

  void _saveRecord(String status) {
    if (_entryCtrl.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter entry price')),
      );
      return;
    }

    if (_editingRecord != null) {
      // Update existing
      setState(() {
        _editingRecord!.status = status;
        final idx = _tradeRecords.indexWhere((r) => r.id == _editingRecord!.id);
        if (idx != -1) {
          _tradeRecords[idx] = TradeRecord(
            id: _editingRecord!.id,
            instrument: _selectedInstrument?.name ?? 'UNKNOWN',
            strikePrice: _strikePriceCtrl.text,
            tradeType: _selectedTradeType,
            dateString: DateFormat('dd MMM, hh:mm a').format(_selectedEntryDate),
            timestamp: _selectedEntryDate,
            entry: _entryCtrl.text,
            sl: _slCtrl.text,
            t1: _t1Ctrl.text,
            t2: _t2Ctrl.text,
            t3: _t3Ctrl.text,
            note: _noteCtrl.text,
            status: status,
          );
        }
        _clearAll();
      });
      _saveTradeRecords();
      return;
    }

    final record = TradeRecord(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      instrument: _selectedInstrument?.name ?? 'UNKNOWN',
      strikePrice: _strikePriceCtrl.text,
      tradeType: _selectedTradeType,
      dateString: DateFormat('dd MMM, hh:mm a').format(_selectedEntryDate),
      timestamp: _selectedEntryDate,
      entry: _entryCtrl.text,
      sl: _slCtrl.text.isEmpty ? '-' : _slCtrl.text,
      t1: _t1Ctrl.text.isEmpty ? '-' : _t1Ctrl.text,
      t2: _t2Ctrl.text.isEmpty ? '-' : _t2Ctrl.text,
      t3: _t3Ctrl.text.isEmpty ? '-' : _t3Ctrl.text,
      note: _noteCtrl.text,
      status: status,
    );

    setState(() {
      _tradeRecords.insert(0, record);
      _clearAll();
    });
    _saveTradeRecords();
  }

  void _loadForEditing(TradeRecord record) {
    setState(() {
      _editingRecord = record;
      _selectedInstrument = _instruments.firstWhere((i) => i.name == record.instrument, orElse: () => _instruments.first);
      _strikePriceCtrl.text = record.strikePrice;
      _selectedTradeType = record.tradeType;
      _selectedEntryDate = record.timestamp;
      _entryCtrl.text = record.entry;
      _slCtrl.text = record.sl == '-' ? '' : record.sl;
      _t1Ctrl.text = record.t1 == '-' ? '' : record.t1;
      _t2Ctrl.text = record.t2 == '-' ? '' : record.t2;
      _t3Ctrl.text = record.t3 == '-' ? '' : record.t3;
      _noteCtrl.text = record.note;
      _selectedStatus = record.status;
      _activeField = 'entry';
    });
  }

  void _setFocus(String id) {
    setState(() {
      _activeField = id;
    });
  }

  void _clearAll() {
    setState(() {
      _editingRecord = null;
      _strikePriceCtrl.clear();
      _entryCtrl.clear();
      _slCtrl.clear();
      _t1Ctrl.clear();
      _t2Ctrl.clear();
      _t3Ctrl.clear();
      _noteCtrl.clear();
      _selectedEntryDate = DateTime.now();
      _activeField = 'entry';
      _selectedStatus = 'Pending';
      _selectedRecords.clear();
    });
  }

  void _clearField(String id) {
    setState(() {
      switch (id) {
        case 'strike': _strikePriceCtrl.clear(); break;
        case 'entry': _entryCtrl.clear(); break;
        case 'sl': _slCtrl.clear(); break;
        case 't1': _t1Ctrl.clear(); break;
        case 't2': _t2Ctrl.clear(); break;
        case 't3': _t3Ctrl.clear(); break;
        case 'note': _noteCtrl.clear(); break;
      }
    });
  }

  TextEditingController _getActiveController() {
    switch (_activeField) {
      case 'strike': return _strikePriceCtrl;
      case 'entry': return _entryCtrl;
      case 'sl': return _slCtrl;
      case 't1': return _t1Ctrl;
      case 't2': return _t2Ctrl;
      case 't3': return _t3Ctrl;
      case 'note': return _noteCtrl;
      default: return _entryCtrl;
    }
  }

  void _cycleField() {
    setState(() {
      if (_activeField == 'strike') _activeField = 'entry';
      else if (_activeField == 'entry') _activeField = 'sl';
      else if (_activeField == 'sl') _activeField = 't1';
      else if (_activeField == 't1') _activeField = 't2';
      else if (_activeField == 't2') _activeField = 't3';
      else if (_activeField == 't3') _activeField = 'note';
      else if (_activeField == 'note') _activeField = 'strike';
    });
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedEntryDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (date != null) {
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(_selectedEntryDate),
      );
      if (time != null) {
        setState(() {
          _selectedEntryDate = DateTime(
            date.year,
            date.month,
            date.day,
            time.hour,
            time.minute,
          );
        });
      }
    }
  }

  void _showInstrumentDialog([Instrument? inst]) {
    final nameCtrl = TextEditingController(text: inst?.name ?? '');
    final lotCtrl = TextEditingController(text: inst?.lotSize.toString() ?? '');
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: Text(inst == null ? 'Add Instrument' : 'Edit ${inst.name}', style: const TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Name (e.g. NIFTY)', labelStyle: TextStyle(color: Colors.white60)),
              style: const TextStyle(color: Colors.white),
              textCapitalization: TextCapitalization.characters,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: lotCtrl,
              decoration: const InputDecoration(labelText: 'Lot Size', labelStyle: TextStyle(color: Colors.white60)),
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white),
            ),
          ],
        ),
        actions: [
          if (inst != null) 
            TextButton(
              onPressed: () {
                setState(() {
                  _instruments.remove(inst);
                  if (_selectedInstrument == inst) _selectedInstrument = _instruments.isNotEmpty ? _instruments.first : null;
                });
                _saveInstruments();
                Navigator.pop(context);
              },
              child: const Text('DELETE', style: TextStyle(color: Colors.redAccent)),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('CANCEL', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            onPressed: () {
              if (nameCtrl.text.isEmpty || lotCtrl.text.isEmpty) return;
              final lot = int.tryParse(lotCtrl.text) ?? 1;
              setState(() {
                if (inst != null) {
                  inst.name = nameCtrl.text.toUpperCase();
                  inst.lotSize = lot;
                  // Sync if this is the active instrument
                  if (_selectedInstrument == inst) {
                    _customLotSizeCtrl.text = lot.toString();
                  }
                } else {
                  _instruments.add(Instrument(nameCtrl.text.toUpperCase(), lot));
                }
              });
              _saveInstruments();
              Navigator.pop(context);
            },
            child: const Text('SAVE'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_selectedInstrument == null && _instruments.isNotEmpty) {
      _selectedInstrument = _instruments.first;
    }

    return Scaffold(
      body: Column(
        children: [
          // 1. Selector & Mode Section
          Container(
            padding: const EdgeInsets.only(top: 40, bottom: 5),
            color: Colors.white,
            child: Column(
              children: [
                SizedBox(
                  height: 50,
                  child: ReorderableListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    onReorder: (oldIndex, newIndex) {
                      setState(() {
                        if (newIndex > oldIndex) newIndex -= 1;
                        final Instrument item = _instruments.removeAt(oldIndex);
                        _instruments.insert(newIndex, item);
                      });
                      _saveInstruments();
                    },
                    proxyDecorator: (child, index, animation) => Material(
                      color: Colors.transparent,
                      child: child,
                    ),
                    children: [
                      ..._instruments.map((inst) {
                        final isSelected = _selectedInstrument == inst;
                        return Padding(
                          key: ValueKey(inst.name),
                          padding: const EdgeInsets.only(right: 8),
                          child: GestureDetector(
                            onTap: () => _onInstrumentChanged(inst),
                            onDoubleTap: () => _showInstrumentDialog(inst),
                            child: AnimatedContainer(
                              duration: 200.ms,
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              decoration: BoxDecoration(
                                color: isSelected ? const Color(0xFF2196F3) : Colors.grey[200],
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isSelected ? Colors.transparent : Colors.grey[300]!,
                                ),
                              ),
                              child: Text(
                                inst.name,
                                style: TextStyle(
                                  color: isSelected ? Colors.white : Colors.black87,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                    header: null,
                    footer: GestureDetector(
                      onTap: () => _showInstrumentDialog(),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.grey[200],
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.add, color: Colors.black87, size: 20),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Date Selection Bar
          Container(
            padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 16),
            color: Colors.white,
            child: Row(
              children: [
                const Icon(Icons.calendar_month, size: 18, color: Color(0xFF2196F3)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    DateFormat('dd MMM yyyy, hh:mm a').format(_selectedEntryDate),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.blueGrey),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton(
                  onPressed: _pickDateTime,
                  style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                  child: const Text('CHANGE', style: TextStyle(color: Color(0xFF2196F3), fontSize: 11, fontWeight: FontWeight.bold)),
                ),
                TextButton.icon(
                  onPressed: _selectExportPath,
                  icon: const Icon(Icons.folder_open, size: 16, color: Color(0xFF2196F3)),
                  label: const Text('FOLDER', style: TextStyle(color: Color(0xFF2196F3), fontSize: 11, fontWeight: FontWeight.bold)),
                  style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                ),
                TextButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => ReportPage(records: _tradeRecords)),
                    );
                  },
                  icon: const Icon(Icons.analytics_outlined, size: 16, color: Color(0xFF2196F3)),
                  label: const Text('REPORT', style: TextStyle(color: Color(0xFF2196F3), fontSize: 11, fontWeight: FontWeight.bold)),
                  style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                ),
              ],
            ),
          ),

          // 2. Main Calc Display
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(16),
              child: ListView( 
                padding: EdgeInsets.zero,
                children: [
                  // Row 0: Strike Price & CE/PE
                  Row(
                    children: [
                      Expanded(
                        child: _buildInputField(
                          label: 'STRIKE PRICE',
                          id: 'strike',
                          value: _strikePriceCtrl.text,
                          hint: '0',
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildInputField(
                          label: 'NOTE',
                          id: 'note',
                          value: _noteCtrl.text,
                          hint: '...',
                          color: Colors.brown[700]!,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Row(
                        children: [
                          _typeBtn('CE', Colors.green, _selectedTradeType == 'CE'),
                          const SizedBox(width: 8),
                          _typeBtn('PE', Colors.red, _selectedTradeType == 'PE'),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Row 1: Entry & SL
                  Row(
                    children: [
                      Expanded(
                        child: _buildInputField(
                          label: 'ENTRY PRICE',
                          id: 'entry',
                          value: _entryCtrl.text,
                          hint: '0.00',
                          color: Colors.blue[700]!,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildInputField(
                          label: 'STOP LOSS',
                          id: 'sl',
                          value: _slCtrl.text,
                          hint: '0.00',
                          color: Colors.red[700]!,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  
                  // Row 2: T1 & T2
                  Row(
                    children: [
                      Expanded(
                        child: _buildInputField(
                          label: 'TARGET 1',
                          id: 't1',
                          value: _t1Ctrl.text,
                          hint: '0.00',
                          color: Colors.green[700]!,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildInputField(
                          label: 'TARGET 2',
                          id: 't2',
                          value: _t2Ctrl.text,
                          hint: '0.00',
                          color: Colors.green[800]!,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  
                  // Row 3: T3 + (Quick Status Buttons & Save Button Column)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Left: Large T3 Input
                      Expanded(
                        child: _buildInputField(
                          label: 'TARGET 3',
                          id: 't3',
                          value: _t3Ctrl.text,
                          hint: '0.00',
                          color: Colors.teal[700]!,
                        ),
                      ),
                      const SizedBox(width: 12),
                      // Right: Column of Status Buttons & Save Button
                      Expanded(
                        flex: 2,
                        child: Column(
                          children: [
                            // Status Row (T1, T2, T3, SL, NA)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _miniStatusBtn('T1', Colors.green, () => setState(() => _selectedStatus = 'Target 1'), isSelected: _selectedStatus == 'Target 1'),
                                _miniStatusBtn('T2', Colors.green[700]!, () => setState(() => _selectedStatus = 'Target 2'), isSelected: _selectedStatus == 'Target 2'),
                                _miniStatusBtn('T3', Colors.teal, () => setState(() => _selectedStatus = 'Target 3'), isSelected: _selectedStatus == 'Target 3'),
                                _miniStatusBtn('SL', Colors.red, () => setState(() => _selectedStatus = 'Stop Loss'), isSelected: _selectedStatus == 'Stop Loss'),
                                _miniStatusBtn('NA', Colors.blueGrey, () => setState(() => _selectedStatus = 'Not Activated'), isSelected: _selectedStatus == 'Not Activated'),
                              ],
                            ),
                            const SizedBox(height: 8),
                            // Save Button (Spans under status buttons only)
                            Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () => _saveRecord(_selectedStatus),
                                    child: Container(
                                      height: 44, // Slightly shorter to fit
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF1E293B),
                                        borderRadius: BorderRadius.circular(12),
                                        boxShadow: [
                                          BoxShadow(color: Colors.black.withOpacity(0.2), blurRadius: 4, offset: const Offset(0, 2)),
                                        ],
                                      ),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            _editingRecord == null ? Icons.save_alt : Icons.update,
                                            color: _editingRecord == null ? Colors.white : Colors.orange,
                                            size: 18,
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            _editingRecord == null ? 'SAVE' : 'UPDATE',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                if (_editingRecord != null) ...[
                                  const SizedBox(width: 6),
                                  GestureDetector(
                                    onTap: _clearAll,
                                    child: Container(
                                      height: 44,
                                      width: 44,
                                      decoration: BoxDecoration(
                                        color: Colors.grey[200],
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Icon(Icons.close, color: Colors.grey, size: 18),
                                    ),
                                  ),
                                ]
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  
                  const SizedBox(height: 20),
                  
                  
                  const SizedBox(height: 24),

                  // Recent Saved Data (Scrollable list inside ListView)
                  if (_tradeRecords.isNotEmpty) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(_selectedRecords.isEmpty ? 'TODAY\'S TRADES' : '${_selectedRecords.length} SELECTED', 
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 1),
                        ),
                        if (_selectedRecords.isNotEmpty)
                          Row(
                            children: [
                              TextButton(
                                onPressed: () {
                                  setState(() {
                                    final todayRecords = _tradeRecords.where((r) {
                                      final today = DateTime.now();
                                      return r.timestamp.year == today.year && r.timestamp.month == today.month && r.timestamp.day == today.day;
                                    }).toList();
                                    
                                    if (_selectedRecords.length == todayRecords.length) {
                                      _selectedRecords.clear();
                                    } else {
                                      _selectedRecords.addAll(todayRecords.map((e) => e.id));
                                    }
                                  });
                                },
                                child: Text('TOGGLE ALL', style: const TextStyle(fontSize: 10)),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                                onPressed: () {
                                  setState(() {
                                    _tradeRecords.removeWhere((r) => _selectedRecords.contains(r.id));
                                    _selectedRecords.clear();
                                  });
                                  _saveTradeRecords();
                                },
                              ),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ..._tradeRecords.where((r) {
                      final today = DateTime.now();
                      return r.timestamp.year == today.year && r.timestamp.month == today.month && r.timestamp.day == today.day;
                    }).take(20).map((r) {
                      final isSelected = _selectedRecords.contains(r.id);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8.0),
                        child: InkWell(
                          onTap: () {
                            if (_selectedRecords.isNotEmpty) {
                              setState(() {
                                if (isSelected) {
                                  _selectedRecords.remove(r.id);
                                } else {
                                  _selectedRecords.add(r.id);
                                }
                              });
                            } else {
                              _loadForEditing(r);
                            }
                          },
                          onLongPress: () {
                            setState(() {
                              _selectedRecords.add(r.id);
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isSelected ? Colors.blue.withOpacity(0.05) : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected 
                                  ? Colors.blue 
                                  : (_editingRecord?.id == r.id ? Colors.blue.withOpacity(0.5) : Colors.grey[200]!),
                                width: isSelected ? 2 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                if (_selectedRecords.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 12),
                                    child: Icon(
                                      isSelected ? Icons.check_circle : Icons.circle_outlined,
                                      color: isSelected ? Colors.blue : Colors.grey[400],
                                      size: 20,
                                    ),
                                  ),
                                Expanded(
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('${r.instrument} ${r.strikePrice} ${r.tradeType}', 
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)
                                          ),
                                          if (r.note.isNotEmpty)
                                            Text(r.note, style: TextStyle(color: Colors.grey[700], fontSize: 10, fontStyle: FontStyle.italic)),
                                          Text(r.dateString, style: TextStyle(color: Colors.grey[600], fontSize: 10)),
                                        ],
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: _getStatusColor(r.status).withOpacity(0.1),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(r.status, 
                                          style: TextStyle(color: _getStatusColor(r.status), fontWeight: FontWeight.bold, fontSize: 10)
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                  
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),

          // 3. Custom Keypad
          if (_activeField != 'note')
            Container(
              padding: const EdgeInsets.only(bottom: 20, top: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(30),
                  topRight: Radius.circular(30),
                ),
              ),
              child: Column(
                children: [
                  // Removed Mode Toggle Section

                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _key('1'), _key('2'), _key('3'), _actionKey('CLEAR', Colors.orange[100]!, Colors.orange[700]!),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _key('4'), _key('5'), _key('6'), _actionKey('.', Colors.grey[200]!, Colors.black87),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _key('7'), _key('8'), _key('9'), _key('00'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _actionKey('RESET', Colors.red[100]!, Colors.red[700]!), _key('0'), 
                      GestureDetector(
                        onTap: () => _onKeyPair('Next'),
                        child: Container(
                          width: 160,
                          height: 60,
                          decoration: BoxDecoration(
                            color: const Color(0xFF2196F3),
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF2196F3).withOpacity(0.3),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              )
                            ],
                          ),
                          child: const Center(
                            child: Text(
                              'NEXT',
                              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInputField({
    required String label, 
    required String id, 
    required String value, 
    required String hint, 
    String? suffix,
    Color color = Colors.white,
  }) {
    final isActive = _activeField == id;
    
    return GestureDetector(
      onTap: () {
        setState(() {
          _activeField = id;
          if (id == 'note') {
            _noteFocusNode.requestFocus();
          } else {
            FocusScope.of(context).unfocus();
          }
        });
      },
      child: AnimatedContainer(
        duration: 200.ms,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isActive ? Colors.grey[200] : Colors.grey[100],
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isActive ? color : Colors.grey[300]!,
            width: 1.5,
          ),
        ),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(label, style: TextStyle(color: Colors.grey[600], fontSize: 11)),
                    if (suffix != null)
                       Text(suffix, style: TextStyle(color: Colors.grey[600], fontSize: 10)),
                  ],
                ),
                const SizedBox(height: 4),
                if (id == 'note')
                  TextField(
                    controller: _noteCtrl,
                    focusNode: _noteFocusNode,
                    decoration: InputDecoration(
                      hintText: hint,
                      hintStyle: TextStyle(color: Colors.grey[400], fontSize: 18, fontWeight: FontWeight.w600),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                    style: TextStyle(
                      fontSize: 18, 
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                    onChanged: (v) => setState(() {}),
                    maxLines: 1,
                  )
                else
                  Text(
                    value.isEmpty ? hint : value,
                    style: TextStyle(
                      fontSize: 22, 
                      fontWeight: FontWeight.w600,
                      color: value.isEmpty ? Colors.grey[400] : color,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
            
            if (value.isNotEmpty && id != 'note') 
              Positioned(
                right: -12,
                bottom: -12,
                child: IconButton(
                  icon: const Icon(Icons.close, size: 14, color: Colors.grey),
                  onPressed: () => _clearField(id),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _statusButton(String label, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 80,
        height: 50,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(color: color.withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 3)),
          ],
        ),
        child: Center(
          child: Text(
            label,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
          ),
        ),
      ),
    );
  }
  Widget _key(String label) {
    return GestureDetector(
      onTap: () => _onKeyPair(label),
      child: Container(
        width: 75,
        height: 60,
        decoration: BoxDecoration(
          color: Colors.grey[200],
          borderRadius: BorderRadius.circular(18),
        ),
        child: Center(
          child: Text(
            label,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w500, color: Colors.black87),
          ),
        ),
      ),
    );
  }

  Widget _actionKey(String label, Color bg, Color text) {
     return GestureDetector(
      onTap: () => _onKeyPair(label),
      child: Container(
        width: 75,
        height: 60,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Center(
          child: label == 'CLEAR' 
            ? Icon(Icons.backspace_outlined, color: text)
            : Text(
                label,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: text),
              ),
        ),
      ),
    );
  }
}

class ReportPage extends StatefulWidget {
  final List<TradeRecord> records;
  const ReportPage({super.key, required this.records});

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  int _selectedMonth = DateTime.now().month;
  int _selectedYear = DateTime.now().year;
  String _selectedDate = 'All'; // 'All' or '1', '2', etc.

  List<TradeRecord> get _filteredRecords {
    return widget.records.where((r) {
      final matchesMonth = r.timestamp.month == _selectedMonth && r.timestamp.year == _selectedYear;
      if (!matchesMonth) return false;
      if (_selectedDate == 'All') return true;
      return r.timestamp.day == int.parse(_selectedDate);
    }).toList();
  }

  Map<String, List<TradeRecord>> get _groupedRecords {
    final Map<String, List<TradeRecord>> groups = {};
    for (var r in _filteredRecords) {
      groups.putIfAbsent(r.instrument, () => []).add(r);
    }
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredRecords;
    final groups = _groupedRecords;
    final totalT1 = filtered.where((r) => r.status == 'T1' || r.status == 'Target 1').length;
    final totalT2 = filtered.where((r) => r.status == 'T2' || r.status == 'Target 2').length;
    final totalT3 = filtered.where((r) => r.status == 'T3' || r.status == 'Target 3').length;
    final totalSl = filtered.where((r) => r.status == 'SL' || r.status == 'Stop Loss').length;
    final totalNa = filtered.where((r) => r.status == 'NA' || r.status == 'Not Activated').length;

    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        title: const Text('Trade Report', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        centerTitle: true,
      ),
      body: Column(
        children: [
          // Filters & Summary Section
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _buildFilterDropdown<int>(
                        label: 'Month',
                        value: _selectedMonth,
                        items: List.generate(12, (i) => i + 1),
                        itemLabel: (m) => DateFormat('MMMM').format(DateTime(2024, m)),
                        onChanged: (val) => setState(() => _selectedMonth = val!),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildFilterDropdown<String>(
                        label: 'Date',
                        value: _selectedDate,
                        items: ['All', ...List.generate(31, (i) => (i + 1).toString())],
                        itemLabel: (d) => d,
                        onChanged: (val) => setState(() => _selectedDate = val!),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _summaryCard('Target 1', totalT1, Colors.green),
                    _summaryCard('Target 2', totalT2, Colors.green[700]!),
                    _summaryCard('Target 3', totalT3, Colors.teal),
                    _summaryCard('Stop Loss', totalSl, Colors.red),
                    _summaryCard('Not Activated', totalNa, Colors.blueGrey),
                  ],
                ),
              ],
            ),
          ),
          
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.history_edu, size: 64, color: Colors.grey[400]),
                        const SizedBox(height: 16),
                        Text('No records for this period', style: TextStyle(color: Colors.grey[600], fontSize: 16)),
                      ],
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: groups.keys.map((instrument) {
                      final groupRecords = groups[instrument]!;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.blue[100],
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    instrument,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blue[900],
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: Divider(color: Colors.blue[300])),
                              ],
                            ),
                          ),
                          ...groupRecords.map((r) {
                            final isSl = r.status == 'SL' || r.status == 'Stop Loss';
                            final isNa = r.status == 'NA' || r.status == 'Not Activated';
                            return Card(
                              margin: const EdgeInsets.only(bottom: 12),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(color: Colors.grey[200]!),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('${r.instrument} ${r.strikePrice} ${r.tradeType}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                            Text(r.dateString, style: TextStyle(color: Colors.grey[600], fontSize: 12)),
                                          ],
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                          decoration: BoxDecoration(
                                            color: isSl ? Colors.red[50] : (isNa ? Colors.blueGrey[50] : Colors.green[50]),
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            r.status,
                                            style: TextStyle(
                                              color: isSl ? Colors.red[700] : (isNa ? Colors.blueGrey[700] : Colors.green[700]),
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const Divider(height: 24),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        _reportItem('ENTRY', r.entry),
                                        _reportItem('STOP LOSS', r.sl, highlighted: isSl),
                                        _reportItem('TARGET 1', r.t1, highlighted: r.status == 'T1' || r.status == 'Target 1'),
                                        _reportItem('TARGET 2', r.t2, highlighted: r.status == 'T2' || r.status == 'Target 2'),
                                        _reportItem('TARGET 3', r.t3, highlighted: r.status == 'T3' || r.status == 'Target 3'),
                                        _reportItem('NOTE', r.note.isEmpty ? '-' : r.note),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                          const SizedBox(height: 16),
                        ],
                      );
                    }).toList(),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterDropdown<T>({
    required String label,
    required T value,
    required List<T> items,
    required String Function(T) itemLabel,
    required ValueChanged<T?> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey)),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.grey[100],
            borderRadius: BorderRadius.circular(8),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: value,
              isExpanded: true,
              items: items.map((i) => DropdownMenuItem(value: i, child: Text(itemLabel(i)))).toList(),
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _summaryCard(String label, int count, Color color) {
    return Container(
      width: 70, // Slightly reduced width to fit full labels if possible
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Text(label, 
            textAlign: TextAlign.center,
            style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 8)
          ),
          Text(count.toString(), style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 16)),
        ],
      ),
    );
  }

  Widget _reportItem(String label, String value, {bool highlighted = false}) {
    Color? boxColor;
    if (highlighted && value != '-') {
      if (label == 'SL') boxColor = Colors.red;
      else if (label == 'NA') boxColor = Colors.blueGrey;
      else boxColor = Colors.green;
    }
    
    return Column(
      children: [
        Text(label, style: TextStyle(color: Colors.grey[500], fontSize: 10, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Container(
          padding: highlighted ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2) : null,
          decoration: highlighted ? BoxDecoration(
            border: Border.all(color: boxColor!),
            borderRadius: BorderRadius.circular(4),
            color: boxColor.withOpacity(0.05),
          ) : null,
          child: Text(value, style: const TextStyle(
            fontWeight: FontWeight.w600, 
            fontSize: 13,
            color: Colors.black,
          )),
        ),
      ],
    );
  }
}



extension on _CalculatorPageState {
  Widget _typeBtn(String label, Color color, bool isSelected) {
    return GestureDetector(
      onTap: () => setState(() => _selectedTradeType = label),
      child: Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          color: isSelected ? color : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color, width: 2),
          boxShadow: isSelected ? [BoxShadow(color: color.withOpacity(0.3), blurRadius: 8)] : null,
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.white : color,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniStatusBtn(String label, Color color, VoidCallback onTap, {bool isSelected = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: isSelected ? color : color.withOpacity(0.2),
          borderRadius: BorderRadius.circular(8),
          border: isSelected ? Border.all(color: Colors.white, width: 2) : null,
        ),
        child: Center(
          child: Text(
            label, 
            style: TextStyle(
              color: isSelected ? Colors.white : color, 
              fontWeight: FontWeight.bold, 
              fontSize: 11
            )
          )
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'T1':
      case 'Target 1': return Colors.green;
      case 'T2':
      case 'Target 2': return Colors.green[700]!;
      case 'T3':
      case 'Target 3': return Colors.teal;
      case 'SL':
      case 'Stop Loss': return Colors.red;
      case 'NA':
      case 'Not Activated': return Colors.blueGrey;
      default: return Colors.orange;
    }
  }
}
