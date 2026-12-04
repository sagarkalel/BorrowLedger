import 'dart:io';

import 'package:borrow_ledger/core/constants/app_functions.dart';
import 'package:borrow_ledger/core/services/receipt_attachment_service.dart';
import 'package:borrow_ledger/data/models/receipt_attachment_model.dart';
import 'package:borrow_ledger/l10n/app_localizations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../screens/receipt_attachment_viewer_screen.dart';
import 'receipt_attachment_thumbnail.dart';

enum _ReceiptPickAction { camera, gallery, pdf }

class ReceiptAttachmentEditor extends StatefulWidget {
  final ReceiptAttachmentModel? existing;
  final ReceiptAttachmentDraft? draft;
  final bool removeExisting;
  final ValueChanged<ReceiptAttachmentDraft?> onDraftChanged;
  final VoidCallback onRemoveExisting;
  final VoidCallback onUndoRemoveExisting;

  const ReceiptAttachmentEditor({
    super.key,
    required this.existing,
    required this.draft,
    required this.removeExisting,
    required this.onDraftChanged,
    required this.onRemoveExisting,
    required this.onUndoRemoveExisting,
  });

  @override
  State<ReceiptAttachmentEditor> createState() =>
      _ReceiptAttachmentEditorState();
}

class _ReceiptAttachmentEditorState extends State<ReceiptAttachmentEditor> {
  bool _picking = false;
  String? _existingImagePath;
  Future<File?>? _existingImageFile;

