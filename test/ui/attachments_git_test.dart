import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:letopis/core/entry.dart';
import 'package:letopis/l10n/strings.dart';
import 'package:letopis/main.dart';
import 'package:letopis/ui/editor_screen.dart';
import 'package:letopis/ui/settings/git_settings_screen.dart';
import 'package:letopis/ui/widgets/attachments.dart';
import 'package:letopis/ui/widgets/entry_card.dart';
import 'package:letopis/ui/widgets/entry_tile.dart';
import 'package:letopis/ui/widgets/media.dart';
import 'package:letopis/ui/widgets/round_video.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'harness.dart';

class _Camera extends ImagePickerPlatform {
  _Camera(this.file);
  final File file;

  @override
  Future<XFile?> getVideo({
    required ImageSource source,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    Duration? maxDuration,
  }) async {
    expect(source, ImageSource.camera);
    expect(preferredCameraDevice, CameraDevice.front);
    expect(maxDuration, const Duration(seconds: 60));
    return XFile(file.path);
  }
}

class _Player extends VideoPlayerPlatform {
  int seconds = 61;
  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async => 1;
  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream.value(
    VideoEvent(
      eventType: VideoEventType.initialized,
      size: const Size(720, 1280),
      duration: Duration(seconds: seconds),
    ),
  );
  @override
  Future<void> dispose(int playerId) async {}
  @override
  Future<void> pause(int playerId) async {}
  @override
  Future<void> play(int playerId) async {}
  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Widget buildView(int playerId) => const ColoredBox(color: Colors.blue);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('reorder photos and choose a cover independently, then lock and reopen', (tester) async {
    final app = (await tester.runAsync(makeApp))!;
    final entry = Entry.create()
      ..attachments = [
        for (final id in ['one', 'two', 'three'])
          Attachment(id: id, type: AttachmentType.photo, name: '$id.jpg', mime: 'image/jpeg'),
      ];
    await tester.runAsync(() async {
      await app.createVault('test-123');
      await app.saveEntry(entry);
    });
    await tester.pumpWidget(LetopisApp(state: app));
    await settle(tester);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute(builder: (_) => EditorScreen(entry: entry)));
    await tester.pumpAndSettle();
    expect(find.byTooltip(tr('round_video')), findsOneWidget);
    await tester.ensureVisible(find.text(tr('photo_order')));
    await tester.tap(find.text(tr('photo_order')));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoOrderSheet), findsOneWidget);
    await tester.tap(find.byTooltip(tr('set_cover')).last);
    await tester.pumpAndSettle();
    final drag = await tester.startGesture(tester.getCenter(find.byType(ReorderableDragStartListener).first));
    await tester.pump();
    await drag.moveBy(const Offset(0, 25));
    await tester.pump();
    await drag.moveBy(const Offset(0, 40));
    await tester.pump(const Duration(milliseconds: 240));
    await drag.up();
    await tester.pumpAndSettle();
    expect(tester.widget<PhotoOrderSheet>(find.byType(PhotoOrderSheet)).entry.photos.first.id, 'two');
    await settle(tester, until: () => !app.busy);
    await tester.runAsync(() async {
      await app.lock();
      await app.unlock('test-123');
    });
    await settle(tester);
    final stored = app.entries.single;
    expect(stored.photos.map((a) => a.id), ['two', 'one', 'three']);
    expect(stored.coverId, 'three');
    nav.popUntil((r) => r.isFirst);
    await tester.pumpAndSettle();
    for (final type in [EntryCard, EntryTile]) {
      if (type == EntryTile) {
        await tester.tap(find.byTooltip(tr('view_tiles')));
        await tester.pumpAndSettle();
      }
      final shown = find.descendant(of: find.byType(type), matching: find.byType(EncryptedThumb));
      expect(tester.widget<EncryptedThumb>(shown.first).attachment.id, 'three');
    }
  });

  testWidgets('GitHub setup validates a pasted URL and only saves on explicit action', (tester) async {
    final app = (await tester.runAsync(makeApp))!;
    await tester.runAsync(() => app.createVault('test-123'));
    await tester.pumpWidget(LetopisApp(state: app));
    await settle(tester);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute(builder: (_) => const GitSettingsScreen()));
    await tester.pumpAndSettle();
    expect(find.text(tr('git_new_token')), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField).first).obscureText, isTrue);
    await tester.enterText(find.byType(TextField).first, 'test-token');
    await tester.enterText(find.byType(TextField).at(1), 'https://other.test/user/repo');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text(tr('save')), 200, scrollable: find.byType(Scrollable).first);
    final save = find.widgetWithText(TextButton, tr('save'));
    expect(tester.widget<TextButton>(save).onPressed, isNull);
    await tester.enterText(find.byType(TextField).at(1), 'https://github.com/user/repo.git');
    await tester.pumpAndSettle();
    expect(app.git.isConfigured, isFalse);
    await tester.ensureVisible(save);
    await tester.tap(save);
    await settle(tester, until: () => find.byType(GitSettingsScreen).evaluate().isEmpty);
    expect(app.git.token, 'test-token');
    expect(app.git.label, 'user/repo');
    expect(app.git.plain, isFalse);
    expect(app.git.branch, 'main');
    expect(app.git.dir, 'letopis');
    await tester.runAsync(() async {
      await app.lock();
      await app.unlock('test-123');
    });
    expect(app.git.token, 'test-token');
  });

  testWidgets('camera circle: reject overlong clip, cancel cleanly and save encrypted video', (tester) async {
    final app = (await tester.runAsync(makeApp))!;
    await tester.runAsync(() => app.createVault('test-123'));
    final originalPicker = ImagePickerPlatform.instance;
    final originalPlayer = VideoPlayerPlatform.instance;
    final player = _Player();
    final source = File('${app.temp.parent.path}/camera.mp4');
    ImagePickerPlatform.instance = _Camera(source);
    VideoPlayerPlatform.instance = player;
    addTearDown(() {
      ImagePickerPlatform.instance = originalPicker;
      VideoPlayerPlatform.instance = originalPlayer;
    });
    await tester.pumpWidget(LetopisApp(state: app));
    await settle(tester);
    await tester.tap(find.text(tr('new_entry')));
    await tester.pumpAndSettle();
    Future<void> capture() async {
      source.writeAsBytesSync([1, 2, 3]);
      await tester.tap(find.byTooltip(tr('round_video')));
      await settle(tester);
      await tester.pumpAndSettle();
      expect(find.byType(RoundPreview), findsOneWidget);
    }

    await capture();
    expect(find.text(tr('round_too_long')), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, tr('save'))).onPressed, isNull);
    await tester.tap(find.text(tr('cancel')));
    await settle(tester);
    expect(app.temp.listSync(), isEmpty);
    expect(app.entries, isEmpty);
    player.seconds = 23;
    await capture();
    expect(find.byType(RoundPlayer), findsOneWidget);
    await tester.tap(find.text(tr('save')));
    await settle(tester, until: () => find.byType(AttachmentGallery).evaluate().isNotEmpty);
    await tester.pump(const Duration(seconds: 3));
    await settle(tester, until: () => app.entries.isNotEmpty && !app.busy);
    final a = app.entries.single.attachments.single;
    expect(a.round, isTrue);
    expect(a.durationMs, 23000);
    expect(a.type, AttachmentType.video);
    expect(await tester.runAsync(() => app.store!.mediaBytes(a.id)), [1, 2, 3]);
    expect(app.temp.listSync(), isEmpty);
    expect(source.existsSync(), isFalse);
    final circle = find.descendant(of: find.byType(AttachmentGallery), matching: find.byType(ClipOval));
    await tester.ensureVisible(circle);
    await tester.pumpAndSettle();
    await tester.tap(circle);
    await settle(tester, until: () => find.byType(RoundPlayer).evaluate().isNotEmpty);
    expect(find.byType(RoundPlayer), findsOneWidget);
    await tester.runAsync(() => app.lock());
    await tester.pumpAndSettle();
    expect(app.temp.existsSync(), isFalse);
    expect(find.byType(VideoScreen), findsNothing);
  });

  test('circle staging preserves an external original and lock clears the temp copy', () async {
    final app = await makeApp();
    await app.createVault('test-123');
    final file = File('${app.root.path}/sample.MOV')..writeAsBytesSync([1, 2]);
    final staged = await stageClip(file, app.temp, move: false);
    expect(staged.path, endsWith('.mov'));
    expect(staged.parent.path, app.temp.path);
    await app.lock();
    expect(file.existsSync(), isTrue);
    expect(staged.existsSync(), isFalse);
  });
}
