import 'dart:math' as math;
import 'package:broker_app/core/models/listing_photo_draft.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/utils/image_helper.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// Older backends keep ordinary uploads working and do not expose unsupported controls.
final photoOrderingProvider = FutureProvider.autoDispose<bool>((ref) async {
  try {
    final response = await ref
        .read(dioClientProvider)
        .dio
        .get('/photo-capabilities')
        .timeout(const Duration(seconds: 5));
    return response.data is Map && response.data['ordering'] == true;
  } catch (_) {
    return false;
  }
});

class ListingPhotoEditor extends StatelessWidget {
  const ListingPhotoEditor({
    super.key,
    required this.draft,
    required this.onAdd,
  });
  final ListingPhotoDraft draft;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: draft,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Your first photo is the cover. Changes are applied when you save the listing.',
        ),
        if (draft.canArrange)
          const Text(
            'Use photo options to choose your cover or change the order.',
          ),
        const SizedBox(height: 16),
        if (draft.items.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Add clear photos that show the space and its surroundings.',
            ),
          ),
        if (draft.items.isNotEmpty)
          SizedBox(
            height: math.min(
              MediaQuery.sizeOf(context).height * .5,
              draft.items.length * 144.0,
            ),
            child: ListView.builder(
              primary: false,
              itemCount: draft.items.length,
              itemBuilder: (context, index) {
                final photo = draft.items[index];
                return Card(
                  key: ValueKey(photo.key),
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox.square(
                            dimension: 80,
                            child: _PhotoPreview(photo: photo),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                index == 0
                                    ? 'Cover photo'
                                    : 'Photo ${index + 1}',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                photo.error != null
                                    ? 'Upload needs a retry'
                                    : photo.mediaId != null ||
                                          photo.file == null
                                    ? 'Saved photo'
                                    : draft.busy && photo.attempted
                                    ? 'Uploading…'
                                    : 'Ready to upload',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              if (photo.file != null)
                                ValueListenableBuilder<double>(
                                  valueListenable: photo.progress,
                                  builder: (_, value, _) =>
                                      value > 0 && value < 1
                                      ? Padding(
                                          padding: const EdgeInsets.only(
                                            top: 8,
                                          ),
                                          child: LinearProgressIndicator(
                                            value: value,
                                            semanticsLabel:
                                                'Photo upload progress',
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                            ],
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Photo ${index + 1} options',
                          enabled:
                              !draft.busy &&
                              (photo.file != null || photo.mediaId != null),
                          onSelected: (action) {
                            if (action == 'cover') draft.move(index, 0);
                            if (action == 'up') draft.move(index, index - 1);
                            if (action == 'down') draft.move(index, index + 1);
                            if (action == 'remove') draft.remove(photo);
                          },
                          itemBuilder: (_) => [
                            if (draft.canArrange && index > 0)
                              const PopupMenuItem(
                                value: 'cover',
                                child: Text('Make cover photo'),
                              ),
                            if (draft.canArrange && index > 0)
                              const PopupMenuItem(
                                value: 'up',
                                child: Text('Move earlier'),
                              ),
                            if (draft.canArrange &&
                                index < draft.items.length - 1)
                              const PopupMenuItem(
                                value: 'down',
                                child: Text('Move later'),
                              ),
                            if (photo.file != null || photo.mediaId != null)
                              const PopupMenuItem(
                                value: 'remove',
                                child: Text('Remove photo'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        OutlinedButton.icon(
          onPressed: draft.busy ? null : onAdd,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: const Text('Add photos'),
        ),
      ],
    ),
  );
}

class _PhotoPreview extends StatelessWidget {
  const _PhotoPreview({required this.photo});
  final DraftPhoto photo;
  @override
  Widget build(BuildContext context) {
    final width = (80 * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(
      80,
      512,
    );
    final colors = Theme.of(context).colorScheme;
    final fallback = ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(Icons.image_outlined, color: colors.onSurfaceVariant),
      ),
    );
    if (photo.file != null) {
      return Image.file(
        photo.file!,
        fit: BoxFit.cover,
        cacheWidth: width,
        errorBuilder: (_, __, ___) => fallback,
      );
    }
    return CachedNetworkImage(
      imageUrl: ImageHelper.fixUrl(photo.thumbnail ?? photo.url ?? ''),
      fit: BoxFit.cover,
      memCacheWidth: width,
      placeholder: (_, __) => fallback,
      errorWidget: (_, __, ___) => fallback,
    );
  }
}

class ListingPhotoSaveStatus extends StatelessWidget {
  const ListingPhotoSaveStatus({
    super.key,
    required this.draft,
    required this.onRetry,
    required this.isSaving,
  });
  final ListingPhotoDraft draft;
  final VoidCallback onRetry;
  final bool isSaving;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: draft,
    builder: (context, _) => !draft.busy && draft.error == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (draft.busy)
                  const LinearProgressIndicator(
                    semanticsLabel: 'Saving listing photos',
                  ),
                Text(
                  draft.error == null
                      ? draft.status
                      : 'Save interrupted. Completed uploads are kept. Retry to finish.',
                  textAlign: TextAlign.center,
                ),
                if (draft.error != null)
                  TextButton(
                    onPressed: isSaving ? null : onRetry,
                    child: const Text('Retry save'),
                  ),
              ],
            ),
          ),
  );
}
