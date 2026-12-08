import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/register_repository.dart';
import 'data/register_store.dart';
import 'ui/app_scope.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // If the phone will not give the app storage, it still opens and still
  // counts — it just cannot keep anything, and the home screen says so.
  RegisterRepository repository;
  try {
    repository = RegisterRepository(await SharedPreferences.getInstance());
  } on Exception {
    repository = RegisterRepository.unavailable();
  }

  runApp(DdGuardApp(store: RegisterStore(repository)));
}

class DdGuardApp extends StatefulWidget {
  const DdGuardApp({required this.store, super.key});

  final RegisterStore store;

  @override
  State<DdGuardApp> createState() => _DdGuardAppState();
}

class _DdGuardAppState extends State<DdGuardApp> {
  @override
  void dispose() {
    widget.store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RegisterScope(
      notifier: widget.store,
      child: MaterialApp(
        title: 'D&D Guard',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: const HomeScreen(),
      ),
    );
  }
}
