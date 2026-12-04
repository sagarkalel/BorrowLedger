import 'dart:developer' as developer;
import 'dart:io';

import 'package:borrow_ledger/l10n/app_localizations.dart';
import 'package:borrow_ledger/presentation/cubit/borrow_lend_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'core/theme/app_theme.dart';
import 'core/services/app_info_service.dart';
import 'core/services/app_lock_discovery_service.dart';
import 'core/services/app_lock_service.dart';
import 'core/services/receipt_attachment_service.dart';
import 'data/repositories/contact_repository.dart';
import 'data/repositories/expense_repository.dart';
import 'data/repositories/split_repository.dart';
import 'data/repositories/transaction_repository.dart';
import 'data/repositories/user_profile_repository.dart';
import 'presentation/cubit/contact_cubit.dart';
import 'presentation/cubit/expense_cubit.dart';
import 'presentation/cubit/locale_cubit.dart';
import 'presentation/cubit/split_cubit.dart';
import 'presentation/cubit/theme_cubit.dart';
import 'presentation/screens/splash_screen.dart';
import 'presentation/widgets/app_lock_gate.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppInfoService.initialize();
  await AppLockService.instance.initialize();
  await AppLockDiscoveryService.instance.initialize();
  try {
    await ReceiptAttachmentService.instance.cleanupOrphanedFiles();
  } catch (error, stackTrace) {
    developer.log(
      'Receipt file cleanup failed; the app will continue.',
      error: error,
      stackTrace: stackTrace,
    );
  }
  try {
    final temporaryDirectory = await getTemporaryDirectory();
    const stalePrefixes = [
      'borrowledger_backup_',
      'borrowledger_import_',
      'borrowledger_import_source_',
      'borrowledger_receipt_import_',
      'borrowledger_avatar_import_',
    ];
    await for (final entity in temporaryDirectory.list()) {
      if (!stalePrefixes.any(
        (prefix) => p.basename(entity.path).startsWith(prefix),
      )) {
        continue;
      }
      await entity.delete(recursive: entity is Directory);
    }
  } catch (error, stackTrace) {
    developer.log(
      'Temporary backup cleanup failed; the app will continue.',
      error: error,
      stackTrace: stackTrace,
    );
  }
  runApp(const BorrowLedgerApp());
}

class BorrowLedgerApp extends StatelessWidget {
  const BorrowLedgerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final tr = AppLocalizations.of(context);

    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider(create: (context) => TransactionRepository()),
        RepositoryProvider(create: (context) => ContactRepository()),
        RepositoryProvider(create: (context) => ExpenseRepository()),
        RepositoryProvider(create: (context) => SplitRepository()),
        RepositoryProvider(create: (context) => UserProfileRepository()),
      ],
      child: Builder(
        builder: (context) {
          return MultiBlocProvider(
            providers: [
              BlocProvider(create: (context) => ThemeCubit()),
              BlocProvider(create: (context) => LocaleCubit()),
              BlocProvider(
                create: (context) => BorrowLendCubit(
                  context.read<TransactionRepository>(),
                  context.read<SplitRepository>(),
                ),
              ),
              BlocProvider(
                create: (context) =>
                    ContactCubit(context.read<ContactRepository>()),
              ),
              BlocProvider(
                create: (context) =>
                    ExpenseCubit(context.read<ExpenseRepository>()),
              ),
              BlocProvider(
                create: (context) =>
                    SplitCubit(context.read<SplitRepository>()),
              ),
            ],
            child: BlocBuilder<ThemeCubit, ThemeMode>(
              builder: (context, themeMode) {
                return BlocBuilder<LocaleCubit, Locale>(
                  builder: (context, locale) {
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        FocusScopeNode currentFocus = FocusScope.of(context);
                        if (!currentFocus.hasPrimaryFocus &&
                            currentFocus.focusedChild != null) {
                          FocusManager.instance.primaryFocus?.unfocus();
                        }
                      },
                      child: MaterialApp(
                        title: tr?.appName,
                        // debugShowCheckedModeBanner: false,

                        // Localization configuration
                        locale: locale,
                        localizationsDelegates: const [
                          AppLocalizations.delegate,
                          GlobalMaterialLocalizations.delegate,
                          GlobalWidgetsLocalizations.delegate,
                          GlobalCupertinoLocalizations.delegate,
                        ],
                        supportedLocales: const [
                          Locale('en'), // English
                          Locale('hi'), // Hindi
                          Locale('mr'), // Marathi
                        ],
                        localeResolutionCallback: (locale, supportedLocales) {
                          if (locale == null) {
                            return supportedLocales.first;
                          }

                          // Check if device locale is supported
                          for (var supportedLocale in supportedLocales) {
                            if (supportedLocale.languageCode ==
                                locale.languageCode) {
                              return supportedLocale;
                            }
                          }

                          // Fallback to English
                          return supportedLocales.first;
                        },

                        theme: AppTheme.lightTheme,
                        darkTheme: AppTheme.darkTheme,
                        themeMode: themeMode,
                        builder: (context, child) => AppLockGate(
                          child: child ?? const SizedBox.shrink(),
                        ),
                        home: const SplashScreen(),
                      ),
                    );
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }
}
