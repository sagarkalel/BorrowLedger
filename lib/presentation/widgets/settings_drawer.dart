import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:borrow_ledger/core/constants/app_functions.dart';
import 'package:borrow_ledger/core/services/backup_file_service.dart';
import 'package:borrow_ledger/core/services/backup_crypto_service.dart';
import 'package:borrow_ledger/core/services/receipt_attachment_service.dart';
import 'package:borrow_ledger/data/models/receipt_attachment_model.dart';
import 'package:borrow_ledger/core/services/app_info_service.dart';
import 'package:borrow_ledger/core/services/app_lock_service.dart';
import 'package:borrow_ledger/core/services/upi_service.dart';
import 'package:borrow_ledger/core/services/contact_avatar_service.dart';
import 'package:borrow_ledger/core/utils/form_input_utils.dart';
import 'package:borrow_ledger/core/utils/split_bill_allocation.dart';
import 'package:borrow_ledger/l10n/app_localizations.dart';
import 'package:borrow_ledger/presentation/screens/splash_screen.dart';
import 'package:borrow_ledger/presentation/widgets/clear_data_dialog.dart';
import 'package:borrow_ledger/presentation/widgets/app_dialog_components.dart';
import 'package:borrow_ledger/presentation/widgets/backup_password_dialog.dart';
import 'package:borrow_ledger/presentation/widgets/export_data_dialog.dart';
import 'package:borrow_ledger/presentation/widgets/export_success_dialog.dart';
import 'package:borrow_ledger/presentation/widgets/import_data_dialog.dart';
import 'package:borrow_ledger/presentation/widgets/import_success_dialog.dart';
import 'package:borrow_ledger/presentation/widgets/info_dialog.dart';
import 'package:borrow_ledger/presentation/widgets/legacy_backup_warning_dialog.dart';
import 'package:borrow_ledger/presentation/widgets/language_selector_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../data/database/database_helper.dart';
import '../../data/models/user_profile_model.dart';
import '../../data/repositories/user_profile_repository.dart';
import '../cubit/theme_cubit.dart';

class _ParsedBackup {
  final Map<String, List<Map<String, dynamic>>> rows;
  final Directory? extractedAvatarDirectory;
  final Directory? extractedReceiptDirectory;
  final Map<int, File> extractedReceiptFiles;

  const _ParsedBackup({
    required this.rows,
    this.extractedAvatarDirectory,
    this.extractedReceiptDirectory,
    this.extractedReceiptFiles = const {},
  });
}

class SettingsDrawer extends StatefulWidget {
  final bool focusSecurityOnOpen;
  final VoidCallback? onSecurityFocused;

  const SettingsDrawer({
    super.key,
    this.focusSecurityOnOpen = false,
    this.onSecurityFocused,
  });

  @visibleForTesting
  static Map<String, List<Map<String, dynamic>>> parseBackupRowsForTesting(
    String jsonString,
  ) => _SettingsDrawerState._parseBackupRows(jsonString);

  @override
  State<SettingsDrawer> createState() => _SettingsDrawerState();
}

class _SettingsDrawerState extends State<SettingsDrawer> {
  UserProfileModel _userProfile = const UserProfileModel(name: '');
  bool _appLockToggleInProgress = false;
  final GlobalKey _securityCardKey = GlobalKey();
  Timer? _securityHighlightTimer;
  bool _securityHighlighted = false;
  bool _securityFocusRequestHandled = false;
  final BackupFileService _backupFileService = BackupFileService();
  final BackupCryptoService _backupCryptoService = const BackupCryptoService();

  static const List<String> _backupInsertOrder = [
    'contacts',
    'transactions',
    'expenses',
    'split_expenses',
    'split_review_audit',
    'split_participants',
    'split_bills',
    'split_bill_shares',
    'split_obligations',
    'split_payment_events',
    'contact_settlements',
    'contact_settlement_effects',
    'udhari_items',
    'udhari_quantities',
    'shared_spend_purposes',
    'receipt_attachments',
  ];

  static const List<String> _backupDeleteOrder = [
    'receipt_attachments',
    'split_review_audit',
    'contact_settlement_effects',
    'split_payment_events',
    'split_obligations',
    'contact_settlements',
    'split_bill_shares',
    'split_bills',
    'split_participants',
    'split_expenses',
    'expenses',
    'transactions',
    'contacts',
    'udhari_items',
    'udhari_quantities',
    'shared_spend_purposes',
  ];

  @override
  void initState() {
    super.initState();
    _loadUserProfile();
    if (widget.focusSecurityOnOpen) _scheduleSecurityFocus();
  }

