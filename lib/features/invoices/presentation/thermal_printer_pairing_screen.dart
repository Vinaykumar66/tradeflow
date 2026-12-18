import 'package:flutter/material.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ↓↓ [kept from before] old code, replaced below – safe to delete later
// [kept from before] const _kPrefKeyPairedPrinter = 'thermal_printer_mac_address';
// ↑↑ [kept from before] end
import '../data/printers/thermal_invoice_printer.dart'; // printer keys

class ThermalPrinterPairingScreen extends StatefulWidget {
  // ↓↓ [kept from before] old code, replaced below – safe to delete later
  // [kept from before] const ThermalPrinterPairingScreen({super.key});
  // ↑↑ [kept from before] end
  // kitchen = pick the KOT (kitchen) printer instead of the billing printer
  final bool kitchen;
  const ThermalPrinterPairingScreen({super.key, this.kitchen = false});

  @override
  State<ThermalPrinterPairingScreen> createState() =>
      _ThermalPrinterPairingScreenState();
}

class _ThermalPrinterPairingScreenState
    extends State<ThermalPrinterPairingScreen> {
  String get _prefKey =>
      widget.kitchen ? kPrefKeyKitchenPrinter : kPrefKeyPairedPrinter;
  List<BluetoothInfo> _devices = [];
  String? _savedMac;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final paired = await PrintBluetoothThermal.pairedBluetooths;
    setState(() {
      _devices = paired;
      // ↓↓ [kept from before] old code, replaced below – safe to delete later
      // [kept from before] _savedMac = prefs.getString(_kPrefKeyPairedPrinter);
      // ↑↑ [kept from before] end
      _savedMac = prefs.getString(_prefKey);
      _loading = false;
    });
  }

  Future<void> _select(BluetoothInfo device) async {
    final prefs = await SharedPreferences.getInstance();
    // ↓↓ [kept from before] old code, replaced below – safe to delete later
    // [kept from before] await prefs.setString(_kPrefKeyPairedPrinter, device.macAdress);
    // ↑↑ [kept from before] end
    await prefs.setString(_prefKey, device.macAdress);
    setState(() {
      _savedMac = device.macAdress;
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          // ↓↓ [kept from before] old code, replaced below – safe to delete later
          // [kept from before] SnackBar(content: Text('${device.name} saved as your printer.')));
          // ↑↑ [kept from before] end
          SnackBar(content: Text(widget.kitchen ? '${device.name} saved as the kitchen (KOT) printer.' : '${device.name} saved as your printer.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        // ↓↓ [kept from before] old code, replaced below – safe to delete later
        // [kept from before] appBar: AppBar(title: const Text('Thermal Printer'), actions: [
        // ↑↑ [kept from before] end
        appBar: AppBar(title: Text(widget.kitchen ? 'Kitchen (KOT) printer' : 'Thermal Printer'), actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
        ]),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _devices.isEmpty
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.bluetooth_disabled,
                        size: 48, color: Colors.grey),
                    const SizedBox(height: 12),
                    const Text('No paired Bluetooth printers found.'),
                    const SizedBox(height: 4),
                    const Text(
                        'Pair the printer in your phone Bluetooth settings first, then tap Refresh.')
                  ]))
                : ListView.builder(
                    itemCount: _devices.length,
                    itemBuilder: (_, i) {
                      final d = _devices[i];
                      final selected = d.macAdress == _savedMac;
                      return ListTile(
                          leading: Icon(
                              selected
                                  ? Icons.check_circle
                                  : Icons.print_outlined,
                              color: selected ? Colors.green : Colors.grey),
                          title: Text(d.name),
                          subtitle: Text(d.macAdress),
                          onTap: () => _select(d));
                    }));
  }
}
