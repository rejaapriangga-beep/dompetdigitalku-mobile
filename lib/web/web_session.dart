// lib/web/web_session.dart
// Sesi versi web (PC): data tersimpan di penyimpanan browser komputer ini
// dan disinkronkan lewat Google Drive pengguna. "Keluar" menghapus seluruh
// data di browser ini (data tetap ada di Google Drive & HP).
import 'package:flutter/material.dart';
import '../data/local_store.dart';
import '../l10n/app_strings.dart';
import '../sync/drive_sync.dart';
import '../theme.dart';

class WebSession {
  WebSession._();

  /// Sudah melewati layar masuk di tab ini.
  static final unlocked = ValueNotifier(false);

  /// Konfirmasi lalu keluar: sinkron terakhir dulu, hapus sesi & data lokal.
  static Future<void> logout(BuildContext context) async {
    if (!await _confirm(
      context,
      S.t.webLogoutConfirmTitle,
      S.t.webLogoutConfirmBody,
    )) {
      return;
    }
    if (DriveSync.state.value.enabled) {
      await DriveSync.syncNow();
      if (DriveSync.state.value.problem != SyncProblem.none) {
        if (!context.mounted) return;
        if (!await _confirm(
          context,
          S.t.webLogoutConfirmTitle,
          S.t.webLogoutUnsynced,
        )) {
          return;
        }
      }
    }
    await DriveSync.disable();
    await LocalStore.wipeAll();
    unlocked.value = false;
    if (context.mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  static Future<bool> _confirm(
    BuildContext context,
    String title,
    String body,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(S.t.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              S.t.webLogout,
              style: TextStyle(color: AppColors.coral),
            ),
          ),
        ],
      ),
    );
    return ok == true;
  }
}
