import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/marketplace_verification.dart';
import '../repositories/verification_repository.dart';

class VerificationState {
  VerificationState({
    this.overview = const AsyncLoading(),
    this.requirements = const AsyncLoading(),
    Iterable<EvidenceFile> documents = const [],
    this.consent = false,
    this.updateIdentity = false,
    this.busy = false,
    this.commandError,
  }) : documents = List.unmodifiable(documents);
  final AsyncValue<VerificationOverview> overview;
  final AsyncValue<EvidenceRequirements> requirements;
  final List<EvidenceFile> documents;
  final bool consent;
  final bool updateIdentity;
  final bool busy;
  final String? commandError;

  EvidencePolicy? get policy => overview.valueOrNull?.policy;

  bool get canAddDocument {
    final maximum = requirements.valueOrNull?.maximumDocuments ?? 4;
    return !busy && documents.length < maximum;
  }

  bool get canSubmit {
    final rule = requirements.valueOrNull;
    return !busy &&
        consent &&
        policy != null &&
        rule != null &&
        documents.length >= rule.minimumDocuments &&
        documents.length <= rule.maximumDocuments;
  }

  VerificationState copyWith({
    AsyncValue<VerificationOverview>? overview,
    AsyncValue<EvidenceRequirements>? requirements,
    Iterable<EvidenceFile>? documents,
    bool? consent,
    bool? updateIdentity,
    bool? busy,
    String? Function()? commandError,
  }) => VerificationState(
    overview: overview ?? this.overview,
    requirements: requirements ?? this.requirements,
    documents: documents ?? this.documents,
    consent: consent ?? this.consent,
    updateIdentity: updateIdentity ?? this.updateIdentity,
    busy: busy ?? this.busy,
    commandError: commandError == null ? this.commandError : commandError(),
  );
}

class VerificationController extends StateNotifier<VerificationState> {
  VerificationController(this._repository, this.target)
    : super(
        VerificationState(
          requirements: target.kind.hasListingRequirements
              ? const AsyncLoading()
              : AsyncData(EvidenceRequirements.general),
        ),
      );
  final VerificationRepository _repository;
  final VerificationTarget target;
  int _overviewGeneration = 0;
  int _requirementsGeneration = 0;

  Future<void> loadOverview() async {
    if (!mounted) return;
    final generation = ++_overviewGeneration;
    state = state.copyWith(
      overview: const AsyncLoading<VerificationOverview>().copyWithPrevious(
        state.overview,
      ),
    );
    try {
      final result = await _repository.overview();
      if (!mounted || generation != _overviewGeneration) return;
      // Consent applies to one storage policy; a changed policy needs a
      // fresh agreement.
      final policyChanged = result.policy != state.policy;
      state = state.copyWith(
        overview: AsyncData(result),
        consent: policyChanged ? false : state.consent,
      );
    } catch (error, stack) {
      if (!mounted || generation != _overviewGeneration) return;
      state = state.copyWith(
        overview: AsyncError<VerificationOverview>(
          error,
          stack,
        ).copyWithPrevious(state.overview),
      );
    }
  }

  Future<void> loadRequirements() async {
    if (!mounted || !target.kind.hasListingRequirements) return;
    final generation = ++_requirementsGeneration;
    state = state.copyWith(requirements: const AsyncLoading());
    try {
      final subject = target.subject;
      if (subject == null) {
        throw const VerificationFailure('This listing could not be found.');
      }
      final result = await _repository.requirements(target.kind, subject);
      if (!mounted || generation != _requirementsGeneration) return;
      state = state.copyWith(requirements: AsyncData(result));
    } catch (error, stack) {
      if (!mounted || generation != _requirementsGeneration) return;
      state = state.copyWith(requirements: AsyncError(error, stack));
    }
  }

  void addDocument(EvidenceFile file) {
    if (!mounted || !state.canAddDocument) return;
    state = state.copyWith(documents: [...state.documents, file]);
  }

  void clearDocuments() {
    if (!mounted || state.busy) return;
    state = state.copyWith(documents: const []);
  }

  void setConsent(bool value) {
    if (!mounted || state.busy) return;
    state = state.copyWith(consent: value);
  }

  void startIdentityUpdate() {
    if (!mounted) return;
    state = state.copyWith(updateIdentity: true);
  }

  Future<bool> sendEmailCode() => _command(_repository.sendEmailCode);

  Future<bool> verifyEmail(String code) {
    final trimmed = code.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(trimmed)) return Future.value(false);
    return _command(() async {
      await _repository.verifyEmail(trimmed);
      final current = state.overview.valueOrNull;
      if (!mounted || current == null) return;
      state = state.copyWith(
        overview: AsyncData(current.copyWith(emailVerified: true)),
      );
    });
  }

  Future<bool> submit() {
    final policy = state.policy;
    if (!state.canSubmit || policy == null) return Future.value(false);
    final documents = state.documents;
    return _command(() async {
      await _repository.submit(
        target,
        consentVersion: policy.version,
        documents: documents,
      );
      if (!mounted) return;
      state = state.copyWith(
        documents: const [],
        updateIdentity: false,
        consent: false,
      );
      unawaited(loadOverview());
    });
  }

  Future<bool> _command(Future<void> Function() action) async {
    if (!mounted || state.busy) return false;
    state = state.copyWith(busy: true, commandError: () => null);
    try {
      await action();
      if (mounted) state = state.copyWith(busy: false);
      return mounted;
    } catch (error) {
      if (!mounted) return false;
      final failure = error is VerificationFailure ? error : null;
      state = state.copyWith(
        busy: false,
        commandError: () =>
            failure?.message ?? 'Could not complete the request.',
      );
      if (failure?.consentExpired ?? false) {
        // The agreement no longer matches the server policy. Hide the old
        // policy and ask again once the current one is loaded.
        final current = state.overview.valueOrNull;
        state = state.copyWith(
          consent: false,
          overview: current == null ? null : AsyncData(current.withoutPolicy()),
        );
        await loadOverview();
      }
      return false;
    }
  }
}
