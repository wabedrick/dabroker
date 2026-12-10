import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'theme_provider.dart';

class ThemeModeTile extends ConsumerWidget {
  const ThemeModeTile({super.key});

  static const _labels = {
    ThemeMode.light: 'Light',
    ThemeMode.dark: 'Dark',
    ThemeMode.system: 'System',
  };
  static const _icons = {
    ThemeMode.light: Icons.light_mode_outlined,
    ThemeMode.dark: Icons.dark_mode_outlined,
    ThemeMode.system: Icons.brightness_auto_outlined,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(themeModeProvider);
    return ListTile(
      leading: Icon(_icons[selected]),
      title: const Text('Appearance'),
      trailing: Text(_labels[selected]!),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        builder: (context) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Choose appearance'),
                ),
                for (final mode in _labels.keys)
                  ListTile(
                    leading: Icon(_icons[mode]),
                    title: Text(_labels[mode]!),
                    selected: mode == selected,
                    trailing: mode == selected ? const Icon(Icons.check) : null,
                    onTap: () {
                      Navigator.pop(context);
                      ref.read(themeModeProvider.notifier).setThemeMode(mode);
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
