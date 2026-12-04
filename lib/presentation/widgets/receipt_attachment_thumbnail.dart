import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

/// A small visual cue for a receipt. Full PDF and image viewing stays in the
/// receipt viewer; this widget only decodes JPEGs at thumbnail resolution.
class ReceiptAttachmentThumbnail extends StatefulWidget {
  final String mimeType;
  final File? imageFile;
  final List<int>? imageBytes;
  final double size;

  const ReceiptAttachmentThumbnail({
    super.key,
    required this.mimeType,
    this.imageFile,
    this.imageBytes,
    this.size = 42,
  });

  @override
  State<ReceiptAttachmentThumbnail> createState() =>
      _ReceiptAttachmentThumbnailState();
}

class _ReceiptAttachmentThumbnailState
    extends State<ReceiptAttachmentThumbnail> {
  Uint8List? _cachedBytes;

  @override
  void initState() {
    super.initState();
    _cacheBytes();
  }

  @override
  void didUpdateWidget(ReceiptAttachmentThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.imageBytes, oldWidget.imageBytes) ||
        widget.mimeType != oldWidget.mimeType) {
      _cacheBytes();
    }
  }

  void _cacheBytes() {
    final bytes = widget.imageBytes;
    _cachedBytes = widget.mimeType == 'image/jpeg' && bytes != null
        ? bytes is Uint8List
              ? bytes
              : Uint8List.fromList(bytes)
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isPdf = widget.mimeType == 'application/pdf';
    final fallback = Center(
      child: Icon(
        isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
        size: 22,
        color: colorScheme.primary,
      ),
    );
    Widget content = fallback;
    if (!isPdf && widget.mimeType == 'image/jpeg') {
      if (_cachedBytes != null) {
        content = Image.memory(
          _cachedBytes!,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.cover,
          cacheWidth: 128,
          cacheHeight: 128,
          errorBuilder: (_, error, stackTrace) => fallback,
        );
      } else if (widget.imageFile != null) {
        content = Image.file(
          widget.imageFile!,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.cover,
          cacheWidth: 128,
          cacheHeight: 128,
          errorBuilder: (_, error, stackTrace) => fallback,
        );
      }
    }

    return SizedBox.square(
      dimension: widget.size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: ColoredBox(
          color: colorScheme.onSurface.withValues(alpha: 0.06),
          child: content,
        ),
      ),
    );
  }
}
