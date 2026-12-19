import 'package:flutter/material.dart';

import '../../core/entry.dart';
import '../../l10n/strings.dart';
import 'media.dart';

/// Attachments of an entry: photo/video grid, then audio players, then other files.
class AttachmentGallery extends StatelessWidget {
  const AttachmentGallery({super.key, required this.entry, required this.attachments, this.onDelete});
  final Entry entry;
  final List<Attachment> attachments;
  final ValueChanged<Attachment>? onDelete;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final visual = attachments.where((a) => a.type == AttachmentType.photo || a.type == AttachmentType.video).toList();
    final coverId = onDelete == null ? null : entry.cover?.id;
    final audio = attachments.where((a) => a.type == AttachmentType.audio).toList();
    final files = attachments.where((a) => a.type == AttachmentType.file).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (visual.isNotEmpty)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: visual.length == 1 ? 1 : (visual.length == 2 || visual.length == 4 ? 2 : 3),
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              childAspectRatio: visual.length == 1 ? 4 / 3 : 1,
            ),
            itemCount: visual.length,
            itemBuilder: (context, i) {
              final a = visual[i];
              return GestureDetector(
                onTap: () => openAttachment(context, a, entry.attachments),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (a.type == AttachmentType.photo)
                      EncryptedThumb(a, key: ValueKey(a.id))
                    else if (a.round)
                      Center(
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: ClipOval(
                            child: Stack(
                              fit: StackFit.expand,
                              alignment: Alignment.center,
                              children: [
                                EncryptedThumb(a, key: ValueKey(a.id), radius: 0),
                                const ColoredBox(color: Colors.black26),
                                const Center(
                                  child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 42),
                                ),
                                if (a.durationMs != null)
                                  Align(
                                    alignment: const Alignment(0, .72),
                                    child: Text(
                                      formatDuration(Duration(milliseconds: a.durationMs!)),
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          gradient: LinearGradient(colors: [cs.primaryContainer, cs.tertiaryContainer]),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.play_circle_fill_rounded, size: 44, color: cs.onPrimaryContainer),
                            const SizedBox(height: 6),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Text(
                                a.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: cs.onPrimaryContainer),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (a.id == coverId)
                      PositionedDirectional(
                        start: 6,
                        bottom: 6,
                        child: Tooltip(
                          message: tr('cover'),
                          child: const CircleAvatar(
                            backgroundColor: Colors.black54,
                            radius: 14,
                            child: Icon(Icons.star_rounded, color: Colors.white, size: 20),
                          ),
                        ),
                      ),
                    if (onDelete != null)
                      PositionedDirectional(
                        top: 4,
                        end: 4,
                        child: IconButton.filledTonal(
                          visualDensity: VisualDensity.compact,
                          onPressed: () => onDelete!(a),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        for (final a in audio) ...[
          const SizedBox(height: 8),
          AudioTile(a, key: ValueKey(a.id), onDelete: onDelete == null ? null : () => onDelete!(a)),
        ],
        for (final a in files) ...[
          const SizedBox(height: 8),
          ListTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            tileColor: cs.surfaceContainerHigh,
            leading: Icon(iconFor(a.type)),
            title: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(_size(a.size)),
            onTap: () => shareAttachment(context, a),
            trailing: onDelete == null
                ? const Icon(Icons.ios_share_rounded)
                : IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => onDelete!(a)),
          ),
        ],
      ],
    );
  }

  static String _size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}

/// Changes apply immediately so auto-lock also saves the last drag.
class PhotoOrderSheet extends StatefulWidget {
  const PhotoOrderSheet({super.key, required this.entry, required this.onChanged});
  final Entry entry;
  final VoidCallback onChanged;

  @override
  State<PhotoOrderSheet> createState() => _PhotoOrderSheetState();
}

class _PhotoOrderSheetState extends State<PhotoOrderSheet> {
  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final photos = entry.photos.toList();
    final cover = entry.cover;
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(tr('photo_order'), style: Theme.of(context).textTheme.titleLarge),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Text(tr('photo_order_hint'), style: TextStyle(color: cs.onSurfaceVariant)),
          ),
          Flexible(
            child: ReorderableListView.builder(
              shrinkWrap: true,
              buildDefaultDragHandles: false,
              itemCount: photos.length,
              onReorderItem: (from, to) {
                setState(() => entry.reorderPhotos(from, to));
                widget.onChanged();
              },
              itemBuilder: (context, i) {
                final photo = photos[i];
                final selected = photo == cover;
                return ListTile(
                  key: ValueKey(photo.id),
                  contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 8),
                  leading: EncryptedThumb(photo, size: 56, radius: 10),
                  minTileHeight: 76,
                  title: Text(photo.name, overflow: TextOverflow.ellipsis, maxLines: 1),
                  subtitle: selected ? Text(tr('cover'), style: TextStyle(color: cs.primary)) : null,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: tr('set_cover'),
                        color: cs.primary,
                        icon: Icon(selected ? Icons.star_rounded : Icons.star_outline_rounded),
                        onPressed: () {
                          setState(() => entry.coverId = photo.id);
                          widget.onChanged();
                        },
                      ),
                      ReorderableDragStartListener(
                        index: i,
                        child: const ColoredBox(
                          color: Colors.transparent,
                          child: SizedBox.square(dimension: 48, child: Icon(Icons.drag_handle_rounded)),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: () => Navigator.pop(context), child: Text(tr('done'))),
            ),
          ),
        ],
      ),
    );
  }
}
