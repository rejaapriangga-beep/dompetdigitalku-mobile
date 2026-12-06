// lib/screens/web_gate_screen.dart
// Layar masuk versi web (PC). Dua keadaan:
// - Belum tersambung: jelaskan cara kerjanya lalu buka Sinkron Google Drive
//   (pilih akun → masukkan/buat sandi sinkron) — data diambil dari Drive.
// - Sudah tersambung (data ada di browser ini): masuk Google lagi supaya
//   data terbaru dari HP ikut terambil; atau buka tanpa sinkron.
import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../sync/drive_sync.dart';
import '../theme.dart';
import '../web/web_session.dart';
import 'sync_screen.dart';

class WebGateScreen extends StatefulWidget {
  final bool syncEnabled;

  const WebGateScreen({super.key, required this.syncEnabled});

  @override
  State<WebGateScreen> createState() => _WebGateScreenState();
}

class _WebGateScreenState extends State<WebGateScreen> {
  bool _working = false;
  String? _error;

  Future<void> _connect() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SyncScreen(popWhenEnabled: true)),
    );
    if (DriveSync.state.value.enabled) WebSession.unlocked.value = true;
  }

  Future<void> _unlock() async {
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      if (await DriveSync.reconnect()) {
        WebSession.unlocked.value = true;
        return;
      }
    } catch (_) {
      if (mounted) setState(() => _error = S.t.syncConnectFailed);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = DriveSync.state.value.email;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.account_balance_wallet_rounded,
                  size: 56,
                  color: AppColors.primary,
                ),
                const SizedBox(height: 16),
                Text(
                  widget.syncEnabled ? S.t.webUnlockTitle : S.t.webWelcomeTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  widget.syncEnabled ? S.t.webUnlockBody : S.t.webWelcomeBody,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.inkSoft, height: 1.4),
                ),
                if (widget.syncEnabled && email != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    email,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _working
                      ? null
                      : (widget.syncEnabled ? _unlock : _connect),
                  icon: _working
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.login),
                  label: Text(S.t.webConnectButton),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.coral),
                  ),
                ],
                if (widget.syncEnabled) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _working
                        ? null
                        : () => WebSession.unlocked.value = true,
                    child: Text(S.t.webContinueOffline),
                  ),
                  TextButton(
                    onPressed: _working
                        ? null
                        : () => WebSession.logout(context),
                    child: Text(
                      S.t.webLogout,
                      style: TextStyle(color: AppColors.coral),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  S.t.webSharedComputerNote,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
