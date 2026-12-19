import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:url_launcher/url_launcher.dart';

import '../../core/entry.dart';
import '../../l10n/strings.dart';
import '../theme.dart';
import 'media.dart';

final _codeOrTag = RegExp(
  r'```[\s\S]*?(```|$)|`[^`\n]*`|\]\([^)]*\)|(?<![\p{L}\p{N}_&/#\[])#([\p{L}\p{N}_][\p{L}\p{N}_\-]*)',
  unicode: true,
);

/// Turns `#tag` into a `tag:` link so it can be tapped; leaves code and link targets alone.
String linkHashtags(String body) => body.replaceAllMapped(_codeOrTag, (m) {
  final tag = m.group(2);
  if (tag == null || RegExp(r'^\d+$').hasMatch(tag)) return m.group(0)!;
  return '[#$tag](tag:${Uri.encodeComponent(tag.toLowerCase())})';
});

/// Renders an entry body: `att:` images come from the encrypted store, `att:` links open the
/// attachment, `#tags` are tappable.
class EntryMarkdown extends StatelessWidget {
  const EntryMarkdown({super.key, required this.entry, this.onTag, this.selectable = true});

  final Entry entry;
  final ValueChanged<String>? onTag;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final atts = {for (final a in entry.attachments) a.id: a};
    final style = MarkdownStyleSheet.fromTheme(theme).copyWith(
      p: theme.textTheme.bodyLarge,
      h1: theme.textTheme.headlineSmall?.copyWith(fontFamily: serif),
      h2: theme.textTheme.titleLarge?.copyWith(fontFamily: serif),
      h3: theme.textTheme.titleMedium?.copyWith(fontFamily: serif, fontWeight: FontWeight.w700),
      a: TextStyle(color: cs.primary, fontWeight: FontWeight.w600, decoration: TextDecoration.none),
      blockquote: theme.textTheme.bodyLarge?.copyWith(color: cs.onSurfaceVariant, fontStyle: FontStyle.italic),
      blockquoteDecoration: BoxDecoration(
        border: BorderDirectional(start: BorderSide(color: cs.primary, width: 3)),
        color: cs.primaryContainer.withValues(alpha: 0.25),
      ),
      blockquotePadding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      code: TextStyle(fontFamily: 'monospace', backgroundColor: cs.surfaceContainerHighest, fontSize: 14),
      codeblockDecoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(top: BorderSide(color: cs.outlineVariant)),
      ),
      blockSpacing: 12,
    );
    return MarkdownBody(
      data: linkHashtags(entry.body),
      selectable: selectable,
      styleSheet: style,
      extensionSet: md.ExtensionSet.gitHubFlavored,
      imageBuilder: (uri, title, alt) {
        final a = uri.scheme == 'att' ? atts[uri.path] : null;
        if (a == null || a.type != AttachmentType.photo) {
          return Icon(Icons.image_not_supported_rounded, color: cs.onSurfaceVariant);
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: GestureDetector(
            onTap: () => openAttachment(context, a, entry.attachments),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: EncryptedImage(a, key: ValueKey(a.id), fit: BoxFit.cover),
              ),
            ),
          ),
        );
      },
      onTapLink: (text, href, title) {
        if (href == null) return;
        if (href.startsWith('tag:')) {
          onTag?.call(Uri.decodeComponent(href.substring(4)));
        } else if (href.startsWith('att:')) {
          final a = atts[href.substring(4)];
          if (a != null) openAttachment(context, a, entry.attachments);
        } else {
          openExternalLink(context, href);
        }
      },
    );
  }
}

/// Opens a web or mail link from an entry after showing where it leads: link text can hide
/// any address, and opening it tells that site the diary was read.
Future<void> openExternalLink(BuildContext context, String href) async {
  final uri = Uri.tryParse(href.trim());
  if (uri == null || !const {'https', 'http', 'mailto'}.contains(uri.scheme)) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.open_in_new_rounded),
      title: Text(tr('open_link_title')),
      content: SelectableText(uri.toString()),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('open_link'))),
      ],
    ),
  );
  if (ok != true) return;
  try {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('open_link_error'))));
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('open_link_error'))));
    }
  }
}
