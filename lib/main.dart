// lib/main.dart
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'ads/ads_consent.dart';
import 'backup/auto_backup.dart';
import 'biometric/biometric_prefs.dart';
import 'data/server_migration.dart';
import 'locale_controller.dart';
import 'route_observer.dart';
import 'screens/biometric_lock_screen.dart';
import 'screens/consent_screen.dart';
import 'screens/migration_screen.dart';
import 'screens/web_gate_screen.dart';
import 'sync/drive_sync.dart';
import 'screens/home_screen.dart';
import 'theme.dart';
import 'web/web_session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Kunci ke mode potret saja. UI aplikasi ini sama sekali tidak didesain
  // untuk lanskap (tidak ada satu layar pun yang menanganinya), dan dari
  // logcat perangkat asli terlihat layar hitam (konten Flutter tidak
  // tergambar, hanya banner iklan native yang tetap tampil) selalu terjadi
  // tepat setelah event rotasi layar — kemungkinan besar ada race saat
  // engine Flutter/Skia harus menggambar ulang ke surface Android yang
  // baru saja di-resize akibat rotasi. Mengunci orientasi menghilangkan
  // seluruh kelas bug ini alih-alih menambal gejalanya satu per satu.
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  // Edge-to-edge eksplisit (wajib di Android 15+/API 35 — status & navigation
  // bar jadi transparan dan konten menggambar sampai ke tepi layar sendiri,
  // bukan lewat API Window.setStatusBarColor/setNavigationBarColor yang sudah
  // di-deprecate Android untuk tujuan ini). Warna status/nav bar per-tema
  // diatur lewat AppBarTheme.systemOverlayStyle di theme.dart.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // Data format tanggal untuk kedua bahasa (nama bulan dsb.) — dipakai lewat
  // DateFormat(..., LocaleController.instance.isEnglish ? 'en_US' : 'id_ID')
  // di layar-layar yang menampilkan tanggal dalam bentuk teks panjang.
  await initializeDateFormatting('id_ID', null);
  await initializeDateFormatting('en_US', null);
  await ThemeController.instance.load();
  await LocaleController.instance.load();
  // Versi web: status sinkron harus sudah terbaca sebelum layar pertama
  // (menentukan layar masuk mana yang tampil, lihat _WebGate).
  if (kIsWeb) await DriveSync.init();
  runApp(const DompetDigitalKuApp());
  // Persetujuan iklan (GDPR, hanya muncul untuk pengguna Eropa) lalu
  // inisialisasi SDK AdMob — lihat ads/ads_consent.dart. Device tanpa GMS
  // (Huawei/Honor) tetap di-skip lewat AdsGate di dalamnya.
  AdsConsent.gatherAndInit();
  // Sinkron Google Drive (kalau diaktifkan) — tidak ditunggu, berjalan di
  // belakang setelah UI tampil.
  if (!kIsWeb) DriveSync.init();
  // Salinan otomatis harian di HP (lihat backup/auto_backup.dart).
  AutoBackup.runIfDue();
}

class DompetDigitalKuApp extends StatelessWidget {
  const DompetDigitalKuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.instance,
      builder: (context, mode, _) {
        return ValueListenableBuilder<Locale>(
          valueListenable: LocaleController.instance,
          builder: (context, locale, _) {
            return MaterialApp(
              title: 'DompetDigitalKu',
              debugShowCheckedModeBanner: false,
              navigatorObservers: [routeObserver],
              themeMode: mode,
              theme: buildAppTheme(),
              darkTheme: buildDarkAppTheme(),
              locale: locale,
              supportedLocales: LocaleController.supportedLocales,
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              // Key ini sengaja diikat ke isDark & bahasa aktif: AppColors.xxx
              // dan S.t.xxx yang dipakai di seluruh app itu getter statis
              // biasa (bukan lewat Theme.of/context), jadi Flutter tidak tahu
              // perlu rebuild widget yang sudah ter-mount saat mode
              // gelap/terang atau bahasa berganti — cuma MaterialApp-nya
              // sendiri yang otomatis rebuild. Ganti key di sini memaksa
              // seluruh isi app (mulai dari _AuthGate ke bawah) dibangun
              // ulang total begitu salah satunya berganti, jadi warna/teksnya
              // langsung berubah tanpa perlu refresh manual.
              // Versi web di layar lebar: konten dibatasi selebar ini di
              // tengah (UI aplikasi dirancang untuk layar HP/tablet).
              builder: kIsWeb
                  ? (context, child) => ColoredBox(
                      color: AppColors.bg,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 860),
                          child: child,
                        ),
                      ),
                    )
                  : null,
              home: _AuthGate(
                key: ValueKey(
                  '${ThemeController.instance.isDark}_${locale.languageCode}',
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _AuthGate extends StatefulWidget {
  const _AuthGate({super.key});

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  // (ada data lama di server yang belum dipindah?, kunci sidik jari aktif?)
  // — dicek bareng sekali di awal. Tidak ada lagi layar login: data
  // tersimpan di HP, jadi aplikasi langsung terbuka. Pengguna lama yang
  // masih punya sesi login diarahkan dulu ke layar pindahan data. Sebelum
  // semuanya, pengguna harus menyetujui Kebijakan Privasi & Syarat
  // Ketentuan sekali (ConsentScreen).
  late Future<(bool, bool, bool)> _stateFuture;

  @override
  void initState() {
    super.initState();
    _stateFuture = _check();
  }

  Future<(bool, bool, bool)> _check() => Future.wait([
    ConsentScreen.isAccepted(),
    ServerMigration.isPending(),
    BiometricPrefs.isEnabled(),
  ]).then((r) => (r[0], r[1], r[2]));

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(bool, bool, bool)>(
      future: _stateFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final (consented, migrationPending, biometricLockOn) =
            snapshot.data ?? (false, false, false);
        if (!consented) {
          return ConsentScreen(
            onAccepted: () => setState(() => _stateFuture = _check()),
          );
        }
        if (kIsWeb) return const _WebGate();
        if (migrationPending) return const MigrationScreen();
        return biometricLockOn
            ? const BiometricLockScreen()
            : const HomeScreen();
      },
    );
  }
}

/// Versi web: harus melewati layar masuk (Google + sandi sinkron) dulu
/// setiap tab dibuka; setelah Keluar, kembali ke layar masuk.
class _WebGate extends StatelessWidget {
  const _WebGate();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: WebSession.unlocked,
      builder: (context, unlocked, _) {
        if (unlocked) return const HomeScreen();
        return ValueListenableBuilder<SyncState>(
          valueListenable: DriveSync.state,
          builder: (context, sync, _) => WebGateScreen(
            key: ValueKey(sync.enabled),
            syncEnabled: sync.enabled,
          ),
        );
      },
    );
  }
}
