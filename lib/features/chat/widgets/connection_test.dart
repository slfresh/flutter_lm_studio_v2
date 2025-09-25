import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import '../../../config/your_config.dart';

class QuickConnectionTest extends StatefulWidget {
  const QuickConnectionTest({super.key});
  
  @override
  State<QuickConnectionTest> createState() => _QuickConnectionTestState();
}

class _QuickConnectionTestState extends State<QuickConnectionTest> {
  String _status = 'Not tested';
  bool _isTesting = false;
  
  Future<void> _testConnection() async {
    setState(() {
      _isTesting = true;
      _status = 'Testing...';
    });
    
    final dio = Dio();
    dio.options.connectTimeout = const Duration(seconds: 5);
    
    try {
      // Test Tailscale connection to your Gaming PC
      final response = await dio.get(
        '${MyDeviceConfig.TAILSCALE_SERVER_URL}/v1/models'
      );
      
      if (response.statusCode == 200) {
        final models = response.data['data'] as List;
        setState(() {
          _status = '✅ Connected to Gaming PC!\n'
              '🤖 Model: ${MyDeviceConfig.DEFAULT_MODEL}\n'
              '📡 Via Tailscale: ${MyDeviceConfig.GAMING_PC_TAILSCALE_IP}\n'
              '🎮 Models available: ${models.length}';
        });
      }
    } catch (e) {
      setState(() {
        _status = '❌ Connection failed\n'
            'Make sure:\n'
            '1. LM Studio is running on Gaming PC\n'
            '2. Tailscale is active on both devices\n'
            '3. Server is at ${MyDeviceConfig.TAILSCALE_SERVER_URL}\n'
            'Error: ${e.toString()}';
      });
    } finally {
      setState(() => _isTesting = false);
    }
  }
  
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '🎮 Gaming PC Connection Test',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            Text(_status),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _isTesting ? null : _testConnection,
              icon: _isTesting 
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.wifi_tethering),
              label: Text(_isTesting ? 'Testing...' : 'Test Connection'),
            ),
          ],
        ),
      ),
    );
  }
}