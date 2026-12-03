import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Notificações do sistema no navegador através da Notifications API.
///
/// O painel Web do Admin (Vercel) fica atrás desta camada:
///   • Permissão pedida no arranque do shell (com fallback ao botão no menu).
///   • Quando a tab está escondida, cada evento novo é espelhado como
///     notificação nativa do browser — aparece mesmo com o painel em segundo plano.
class AdminSystemNotifications {
  static bool get isSupported {
    try {
      web.Notification.permission;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Estado da permissão: 'granted' | 'denied' | 'default'.
  static String get permissionStatus {
    if (!isSupported) return 'unsupported';
    return web.Notification.permission;
  }

  /// Pede permissão ao utilizador (idempotente). Retorna true só se granted.
  static Future<bool> ensurePermission() async {
    if (!isSupported) return false;
    try {
      if (web.Notification.permission == 'granted') return true;
      if (web.Notification.permission == 'denied') return false;
      final result = await web.Notification.requestPermission().toDart;
      return result.toDart == 'granted';
    } catch (_) {
      return false;
    }
  }

  /// Mostra uma notificação nativa. `tag` agrupa duplicados.
  static void show({required String title, required String body, String? tag}) {
    if (!isSupported || web.Notification.permission != 'granted') return;
    try {
      web.Notification(
        title,
        web.NotificationOptions(
          body: body,
          tag: tag ?? '',
          icon: 'favicon.png',
        ),
      );
    } catch (_) {
      // Alguns browsers lançam se a página não estiver "desperta"; ignora.
    }
  }
}
