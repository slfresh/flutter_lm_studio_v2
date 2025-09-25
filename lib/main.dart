import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'features/chat/providers/chat_provider.dart';
import 'features/settings/providers/settings_provider.dart';
import 'features/chat/screens/chat_screen.dart';

void main() {
  runApp(const LMStudioApp());
}

class LMStudioApp extends StatelessWidget {
  const LMStudioApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => ChatProvider()),
      ],
      child: MaterialApp(
        title: 'LM Studio Client',
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.indigo,
            brightness: Brightness.light,
          ),
          useMaterial3: true,
        ),
        darkTheme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.indigo,
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
        ),
        themeMode: ThemeMode.system,
        home: const ChatScreen(),
      ),
    );
  }
}
