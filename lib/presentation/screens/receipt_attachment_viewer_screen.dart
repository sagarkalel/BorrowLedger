import 'dart:io';

import 'package:borrow_ledger/core/services/receipt_attachment_service.dart';
import 'package:borrow_ledger/data/models/receipt_attachment_model.dart';
import 'package:borrow_ledger/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';
import 'package:share_plus/share_plus.dart';

class ReceiptAttachmentViewerScreen extends StatelessWidget {
  final ReceiptAttachmentModel attachment;

  const ReceiptAttachmentViewerScreen({super.key, required this.attachment});

  @override
  Widget build(BuildContext context) {
    final tr = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          attachment.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: tr.share,
            onPressed: () => _share(context),
            icon: const Icon(Icons.share_outlined),
          ),
        ],
      ),
      body: FutureBuilder<File?>(
        future: ReceiptAttachmentService.instance.resolveFile(attachment),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final file = snapshot.data;
          if (file == null) return Center(child: Text(tr.receiptUnavailable));
          if (attachment.mimeType == 'application/pdf') {
            return _PdfReceiptViewer(path: file.path);
          }
          return InteractiveViewer(
            minScale: 0.8,
            maxScale: 5,
            child: Center(
              child: Image.file(
                file,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) =>
                    Center(child: Text(tr.receiptPreviewFailed)),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _share(BuildContext context) async {
    final file = await ReceiptAttachmentService.instance.resolveFile(
      attachment,
    );
    if (file == null || !context.mounted) return;
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path, name: attachment.displayName)]),
    );
  }
}

class _PdfReceiptViewer extends StatefulWidget {
  final String path;

  const _PdfReceiptViewer({required this.path});

  @override
  State<_PdfReceiptViewer> createState() => _PdfReceiptViewerState();
}

class _PdfReceiptViewerState extends State<_PdfReceiptViewer> {
  late final PdfControllerPinch _controller = PdfControllerPinch(
    document: PdfDocument.openFile(widget.path),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tr = AppLocalizations.of(context)!;
    return PdfViewPinch(
      controller: _controller,
      builders: PdfViewPinchBuilders<DefaultBuilderOptions>(
        options: const DefaultBuilderOptions(),
        errorBuilder: (_, error) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(tr.receiptPreviewFailed, textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }
}
