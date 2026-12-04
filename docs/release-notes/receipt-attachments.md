# Release notes: optional receipt attachments

Users can attach one optional receipt image or PDF to a personal expense, an
eligible contact transaction, or an entire group expense. Images can be taken
with the camera or selected from the gallery. Receipt files are limited to
5 MB; images are compressed locally before being saved.

Receipts are stored in app-private local storage. They are excluded from
automatic device backups and included only in the password-encrypted app
backup. Receipt sharing is a separate action; generated group invoices and
statements do not include receipt files.

Encrypted backup format 5 includes receipt files and remains backward
compatible with earlier app backups. Import stages files before replacing
records so a failed restore does not discard the existing receipt files.