  @override
  void didUpdateWidget(covariant SettingsDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.focusSecurityOnOpen && oldWidget.focusSecurityOnOpen) {
      _securityFocusRequestHandled = false;
    }
    if (widget.focusSecurityOnOpen &&
        !oldWidget.focusSecurityOnOpen &&
        !_securityFocusRequestHandled) {
      _scheduleSecurityFocus();
    }
  }

  @override
  void dispose() {
    _securityHighlightTimer?.cancel();
    super.dispose();
  }

  void _scheduleSecurityFocus() {
    if (_securityFocusRequestHandled) return;
    _securityFocusRequestHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !widget.focusSecurityOnOpen) return;
      final targetContext = _securityCardKey.currentContext;
      if (targetContext == null) {
        _securityFocusRequestHandled = false;
        _scheduleSecurityFocus();
        return;
      }

      setState(() => _securityHighlighted = true);
      await Scrollable.ensureVisible(
        targetContext,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        alignment: 0.35,
      );
      if (!mounted) return;
      widget.onSecurityFocused?.call();
      _securityHighlightTimer?.cancel();
      _securityHighlightTimer = Timer(const Duration(milliseconds: 1800), () {
        if (mounted) setState(() => _securityHighlighted = false);
      });
    });
  }

  Future<void> _loadUserProfile() async {
    final profile = await context.read<UserProfileRepository>().getProfile();
    if (!mounted) return;
    setState(() => _userProfile = profile);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final tr = AppLocalizations.of(context)!;

    return Drawer(
      child: Column(
        children: [
          _buildModernHeader(context, colorScheme, isDark),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: [
                const SizedBox(height: 12),
                _buildSectionTitle(tr.yourProfile, colorScheme),
                const SizedBox(height: 6),
                _buildProfileCard(context, colorScheme),
                const SizedBox(height: 16),
                _buildSectionTitle(tr.appearance, colorScheme),
                const SizedBox(height: 6),
                _buildThemeCard(context, colorScheme, isDark),
                const SizedBox(height: 16),
                _buildSectionTitle(tr.language, colorScheme),
                const SizedBox(height: 6),
                LanguageSelectorCard(colorScheme: colorScheme),
                const SizedBox(height: 16),
                _buildSectionTitle(tr.dataManagement, colorScheme),
                const SizedBox(height: 6),
                _buildDataManagementCard(context, colorScheme, isDark),
                const SizedBox(height: 16),
                _buildSectionTitle(tr.security, colorScheme),
                const SizedBox(height: 6),
                _buildSecurityCard(context, colorScheme),
                const SizedBox(height: 16),
                _buildSectionTitle(tr.information, colorScheme),
                const SizedBox(height: 6),
                _buildAboutCard(context, colorScheme, isDark),
                const SizedBox(height: 16),
                _buildSectionTitle(tr.dangerZone, colorScheme),
                const SizedBox(height: 6),
                _buildDangerCard(context, colorScheme, isDark),
                const SizedBox(height: 12),
              ],
            ),
          ),
          _buildModernFooter(context, colorScheme, isDark),
        ],
      ),
    );
  }

  Widget _buildModernHeader(
    BuildContext context,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    final tr = AppLocalizations.of(context)!;
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outline.withValues(alpha: 0.12),
          ),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    height: 44,
                    width: 44,
                    clipBehavior: Clip.hardEdge,
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(
                        alpha: isDark ? 0.18 : 0.1,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Image.asset('assets/images/hisaab_mate_icon.png'),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                tr.appName,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: colorScheme.onSurface,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                tr.appSlogan,
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, ColorScheme colorScheme) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: colorScheme.onSurfaceVariant,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  Widget _buildProfileCard(BuildContext context, ColorScheme colorScheme) {
    final tr = AppLocalizations.of(context)!;
    final hasName = _userProfile.hasName;
    final title = hasName ? _userProfile.name : tr.setYourName;
    final subtitle = hasName
        ? (_userProfile.phone ?? tr.nameUsedInSharedSplits)
        : tr.helpFriendsRecognizeYou;

    return Card(
      child: _buildActionTile(
        context,
        Icons.account_circle_rounded,
        title,
        subtitle,
        colorScheme.primary,
        colorScheme,
        onTap: () => _showProfileDialog(context),
      ),
    );
  }

  Future<void> _showProfileDialog(BuildContext context) async {
    final tr = AppLocalizations.of(context)!;
    final repository = context.read<UserProfileRepository>();
    final profile = await showDialog<UserProfileModel>(
      context: context,
      builder: (_) => _UserProfileDialog(
        initialProfile: _userProfile,
        repository: repository,
      ),
    );

    if (profile == null || !mounted || !context.mounted) return;
    setState(() => _userProfile = profile);
    showSuccessSnackbar(context, tr.profileSaved);
  }

  Widget _buildThemeCard(
    BuildContext context,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    return BlocBuilder<ThemeCubit, ThemeMode>(
      builder: (context, themeMode) {
        final tr = AppLocalizations.of(context)!;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Column(
              children: [
                _buildThemeOption(
                  context,
                  Icons.light_mode_rounded,
                  tr.lightMode,
                  tr.brightAndClean,
                  ThemeMode.light,
                  themeMode,
                  colorScheme,
                ),
                Divider(
                  height: 1,
                  color: colorScheme.outline.withValues(alpha: 0.1),
                ),
                _buildThemeOption(
                  context,
                  Icons.dark_mode_rounded,
                  tr.darkMode,
                  tr.easyOnEyes,
                  ThemeMode.dark,
                  themeMode,
                  colorScheme,
                ),
                Divider(
                  height: 1,
                  color: colorScheme.outline.withValues(alpha: 0.1),
                ),
                _buildThemeOption(
                  context,
                  Icons.brightness_auto_rounded,
                  tr.systemDefault,
                  tr.followDeviceSettings,
                  ThemeMode.system,
                  themeMode,
                  colorScheme,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildThemeOption(
    BuildContext context,
    IconData icon,
    String label,
    String subtitle,
    ThemeMode value,
    ThemeMode currentMode,
    ColorScheme colorScheme,
  ) {
    final isSelected = value == currentMode;
    return InkWell(
      onTap: () => context.read<ThemeCubit>().setTheme(value),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? colorScheme.primary.withValues(alpha: 0.08)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: isSelected
                    ? colorScheme.primary.withValues(alpha: 0.14)
                    : colorScheme.onSurface.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(
                icon,
                color: isSelected
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(
                Icons.check_circle_rounded,
                color: colorScheme.primary,
                size: 20,
              )
            else
              const SizedBox(width: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildDataManagementCard(
    BuildContext context,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    final tr = AppLocalizations.of(context)!;
    return Card(
      child: Column(
        children: [
          _buildActionTile(
            context,
            Icons.cloud_upload_rounded,
            tr.exportData,
            tr.createBackup,
            AppTheme.successColor,
            colorScheme,
            onTap: () => _showExportDialog(context),
          ),
          Divider(
            height: 1,
            indent: 68,
            color: colorScheme.outline.withValues(alpha: 0.1),
          ),
          _buildActionTile(
            context,
            Icons.cloud_download_rounded,
            tr.importData,
            tr.restoreFromBackup,
            colorScheme.secondary,
            colorScheme,
            onTap: () => _showImportDialog(context),
          ),
          Divider(
            height: 1,
            indent: 68,
            color: colorScheme.outline.withValues(alpha: 0.1),
          ),
          _buildActionTile(
            context,
            Icons.help_outline_rounded,
            tr.howItWorks,
            tr.learnBackupRestore,
            AppTheme.infoColor,
            colorScheme,
            onTap: () => _showHowItWorksDialog(context),
          ),
        ],
      ),
    );
  }

  Widget _buildAboutCard(
    BuildContext context,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    final tr = AppLocalizations.of(context)!;
    return Card(
      child: Column(
        children: [
          _buildActionTile(
            context,
            Icons.info_outline_rounded,
            tr.version,
            'v${AppInfoService.instance.fullVersion}',
            colorScheme.primary,
            colorScheme,
            onTap: null,
          ),
          Divider(
            height: 1,
            indent: 68,
            color: colorScheme.outline.withValues(alpha: 0.1),
          ),
          _buildActionTile(
            context,
            Icons.description_outlined,
            tr.termsOfService,
            tr.viewTermsAndConditions,
            AppTheme.splitColor,
            colorScheme,
            onTap: () => _showInfoDialog(
              context,
              tr.termsOfService,
              tr.termsOfServiceContent,
              Icons.description_outlined,
              AppTheme.splitColor,
            ),
          ),
          Divider(
            height: 1,
            indent: 68,
            color: colorScheme.outline.withValues(alpha: 0.1),
          ),
          _buildActionTile(
            context,
            Icons.privacy_tip_outlined,
            tr.privacyPolicy,
            tr.yourDataStaysOnDevice,
            AppTheme.infoColor,
            colorScheme,
            onTap: () => _showInfoDialog(
              context,
              tr.privacyPolicy,
              tr.privacyPolicyContent,
              Icons.privacy_tip_outlined,
              AppTheme.infoColor,
              actionLabel: tr.openPrivacyPolicy,
              onAction: () => _openPrivacyPolicy(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecurityCard(BuildContext context, ColorScheme colorScheme) {
    final tr = AppLocalizations.of(context)!;
    final service = AppLockService.instance;
    return AnimatedBuilder(
      animation: service,
      builder: (context, _) {
        final enabled = service.isEnabled;
        final subtitle = service.initializationFailed
            ? tr.appLockSettingsLoadFailed
            : enabled
            ? tr.appLockEnabledSubtitle
            : tr.appLockDisabledSubtitle;
        return AnimatedContainer(
          key: _securityCardKey,
          duration: const Duration(milliseconds: 220),
          padding: EdgeInsets.all(_securityHighlighted ? 2 : 0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _securityHighlighted
                  ? colorScheme.primary
                  : Colors.transparent,
              width: _securityHighlighted ? 1.5 : 0,
            ),
          ),
          child: Card(
            margin: EdgeInsets.zero,
            child: SwitchListTile.adaptive(
              value: enabled,
              secondary: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  Icons.lock_outline_rounded,
                  color: colorScheme.primary,
                  size: 18,
                ),
              ),
              title: Text(
                tr.appLock,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              onChanged:
                  _appLockToggleInProgress || service.initializationFailed
                  ? null
                  : (value) => _toggleAppLock(context, value),
            ),
          ),
        );
      },
    );
  }

  Future<void> _toggleAppLock(BuildContext context, bool enabled) async {
    if (_appLockToggleInProgress) return;
    setState(() => _appLockToggleInProgress = true);
    final tr = AppLocalizations.of(context)!;
    try {
      final result = await AppLockService.instance.setEnabled(
        enabled: enabled,
        localizedReason: tr.appLockAuthenticationReason,
      );
      if (!mounted || !context.mounted || result.isAuthenticated) return;

      final message = switch (result.status) {
        AppLockAuthStatus.cancelled => tr.appLockAuthenticationCancelled,
        AppLockAuthStatus.unavailable => tr.appLockAuthenticationUnavailable,
        AppLockAuthStatus.lockedOut => tr.appLockAuthenticationLockedOut,
        AppLockAuthStatus.failed => tr.appLockAuthenticationFailed,
        AppLockAuthStatus.authenticated => null,
      };
      if (message != null) showWarningSnackbar(context, message);
    } finally {
      if (mounted) setState(() => _appLockToggleInProgress = false);
    }
  }

  Widget _buildDangerCard(
    BuildContext context,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    final tr = AppLocalizations.of(context)!;
    return Card(
      elevation: 0,
      color: AppTheme.errorColor.withValues(alpha: isDark ? 0.1 : 0.05),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: AppTheme.errorColor.withValues(alpha: 0.22)),
      ),
      child: _buildActionTile(
        context,
        Icons.delete_forever_rounded,
        tr.clearAllData,
        tr.clearAllDataMessage,
        AppTheme.errorColor,
        colorScheme,
        onTap: _showClearDataDialog,
      ),
    );
  }

  Widget _buildActionTile(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
    Color color,
    ColorScheme colorScheme, {
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                size: 20,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildModernFooter(
    BuildContext context,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: colorScheme.outline.withValues(alpha: 0.12),
            width: 1,
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.code_rounded,
            size: 14,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Text(
            'Developed By: Sagar Haridas Kalel',
            style: TextStyle(
              fontSize: 11.5,
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  // MODERN DIALOG METHODS

  Future<void> _showExportDialog(BuildContext context) async {
    showDialog(
      context: context,
      builder: (context) => ExportDataDialog(onConfirm: _exportData),
    );
  }

  Future<void> _showImportDialog(BuildContext context) async {
    showDialog(
      context: context,
      builder: (context) => ImportDataDialog(onConfirm: _importData),
    );
  }

  void _showInfoDialog(
    BuildContext context,
    String title,
    String content,
    IconData icon,
    Color color, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    showDialog(
      context: context,
      builder: (context) => InfoDialog(
        title: title,
        content: content,
        icon: icon,
        color: color,
        actionLabel: actionLabel,
        onAction: onAction,
      ),
    );
  }

  Future<void> _openPrivacyPolicy(BuildContext context) async {
    final uri = Uri.parse(AppConstants.privacyPolicyUrl);
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      showFailureSnackbar(context, 'Could not open the privacy policy.');
    }
  }

  void _showClearDataDialog() {
    showDialog(
      context: context,
      builder: (context) => ClearDataDialog(onConfirm: _onDeleteEverything),
    );
  }

  static Map<String, List<Map<String, dynamic>>> _parseBackupRows(
    String jsonString,
  ) {
    final decoded = json.decode(jsonString);
    if (decoded is! Map) {
      throw const FormatException('Selected file is not a valid backup.');
    }

    final data = decoded['data'];
    if (data is! Map) {
      throw const FormatException('Backup file is missing app data.');
    }
    final backupFormat = decoded['backup_format'] is int
        ? decoded['backup_format'] as int
        : 1;
    if (backupFormat > 5 || backupFormat < 1) {
      throw const FormatException('This backup format is not supported.');
    }
    if (backupFormat >= 3 &&
        [
          'contact_settlements',
          'contact_settlement_effects',
          'split_obligations',
          'split_payment_events',
          'split_review_audit',
        ].any((table) => data[table] is! List)) {
      throw const FormatException('Backup is missing settlement records.');
    }
    if (backupFormat >= 5 && data['receipt_attachments'] is! List) {
      throw const FormatException('Backup is missing receipt attachments.');
    }
    final rowsByTable = <String, List<Map<String, dynamic>>>{};
    for (final table in _backupInsertOrder) {
      final rows = data[table];
      if (rows == null) {
        rowsByTable[table] = const [];
        continue;
      }

      if (rows is! List) {
        throw FormatException('Backup table "$table" is invalid.');
      }

      rowsByTable[table] = rows.map((row) {
        if (row is! Map) {
          throw FormatException('Backup table "$table" has invalid records.');
        }
        return Map<String, dynamic>.from(row);
      }).toList();
    }

    SplitBillAllocation.validateBackupRows(rowsByTable);
    if (backupFormat >= 5) _validateReceiptAttachmentRows(rowsByTable);
    final obligations = rowsByTable['split_obligations'] ?? const [];
    final obligationIds = obligations.map((row) => row['id']).toSet();
    final participantSplitById = {
      for (final row in rowsByTable['split_participants'] ?? const [])
        row['id']: row['split_id'],
    };
    final participantById = {
      for (final row in rowsByTable['split_participants'] ?? const [])
        row['id']: row,
    };
    final participantIds = participantSplitById.keys.toSet();
    final splitIds = (rowsByTable['split_expenses'] ?? const [])
        .map((row) => row['id'])
        .toSet();
    final paidByObligation = <dynamic, int>{};
    final paymentById = {
      for (final row in rowsByTable['split_payment_events'] ?? const [])
        row['id']: row,
    };
    final reversedEventIds = <dynamic>{};
    for (final row in rowsByTable['split_payment_events'] ?? const []) {
      final id = row['obligation_id'];
      final reversalId = row['reverses_event_id'];
      final amount = row['amount_paise'];
      if (!obligationIds.contains(id) ||
          amount is! int ||
          amount == 0 ||
          (amount > 0 && reversalId != null) ||
          (amount < 0 &&
              (reversalId == null ||
                  row['source_id'] != reversalId ||
                  row['source_type'] is! String ||
                  !(row['source_type'] as String).startsWith('reversal:') ||
                  !reversedEventIds.add(reversalId) ||
                  paymentById[reversalId]?['obligation_id'] != id ||
                  paymentById[reversalId]?['amount_paise'] != -amount ||
                  (paymentById[reversalId]?['amount_paise'] as int? ?? 0) <=
                      0))) {
        throw const FormatException('Backup has an invalid group payment.');
      }
      paidByObligation.update(
        id,
        (paid) => paid + (row['amount_paise'] as num).toInt(),
        ifAbsent: () => (row['amount_paise'] as num).toInt(),
      );
    }
    for (final row in obligations) {
      final amount = row['amount_paise'];
      if (!splitIds.contains(row['split_id']) ||
          amount is! int ||
          amount <= 0 ||
          (row['from_participant_id'] != null &&
              !participantIds.contains(row['from_participant_id'])) ||
          (row['to_participant_id'] != null &&
              !participantIds.contains(row['to_participant_id'])) ||
          (row['from_participant_id'] != null &&
              participantSplitById[row['from_participant_id']] !=
                  row['split_id']) ||
          (row['to_participant_id'] != null &&
              participantSplitById[row['to_participant_id']] !=
                  row['split_id']) ||
          row['from_participant_id'] == row['to_participant_id'] ||
          (paidByObligation[row['id']] ?? 0) < 0 ||
          (paidByObligation[row['id']] ?? 0) > amount) {
        throw const FormatException('Backup has an invalid group obligation.');
      }
    }
    final settlementIds = {
      for (final row in rowsByTable['contact_settlements'] ?? const [])
        row['id'],
    };
    final settlementById = {
      for (final row in rowsByTable['contact_settlements'] ?? const [])
        row['id']: row,
    };
    final obligationById = {for (final row in obligations) row['id']: row};
    final effectById = {
      for (final row in rowsByTable['contact_settlement_effects'] ?? const [])
        row['id']: row,
    };
    final auditById = {
      for (final row in rowsByTable['split_review_audit'] ?? const [])
        row['id']: row,
    };
    for (final row in rowsByTable['contact_settlement_effects'] ?? const []) {
      if (!settlementIds.contains(row['settlement_id']) ||
          (row['split_obligation_id'] != null &&
              !obligationIds.contains(row['split_obligation_id'])) ||
          (row['split_id'] != null && !splitIds.contains(row['split_id']))) {
        throw const FormatException('Backup has an invalid settlement effect.');
      }
      final obligationId = row['split_obligation_id'];
      if (obligationId != null) {
        final obligation = obligationById[obligationId]!;
        final contactParticipantId =
            obligation['from_participant_id'] ??
            obligation['to_participant_id'];
        final contactId = participantById[contactParticipantId]?['contact_id'];
        final expectedDirection = obligation['to_participant_id'] == null
            ? AppConstants.typeLend
            : AppConstants.typeBorrow;
        if (row['split_id'] != obligation['split_id'] ||
            row['effect_type'] != 'split_participant' ||
            (obligation['from_participant_id'] != null &&
                obligation['to_participant_id'] != null) ||
            contactId != settlementById[row['settlement_id']]?['contact_id'] ||
            row['direction'] != expectedDirection) {
          throw const FormatException(
            'Backup links a contact settlement to the wrong group payment.',
          );
        }
      }
    }
    final contactEventAmounts = <String, int>{};
    final legacyEffectEventIds = <dynamic>{};
    for (final event in rowsByTable['split_payment_events'] ?? const []) {
      final obligation = obligationById[event['obligation_id']]!;
      final amount = event['amount_paise'] as int;
      if (amount < 0) continue;
      final sourceType = event['source_type'];
      final sourceId = event['source_id'];
      if (sourceType == 'contact_settlement') {
        final settlement = settlementById[sourceId];
        final participantId =
            obligation['from_participant_id'] ??
            obligation['to_participant_id'];
        final contactId = participantById[participantId]?['contact_id'];
        if (settlement == null ||
            (obligation['from_participant_id'] != null &&
                obligation['to_participant_id'] != null) ||
            settlement['contact_id'] != contactId) {
          throw const FormatException(
            'Backup has a group payment without matching contact history.',
          );
        }
        final key = '$sourceId:${event['obligation_id']}';
        contactEventAmounts.update(
          key,
          (sum) => sum + amount,
          ifAbsent: () => amount,
        );
      } else if (sourceType == 'legacy_review_effect') {
        final effect = effectById[sourceId];
        if (effect == null ||
            effect['split_obligation_id'] != event['obligation_id'] ||
            effect['split_id'] != obligation['split_id'] ||
            !legacyEffectEventIds.add(sourceId) ||
            SplitBillAllocation.toPaise((effect['amount'] as num).toDouble()) !=
                amount) {
          throw const FormatException(
            'Backup has an invalid reviewed contact payment.',
          );
        }
      } else if (sourceType == 'legacy_review_manual') {
        if (auditById[sourceId]?['split_id'] != obligation['split_id']) {
          throw const FormatException(
            'Backup has an invalid reviewed group payment.',
          );
        }
      } else if (sourceType != 'group_detail' &&
          sourceType != 'group_bulk_confirmed') {
        throw const FormatException('Backup has an unknown group payment.');
      }
    }
    final expectedContactEventAmounts = <String, int>{};
    for (final effect in effectById.values) {
      final obligationId = effect['split_obligation_id'];
      if (obligationId == null || legacyEffectEventIds.contains(effect['id'])) {
        continue;
      }
      final key = '${effect['settlement_id']}:$obligationId';
      final amount = SplitBillAllocation.toPaise(
        (effect['amount'] as num).toDouble(),
      );
      expectedContactEventAmounts.update(
        key,
        (sum) => sum + amount,
        ifAbsent: () => amount,
      );
    }
    if (contactEventAmounts.length != expectedContactEventAmounts.length ||
        contactEventAmounts.keys.any(
          (key) => contactEventAmounts[key] != expectedContactEventAmounts[key],
        )) {
      throw const FormatException(
        'Backup group payments do not match contact settlement history.',
      );
    }
    for (final row in rowsByTable['split_expenses'] ?? const []) {
      final participantRows = (rowsByTable['split_participants'] ?? const [])
          .where((participant) => participant['split_id'] == row['id']);
      final totalPaise = ((row['total_amount'] as num).toDouble() * 100)
          .round();
      final participantSharePaise = participantRows.fold<int>(
        0,
        (sum, participant) =>
            sum +
            ((participant['share_amount'] as num).toDouble() * 100).round(),
      );
      final userNet =
          ((row['paid_by_user'] as num).toDouble() * 100).round() -
          (totalPaise - participantSharePaise);
      final hasObligation = obligations.any(
        (obligation) => obligation['split_id'] == row['id'],
      );
      final hasUnrepresentedDebt =
          userNet != 0 ||
          participantRows.any(
            (participant) =>
                (((participant['expense_paid'] as num?) ?? 0).toDouble() * 100)
                    .round() !=
                ((participant['share_amount'] as num).toDouble() * 100).round(),
          );
      if (row['settlement_mode'] == null ||
          (row['settlement_mode'] == 'edge_ledger' &&
              (backupFormat < 3 || (!hasObligation && hasUnrepresentedDebt)))) {
        row['settlement_mode'] = 'review_required';
      }
      if (row['settlement_mode'] != 'edge_ledger' &&
          row['settlement_mode'] != 'review_required') {
        throw const FormatException('Backup has an unknown settlement mode.');
      }
      if (row['settlement_mode'] != 'edge_ledger') {
        if (hasObligation) {
          throw const FormatException(
            'Backup review expense has active group obligations.',
          );
        }
        continue;
      }

      if (row['status'] == AppConstants.statusSettled &&
          obligations.any(
            (obligation) =>
                obligation['split_id'] == row['id'] &&
                (obligation['amount_paise'] as int) >
                    (paidByObligation[obligation['id']] ?? 0),
          )) {
        throw const FormatException(
          'Backup marks an unpaid group obligation as settled.',
        );
      }

      final incoming = <dynamic, int>{};
      final outgoing = <dynamic, int>{};
      for (final obligation in obligations.where(
        (item) => item['split_id'] == row['id'],
      )) {
        final amount = obligation['amount_paise'] as int;
        incoming.update(
          obligation['to_participant_id'],
          (current) => current + amount,
          ifAbsent: () => amount,
        );
        outgoing.update(
          obligation['from_participant_id'],
          (current) => current + amount,
          ifAbsent: () => amount,
        );
      }
      final userRouteNet = (incoming[null] ?? 0) - (outgoing[null] ?? 0);
      if (userRouteNet != userNet ||
          participantRows.any((participant) {
            final id = participant['id'];
            final routeNet = (incoming[id] ?? 0) - (outgoing[id] ?? 0);
            final paid =
                (((participant['expense_paid'] as num?) ?? 0).toDouble() * 100)
                    .round();
            final share =
                ((participant['share_amount'] as num).toDouble() * 100).round();
            return routeNet != paid - share;
          })) {
        throw const FormatException('Backup group obligations do not balance.');
      }
      final expectedContactBalance = <String, int>{};
      for (final obligation in obligations.where(
        (item) => item['split_id'] == row['id'],
      )) {
        final fromId = obligation['from_participant_id'];
        final toId = obligation['to_participant_id'];
        if (fromId != null && toId != null) continue;
        final remaining =
            (obligation['amount_paise'] as int) -
            (paidByObligation[obligation['id']] ?? 0);
        if (remaining == 0) continue;
        final contactId = participantById[fromId ?? toId]?['contact_id'];
        final type = toId == null
            ? AppConstants.typeLend
            : AppConstants.typeBorrow;
        final key = '$contactId:$type';
        expectedContactBalance.update(
          key,
          (amount) => amount + remaining,
          ifAbsent: () => remaining,
        );
      }
      final recordedContactBalance = <String, int>{};
      for (final transaction in (rowsByTable['transactions'] ?? const []).where(
        (item) =>
            item['source_type'] == AppConstants.sourceTypeSplit &&
            item['source_id'] == row['id'] &&
            item['transaction_category'] == AppConstants.categorySplit,
      )) {
        final key = '${transaction['contact_id']}:${transaction['type']}';
        final amount = ((transaction['amount'] as num).toDouble() * 100)
            .round();
        recordedContactBalance.update(
          key,
          (current) => current + amount,
          ifAbsent: () => amount,
        );
      }
      if (expectedContactBalance.length != recordedContactBalance.length ||
          expectedContactBalance.keys.any(
            (key) => expectedContactBalance[key] != recordedContactBalance[key],
          )) {
        throw const FormatException(
          'Backup group contact balances do not match payment records.',
        );
      }
    }
    return rowsByTable;
  }

  static void _validateReceiptAttachmentRows(
    Map<String, List<Map<String, dynamic>>> rows,
  ) {
    final expenseIds = (rows['expenses'] ?? const [])
        .map((row) => row['id'])
        .toSet();
    final transactionRows = {
      for (final row in rows['transactions'] ?? const []) row['id']: row,
    };
    final splitIds = (rows['split_expenses'] ?? const [])
        .map((row) => row['id'])
        .toSet();
    final ids = <int>{};
    for (final row in rows['receipt_attachments'] ?? const []) {
      final id = row['id'];
      if (id is! int || !ids.add(id)) {
        throw const FormatException('Backup has invalid receipt records.');
      }
      final owners = [
        row['expense_id'],
        row['transaction_id'],
        row['split_id'],
      ];
      if (owners.where((value) => value != null).length != 1) {
        throw const FormatException('Backup receipt owner is invalid.');
      }
      final owner = owners.singleWhere((value) => value != null);
      final validOwner = row['expense_id'] != null
          ? expenseIds.contains(owner)
          : row['split_id'] != null
          ? splitIds.contains(owner)
          : transactionRows.containsKey(owner);
      if (!validOwner ||
          row['byte_size'] is! int ||
          (row['byte_size'] as int) <= 0 ||
          (row['byte_size'] as int) > ReceiptAttachmentConfig.maxFileBytes) {
        throw const FormatException('Backup receipt record is invalid.');
      }
      final mime = row['mime_type'];
      final extension = mime == 'application/pdf'
          ? 'pdf'
          : mime == 'image/jpeg'
          ? 'jpg'
          : null;
      final displayName = row['display_name'];
      if (extension == null ||
          row['relative_path'] != 'receipts/$id.$extension' ||
          displayName is! String ||
          displayName.isEmpty ||
          displayName.length > 120 ||
          displayName.contains('/') ||
          displayName.contains(r'\') ||
          RegExp(r'[\u0000-\u001f]').hasMatch(displayName) ||
          !displayName.toLowerCase().endsWith('.$extension')) {
        throw const FormatException('Backup receipt path is invalid.');
      }
      if (row['transaction_id'] != null) {
        final transaction = transactionRows[owner] as Map?;
        final category = transaction?['transaction_category'];
        if (![
              AppConstants.categoryCash,
              AppConstants.categoryUdhari,
              AppConstants.categorySharedSpend,
            ].contains(category) ||
            transaction?['is_settlement'] == 1 ||
            transaction?['source_type'] == AppConstants.sourceTypeSplit ||
            (transaction?['source_type'] is String &&
                (transaction?['source_type'] as String).startsWith(
                  'contact_settlement',
                ))) {
          throw const FormatException(
            'Backup receipt transaction owner is invalid.',
          );
        }
      }
    }
  }

  Future<_ParsedBackup> _parseBackupBytes(
    Uint8List bytes,
    String fileName,
  ) async {
    final extension = fileName.toLowerCase();
    if (extension.endsWith(AppConstants.jsonExtension)) {
      final jsonString = utf8.decode(bytes);
      final rows = _parseBackupRows(jsonString);
      if ((rows['receipt_attachments'] ?? const []).isNotEmpty) {
        throw const FormatException(
          'This backup contains receipts but is missing its archive files.',
        );
      }
      return _ParsedBackup(rows: rows);
    }

    if (!extension.endsWith(AppConstants.backupExtension) &&
        !extension.endsWith('.zip')) {
      throw const FormatException('Selected file is not a valid backup.');
    }

    final archive = ZipDecoder().decodeBytes(bytes, verify: true);
    return _parseBackupArchive(archive);
  }

  Future<_ParsedBackup> _parseBackupFile(File file, String fileName) async {
    final extension = fileName.toLowerCase();
    if (!extension.endsWith(AppConstants.backupExtension) &&
        !extension.endsWith('.zip')) {
      throw const FormatException('Selected file is not a valid backup.');
    }
    final input = InputFileStream(file.path);
    try {
      final archive = ZipDecoder().decodeStream(input, verify: true);
      return await _parseBackupArchive(archive);
    } finally {
      input.close();
    }
  }

  Future<_ParsedBackup> _parseBackupArchive(Archive archive) async {
    final dataEntry = archive.findFile('data.json');
    if (dataEntry == null) {
      throw const FormatException('Backup file is missing app data.');
    }

    final dataJson = utf8.decode(dataEntry.content);
    final rows = _parseBackupRows(dataJson);
    final tempRoot = await getTemporaryDirectory();
    final tempAvatarDir = Directory(
      '${tempRoot.path}/borrowledger_avatar_import_${DateTime.now().microsecondsSinceEpoch}',
    );
    await tempAvatarDir.create(recursive: true);
    Directory? extractedAvatarDirectory;
    Directory? extractedReceiptDirectory;
    final extractedReceiptFiles = <int, File>{};
    try {
      var extractedCount = 0;
      final avatarService = ContactAvatarService.instance;
      for (final entry in archive.files) {
        if (!entry.isFile || !entry.name.startsWith('avatars/')) continue;
        final fileName = entry.name.substring('avatars/'.length);
        if (!avatarService.isSafeArchiveAvatarName(fileName)) {
          throw const FormatException('Backup contains an unsafe avatar file.');
        }
        if (entry.size > ContactAvatarService.maxImportAvatarBytes) continue;
        final content = entry.content;
        if (content.isEmpty) continue;
        final outFile = File('${tempAvatarDir.path}/$fileName');
        await outFile.writeAsBytes(content, flush: true);
        extractedCount++;
      }
      if (extractedCount > 0) {
        extractedAvatarDirectory = tempAvatarDir;
      } else {
        await tempAvatarDir.delete(recursive: true);
      }

      final receiptRows = rows['receipt_attachments'] ?? const [];
      if (receiptRows.isNotEmpty) {
        extractedReceiptDirectory = Directory(
          '${tempRoot.path}/borrowledger_receipt_import_${DateTime.now().microsecondsSinceEpoch}',
        );
        await extractedReceiptDirectory.create(recursive: true);
        final expectedPaths = receiptRows
            .map((row) => row['relative_path'] as String)
            .toSet();
        final archivedReceiptPaths = archive.files
            .where(
              (entry) => entry.isFile && entry.name.startsWith('receipts/'),
            )
            .map((entry) => entry.name)
            .toList();
        if (archivedReceiptPaths.length != expectedPaths.length ||
            archivedReceiptPaths.toSet().length !=
                archivedReceiptPaths.length ||
            archivedReceiptPaths.toSet().difference(expectedPaths).isNotEmpty) {
          throw const FormatException(
            'Backup receipt files do not match their records.',
          );
        }
        for (final row in receiptRows) {
          final id = row['id'] as int;
          final archivePath = row['relative_path'] as String;
          final entry = archive.findFile(archivePath);
          if (entry == null ||
              !entry.isFile ||
              entry.size != row['byte_size'] ||
              entry.size > ReceiptAttachmentConfig.maxFileBytes) {
            throw const FormatException(
              'Backup receipt file is missing or too large.',
            );
          }
          final content = entry.content;
          final mime = row['mime_type'];
          final validSignature = mime == 'application/pdf'
              ? content.length >= 5 &&
                    String.fromCharCodes(content.take(5)) == '%PDF-'
              : content.length >= 3 &&
                    content[0] == 0xff &&
                    content[1] == 0xd8 &&
                    content[2] == 0xff;
          if (!validSignature || content.length != row['byte_size']) {
            throw const FormatException('Backup receipt file is damaged.');
          }
          final extension = mime == 'application/pdf' ? 'pdf' : 'jpg';
          final outFile = File(
            '${extractedReceiptDirectory.path}/$id.$extension',
          );
          await outFile.writeAsBytes(content, flush: true);
          extractedReceiptFiles[id] = outFile;
        }
      } else if (archive.files.any(
        (entry) => entry.isFile && entry.name.startsWith('receipts/'),
      )) {
        throw const FormatException(
          'Backup contains unreferenced receipt files.',
        );
      }
      return _ParsedBackup(
        rows: rows,
        extractedAvatarDirectory: extractedAvatarDirectory,
        extractedReceiptDirectory: extractedReceiptDirectory,
        extractedReceiptFiles: extractedReceiptFiles,
      );
    } catch (_) {
      if (await tempAvatarDir.exists()) {
        await tempAvatarDir.delete(recursive: true);
      }
      if (extractedReceiptDirectory != null &&
          await extractedReceiptDirectory.exists()) {
        await extractedReceiptDirectory.delete(recursive: true);
      }
      rethrow;
    }
  }

  Future<String?> _askForBackupPassword({required bool importing}) {
    return showDialog<String>(
      context: context,
      builder: (context) => BackupPasswordDialog(importing: importing),
    );
  }

  Future<bool> _confirmLegacyBackupImport() async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => const LegacyBackupWarningDialog(),
        ) ??
        false;
  }

  Future<void> _replaceAvatarDirectoryFromImport(
    Directory? tempAvatarDir,
  ) async {
    final avatarService = ContactAvatarService.instance;
    await avatarService.clearAllAvatars();
    if (tempAvatarDir == null || !await tempAvatarDir.exists()) return;

    final avatarDir = await avatarService.avatarDirectory();
    await for (final entity in tempAvatarDir.list()) {
      if (entity is! File) continue;
      final fileName = entity.uri.pathSegments.last;
      if (!avatarService.isSafeArchiveAvatarName(fileName)) continue;
      await entity.copy('${avatarDir.path}/$fileName');
    }
    await tempAvatarDir.delete(recursive: true);
  }

  String _backupErrorMessage(Object error, AppLocalizations tr) {
    if (error is BackupAuthenticationException) {
      return tr.incorrectBackupPassword;
    }
    if (error is BackupFormatException) {
      return tr.backupTamperedOrInvalid;
    }
    if (error is FormatException) {
      if (error.message.toLowerCase().contains('receipt')) {
        return tr.receiptBackupIssue;
      }
      return error.message;
    }

    return error.toString().replaceFirst('Exception: ', '');
  }

  Future<void> _rebuildSplitBillsFromLegacyBackup(
    sqflite.Transaction txn,
  ) async {
    await txn.execute('''
      INSERT INTO split_bills (
        split_id,
        title,
        amount,
        paid_by_user,
        paid_by_contact_id,
        date,
        note,
        created_at,
        updated_at
      )
      SELECT
        id,
        title,
        paid_by_user,
        1,
        NULL,
        date,
        description,
        created_at,
        updated_at
      FROM split_expenses
      WHERE paid_by_user > 0.009
    ''');

    await txn.execute('''
      INSERT INTO split_bills (
        split_id,
        title,
        amount,
        paid_by_user,
        paid_by_contact_id,
        date,
        note,
        created_at,
        updated_at
      )
      SELECT
        se.id,
        se.title,
        sp.expense_paid,
        0,
        sp.contact_id,
        se.date,
        se.description,
        se.created_at,
        se.updated_at
      FROM split_expenses se
      INNER JOIN split_participants sp ON se.id = sp.split_id
      WHERE sp.expense_paid > 0.009
    ''');

    await txn.execute('''
      INSERT INTO split_bills (
        split_id,
        title,
        amount,
        paid_by_user,
        paid_by_contact_id,
        date,
        note,
        created_at,
        updated_at
      )
      SELECT
        se.id,
        se.title,
        se.total_amount,
        1,
        NULL,
        se.date,
        se.description,
        se.created_at,
        se.updated_at
      FROM split_expenses se
      WHERE NOT EXISTS (
        SELECT 1 FROM split_bills sb WHERE sb.split_id = se.id
      )
    ''');
  }

  void _dismissLoadingDialog() {
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
  }

  // EXPORT FUNCTIONALITY
  Future<void> _exportData() async {
    developer.log('🚀 Starting export process...');

    final tr = AppLocalizations.of(context)!;
    var loadingShown = false;
    Directory? workDirectory;
    var transferOwnershipToDialog = false;
    try {
      final password = await _askForBackupPassword(importing: false);
      if (password == null) return;
      if (!mounted) return;

      // Show loading
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AppLoadingDialog(message: tr.preparingExport),
      );
      loadingShown = true;

      developer.log('📊 Fetching database data...');
      final dbHelper = DatabaseHelper();
      await dbHelper.ensureSharedSpendPurposeTable();
      final db = await dbHelper.database;
      // A single SQLite read transaction keeps bills, obligations, payments,
      // and contact effects at the same point in time during export.
      final snapshot = await db.transaction((txn) async {
        final tables = <String, List<Map<String, Object?>>>{};
        for (final table in _backupInsertOrder) {
          tables[table] = await txn.query(table);
        }
        return tables;
      });
      final tempRoot = await getTemporaryDirectory();
      final backupWorkDirectory = Directory(
        '${tempRoot.path}/borrowledger_backup_${DateTime.now().microsecondsSinceEpoch}',
      );
      workDirectory = backupWorkDirectory;
      await backupWorkDirectory.create(recursive: true);
      final contacts = snapshot['contacts']!;
      final transactions = snapshot['transactions']!;
      final expenses = snapshot['expenses']!;
      final splits = snapshot['split_expenses']!;
      final participants = snapshot['split_participants']!;
      final splitBills = snapshot['split_bills']!;
      final splitBillShares = snapshot['split_bill_shares']!;
      final splitObligations = snapshot['split_obligations']!;
      final splitReviewAudit = snapshot['split_review_audit']!;
      final splitPaymentEvents = snapshot['split_payment_events']!;
      final contactSettlements = snapshot['contact_settlements']!;
      final contactSettlementEffects = snapshot['contact_settlement_effects']!;
      final udhariItems = snapshot['udhari_items']!;
      final udhariQuantities = snapshot['udhari_quantities']!;
      final sharedSpendPurposes = snapshot['shared_spend_purposes']!;
      final receiptRows = <Map<String, Object?>>[];
      final receiptFiles = <String, File>{};
      for (final storedRow in snapshot['receipt_attachments']!) {
        final attachment = ReceiptAttachmentModel.fromMap(storedRow);
        final id = attachment.id;
        if (id == null) {
          throw const FormatException('A receipt record has no identifier.');
        }
        final file = await ReceiptAttachmentService.instance.resolveFile(
          attachment,
        );
        if (file == null) {
          throw const FormatException(
            'A saved receipt file is missing. Reattach it before creating a backup.',
          );
        }
        final extension = attachment.mimeType == 'application/pdf'
            ? 'pdf'
            : 'jpg';
        final archivePath = 'receipts/$id.$extension';
        receiptFiles[archivePath] = file;
        receiptRows.add({...storedRow, 'relative_path': archivePath});
      }

      final exportData = {
        'app': tr.appName,
        'version': AppInfoService.instance.fullVersion,
        'backup_format': 5,
        'exported_at': DateTime.now().toIso8601String(),
        'data': {
          'contacts': contacts,
          'transactions': transactions,
          'expenses': expenses,
          'split_expenses': splits,
          'split_participants': participants,
          'split_bills': splitBills,
          'split_bill_shares': splitBillShares,
          'split_obligations': splitObligations,
          'split_review_audit': splitReviewAudit,
          'split_payment_events': splitPaymentEvents,
          'contact_settlements': contactSettlements,
          'contact_settlement_effects': contactSettlementEffects,
          'udhari_items': udhariItems,
          'udhari_quantities': udhariQuantities,
          'shared_spend_purposes': sharedSpendPurposes,
          'receipt_attachments': receiptRows,
        },
        'stats': {
          'total_transactions': transactions.length,
          'total_expenses': expenses.length,
          'total_splits': splits.length,
          'total_split_bills': splitBills.length,
          'total_split_bill_shares': splitBillShares.length,
          'total_udhari_items': udhariItems.length,
          'total_udhari_quantities': udhariQuantities.length,
          'total_shared_spend_purposes': sharedSpendPurposes.length,
        },
      };

      developer.log('🔄 Preparing streaming archive...');
      final dataJsonFile = File('${backupWorkDirectory.path}/data.json');
      await dataJsonFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(exportData),
        flush: true,
      );

      final avatarService = ContactAvatarService.instance;
      final avatarFiles = <String, File>{};
      for (final contact in contacts) {
        final avatar = contact['avatar'] as String?;
        final avatarName = avatarService.avatarFileNameFromReference(avatar);
        if (avatarName == null || avatarFiles.containsKey(avatarName)) {
          continue;
        }
        final avatarFile = await avatarService.resolveAvatarFile(avatar);
        if (avatarFile != null && await avatarFile.exists()) {
          avatarFiles[avatarName] = avatarFile;
        }
      }

      final manifest = {
        'format': 'borrowledger_backup',
        'format_version': 5,
        'app_version': AppInfoService.instance.fullVersion,
        'exported_at': exportData['exported_at'],
        'avatar_count': avatarFiles.length,
        'receipt_count': receiptFiles.length,
      };
      final manifestFile = File('${backupWorkDirectory.path}/manifest.json');
      await manifestFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert(manifest),
        flush: true,
      );
      final zipFile = File('${backupWorkDirectory.path}/backup.zip');
      final zipEncoder = ZipFileEncoder()..create(zipFile.path);
      await zipEncoder.addFile(dataJsonFile, 'data.json');
      await zipEncoder.addFile(manifestFile, 'manifest.json');
      for (final entry in avatarFiles.entries) {
        await zipEncoder.addFile(entry.value, 'avatars/${entry.key}');
      }
      for (final entry in receiptFiles.entries) {
        await zipEncoder.addFile(entry.value, entry.key);
      }
      await zipEncoder.close();
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final fileName =
          '${AppConstants.exportFilePrefix}$timestamp${AppConstants.backupExtension}';
      final encryptedFile = File('${backupWorkDirectory.path}/$fileName');
      await _backupCryptoService.encryptFile(
        input: zipFile,
        output: encryptedFile,
        password: password,
      );
      developer.log('📝 File name: $fileName');

      if (!mounted) return;
      _dismissLoadingDialog();
      loadingShown = false;

      final savedPath = await _backupFileService.saveBackupFile(
        fileName: fileName,
        file: encryptedFile,
      );
      if (savedPath == null) {
        developer.log('ℹ️ Export cancelled by user');
        return;
      }

      developer.log('✅ Export completed successfully: $savedPath');
      if (!mounted) return;

      // Show success dialog
      transferOwnershipToDialog = true;
      showDialog(
        context: context,
        builder: (context) => ExportSuccessDialog(
          fileName: fileName,
          transactionsCount: transactions.length,
          splitsCount: splits.length,
          expensesCount: expenses.length,
          onShare: () async {
            try {
              await _backupFileService.shareBackupFile(
                fileName: fileName,
                file: encryptedFile,
                text: tr.encryptedBackupShareWarning,
                subject: tr.appName,
              );
              if (context.mounted) Navigator.pop(context);
            } catch (error) {
              if (context.mounted) {
                showFailureSnackbar(context, '${tr.shareFailed}: $error');
              }
            }
          },
        ),
      ).whenComplete(() async {
        try {
          if (await backupWorkDirectory.exists()) {
            await backupWorkDirectory.delete(recursive: true);
          }
        } catch (error) {
          developer.log('Temporary backup cleanup failed: $error');
        }
      });
    } catch (e, stackTrace) {
      developer.log('❌ Export failed: $e');
      developer.log('Stack trace: $stackTrace');

      if (!mounted) return;
      if (loadingShown) _dismissLoadingDialog();

      showFailureSnackbar(
        context,
        '${tr.exportFailed}: ${_backupErrorMessage(e, tr)}',
        action: SnackBarAction(
          label: tr.retry,
          textColor: Colors.white,
          onPressed: _exportData,
        ),
      );
    } finally {
      if (!transferOwnershipToDialog && workDirectory != null) {
        try {
          if (await workDirectory.exists()) {
            await workDirectory.delete(recursive: true);
          }
        } catch (error) {
          developer.log('Temporary backup cleanup failed: $error');
        }
      }
    }
  }

  // IMPORT FUNCTIONALITY
  Future<void> _importData() async {
    developer.log('🚀 Starting import process...');

    final tr = AppLocalizations.of(context)!;
    var loadingShown = false;
    File? decryptedArchiveFile;
    File? encryptedSourceFile;
    _ParsedBackup? parsedBackupForCleanup;
    final stagedReceiptFiles = <File>[];
    var databaseImportCommitted = false;
    void showImportLoading() {
      if (!mounted || loadingShown) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AppLoadingDialog(message: tr.importingData),
      );
      loadingShown = true;
    }

    try {
      // Pick file
      developer.log('📁 Opening file picker...');
      final selectedBackup = await _backupFileService.pickBackup();
      if (selectedBackup == null) {
        developer.log('❌ No file selected');
        return;
      }

      developer.log('✅ File selected: ${selectedBackup.name}');

      _ParsedBackup? parsedBackup;
      Uint8List? bytesToParse;
      var usedEncryptedBackup = false;
      final selectedFile = selectedBackup.path == null
          ? null
          : File(selectedBackup.path!);
      if (selectedFile != null &&
          await _backupCryptoService.isStreamingEnvelopeFile(selectedFile)) {
        final password = await _askForBackupPassword(importing: true);
        if (password == null) return;
        showImportLoading();
        final temporaryDirectory = await getTemporaryDirectory();
        decryptedArchiveFile = File(
          '${temporaryDirectory.path}/borrowledger_import_${DateTime.now().microsecondsSinceEpoch}.zip',
        );
        await _backupCryptoService.decryptFile(
          input: selectedFile,
          output: decryptedArchiveFile,
          password: password,
        );
        usedEncryptedBackup = true;
        parsedBackup = await _parseBackupFile(
          decryptedArchiveFile,
          'inner.blbackup',
        );
      } else {
        final selectedBytes = await selectedBackup.readBytes();
        if (_backupCryptoService.isStreamingEnvelopeBytes(selectedBytes)) {
          final password = await _askForBackupPassword(importing: true);
          if (password == null) return;
          showImportLoading();
          final temporaryDirectory = await getTemporaryDirectory();
          encryptedSourceFile = File(
            '${temporaryDirectory.path}/borrowledger_import_source_${DateTime.now().microsecondsSinceEpoch}.blbackup',
          );
          await encryptedSourceFile.writeAsBytes(selectedBytes, flush: true);
          decryptedArchiveFile = File(
            '${temporaryDirectory.path}/borrowledger_import_${DateTime.now().microsecondsSinceEpoch}.zip',
          );
          await _backupCryptoService.decryptFile(
            input: encryptedSourceFile,
            output: decryptedArchiveFile,
            password: password,
          );
          await encryptedSourceFile.delete();
          encryptedSourceFile = null;
          usedEncryptedBackup = true;
          parsedBackup = await _parseBackupFile(
            decryptedArchiveFile,
            'inner.blbackup',
          );
        } else if (_backupCryptoService.isEncryptedEnvelope(selectedBytes)) {
          final password = await _askForBackupPassword(importing: true);
          if (password == null) return;
          showImportLoading();
          bytesToParse = await _backupCryptoService.decrypt(
            envelopeBytes: selectedBytes,
            password: password,
          );
          usedEncryptedBackup = true;
        } else {
          if (!await _confirmLegacyBackupImport()) return;
          showImportLoading();
          bytesToParse = selectedBytes;
        }
      }

      if (!mounted) return;

      developer.log('📖 Reading file...');
      parsedBackup ??= await _parseBackupBytes(
        bytesToParse!,
        usedEncryptedBackup ? 'inner.blbackup' : selectedBackup.name,
      );
      parsedBackupForCleanup = parsedBackup;
      final backupRows = parsedBackup.rows;
      developer.log('✅ Backup parsed');

      developer.log('✅ Backup file validated');
      final dbHelper = DatabaseHelper();

      // Log what we're about to import
      developer.log('📊 Import contents:');
      developer.log('  - Contacts: ${backupRows['contacts']?.length ?? 0}');
      developer.log(
        '  - Transactions: ${backupRows['transactions']?.length ?? 0}',
      );
      developer.log('  - Expenses: ${backupRows['expenses']?.length ?? 0}');
      developer.log(
        '  - Split Expenses: ${backupRows['split_expenses']?.length ?? 0}',
      );
      developer.log(
        '  - Participants: ${backupRows['split_participants']?.length ?? 0}',
      );
      developer.log(
        '  - Split Bills: ${backupRows['split_bills']?.length ?? 0}',
      );

      await dbHelper.ensureSharedSpendPurposeTable();
      stagedReceiptFiles.addAll(await _stageImportedReceiptFiles(parsedBackup));
      final db = await dbHelper.database;
      await db.transaction((txn) async {
        developer.log('🗑️ Clearing existing data...');
        for (final table in _backupDeleteOrder) {
          await txn.delete(table);
        }
        developer.log('✅ Data cleared');

        for (final table in _backupInsertOrder) {
          final rows = backupRows[table] ?? const <Map<String, dynamic>>[];
          developer.log('📥 Importing $table...');
          for (final row in rows) {
            await txn.insert(table, row);
          }
          developer.log('✅ Imported ${rows.length} rows into $table');
        }

        if ((backupRows['split_bills'] ?? const []).isEmpty &&
            (backupRows['split_expenses'] ?? const []).isNotEmpty) {
          developer.log('🧾 Rebuilding split bill rows for older backup...');
          await _rebuildSplitBillsFromLegacyBackup(txn);
          developer.log('✅ Split bill rows rebuilt');
        }
      });
      databaseImportCommitted = true;
      try {
        await ReceiptAttachmentService.instance.cleanupOrphanedFiles();
      } catch (error) {
        developer.log('Receipt orphan cleanup after import failed: $error');
      }
      if (parsedBackup.extractedAvatarDirectory != null) {
        await _replaceAvatarDirectoryFromImport(
          parsedBackup.extractedAvatarDirectory,
        );
      }

      // Reload stats
      developer.log('🔄 Reloading statistics...');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      developer.log('✅ Statistics reloaded');

      if (!mounted) return;
      _dismissLoadingDialog();
      loadingShown = false;
      Navigator.pop(context); // Close drawer
      developer.log('✅ Import completed successfully');

      // Show success dialog
      showDialog(
        context: context,
        builder: (context) => ImportSuccessDialog(
          transactionsCount: backupRows['transactions']?.length ?? 0,
          splitsCount: backupRows['split_expenses']?.length ?? 0,
          expensesCount: backupRows['expenses']?.length ?? 0,
          onRestart: () => restartApp(context),
        ),
      );
    } catch (e, stackTrace) {
      developer.log('❌ Import failed: $e');
      developer.log('Stack trace: $stackTrace');

      if (!mounted) return;
      if (loadingShown) _dismissLoadingDialog();
      showFailureSnackbar(
        context,
        '${tr.importFailed}: ${_backupErrorMessage(e, tr)}',
      );
    } finally {
      try {
        if (!databaseImportCommitted) {
          for (final file in stagedReceiptFiles) {
            if (await file.exists()) await file.delete();
          }
        }
        final avatarDirectory =
            parsedBackupForCleanup?.extractedAvatarDirectory;
        final receiptDirectory =
            parsedBackupForCleanup?.extractedReceiptDirectory;
        if (avatarDirectory != null && await avatarDirectory.exists()) {
          await avatarDirectory.delete(recursive: true);
        }
        if (receiptDirectory != null && await receiptDirectory.exists()) {
          await receiptDirectory.delete(recursive: true);
        }
        if (decryptedArchiveFile != null &&
            await decryptedArchiveFile.exists()) {
          await decryptedArchiveFile.delete();
        }
        if (encryptedSourceFile != null && await encryptedSourceFile.exists()) {
          await encryptedSourceFile.delete();
        }
      } catch (error) {
        developer.log('Temporary import cleanup failed: $error');
      }
    }
  }

  Future<List<File>> _stageImportedReceiptFiles(_ParsedBackup backup) async {
    final rows = backup.rows['receipt_attachments'] ?? const [];
    if (rows.isEmpty) return const [];
    final directory = await ReceiptAttachmentService.instance
        .attachmentDirectory();
    final staged = <File>[];
    final generation = DateTime.now().microsecondsSinceEpoch;
    try {
      for (final row in rows) {
        final id = row['id'] as int;
        final source = backup.extractedReceiptFiles[id];
        if (source == null || !await source.exists()) {
          throw const FormatException('Backup receipt file is missing.');
        }
        final extension = row['mime_type'] == 'application/pdf' ? 'pdf' : 'jpg';
        final fileName = 'receipt_import_${generation}_$id.$extension';
        final target = File('${directory.path}/$fileName');
        await source.copy(target.path);
        staged.add(target);
        row['relative_path'] =
            '${ReceiptAttachmentConfig.directoryName}/$fileName';
      }
      return staged;
    } catch (_) {
      for (final file in staged) {
        if (await file.exists()) await file.delete();
      }
      rethrow;
    }
  }

  // HOW IT WORKS DIALOG
  void _showHowItWorksDialog(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final tr = AppLocalizations.of(context)!;

    showDialog(
      context: context,
      builder: (context) => AppDialogShell(
        icon: const AppDialogIcon(
          icon: Icons.help_outline_rounded,
          color: AppTheme.infoColor,
        ),
        title: tr.howBackupWorks,
        content: [
          _buildHowItWorksItem(
            context,
            Icons.cloud_upload_rounded,
            tr.exportData,
            '${tr.createsJsonFile}\n'
            '• ${tr.allTransactionsLendBorrow}\n'
            '• ${tr.allPersonalExpenses}\n'
            '• ${tr.allSplitExpenses}\n'
            '• ${tr.contactReferences}\n\n'
            '${tr.fileSavedLocally}',
            AppTheme.successColor,
            colorScheme,
          ),
          const SizedBox(height: 10),
          _buildHowItWorksItem(
            context,
            Icons.cloud_download_rounded,
            tr.importData,
            '${tr.restoresDataFromBackup}\n'
            '• ${tr.replacesAllCurrentData}\n'
            '• ${tr.importsAllRecords}\n'
            '• ${tr.maintainsRelationships}\n\n'
            '${tr.alwaysExportBeforeImporting}',
            colorScheme.secondary,
            colorScheme,
          ),
          const SizedBox(height: 10),
          _buildHowItWorksItem(
            context,
            Icons.tips_and_updates_rounded,
            tr.bestPractices,
            '• ${tr.exportRegularly}\n'
            '• ${tr.storeInCloudStorage}\n'
            '• ${tr.neverDeleteLastBackup}\n'
            '• ${tr.shareBackupsSecurely}',
            AppTheme.warningColor,
            colorScheme,
          ),
          const SizedBox(height: 10),
          AppDialogNotice(
            color: colorScheme.primary,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: colorScheme.primary, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tr.backupFilesInJson,
                    style: TextStyle(
                      fontSize: 12,
                      color: colorScheme.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        actions: [
          Expanded(
            child: FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr.gotIt),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHowItWorksItem(
    BuildContext context,
    IconData icon,
    String title,
    String content,
    Color color,
    ColorScheme colorScheme,
  ) {
    return AppDialogNotice(
      color: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            content,
            style: TextStyle(
              fontSize: 13,
              color: colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> restartApp(context) async {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (context) => const SplashScreen()),
      (_) => false,
    );
  }

  Future<void> shareExportedData(Uint8List bytes, String fileName) async {
    final tr = AppLocalizations.of(context)!;
    Navigator.pop(context);
    developer.log('📤 Attempting to share file...');

    try {
      final formattedDate = DateFormat(
        AppConstants.dateTimeFormat,
      ).format(DateTime.now());

      await _backupFileService.shareBackup(
        fileName: fileName,
        bytes: bytes,
        text: 'HisaabMate Backup File\nExported on: $formattedDate',
        subject: 'HisaabMate Backup ($formattedDate)',
      );
      developer.log('✅ Share dialog opened');
    } catch (e) {
      developer.log('❌ Share failed: $e');
      if (mounted) showFailureSnackbar(context, '${tr.shareFailed} $e');
    }
  }

  Future<void> _onDeleteEverything() async {
    Navigator.pop(context); // Close dialog
    Navigator.pop(context); // Close drawer
    final tr = AppLocalizations.of(context)!;
    // Show loading
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AppLoadingDialog(
        message: tr.deletingData,
        color: AppTheme.errorColor,
      ),
    );

    try {
      await DatabaseHelper().clearAllData();
      await ReceiptAttachmentService.instance.clearAllFiles();

      if (mounted) {
        Navigator.pop(context); // Close loading
        showSuccessSnackbar(context, tr.allDataCleared);
        restartApp(context);
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // Close loading
        showFailureSnackbar(context, '${tr.failedToDelete} $e');
      }
    }
  }
}

class _UserProfileDialog extends StatefulWidget {
  final UserProfileModel initialProfile;
  final UserProfileRepository repository;

  const _UserProfileDialog({
    required this.initialProfile,
    required this.repository,
  });

  @override
  State<_UserProfileDialog> createState() => _UserProfileDialogState();
}

class _UserProfileDialogState extends State<_UserProfileDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _upiIdController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialProfile.name);
    _phoneController = TextEditingController(text: widget.initialProfile.phone);
    _upiIdController = TextEditingController(text: widget.initialProfile.upiId);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _upiIdController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tr = AppLocalizations.of(context)!;

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
      contentPadding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
      actionsPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      title: Text(
        tr.yourProfile,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nameController,
              style: const TextStyle(fontSize: 15, height: 1.15),
              decoration: _profileInputDecoration(
                labelText: tr.yourNameRequired,
                icon: Icons.person_outline_rounded,
              ),
              textCapitalization: TextCapitalization.words,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return tr.pleaseEnterYourName;
                }
                return null;
              },
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _phoneController,
              style: const TextStyle(fontSize: 15, height: 1.15),
              decoration: _profileInputDecoration(
                labelText: '${tr.phoneNumber} *',
                hintText: tr.enterPhoneNumber,
                icon: Icons.phone_outlined,
              ),
              keyboardType: TextInputType.phone,
              inputFormatters: FormInputUtils.phoneInputFormatters,
              validator: (value) {
                final phone = value?.trim() ?? '';
                if (phone.isEmpty) {
                  return tr.pleaseEnterPhoneNumber;
                }
                if (!FormInputUtils.isValidOptionalPhone(phone)) {
                  return tr.invalidPhone;
                }
                return null;
              },
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _upiIdController,
              style: const TextStyle(fontSize: 15, height: 1.15),
              decoration: _profileInputDecoration(
                labelText: tr.upiIdOptional,
                hintText: tr.enterUpiId,
                icon: Icons.payments_outlined,
              ),
              keyboardType: TextInputType.emailAddress,
              validator: (value) {
                final upiId = value?.trim() ?? '';
                if (upiId.isEmpty) return null;
                if (!UpiService.isValidUpiId(upiId)) {
                  return tr.invalidUpiId;
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          style: TextButton.styleFrom(
            minimumSize: const Size(80, 42),
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
          child: Text(tr.cancel),
        ),
        FilledButton(
          onPressed: _isSaving ? null : _saveProfile,
          style: FilledButton.styleFrom(
            minimumSize: const Size(92, 42),
            padding: const EdgeInsets.symmetric(horizontal: 18),
          ),
          child: _isSaving
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(tr.save),
        ),
      ],
    );
  }

  InputDecoration _profileInputDecoration({
    required String labelText,
    required IconData icon,
    String? hintText,
  }) {
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      isDense: true,
      labelStyle: const TextStyle(fontSize: 14),
      hintStyle: TextStyle(fontSize: 14, color: Colors.grey.shade500),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      prefixIcon: Icon(icon, size: 19),
      prefixIconConstraints: const BoxConstraints(minWidth: 42, minHeight: 42),
    );
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    final profile = UserProfileModel(
      name: _nameController.text.trim(),
      phone: _phoneController.text.trim(),
      upiId: UpiService.normalizeUpiId(_upiIdController.text),
    );

    await widget.repository.saveProfile(profile);

    if (!mounted) return;
    Navigator.pop(context, profile);
  }
}
