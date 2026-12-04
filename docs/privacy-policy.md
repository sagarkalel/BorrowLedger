---
layout: default
title: HisaabMate Privacy Policy
description: Privacy policy for HisaabMate, a local-first personal finance app.
permalink: /privacy-policy/
---

# HisaabMate Privacy Policy

**Effective date:** 3 December 2026

HisaabMate is a local-first personal finance app developed by **Sagar Haridas Kalel**. It helps you record borrowing, lending, expenses, shared spending, group expenses, and settlements.

## What data the app handles

Depending on the features you use, HisaabMate may store the following on your device:

- Ledger records, expenses, split expenses, and settlement details.
- Contact names, phone numbers, email addresses, and UPI IDs that you enter or choose to use.
- Contact profile photos selected from your device or taken with the camera.
- Optional receipt images or PDFs that you attach to a personal expense, an
  eligible contact transaction, or a whole group expense.
- App preferences such as language and theme.

## Where your data is stored

HisaabMate stores this information locally on your device using local app storage. The current version does not require an account and has no developer-operated backend, cloud database, analytics, advertising, or cloud synchronization.

We do not collect or transmit your personal or financial data to our servers.

## Contacts, camera, and photos

The app requests contacts access only when you choose a contact-related feature. Contacts are used to help create or match ledger contacts; HisaabMate does not modify your device contacts.

Camera and photo-library access are optional. They are used only when you
choose to take or select a contact profile photo or expense receipt. Receipt
attachments are stored in app-private local storage. A group expense can have
one receipt for the group record; receipts are not attached to individual bill
lines. Settlement/payment records do not accept receipt attachments.

## App Lock and device authentication

App Lock is optional and can be enabled from Settings. When enabled, HisaabMate asks the operating system to authenticate you using an available biometric method or device credential and locks the app after one minute in the background. HisaabMate does not receive, collect, or store your fingerprint, face data, PIN, pattern, or password.

## Backups and sharing

When you choose Export Data, HisaabMate creates a backup containing your
records, receipt attachments, contact details, UPI IDs, and saved contact
photos. Receipt files are included only in this explicit app export, which is
password-encrypted. Receipt attachments are excluded from automatic Android
cloud/device-transfer backups and marked excluded from iOS device backups.
The encrypted backup is saved to a location selected by you through the
operating system’s file picker.

You may also share a backup through the operating system share sheet. Once you share a file, the receiving app, service, or person may store or access it according to their own policies. Share backups only with destinations and people you trust.

New backups are encrypted by default with a password you choose. HisaabMate does not store or transmit that password and cannot recover it if forgotten. The password is required to restore the backup. Older unencrypted backup files remain importable for compatibility, but should be exported again using the current encrypted format.

Receipts are not added to generated statements or group invoices. If you want
to send a receipt, open it and use its separate Share action. Once shared, the
receiving app, service, or person may store or access that file according to
their own policies.

Backups are not automatically uploaded to HisaabMate or deleted when you clear app data or uninstall the app. You are responsible for managing copies you save or share.

## UPI and external apps

UPI actions open compatible external UPI applications installed on your device. HisaabMate does not process, hold, or access your payment funds. Any payment activity is handled by the external UPI application and its provider.

## Your choices and deletion

You can:

- Use the app without creating an account.
- Deny optional contacts, camera, or photo-library permissions.
- Choose whether to attach, replace, or remove a receipt when editing a record.
- Export your data when you choose.
- Import a backup, which replaces the current app records after confirmation.
- Clear app data from the app’s settings.
- Remove app-local data by uninstalling HisaabMate.

Exported or shared backup files are separate copies and are not removed automatically when app data is cleared or the app is uninstalled.

## Security note

The current version is designed as a local-first app. New backup exports use password-based Argon2id key derivation and AES-256-GCM authenticated encryption. The local SQLite database is stored in app-private device storage but is not application-encrypted. App Lock adds an authentication barrier through the operating system; it is not database encryption. Account recovery is not provided. Protect your device, keep your backup password safe, and treat exported backups as sensitive files.

## Changes to this policy

We may update this policy when app behavior changes. The effective date at the top of this page will be updated when a new version is published.

## Contact

For privacy questions or support, contact:

**Sagar Haridas Kalel**  
[sagarkalel4141@gmail.com](mailto:sagarkalel4141@gmail.com)
