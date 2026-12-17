import 'package:broker_app/data/models/lodging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'lodging_list_provider.dart';

/// One lodging by ID, for routes that carry only the ID (links).
final lodgingByIdProvider = FutureProvider.autoDispose.family<Lodging, String>(
  (ref, id) => ref.watch(lodgingRepositoryProvider).fetchLodgingDetail(id),
);
