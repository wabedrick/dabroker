import 'package:broker_app/features/admin/data/admin_repository.dart';
import 'package:broker_app/features/admin/providers/deletion_request_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Admin extends Mock implements AdminRepository {}

void main() {
  late _Admin admin;
  setUp(() => admin = _Admin());

  test('needs a reason of at least five characters', () async {
    final notifier = DeletionRequestNotifier(admin);
    expect(DeletionRequestNotifier.reasonValid(' spam '), isFalse);
    expect(await notifier.submit('users', 'u1', 'spam'), isFalse);
    verifyNever(() => admin.requestDeletion(any(), any(), any()));
  });

  test('sends the trimmed reason and reports failures', () async {
    when(
      () => admin.requestDeletion('users', 'u1', 'Fraudulent account'),
    ).thenAnswer((_) async {});
    final notifier = DeletionRequestNotifier(admin);
    expect(
      await notifier.submit('users', 'u1', '  Fraudulent account '),
      isTrue,
    );
    expect(notifier.state, (busy: false, error: null));

    when(
      () => admin.requestDeletion('users', 'u2', 'Duplicate'),
    ).thenThrow(const FormatException('Already requested.'));
    expect(await notifier.submit('users', 'u2', 'Duplicate'), isFalse);
    expect(notifier.state, (busy: false, error: 'Already requested.'));
  });
}
