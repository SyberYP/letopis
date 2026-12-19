import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../core/entry.dart';
import '../../core/store.dart';
import '../../l10n/strings.dart';

const roundVideoLimit = Duration(minutes: 1);

/// Move the system camera's temporary result under the diary's lock cleanup.
Future<File> stageClip(File source, Directory temp, {required bool move}) async {
  await temp.create(recursive: true);
  final name = source.uri.pathSegments.last;
  final ext = mimeFromName(name).startsWith('video/') ? name.split('.').last.toLowerCase() : 'mp4';
  final path = '${temp.path}/circle-${newId()}.$ext';
  if (move) {
    try {
      return await source.rename(path);
    } on FileSystemException {
      // Some cameras return a cache file on another volume.
    }
  }
  final copy = await source.copy(path);
  if (move) await source.delete();
  return copy;
}

Future<Uint8List?> videoThumbnail(File file) async {
  if (!Platform.isAndroid) return null;
  try {
    return await const MethodChannel('letopis/secure')
        .invokeMethod<Uint8List>('videoThumbnail', file.uri.pathSegments.last);
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

/// The original video stays intact, including when sharing with another app.
class RoundPlayer extends StatelessWidget {
  const RoundPlayer(this.controller, {super.key});
  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) {
    final size = controller.value.size;
    return GestureDetector(
      onTap: () => controller.value.isPlaying ? controller.pause() : controller.play(),
      child: AspectRatio(
        aspectRatio: 1,
        child: ClipOval(
          child: Stack(
            fit: StackFit.expand,
            children: [
              FittedBox(
                fit: BoxFit.cover,
                child: SizedBox.fromSize(size: size, child: VideoPlayer(controller)),
              ),
              ValueListenableBuilder(
                valueListenable: controller,
                builder: (_, value, _) => value.isPlaying
                    ? const SizedBox.shrink()
                    : const Center(child: Icon(Icons.play_circle_fill_rounded, size: 64, color: Colors.white70)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RoundPreview extends StatefulWidget {
  const RoundPreview(this.file, {super.key});
  final File file;

  @override
  State<RoundPreview> createState() => _RoundPreviewState();
}

class _RoundPreviewState extends State<RoundPreview> {
  late final _controller = VideoPlayerController.file(widget.file);
  late final Future<void> _ready;

  @override
  void initState() {
    super.initState();
    _ready = _controller.initialize();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: FutureBuilder<void>(
          future: _ready,
          builder: (context, snap) {
            final duration = _controller.value.duration;
            final ready = snap.connectionState == ConnectionState.done;
            final failed = snap.hasError || (ready && duration <= Duration.zero);
            final valid = ready && !failed && duration <= roundVideoLimit;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(tr('round_video'), style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 16),
                if (failed)
                  Text(tr('open_file_error'))
                else if (!ready)
                  const CircularProgressIndicator()
                else if (!valid)
                  Text(tr('round_too_long'))
                else ...[
                  ConstrainedBox(constraints: const BoxConstraints(maxWidth: 300), child: RoundPlayer(_controller)),
                  VideoProgressIndicator(
                    _controller,
                    allowScrubbing: true,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  Text(tr('round_original'), textAlign: TextAlign.center),
                ],
                const SizedBox(height: 16),
                Wrap(
                  spacing: 16,
                  children: [
                    TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('cancel'))),
                    FilledButton.icon(
                      onPressed: valid ? () => Navigator.pop(context, duration) : null,
                      icon: const Icon(Icons.check_rounded),
                      label: Text(tr('save')),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
