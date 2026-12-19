import 'package:material_ui/material_ui.dart';

/// Which of a folder's contents to add.
class OpenFolderOptions {
  const OpenFolderOptions({
    this.includeSubfolders = false,
    this.includeHidden = false,
  });

  final bool includeSubfolders;
  final bool includeHidden;
}

/// Asks what to include before a folder is picked.
///
/// Returns null if the user cancelled.
Future<OpenFolderOptions?> showOpenFolderDialog(BuildContext context) {
  return showDialog<OpenFolderOptions>(
    context: context,
    builder: (_) => const _OpenFolderDialog(),
  );
}

class _OpenFolderDialog extends StatefulWidget {
  const _OpenFolderDialog();

  @override
  State<_OpenFolderDialog> createState() => _OpenFolderDialogState();
}

class _OpenFolderDialogState extends State<_OpenFolderDialog> {
  bool _includeSubfolders = false;
  bool _includeHidden = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Open folder'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Include subfolders'),
              value: _includeSubfolders,
              onChanged: (value) =>
                  setState(() => _includeSubfolders = value ?? false),
            ),
            const SizedBox(height: 8),
            Text(
              _includeSubfolders
                  ? 'Adds the files in the folder you pick, plus the files in '
                      'every folder inside it.'
                  : 'Adds only the files directly in the folder you pick. '
                      'Folders inside it are ignored.',
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Include hidden files'),
              value: _includeHidden,
              onChanged: (value) =>
                  setState(() => _includeHidden = value ?? false),
            ),
            const SizedBox(height: 8),
            const Text(
              'Hidden files belong to apps or Windows, and renaming them can '
              'break things. They include anything whose name starts with a '
              'dot, such as .git. Leave this off if you are not sure.',
            ),
            const SizedBox(height: 16),
            const Text(
              'Files are never moved to a different folder. '
              'Only their names change, and only when you click Apply.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(
            OpenFolderOptions(
              includeSubfolders: _includeSubfolders,
              includeHidden: _includeHidden,
            ),
          ),
          child: const Text('OK'),
        ),
      ],
    );
  }
}
