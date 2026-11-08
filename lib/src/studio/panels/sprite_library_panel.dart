import 'package:flutter/material.dart';
import 'package:just_editor_core/kit.dart';
import 'package:meta/meta.dart' show internal;

import '../sprite_library.dart';

/// The project's sprites, above the colour: what it holds, and a way in
/// for what it does not.
@internal
class SpriteLibraryPanel extends StatelessWidget {
  const SpriteLibraryPanel({
    super.key,
    required this.assets,
    required this.openPath,
    required this.onOpen,
    required this.onImport,
    required this.onRefresh,
    required this.isOpen,
    required this.onToggle,
    required this.height,
    required this.onResize,
  });

  final List<SpriteAsset> assets;

  /// What is open now, so its row can say so.
  final String? openPath;

  final void Function(SpriteAsset asset) onOpen;
  final VoidCallback onImport;
  final VoidCallback onRefresh;

  /// Whether the section is folded down. Folded, it is one line, and the
  /// colour and the layers have the height.
  final bool isOpen;
  final VoidCallback onToggle;

  /// How tall the list is now. Dragged by the handle under it, the way
  /// the scene tree is sized in the game editor.
  final double height;

  /// Pixels dragged since the last call; down is positive.
  final ValueChanged<double> onResize;

  /// What it opens at, and the least it can be dragged to.
  static const double defaultHeight = 152;
  static const double minHeight = 72;

  @override
  Widget build(BuildContext context) {
    String? folder;
    final rows = <Widget>[];
    for (final asset in assets) {
      if (asset.folder != folder) {
        folder = asset.folder;
        rows.add(_FolderLine(folder));
      }
      rows.add(
        _AssetLine(
          asset: asset,
          isOpen: asset.path == openPath,
          onTap: () => onOpen(asset),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EditorSectionHeader(
          'Sprites',
          padding: const EdgeInsets.fromLTRB(8, 6, 4, 2),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isOpen)
                EditorIconButton(
                  icon: Icons.refresh,
                  tooltip: 'Look again',
                  onTap: onRefresh,
                ),
              EditorIconButton(
                icon: isOpen ? Icons.expand_less : Icons.expand_more,
                tooltip: isOpen ? 'Fold it away' : "The project's sprites",
                onTap: onToggle,
              ),
            ],
          ),
        ),
        if (isOpen) ...[
          SizedBox(
            height: height,
            child: rows.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        'No sprites in this project yet.',
                        textAlign: TextAlign.center,
                        style: _bodyStyle.copyWith(fontSize: 11),
                      ),
                    ),
                  )
                : ListView(padding: EdgeInsets.zero, children: rows),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
            child: _ImportButton(onPressed: onImport),
          ),
          _ResizeHandle(onDrag: onResize),
        ],
      ],
    );
  }
}

class _FolderLine extends StatelessWidget {
  const _FolderLine(this.folder);

  final String folder;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 8, 8, 2),
    child: Text(
      folder.isEmpty ? '/' : folder,
      overflow: TextOverflow.ellipsis,
      style: _bodyStyle.copyWith(fontSize: 9, letterSpacing: 0.4),
    ),
  );
}

class _AssetLine extends StatelessWidget {
  const _AssetLine({
    required this.asset,
    required this.isOpen,
    required this.onTap,
  });

  final SpriteAsset asset;
  final bool isOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      color: isOpen ? EditorTheme.primaryBright.withValues(alpha: 0.18) : null,
      child: Row(
        children: [
          Icon(
            asset.path.endsWith('.jsprite')
                ? Icons.grid_on_rounded
                : Icons.image_outlined,
            size: 13,
            color: EditorTheme.textPrimary.withValues(alpha: 0.7),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              asset.name,
              overflow: TextOverflow.ellipsis,
              style: _bodyStyle.copyWith(
                fontSize: 11,
                fontWeight: isOpen ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
          Text(_size(asset.bytes), style: _bodyStyle.copyWith(fontSize: 9)),
        ],
      ),
    ),
  );

  static String _size(int bytes) => bytes < 1024
      ? '$bytes B'
      : bytes < 1024 * 1024
      ? '${(bytes / 1024).round()} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class _ImportButton extends StatelessWidget {
  const _ImportButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onPressed,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: EditorTheme.primaryBright.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: EditorTheme.primaryBright.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.file_upload_outlined, size: 13),
          const SizedBox(width: 6),
          Text('Import…', style: _bodyStyle.copyWith(fontSize: 11)),
        ],
      ),
    ),
  );
}

/// The line between the sprites and the colour, which can be dragged.
class _ResizeHandle extends StatelessWidget {
  const _ResizeHandle({required this.onDrag});

  final ValueChanged<double> onDrag;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.resizeRow,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (details) => onDrag(details.delta.dy),
      child: Container(
        height: 10,
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: EditorTheme.borderStrong)),
        ),
        child: Container(
          width: 28,
          height: 3,
          decoration: BoxDecoration(
            color: EditorTheme.textPrimary.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    ),
  );
}

// The text this file draws, in the editor's theme.
TextStyle get _bodyStyle =>
    TextStyle(color: EditorTheme.textPrimary, fontSize: EditorMetrics.fontBody);
