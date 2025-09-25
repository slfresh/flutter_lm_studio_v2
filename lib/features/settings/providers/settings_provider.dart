import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsProvider extends ChangeNotifier {
  static const String _keyLocalIP = 'local_ip';
  static const String _keyTailscaleIP = 'tailscale_ip';
  static const String _keyPort = 'port';
  static const String _keyStreamResponses = 'stream_responses';
  static const String _keyTemperature = 'temperature';
  static const String _keyMaxTokens = 'max_tokens';
  static const String _keyAutoRemoveCancelled = 'auto_remove_cancelled';
  
  String _localIP = '192.168.1.100';
  String _tailscaleIP = '100.64.1.2';
  int _port = 1234;
  bool _streamResponses = true;
  double _temperature = 0.7;
  int _maxTokens = 1000;
  bool _autoRemoveCancelled = false;
  
  String get localIP => _localIP;
  String get tailscaleIP => _tailscaleIP;
  int get port => _port;
  bool get streamResponses => _streamResponses;
  double get temperature => _temperature;
  int get maxTokens => _maxTokens;
  bool get autoRemoveCancelled => _autoRemoveCancelled;
  
  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    
    _localIP = prefs.getString(_keyLocalIP) ?? '192.168.1.100';
    _tailscaleIP = prefs.getString(_keyTailscaleIP) ?? '100.64.1.2';
    _port = prefs.getInt(_keyPort) ?? 1234;
    _streamResponses = prefs.getBool(_keyStreamResponses) ?? true;
    _temperature = prefs.getDouble(_keyTemperature) ?? 0.7;
    _maxTokens = prefs.getInt(_keyMaxTokens) ?? 1000;
    _autoRemoveCancelled = prefs.getBool(_keyAutoRemoveCancelled) ?? false;
    
    notifyListeners();
  }
  
  Future<void> saveSettings({
    required String localIP,
    required String tailscaleIP,
    required int port,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    
    await prefs.setString(_keyLocalIP, localIP);
    await prefs.setString(_keyTailscaleIP, tailscaleIP);
    await prefs.setInt(_keyPort, port);
    
    _localIP = localIP;
    _tailscaleIP = tailscaleIP;
    _port = port;
    
    notifyListeners();
  }
  
  void setStreamResponses(bool value) async {
    _streamResponses = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyStreamResponses, value);
    notifyListeners();
  }
  
  void setTemperature(double value) async {
    _temperature = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyTemperature, value);
    notifyListeners();
  }
  
  void setMaxTokens(int value) async {
    _maxTokens = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyMaxTokens, value);
    notifyListeners();
  }

  void setAutoRemoveCancelled(bool value) async {
    _autoRemoveCancelled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoRemoveCancelled, value);
    notifyListeners();
  }
}