import 'package:flutter/material.dart';

import 'ui/board_screen.dart';

class AacApp extends StatelessWidget {
  const AacApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ethiopian AAC',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF1E88E5),
        fontFamily: 'NotoSansEthiopic',
      ),
      home: const BoardScreen(),
    );
  }
}
