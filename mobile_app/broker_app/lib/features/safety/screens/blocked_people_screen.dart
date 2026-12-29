import 'package:broker_app/core/widgets/app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/blocked_person.dart';
import '../providers/safety_providers.dart';

class BlockedPeopleScreen extends ConsumerWidget {
  const BlockedPeopleScreen({super.key});

  Future<void> _unblock(
    BuildContext context,
    WidgetRef ref,
    BlockedPerson person,
  ) async {
    final result = await ref
        .read(safetyActionsProvider.notifier)
        .unblock(person.userId, person.name);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showAppSnackBar(
      result.done
          ? AppSnackBar.success(content: Text(result.message))
          : AppSnackBar.error(content: Text(result.message)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(safetyActionsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Blocked people')),
      body: ref
          .watch(blockedPeopleProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('$error', textAlign: TextAlign.center),
                    TextButton(
                      onPressed: () => ref.invalidate(blockedPeopleProvider),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
            data: (people) => people.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        "You haven't blocked anyone. You can block someone "
                        'from their listing, review or conversation.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      for (final person in people)
                        ListTile(
                          leading: CircleAvatar(
                            child: Text(
                              person.name.isEmpty
                                  ? '?'
                                  : person.name.characters.first.toUpperCase(),
                            ),
                          ),
                          title: Text(person.name),
                          trailing: TextButton(
                            onPressed: busy
                                ? null
                                : () => _unblock(context, ref, person),
                            child: const Text('Unblock'),
                          ),
                        ),
                    ],
                  ),
          ),
    );
  }
}
