import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Alertas sonoros do painel Web através da API nativa de áudio do browser.
///
/// Toca em tempo real assim que a actividade crítica entra no centro
/// de actividade — inclusive com a tab em segundo plano. O browser
/// só permite som após o primeiro gesto do admin (login/clique).
class AdminAlertSounds {
  static bool get isSupported => true;

  /// Toca o ficheiro uma vez, sem bloquear a interface.
  static void play(String asset) {
    try {
      final element = web.HTMLAudioElement()
        ..src = asset
        ..volume = 0.9;
      element.onended = (() => element.remove()).toJS;
      element.play().toDart.then<void>((_) {}, onError: (_) {});
    } catch (_) {
      // Política de autoplay/bloqueio do browser: falha silenciosa.
    }
  }

  static void playSos() => play('assets/audio/ringtone.mp3');

  static void playNewRequest() =>
      play('assets/audio/solicitacao_motorista.mp3');
}