  @override
  Widget build(BuildContext context) {
    final tr = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final fieldBorderSide =
        theme.inputDecorationTheme.enabledBorder?.borderSide ??
        BorderSide(color: colorScheme.outline);
    if (widget.draft == null && widget.existing == null) {
      return Material(
        color: theme.inputDecorationTheme.fillColor ?? colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: fieldBorderSide,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _picking ? null : () => _showPicker(context),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.attach_file_rounded,
                    size: 20,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      tr.receiptOptional,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_picking)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Icon(
                      Icons.add_rounded,
                      size: 20,
                      color: colorScheme.onSurfaceVariant,
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.inputDecorationTheme.fillColor ?? colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.fromBorderSide(fieldBorderSide),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.attach_file_rounded,
                size: 18,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  tr.receiptAttachment,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                tr.receiptOptionalSizeLimit,
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_picking)
            const LinearProgressIndicator(minHeight: 2)
          else if (widget.draft != null)
            _buildDraft(context, widget.draft!)
          else if (widget.removeExisting && widget.existing != null)
            _buildRemoved(context)
          else if (widget.existing != null)
            _buildExisting(context, widget.existing!),
        ],
      ),
    );
  }

  Widget _buildDraft(BuildContext context, ReceiptAttachmentDraft draft) {
    final tr = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        ReceiptAttachmentThumbnail(
          mimeType: draft.mimeType,
          imageBytes: draft.bytes,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                draft.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                _formatBytes(draft.bytes.length),
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: tr.replaceReceipt,
          onPressed: _picking ? null : () => _showPicker(context),
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
          icon: const Icon(Icons.swap_horiz_rounded, size: 19),
        ),
        IconButton(
          tooltip: tr.removeReceipt,
          onPressed: () => widget.onDraftChanged(null),
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
          icon: const Icon(Icons.close_rounded, size: 19),
        ),
      ],
    );
  }

  Widget _buildExisting(
    BuildContext context,
    ReceiptAttachmentModel attachment,
  ) {
    final tr = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  ReceiptAttachmentViewerScreen(attachment: attachment),
            ),
          ),
          child: _buildExistingThumbnail(attachment),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                attachment.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                _formatBytes(attachment.byteSize),
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),

        IconButton(
          tooltip: tr.replaceReceipt,
          onPressed: _picking ? null : () => _showPicker(context),
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
          icon: const Icon(Icons.swap_horiz_rounded, size: 19),
        ),
        IconButton(
          tooltip: tr.removeReceipt,
          onPressed: () => widget.onRemoveExisting,
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
          icon: const Icon(Icons.close_rounded, size: 19),
        ),
      ],
    );
  }

  Widget _buildExistingThumbnail(ReceiptAttachmentModel attachment) {
    if (attachment.mimeType != 'image/jpeg') {
      return ReceiptAttachmentThumbnail(mimeType: attachment.mimeType);
    }
    if (_existingImagePath != attachment.relativePath) {
      _existingImagePath = attachment.relativePath;
      _existingImageFile = ReceiptAttachmentService.instance.resolveFile(
        attachment,
      );
    }
    return FutureBuilder<File?>(
      future: _existingImageFile,
      builder: (context, snapshot) => ReceiptAttachmentThumbnail(
        mimeType: attachment.mimeType,
        imageFile: snapshot.data,
      ),
    );
  }

  Widget _buildRemoved(BuildContext context) {
    final tr = AppLocalizations.of(context)!;
    return Row(
      children: [
        const Icon(Icons.delete_outline_rounded),
        const SizedBox(width: 8),
        Expanded(child: Text(tr.receiptWillBeRemoved)),
        TextButton(
          onPressed: widget.onUndoRemoveExisting,
          child: Text(tr.undoReceiptRemoval),
        ),
      ],
    );
  }

  Future<void> _showPicker(BuildContext context) async {
    final action = await showModalBottomSheet<_ReceiptPickAction>(
      context: context,
      builder: (context) {
        final tr = AppLocalizations.of(context)!;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr.receiptOptionalSizeLimit,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () =>
                          Navigator.pop(context, _ReceiptPickAction.camera),
                      icon: const Icon(Icons.camera_alt_outlined, size: 17),
                      label: Text(tr.takeReceiptPhoto),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          Navigator.pop(context, _ReceiptPickAction.gallery),
                      icon: const Icon(Icons.photo_library_outlined, size: 17),
                      label: Text(tr.chooseReceiptImage),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          Navigator.pop(context, _ReceiptPickAction.pdf),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                      label: Text(tr.chooseReceiptPdf),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _ReceiptPickAction.camera:
        await _pickImage(ImageSource.camera);
      case _ReceiptPickAction.gallery:
        await _pickImage(ImageSource.gallery);
      case _ReceiptPickAction.pdf:
        await _pickPdf();
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    setState(() => _picking = true);
    final tr = AppLocalizations.of(context)!;
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        imageQuality: 100,
      );
      if (picked == null) return;
      final draft = await ReceiptAttachmentService.instance.prepareImageFile(
        displayName: p.basename(picked.path),
        sourcePath: picked.path,
      );
      if (mounted) widget.onDraftChanged(draft);
    } on FormatException catch (error) {
      if (mounted) {
        showFailureSnackbar(
          context,
          error.message.contains('5 MB')
              ? tr.receiptImageTooLarge
              : tr.receiptInvalidFile,
        );
      }
    } catch (_) {
      if (mounted) showFailureSnackbar(context, tr.receiptInvalidFile);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _pickPdf() async {
    setState(() => _picking = true);
    final tr = AppLocalizations.of(context)!;
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        withData: false,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      if (file.size > ReceiptAttachmentConfig.maxFileBytes) {
        throw const FormatException('Receipt files must be 5 MB or smaller.');
      }
      final bytes =
          file.bytes ??
          (file.path == null ? null : await File(file.path!).readAsBytes());
      if (bytes == null) throw const FormatException('The PDF is unavailable.');
      final draft = await ReceiptAttachmentService.instance.preparePdf(
        displayName: file.name,
        bytes: bytes,
      );
      if (mounted) widget.onDraftChanged(draft);
    } on FormatException catch (error) {
      if (mounted) {
        showFailureSnackbar(
          context,
          error.message.contains('5 MB')
              ? tr.receiptFileTooLarge
              : tr.receiptInvalidFile,
        );
      }
    } catch (_) {
      if (mounted) showFailureSnackbar(context, tr.receiptInvalidFile);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  String _formatBytes(int bytes) =>
      '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}
