import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../../chat/providers/chat_provider.dart';
import '../../../config/your_config.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _localIPController = TextEditingController();
  final _tailscaleIPController = TextEditingController();
  final _portController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  
  @override
  void initState() {
    super.initState();
    _loadSettingsWithDefaults();
  }
  
  Future<void> _loadSettingsWithDefaults() async {
    final settings = context.read<SettingsProvider>();
    await settings.loadSettings();
    
    // Use your specific IPs as defaults
    _localIPController.text = settings.localIP.isEmpty 
        ? '192.168.178.24'  // Update this with your actual local IP
        : settings.localIP;
    _tailscaleIPController.text = settings.tailscaleIP.isEmpty 
        ? MyDeviceConfig.GAMING_PC_TAILSCALE_IP  // Your Gaming PC IP
        : settings.tailscaleIP;
    _portController.text = settings.port == 0 
        ? MyDeviceConfig.LM_STUDIO_PORT.toString() 
        : settings.port.toString();
  }
  
  Future<void> _saveSettings() async {
    if (!_formKey.currentState!.validate()) return;
    
    final settings = context.read<SettingsProvider>();
    await settings.saveSettings(
      localIP: _localIPController.text,
      tailscaleIP: _tailscaleIPController.text,
      port: int.parse(_portController.text),
    );
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Settings saved')),
      );
      
      // Reinitialize chat provider with new settings
      await context.read<ChatProvider>().initialize();
      
      Navigator.pop(context);
    }
  }
  
  Future<void> _testConnection() async {
    final chatProvider = context.read<ChatProvider>();
    await chatProvider.testConnection();
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            chatProvider.isConnected 
                ? 'Connection successful!' 
                : 'Connection failed: ${chatProvider.error}'
          ),
          backgroundColor: chatProvider.isConnected 
              ? Colors.green 
              : Colors.red,
        ),
      );
    }
  }
  
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Network Configuration',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _localIPController,
                      decoration: const InputDecoration(
                        labelText: 'Local IP Address',
                        hintText: '192.168.1.100',
                        prefixIcon: Icon(Icons.wifi),
                      ),
                      validator: _validateIP,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _tailscaleIPController,
                      decoration: const InputDecoration(
                        labelText: 'Tailscale IP Address',
                        hintText: '100.64.1.2',
                        prefixIcon: Icon(Icons.vpn_key),
                      ),
                      validator: _validateIP,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _portController,
                      decoration: const InputDecoration(
                        labelText: 'Port',
                        hintText: '1234',
                        prefixIcon: Icon(Icons.settings_ethernet),
                      ),
                      keyboardType: TextInputType.number,
                      validator: _validatePort,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Model Settings',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 16), // Updated
                    Consumer<ChatProvider>(
                      builder: (context, provider, _) {
                        if (provider.availableModels.isEmpty) {
                          return const Text('No models available');
                        }
                        
                        return DropdownButtonFormField<String>(
                          value: provider.selectedModel,
                          decoration: const InputDecoration(
                            labelText: 'Selected Model',
                            prefixIcon: Icon(Icons.psychology),
                          ),
                          items: provider.availableModels.map((model) {
                            return DropdownMenuItem(
                              value: model,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: MediaQuery.of(context).size.width * 0.55,
                                ),
                                child: Text(
                                  model,
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              ),
                            );
                          }).toList(),
                          onChanged: (value) {
                            if (value != null) {
                              provider.selectModel(value);
                            }
                          },
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    Consumer<SettingsProvider>(
                      builder: (context, settings, _) {
                        return Column(
                          children: [
                            SwitchListTile(
                              title: const Text('Stream Responses'),
                              subtitle: const Text(
                                'Show responses as they are generated'
                              ),
                              value: settings.streamResponses,
                              onChanged: (value) {
                                settings.setStreamResponses(value);
                              },
                            ),
                            SwitchListTile(
                              title: const Text('Auto-remove cancelled partials'),
                              subtitle: const Text('When you press Stop, remove the partial reply'),
                              value: settings.autoRemoveCancelled,
                              onChanged: (value) {
                                settings.setAutoRemoveCancelled(value);
                              },
                            ),
                            ListTile(
                              title: const Text('Temperature'),
                              subtitle: Slider(
                                value: settings.temperature,
                                min: 0.0,
                                max: 2.0,
                                divisions: 20,
                                label: settings.temperature.toStringAsFixed(1),
                                onChanged: (value) {
                                  settings.setTemperature(value);
                                },
                              ),
                            ),
                            ListTile(
                              title: const Text('Max Tokens'),
                              subtitle: Slider(
                                value: settings.maxTokens.toDouble(),
                                min: 100,
                                max: 4000,
                                divisions: 39,
                                label: settings.maxTokens.toString(),
                                onChanged: (value) {
                                  settings.setMaxTokens(value.toInt());
                                },
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Wrap(
              alignment: WrapAlignment.spaceEvenly,
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  onPressed: _testConnection,
                  icon: const Icon(Icons.wifi_tethering),
                  label: const Text('Test Connection'),
                ),
                FilledButton.icon(
                  onPressed: _saveSettings,
                  icon: const Icon(Icons.save),
                  label: const Text('Save Settings'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Instructions',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '1. Start LM Studio and load a model\n'
                      '2. In LM Studio, go to Developer tab\n'
                      '3. Set network interface to 0.0.0.0\n'
                      '4. Note the port number (default: 1234)\n'
                      '5. Find your local IP: ipconfig (Windows) or ifconfig (Mac/Linux)\n'
                      '6. For Tailscale IP, check your Tailscale admin panel\n'
                      '7. Enter the IPs above and test connection',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  String? _validateIP(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please enter an IP address';
    }
    
    final ipRegex = RegExp(
      r'^(\d{1,3}\.){3}\d{1,3}$',
    );
    
    if (!ipRegex.hasMatch(value)) {
      return 'Please enter a valid IP address';
    }
    
    final parts = value.split('.');
    for (final part in parts) {
      final num = int.parse(part);
      if (num < 0 || num > 255) {
        return 'Invalid IP address';
      }
    }
    
    return null;
  }
  
  String? _validatePort(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please enter a port number';
    }
    
    final port = int.tryParse(value);
    if (port == null || port < 1 || port > 65535) {
      return 'Please enter a valid port (1-65535)';
    }
    
    return null;
  }
  
  @override
  void dispose() {
    _localIPController.dispose();
    _tailscaleIPController.dispose();
    _portController.dispose();
    super.dispose();
  }
}