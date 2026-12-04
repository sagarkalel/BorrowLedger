import 'package:borrow_ledger/core/services/receipt_attachment_service.dart';
import 'package:borrow_ledger/data/models/receipt_attachment_model.dart';
import 'package:borrow_ledger/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../screens/receipt_attachment_viewer_screen.dart';
import 'receipt_attachment_thumbnail.dart';

/// Compact read-only receipt entry used by expense detail screens.
class ReceiptAttachmentSection extends StatelessWidget {
  final ReceiptAttachmentOwnerType ownerType;
  final int? ownerId;

  const ReceiptAttachmentSection({
    super.key,
    required this.ownerType,
    required this.ownerId,
  });

  @override
  Widget build(BuildContext context) {
    if (ownerId == null) return const SizedBox.shrink();
    final service = ReceiptAttachmentService.instance;
    return FutureBuilder<ReceiptAttachmentModel?>(
      future: service.getForOwner(ownerType, ownerId!),
      builder: (context, snapshot) {
        final attachment = snapshot.data;
        if (attachment == null) return const SizedBox.shrink();
        final tr = AppLocalizations.of(context)!;
        return FutureBuilder(
          future: service.resolveFile(attachment),
          builder: (context, fileSnapshot) {
            final unavailable =
                fileSnapshot.connectionState == ConnectionState.done &&
                fileSnapshot.data == null;
            return Card(
              margin: const EdgeInsets.only(top: 10),
              child: ListTile(
                dense: true,
                leading: ReceiptAttachmentThumbnail(
                  mimeType: attachment.mimeType,
                  imageFile: unavailable ? null : fileSnapshot.data,
                ),
                title: Text(tr.receiptAttachment),
                subtitle: Text(
                  unavailable ? tr.receiptUnavailable : attachment.displayName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        ReceiptAttachmentViewerScreen(attachment: attachment),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
