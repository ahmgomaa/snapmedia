import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show rootBundle;
import '../theme/app_theme.dart';

/// The help text that ships with the app.
///
/// The document is a small markdown subset: `#` title, `##` section heading,
/// `-` bullets, `1.` numbered steps, blank lines between blocks. It is rendered
/// with plain widgets rather than a WebView, so it follows the app's theme and
/// respects the text scale.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  late final Future<String> _document =
      rootBundle.loadString('docs/help-en.md');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Help')),
      body: FutureBuilder<String>(
        future: _document,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AppTheme.space24),
                child: Text(
                  'The help text could not be loaded.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            );
          }
          return SelectionArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.gutter,
                AppTheme.space16,
                AppTheme.gutter,
                AppTheme.space32,
              ),
              children: buildHelpBody(snapshot.data!, theme),
            ),
          );
        },
      ),
    );
  }
}

/// Turns the help document into widgets. Exposed for the widget test.
List<Widget> buildHelpBody(String document, ThemeData theme) {
  final blocks = <Widget>[];
  var numbered = 0;

  for (final rawLine in document.split('\n')) {
    final trimmed = rawLine.trim();

    if (trimmed.isEmpty) {
      numbered = 0;
      continue;
    }
    if (trimmed.startsWith('## ')) {
      numbered = 0;
      blocks.add(
        Padding(
          padding: const EdgeInsets.only(
            top: AppTheme.space20,
            bottom: AppTheme.space8,
          ),
          child: Text(
            trimmed.substring(3),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );
      continue;
    }
    if (trimmed.startsWith('# ')) {
      blocks.add(
        Padding(
          padding: const EdgeInsets.only(bottom: AppTheme.space8),
          child: Text(
            trimmed.substring(2),
            style: theme.textTheme.headlineSmall,
          ),
        ),
      );
      continue;
    }
    if (trimmed.startsWith('- ')) {
      blocks.add(_bullet(theme, trimmed.substring(2), marker: '•'));
      continue;
    }
    final step = RegExp(r'^(\d+)\.\s+(.*)$').firstMatch(trimmed);
    if (step != null) {
      numbered++;
      blocks.add(_bullet(theme, step.group(2)!, marker: '$numbered.'));
      continue;
    }
    blocks.add(
      Padding(
        padding: const EdgeInsets.only(bottom: AppTheme.space12),
        child: Text(trimmed, style: theme.textTheme.bodyMedium),
      ),
    );
  }

  return blocks;
}

Widget _bullet(ThemeData theme, String text, {required String marker}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: AppTheme.space8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 22,
          child: Text(
            marker,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Expanded(
          child: Text(text, style: theme.textTheme.bodyMedium),
        ),
      ],
    ),
  );
}
