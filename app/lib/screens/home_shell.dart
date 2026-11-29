import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../features/hub_screen.dart';
import 'chat/conversations_screen.dart';
import 'home/home_screen.dart';
import 'profile/profile_screen.dart';
import 'rooms/rooms_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  static void goTo(BuildContext context, int index) =>
      context.findAncestorStateOfType<_HomeShellState>()?._select(index);

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  void _select(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    // "اكتشف" فيها كل المميزات متنظمة في 4 أقسام (والخروجات بقت جواها)
    const pages = [HomeScreen(), RoomsScreen(), ConversationsScreen(), HubScreen(), ProfileScreen()];
    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _select,
        backgroundColor: AppColors.card,
        indicatorColor: AppColors.lavender,
        height: 68,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded, color: AppColors.primary), label: 'الرئيسية'),
          NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups_rounded, color: AppColors.primary), label: 'الدواير'),
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline_rounded), selectedIcon: Icon(Icons.chat_bubble_rounded, color: AppColors.primary), label: 'رسايلي'),
          NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore_rounded, color: AppColors.primary), label: 'اكتشف'),
          NavigationDestination(icon: Icon(Icons.person_outline_rounded), selectedIcon: Icon(Icons.person_rounded, color: AppColors.primary), label: 'حسابي'),
        ],
      ),
    );
  }
}
